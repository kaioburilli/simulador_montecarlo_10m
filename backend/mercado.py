import math
import os
from datetime import datetime
from zoneinfo import ZoneInfo

import httpx
import numpy as np

SP = ZoneInfo("America/Sao_Paulo")


def instante(valor):
    if isinstance(valor, (float, int)):
        return datetime.fromtimestamp(valor, SP)
    data = datetime.fromisoformat(valor)
    return data.astimezone(SP) if data.tzinfo else data.replace(tzinfo=SP)


def positivo(valor):
    return type(valor) in (float, int) and math.isfinite(valor) and valor > 0


def validos(linhas, campo):
    for linha in linhas or []:
        if not isinstance(linha, dict) or not positivo(linha.get(campo)):
            continue
        try:
            yield instante(linha["date"]), linha[campo]
        except (KeyError, ValueError, TypeError, OSError, OverflowError):
            continue


def historico(linhas):
    precos = {hora.date(): preco for hora, preco in validos(linhas, "adjustedClose")}
    datas = sorted(precos)[-253:]
    if len(datas) < 253:
        motivo = (f"Histórico insuficiente ({len(datas)} de 253 fechamentos ajustados)."
                  if datas else "A fonte não forneceu fechamentos ajustados válidos.")
        return {"sigma": None, "motivo": motivo}
    retornos = np.diff(np.log([precos[d] for d in datas]))
    return dict(sigma=np.std(retornos, ddof=1) * np.sqrt(252),
                inicio=datas[0], fim=datas[-1], retornos=len(retornos))


async def consultar(ticker):
    token = os.getenv("BRAPI_TOKEN", "").strip()
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    url = f"https://brapi.dev/api/quote/{ticker}"
    async with httpx.AsyncClient(headers=headers, timeout=10) as client:
        resposta = await client.get(url, params={"range": "2y", "interval": "1d"})
        if resposta.is_error:
            resposta = await client.get(url)
        resposta.raise_for_status()
        item = resposta.json()["results"][0]
    if item["symbol"] != ticker or item.get("currency", "BRL") != "BRL":
        raise ValueError()
    linhas = item.get("historicalDataPrice") or []
    preco = item.get("regularMarketPrice")
    hora = item.get("regularMarketTime")
    tipo = "Última cotação"
    if not positivo(preco) or not hora:
        ultimo = max(validos(linhas, "close"), default=None)
        if not ultimo:
            raise ValueError("Sem preço disponível.")
        hora, preco = ultimo
        tipo = "Fechamento"
    else:
        hora = instante(hora)
    return dict(ticker=ticker, preco=preco, data=hora, tipo=tipo,
                fonte="brapi", atraso=item.get("exchangeDataDelayedBy"),
                **historico(linhas))
