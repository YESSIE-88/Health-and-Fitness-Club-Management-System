k# Health & Fitness Club Management System
COMP 3005 final project.

## Files
- `README.md` — this file.
- `.gitignore` — ignore Python/env files.
- `.env.example` — sample DB env vars.
- `requirements.txt` — Python dependencies.

### `sql/`
- `DDL.sql` — schema, constraints, view, trigger, index.
- `DML.sql` — sample data.
- `reset.sql` — drop/recreate helper.

### `app/`
- `main.py` — entrypoint / role menu.
- `config.py` — load DB config.
- `db.py` — DB connection/query helpers.
- `services/member_service.py` — member operations.
- `services/trainer_service.py` — trainer operations.
- `services/admin_service.py` — admin operations.
- `cli/member_menu.py` — member CLI.
- `cli/trainer_menu.py` — trainer CLI.
- `cli/admin_menu.py` — admin CLI.
- `utils/validators.py` — shared validation helpers.
- `__init__.py` files — package markers.

### `docs/`
- `ERD.pdf` — ER diagram placeholder.
- `mapping.md` — ER-to-relational + normalization notes.
- `report.md` — report draft.

### `tests/`
- `.gitkeep` — keeps the tests directory.


# Installation Steps

Run once from the repo root:

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
pip install -r requirements.txt
```

Run every new terminal session:

```bash
source .venv/bin/activate
```

