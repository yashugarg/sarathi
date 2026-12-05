FROM python:3.12-slim

COPY --from=ghcr.io/astral-sh/uv:0.7.9 /uv /usr/local/bin/uv

ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy PYTHONUNBUFFERED=1 PATH="/app/.venv/bin:$PATH"
WORKDIR /app

COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

COPY sarathi ./sarathi
# Demo seed + mandi snapshot (/app/seed), staged into the build context by infra/deploy.sh
COPY seed ./seed
RUN useradd --system --no-create-home app
USER app

ENV PORT=8080
CMD ["sh", "-c", "exec uvicorn sarathi.main:app --host 0.0.0.0 --port ${PORT}"]
