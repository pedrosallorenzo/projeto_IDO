from pathlib import Path
import time

from fastapi import FastAPI, Request
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest
from starlette.responses import Response

from app.metrics import (
    http_request_duration_seconds,
    http_requests_total,
)
from app.routes import reservas, salas, usuarios


BASE_DIR = Path(__file__).resolve().parent


app = FastAPI(
    title="Sistema de Reservas de Salas/Eventos"
)


@app.middleware("http")
async def prometheus_middleware(request: Request, call_next):
    inicio = time.perf_counter()

    response = await call_next(request)

    duracao = time.perf_counter() - inicio
    path = request.url.path

    http_requests_total.labels(
        method=request.method,
        path=path,
        status=response.status_code
    ).inc()

    http_request_duration_seconds.labels(
        method=request.method,
        path=path
    ).observe(duracao)

    return response


app.mount(
    "/static",
    StaticFiles(directory=BASE_DIR / "static"),
    name="static"
)


app.include_router(usuarios.router)
app.include_router(salas.router)
app.include_router(reservas.router)


@app.get("/metrics", include_in_schema=False)
def metrics():
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST
    )


@app.get("/health", include_in_schema=False)
def health():
    return {"status": "ok"}


@app.get("/", include_in_schema=False)
def home():
    return FileResponse(
        BASE_DIR / "static" / "index.html"
    )