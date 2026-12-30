import numpy as np
from pydantic import BaseModel, ConfigDict, Field


class Parametros(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False, strict=True, extra="forbid")
    preco: float = Field(gt=0)
    sigma: float = Field(ge=0)
    mu: float
    anos: int = Field(gt=0)
    dy_medio: float = Field(ge=0)
    cdi_anual: float = Field(gt=-1)


def simular(p: Parametros, *, n=10_000_000, seed=None):
    rng = np.random.default_rng(seed)
    preco = np.full(n, p.preco, dtype=np.float64)
    proventos = np.zeros_like(preco)
    buffer = np.empty_like(preco)
    with np.errstate(over="raise", invalid="raise", divide="raise"):
        tendencia = p.mu - 0.5 * p.sigma**2
        for _ in range(p.anos):
            rng.standard_normal(out=buffer)
            buffer *= p.sigma
            buffer += tendencia
            np.exp(buffer, out=buffer)
            preco *= buffer
            np.multiply(preco, p.dy_medio, out=buffer)
            proventos += buffer
        return agregar(p, preco, proventos, buffer)


def agregar(p, preco, proventos, patrimonio):
    fator = (1 + p.cdi_anual) ** p.anos
    referencia = p.preco * fator
    np.add(preco, proventos, out=patrimonio)
    vitorias = sum(np.count_nonzero(patrimonio[i:i + 100_000] > referencia)
                   for i in range(0, preco.size, 100_000))
    # Os três vetores podem ser particionados após formar o patrimônio pareado.
    colunas = {}
    for nome, retorno, vetor, base in (
        ("preco", "valorizacao", preco, 1),
        ("proventos", "retorno_proventos", proventos, 0),
        ("patrimonio", "rentabilidade_total", patrimonio, 1),
    ):
        resumo = estatisticas(vetor)
        colunas[nome] = resumo
        # Uma transformação afim crescente preserva os quantis.
        colunas[retorno] = {
            chave: valor / p.preco - (0 if chave == "desvio" else base)
            for chave, valor in resumo.items()
        }
    return dict(quantidade=preco.size, anos=p.anos, dy_medio=p.dy_medio,
                cdi_anual=p.cdi_anual, cdi_acumulado=fator - 1,
                patrimonio_cdi=referencia, probabilidade_superar_cdi=vitorias / preco.size,
                estatisticas=colunas)


def estatisticas(valores):
    media = valores.mean()
    soma = 0.0
    for inicio in range(0, valores.size, 100_000):
        desvios = valores[inicio:inicio + 100_000] - media
        soma += np.sum(np.square(desvios, out=desvios))
    desvio = np.sqrt(soma / valores.size)
    quantis = [5, 20, 50, 70, 90, 95]
    pontos = np.percentile(valores, quantis, overwrite_input=True)
    return dict(media=media, desvio=desvio, **{f"p{q}": v for q, v in zip(quantis, pontos)})
