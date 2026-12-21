
## This project

A Python package: uv for dependencies (`pyproject.toml`, `uv.lock`), pytest, ruff and basedpyright.

- Code in `src/<module_name>/`, tests in `tests/`
- Run: `uv run <project_name>`
- Test: `uv run pytest`
- Check before committing: `uv run ruff format`, `uv run ruff check`, `uv run basedpyright`
- Change dependencies with `uv add` (`--dev` for tools), never with pip
