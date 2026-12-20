
## This project

A FastAPI service: uv for dependencies, Pydantic and Pydantic Settings, pytest, ruff and basedpyright.

- In `src/<module_name>/`: `main.py` builds the app, routes are in `api/`, request and response schemas in `schemas/`, settings in `core/config.py`
- Run: `uv run uvicorn <module_name>.main:app --reload`, with the API docs at http://localhost:8000/docs
- Test: `uv run pytest`, through FastAPI's `TestClient`
- Check before committing: `uv run ruff format`, `uv run ruff check`, `uv run basedpyright`
- Change dependencies with `uv add` (`--dev` for tools), never with pip
- Keep route handlers thin: validation goes through Pydantic models, logic into modules the routes call
- App settings (host, port, debug) come from `.env` locally (gitignored), and `.env.example` lists them
- API keys come from the Keychain through `.mise.toml` (see API keys), never `.env`. Pydantic Settings reads both from the environment.
