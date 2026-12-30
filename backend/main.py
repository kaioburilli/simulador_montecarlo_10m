import asyncio
import re
from datetime import datetime
from pathlib import Path
from threading import Lock

import httpx
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

import gemini
import mercado
from monte_carlo import Parametros, simular

load_dotenv(Path(__file__).with_name(".env"))
app = FastAPI(title="Simulador MonteCarlo 1M")
ocupado = Lock()


@app.exception_handler(RequestValidationError)
async def invalido(request: Request, exc: RequestValidationError):
    return JSONResponse(status_code=422, content={"detail": "Confira os parâmetros informados."})


@app.get("/acoes/{ticker}")
async def acao(ticker: str):
    ticker = ticker.strip().upper()
    if not re.fullmatch(r"[A-Z][A-Z0-9]{3}(?:[3-8]|11)", ticker):
        raise HTTPException(422, "Código de ação inválido. Exemplo: PETR4.")
    try:
        dados = await mercado.consultar(ticker)
    except httpx.HTTPStatusError as erro:
        if erro.response.status_code == 404:
            raise HTTPException(404, "Ação não encontrada.") from None
        raise HTTPException(502, "Consulta recusada pela brapi. Confira o token e o plano.") from None
    except (httpx.HTTPError, ValueError, IndexError, KeyError, TypeError,
            StopIteration, RuntimeError, OverflowError, OSError):
        raise HTTPException(502, "Cotação indisponível na brapi. Preencha os campos manualmente.") from None
    hoje = datetime.now(mercado.SP).date()
    dados["ano"] = hoje.year + 1
    dados["dy"], dados["historico_dy"] = await asyncio.gather(
        asyncio.to_thread(gemini.projetar, ticker, hoje),
        asyncio.to_thread(gemini.historico, ticker, hoje),
    )
    return dados


@app.post("/simular")
def calcular(p: Parametros):
    if not ocupado.acquire(blocking=False):
        raise HTTPException(409, "Já existe uma simulação em andamento.")
    try:
        return simular(p)
    except (OverflowError, FloatingPointError):
        raise HTTPException(422, "Parâmetros fora dos limites numéricos.") from None
    finally:
        ocupado.release()
