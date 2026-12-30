from datetime import date, timedelta
from types import SimpleNamespace as Obj
from unittest.mock import Mock

import httpx
import numpy as np
import pytest
from fastapi.testclient import TestClient

import gemini
import main
import mercado
from monte_carlo import Parametros, simular

api = TestClient(main.app)
entrada = dict(preco=42, sigma=0.25, mu=-0.05, anos=4, dy_medio=0.05, cdi_anual=0.1)


def test_zero():
    p = Parametros(**dict(entrada, sigma=0))
    r = simular(p, n=1234)
    assert r["quantidade"] == 1234
    coluna = r["estatisticas"]["preco"]
    for k in ("media", "p5", "p50", "p70", "p95"):
        assert coluna[k] == pytest.approx(p.preco * np.exp(p.mu * p.anos))
    assert coluna["desvio"] == pytest.approx(0)


def test_semente():
    p = Parametros(**entrada)
    z = np.random.default_rng(97).standard_normal((p.anos, 120000))
    precos = p.preco * np.exp(np.cumsum(p.mu - p.sigma**2 / 2 + p.sigma * z, axis=0))
    caixa = precos.sum(axis=0) * p.dy_medio
    patrimonio = precos[-1] + caixa
    r = simular(p, n=z.shape[1], seed=97)
    esperado = dict(preco=precos[-1], valorizacao=precos[-1]/p.preco - 1,
                    proventos=caixa, retorno_proventos=caixa/p.preco,
                    patrimonio=patrimonio, rentabilidade_total=patrimonio/p.preco - 1)
    for nome, valores in esperado.items():
        coluna = r["estatisticas"][nome]
        assert coluna["media"] == pytest.approx(valores.mean())
        assert coluna["desvio"] == pytest.approx(valores.std())
        for q in (5, 20, 50, 70, 90, 95):
            assert coluna[f"p{q}"] == pytest.approx(np.percentile(valores, q))
    assert r["probabilidade_superar_cdi"] == np.mean(patrimonio > r["patrimonio_cdi"])


@pytest.mark.parametrize("campo,v", [("preco", 0), ("anos", -1), ("sigma", -1),
                                     ("mu", "inf"), ("mu", True), ("anos", 1.2), ("anos", True),
                                     ("dy_medio", -0.01), ("cdi_anual", -1), ("cdi_anual", "nan")])
def test_parametros(campo, v):
    assert api.post("/simular", json={**entrada, campo: v}).status_code == 422


def test_ocupado():
    with main.ocupado:
        assert api.post("/simular", json=entrada).status_code == 409


def test_invalido(monkeypatch):
    mock = Mock()
    monkeypatch.setattr(mercado, "consultar", mock)
    assert api.get("/acoes/PE-TR4").status_code == 422
    mock.assert_not_called()


def serie(n):
    return [{"date": str(date(2024, 1, 1) + timedelta(days=i)),
             "adjustedClose": 10 + i % 17, "close": 20} for i in range(n)]


def test_volatilidade():
    linhas = serie(270)
    r = mercado.historico(linhas[::-1] + [linhas[-1], {"adjustedClose": -1}])
    valores = [x["adjustedClose"] for x in linhas[-253:]]
    assert r["sigma"] == pytest.approx(np.std(np.diff(np.log(valores)), ddof=1)*np.sqrt(252))
    assert r["retornos"] == 252
    assert str(r["inicio"]) == linhas[-253]["date"]
    assert mercado.historico(serie(252))["sigma"] is None
    assert mercado.historico([{"close": 32}])["sigma"] is None


def test_consulta(monkeypatch):
    async def get(self, url, **kwargs):
        assert url.endswith("/PETR4")
        return httpx.Response(200, request=httpx.Request("GET", url),
                              json={"results": [{"symbol": "PETR4", "historicalDataPrice": serie(253)}]})
    monkeypatch.setattr(httpx.AsyncClient, "get", get)
    monkeypatch.setenv("GEMINI_API_KEY", "teste")
    monkeypatch.setenv("GEMINI_MODEL", "teste")
    monkeypatch.setattr(gemini.genai, "Client", Mock(side_effect=RuntimeError))
    r = api.get("/acoes/%20petr4%20").json()
    assert r["preco"] == 20 and r["tipo"] == "Fechamento"
    assert r["dy"] is None and r["sigma"] > 0
    assert r["historico_dy"]["media"] is None


def test_evidencia():
    linha = "PETR4|PN|2027|2026-06-01|8,5"
    apoio = Obj(segment=Obj(text=linha), grounding_chunk_indices=[0])
    meta = Obj(web_search_queries=["PETR4 PN 2027"], grounding_supports=[apoio],
               grounding_chunks=[Obj(web=Obj(uri="https://example.org/relatorio"))])
    resposta = Obj(text=linha, candidates=[Obj(grounding_metadata=meta)])
    hoje = date(2026, 12, 31)
    assert gemini.validar(resposta, "PETR4", "PN", hoje)["taxa"] == 0.085
    for texto in ("PETR3|ON|2027|2026-06-01|8", linha.replace("PN", "ON"),
                  linha.replace("2027", "2026"), linha.replace("8,5", "9")):
        resposta.text = texto
        assert gemini.validar(resposta, "PETR4", "PN", hoje) is None
    resposta.text = linha
    meta.grounding_supports = []
    assert gemini.validar(resposta, "PETR4", "PN", hoje) is None


def test_fechamentos(monkeypatch):
    class Choques:
        def __init__(self):
            self.fatores = iter([1, 1.5])

        def standard_normal(self, out):
            out.fill(np.log(next(self.fatores)))

    monkeypatch.setattr(np.random, "default_rng", lambda seed: Choques())
    for anos, caixa in [(1, 2), (2, 5)]:
        p = Parametros(**dict(entrada, preco=40, anos=anos, mu=0.5, sigma=1))
        resumo = simular(p, n=10)["estatisticas"]
        assert resumo["proventos"]["media"] == pytest.approx(caixa)
    assert resumo["patrimonio"]["media"] == 65
    assert resumo["valorizacao"]["media"] == 0.5
    assert resumo["retorno_proventos"]["media"] == 0.125
    assert resumo["rentabilidade_total"]["media"] == 0.625


@pytest.mark.parametrize("cdi,esperado", [(0, 1), (0.10, 0), (-0.02, 1)])
def test_sem_reinvestimento(cdi, esperado):
    p = Parametros(**dict(entrada, preco=40, sigma=0, mu=0, cdi_anual=cdi))
    r = simular(p, n=100)
    assert r["estatisticas"]["preco"]["media"] == 40
    assert r["estatisticas"]["rentabilidade_total"]["p50"] == pytest.approx(0.2)
    assert r["cdi_acumulado"] == (1+cdi)**4 - 1
    assert r["probabilidade_superar_cdi"] == esperado


def test_sem_dy():
    r = simular(Parametros(**dict(entrada, dy_medio=0)), n=100, seed=12)
    assert r["estatisticas"]["valorizacao"] == r["estatisticas"]["rentabilidade_total"]


def test_empate_e_sete_vitorias():
    from monte_carlo import agregar
    p = Parametros(**dict(entrada, mu=0, sigma=0, dy_medio=0, cdi_anual=0))
    assert simular(p, n=10)["probabilidade_superar_cdi"] == 0
    precos = np.array([41., 42., 42.] + [43.]*7)
    r = agregar(p, precos, np.zeros(10), np.empty(10))
    assert r["probabilidade_superar_cdi"] == 0.7


hoje = date(2026, 1, 1)


def pesquisa(taxas=(2, 4, 6, 8), media=5):
    linhas = [f"PETR4|PN|{ano}|{taxa}|{'PAGO' if taxa else 'SEM_PROVENTOS'}|PRECO_FINAL"
              for ano, taxa in zip(gemini.janela(hoje), taxas)]
    meta = Obj(web_search_queries=["PETR4"], grounding_supports=[
        Obj(segment=Obj(text=texto), grounding_chunk_indices=[i])
        for i, texto in enumerate(linhas)], grounding_chunks=[
            Obj(web=Obj(uri=f"https://example.org/{i}")) for i in range(len(linhas))])
    return Obj(text="\n".join(linhas + [f"PETR4|PN|MEDIA|{media}"]),
               candidates=[Obj(grounding_metadata=meta)])


def validar(r):
    return gemini.validar_historico(r, "PETR4", "PN", hoje)


def test_media():
    r = validar(pesquisa(media="5,01"))
    assert r["media"] == 0.05
    assert [i["ano"] for i in r["valores"]] == [2022, 2023, 2024, 2025]
    assert [i["taxa"] for i in r["valores"]] == [0.02, 0.04, 0.06, 0.08]
    assert validar(pesquisa((0, 4, 6, 8), 4.5))["media"] == 0.045
    assert validar(pesquisa(media=5.011))["media"] is None
    assert validar(pesquisa((2, 4, 6)))["media"] is None


@pytest.mark.parametrize("antes,depois", [("PETR4", "PETR3"), ("PN", "ON"), ("2022", "2026"),
                                          ("2|PAGO", "0|PAGO"), ("PRECO_FINAL", "PRECO_MEDIO")])
def test_inconsistente(antes, depois):
    r = pesquisa()
    r.text = r.text.replace(antes, depois, 1)
    r.candidates[0].grounding_metadata.grounding_supports[0].segment.text = r.text.splitlines()[0]
    dados = validar(r)
    assert dados["media"] is None
    assert dados["valores"][-1]["taxa"] == 0.08


def test_sem_fonte():
    r = pesquisa()
    r.candidates[0].grounding_metadata.grounding_chunks[1].web.uri = None
    dados = validar(r)
    assert dados["media"] is None and dados["valores"][1]["taxa"] is None
    assert dados["valores"][0]["fontes"] == ["https://example.org/0"]


def test_busca_historica_com_sdk(monkeypatch):
    monkeypatch.setenv("GEMINI_API_KEY", "chave-simulada")
    monkeypatch.setenv("GEMINI_MODEL", "modelo-simulado")
    cliente = Mock()
    cliente.models.generate_content.return_value = pesquisa()
    contexto = Mock()
    contexto.__enter__ = Mock(return_value=cliente)
    contexto.__exit__ = Mock(return_value=False)
    monkeypatch.setattr(gemini.genai, "Client", Mock(return_value=contexto))
    r = gemini.historico("PETR4", hoje)
    assert r["media"] == 0.05
    args = cliente.models.generate_content.call_args.kwargs
    assert args["config"].tools[0].google_search is not None
    assert args["model"] == "modelo-simulado"
    assert "2022, 2023, 2024, 2025" in args["contents"]
    assert "chave-simulada" not in str(r)


def test_sem_pagamento_confirmado_e_sem_busca():
    r = pesquisa((0, 4, 6, 8), media=4.5)
    r.text = r.text.replace("SEM_PROVENTOS", "AUSENTE")
    assert validar(r)["valores"][0]["taxa"] is None
    r = pesquisa()
    r.candidates[0].grounding_metadata.web_search_queries = []
    assert validar(r)["media"] is None


def test_fontes_invalidas_preservam_outros_anos():
    r = pesquisa()
    meta = r.candidates[0].grounding_metadata
    meta.grounding_chunks[0].web.uri = "https://"
    meta.grounding_supports[1].grounding_chunk_indices = [9]
    assert [x["taxa"] for x in validar(r)["valores"]] == [None, None, 0.06, 0.08]


def test_agregados_http(monkeypatch):
    def pequeno(p):
        return simular(p, n=10, seed=123)
    monkeypatch.setattr(main, "simular", pequeno)
    r = api.post("/simular", json=dict(entrada, mu=0, sigma=0, preco=40))
    assert r.status_code == 200
    dados = r.json()
    assert dados["patrimonio_cdi"] == pytest.approx(40 * 1.1**4)
    assert len(dados["estatisticas"]) == 6
    assert all(len(coluna) == 8 for coluna in dados["estatisticas"].values())
    assert dados["estatisticas"]["proventos"]["media"] == 8
    for campo in ["dy_medio", "cdi_anual"]:
        assert api.post("/simular", json={k:v for k,v in entrada.items() if k != campo}).status_code == 422
