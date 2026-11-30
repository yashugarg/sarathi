from fastapi import FastAPI

from sarathi.logging import configure_logging


def create_app() -> FastAPI:
    configure_logging()
    app = FastAPI(title="sarathi-api")

    # Not /healthz: Cloud Run reserves paths ending in "z".
    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    return app


app = create_app()
