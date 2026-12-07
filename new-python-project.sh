#!/bin/bash
# Python Project Generator
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: new-python-project <project-name> [--web|--flask|--data|--cli]

Options:
  --web    FastAPI + PostgreSQL + Docker Compose
  --flask  Flask starter (the previous --web template)
  --data   Data science project
  --cli    CLI application
  -h, --help  Show this help

Set PROJECTS_DIR to override the default output directory (~/projects).
HELP
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    usage
    exit 0
fi

PROJECT_NAME="${1:-}"
PROJECT_TYPE="${2:-}"
if [[ "$#" -lt 1 || "$#" -gt 2 || ! "$PROJECT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
    echo "Error: use a project name containing letters, numbers, dots, underscores or hyphens." >&2
    usage >&2
    exit 2
fi

case "$PROJECT_TYPE" in
    ""|--web|--flask|--data|--cli) ;;
    *) printf 'Error: unknown project type %s\n' "$PROJECT_TYPE" >&2; usage >&2; exit 2 ;;
esac

if ! command -v git >/dev/null 2>&1; then
    echo "Error: Git is required to initialize the project." >&2
    exit 1
fi
if [[ "$PROJECT_TYPE" != "--web" ]] && ! command -v uv >/dev/null 2>&1; then
    echo "Error: uv is required for this project type." >&2
    exit 1
fi

PROJECT_ROOT="${PROJECTS_DIR:-$HOME/projects}"
mkdir -p -- "$PROJECT_ROOT"
PROJECT_DIR="$(cd -- "$PROJECT_ROOT" && pwd -P)/$PROJECT_NAME"
if ! mkdir -- "$PROJECT_DIR"; then
    echo "Error: could not create '$PROJECT_DIR' (it may already exist)." >&2
    exit 1
fi
cd -- "$PROJECT_DIR"
printf 'Creating Python project: %s\nLocation: %s\n\n' "$PROJECT_NAME" "$PROJECT_DIR"

# Docker-first web projects also work on hosts where uv isn't installed.
if command -v uv >/dev/null 2>&1; then
    echo "=== Creating virtual environment with uv ==="
    if ! uv venv; then
        if [[ "$PROJECT_TYPE" != "--web" ]]; then exit 1; fi
        echo "Note: uv could not create a local environment. Docker setup is still available." >&2
    fi
fi

# Determine project type and dependencies
case "$PROJECT_TYPE" in
    --web)
        PROJECT_FLAVOR="FastAPI + PostgreSQL"
        REQUIREMENTS="fastapi>=0.115,<1
uvicorn>=0.34,<1
psycopg[binary]>=3.2,<4
python-dotenv>=1,<2"
        ;;
    --flask)
        PROJECT_FLAVOR="Flask Web Application"
        REQUIREMENTS="flask>=3.0.0
python-dotenv>=1.0.0
requests>=2.31.0"
        ;;
    --data)
        PROJECT_FLAVOR="Data Science"
        REQUIREMENTS="pandas>=2.0.0
numpy>=1.24.0
matplotlib>=3.7.0
seaborn>=0.12.0
jupyter>=1.0.0
scikit-learn>=1.3.0
python-dotenv>=1.0.0"
        ;;
    --cli)
        PROJECT_FLAVOR="CLI Application"
        REQUIREMENTS="click>=8.1.0
rich>=13.7.0
typer>=0.9.0
python-dotenv>=1.0.0
requests>=2.31.0"
        ;;
    *)
        PROJECT_FLAVOR="General"
        REQUIREMENTS="requests>=2.31.0
python-dotenv>=1.0.0"
        ;;
esac

# Keep development dependencies out of the web container.
if [[ "$PROJECT_TYPE" == "--web" ]]; then
    printf '%s\n' "$REQUIREMENTS" > requirements.txt
    cat > requirements-dev.txt <<'EOF'
-r requirements.txt
httpx>=0.28,<1
pytest>=8,<10
ruff>=0.9,<1
EOF
else
    cat > requirements.txt <<EOF
# $PROJECT_FLAVOR Project Dependencies
$REQUIREMENTS

# Development
pytest>=7.4.0
pytest-cov>=4.1.0
black>=23.12.0
ruff>=0.1.0
EOF
fi

# Create .gitignore
cat > .gitignore << 'EOF'
# Virtual environment
.venv/
venv/
env/

# Python
__pycache__/
*.py[cod]
*$py.class
*.so
.Python
build/
dist/
*.egg-info/

# IDE
.vscode/
.idea/
*.swp
*.swo

# Environment
.env
.env.local
*.env

# Testing
.coverage
htmlcov/
.pytest_cache/

# OS
.DS_Store
Thumbs.db

# Jupyter
.ipynb_checkpoints/
*.ipynb
EOF

# Create .env template
cat > .env.example << 'EOF'
# Environment variables template
# Copy to .env and fill in your values
DEBUG=True
EOF

# Create README.md
cat > README.md << EOF
# $PROJECT_NAME

$PROJECT_FLAVOR project.

## Setup

1. Activate virtual environment:
   \`\`\`bash
   source .venv/bin/activate
   \`\`\`

2. Install dependencies:
   \`\`\`bash
   uv pip install -r requirements.txt
   \`\`\`

3. Copy environment file:
   \`\`\`bash
   cp .env.example .env
   # Edit .env with your configuration
   \`\`\`

4. Run the application:
   \`\`\`bash
   python main.py
   \`\`\`

## Development

Run tests:
\`\`\`bash
pytest
\`\`\`

Format code:
\`\`\`bash
black .
ruff check .
\`\`\`

## Project Structure

\`\`\`
$PROJECT_NAME/
├── main.py           # Entry point
├── requirements.txt  # Dependencies
├── .env.example     # Environment template
├── .gitignore
├── README.md
└── tests/           # Test files
\`\`\`
EOF

# Create main.py based on type
case "$PROJECT_TYPE" in
    --web)
        cat > main.py <<'EOF'
#!/usr/bin/env python3
"""Starter API for local development."""
import logging

import psycopg
from fastapi import FastAPI, HTTPException

from db import connect

app = FastAPI(title="Starter API")
log = logging.getLogger(__name__)


@app.get("/")
def index() -> dict[str, str]:
    return {"message": "FastAPI is running", "docs": "/docs"}


@app.get("/health")
def health() -> dict[str, str]:
    """Liveness does not depend on the database."""
    return {"status": "ok"}


@app.get("/ready")
def ready() -> dict[str, str]:
    """Check that PostgreSQL accepts authenticated queries."""
    try:
        with connect() as conn:
            conn.execute("SELECT 1").fetchone()
    except psycopg.Error as exc:
        log.warning("PostgreSQL readiness check failed: %s", type(exc).__name__)
        raise HTTPException(status_code=503, detail="Database unavailable") from exc
    return {"status": "ready", "database": "postgresql"}


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("main:app", host="127.0.0.1", port=8000)
EOF
        ;;
    --flask)
        cat > main.py << 'EOF'
#!/usr/bin/env python3
"""
Web application entry point
"""
from flask import Flask
from dotenv import load_dotenv
import os

load_dotenv()

app = Flask(__name__)

@app.route('/')
def index():
    return {'message': 'Hello from Flask!', 'status': 'running'}

@app.route('/health')
def health():
    return {'status': 'healthy'}

if __name__ == '__main__':
    debug = os.getenv('DEBUG', 'False').lower() == 'true'
    app.run(debug=debug, host='0.0.0.0', port=5000)
EOF
        ;;
    --data)
        cat > main.py << 'EOF'
#!/usr/bin/env python3
"""
Data science project
"""
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
from dotenv import load_dotenv

load_dotenv()

def main():
    print("Data Science Project initialized")

    # Example: Create sample data
    data = pd.DataFrame({
        'x': np.random.randn(100),
        'y': np.random.randn(100)
    })

    print(f"Generated {len(data)} data points")
    print(data.describe())

    # Example: Simple plot
    # plt.scatter(data['x'], data['y'])
    # plt.savefig('output.png')

if __name__ == '__main__':
    main()
EOF
        ;;
    --cli)
        cat > main.py << 'EOF'
#!/usr/bin/env python3
"""
CLI application
"""
import click
from rich.console import Console
from dotenv import load_dotenv

load_dotenv()
console = Console()

@click.group()
def cli():
    """CLI Application"""
    pass

@cli.command()
@click.argument('name')
def greet(name):
    """Greet someone"""
    console.print(f"[bold green]Hello, {name}![/bold green]")

@cli.command()
def status():
    """Show application status"""
    console.print("[bold blue]Application is running[/bold blue]")

if __name__ == '__main__':
    cli()
EOF
        ;;
    *)
        cat > main.py << 'EOF'
#!/usr/bin/env python3
"""
Main application entry point
"""
from dotenv import load_dotenv
import os

load_dotenv()

def main():
    print("Python project initialized!")
    debug = os.getenv('DEBUG', 'False')
    print(f"Debug mode: {debug}")

if __name__ == '__main__':
    main()
EOF
        ;;
esac

chmod +x main.py

# Create tests directory
mkdir -p tests
cat > tests/__init__.py << 'EOF'
EOF

cat > tests/test_main.py << 'EOF'
"""
Test suite
"""
def test_example():
    assert True, "Example test"
EOF

# Add container and database files only to the FastAPI web starter.
if [[ "$PROJECT_TYPE" == "--web" ]]; then
    cat > db.py <<'EOF'
"""PostgreSQL connection settings for Compose and host-side development."""
import os
from pathlib import Path

import psycopg
from dotenv import load_dotenv

load_dotenv(Path(__file__).with_name(".env"))


def connect() -> psycopg.Connection:
    """Open a connection. Use it as a context manager to close it reliably."""
    return psycopg.connect(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=os.getenv("DB_PORT", os.getenv("POSTGRES_PORT", "5432")),
        dbname=os.getenv("POSTGRES_DB", "app"),
        user=os.getenv("POSTGRES_USER", "app"),
        password=os.getenv("POSTGRES_PASSWORD") or None,
        connect_timeout=3,
    )
EOF

    cat > .env.example <<'EOF'
# Local development only. Copy to .env and choose a password before starting.
POSTGRES_DB=app
POSTGRES_USER=app
POSTGRES_PASSWORD=local_dev_change_me
POSTGRES_PORT=5432
API_PORT=8000
EOF

    cat > Dockerfile <<'EOF'
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt \
    && useradd --system --no-create-home app
COPY . .
USER app
EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
EOF

    cat > .dockerignore <<'EOF'
.git
.gitignore
.env
.env.*
*.env
.venv
venv
env
**/__pycache__
*.py[cod]
.pytest_cache
.ruff_cache
.coverage
htmlcov
.vscode
.idea
tests
requirements-dev.txt
EOF

    cat > compose.yaml <<'EOF'
services:
  api:
    build: .
    ports:
      - "127.0.0.1:${API_PORT:-8000}:8000"
    environment:
      DB_HOST: db
      DB_PORT: "5432"
      POSTGRES_DB: "${POSTGRES_DB:-app}"
      POSTGRES_USER: "${POSTGRES_USER:-app}"
      POSTGRES_PASSWORD: "${POSTGRES_PASSWORD:?Copy .env.example to .env and set POSTGRES_PASSWORD}"
    depends_on:
      db:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "python", "-c", "from urllib.request import urlopen; urlopen('http://127.0.0.1:8000/ready', timeout=5).close()"]
      interval: 5s
      timeout: 6s
      retries: 10

  db:
    image: postgres:17-alpine
    ports:
      - "127.0.0.1:${POSTGRES_PORT:-5432}:5432"
    environment:
      POSTGRES_DB: "${POSTGRES_DB:-app}"
      POSTGRES_USER: "${POSTGRES_USER:-app}"
      POSTGRES_PASSWORD: "${POSTGRES_PASSWORD:?Copy .env.example to .env and set POSTGRES_PASSWORD}"
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
      interval: 3s
      timeout: 3s
      retries: 15

volumes:
  postgres_data:
EOF

    printf '# %s\n\n' "$PROJECT_NAME" > README.md
    cat >> README.md <<'EOF'
FastAPI and PostgreSQL starter. The containers bind to loopback for local
development; add authentication and a deployment security review before
exposing the app or storing sensitive data.

## Run with Docker Compose

```bash
cp .env.example .env
# Set POSTGRES_PASSWORD in .env before the first run.
docker compose up --build
```

- API docs: http://localhost:8000/docs
- Liveness (no DB dependency): `curl -fsS http://localhost:8000/health`
- Database readiness (executes a query): `curl -fsS http://localhost:8000/ready`

The database volume persists after `docker compose down`. To deliberately
delete the local database, use `docker compose down -v`. Changing
`POSTGRES_USER`, `POSTGRES_PASSWORD`, or `POSTGRES_DB` in `.env` does not
reinitialize an existing volume. If either host port is in use, change
`API_PORT` or `POSTGRES_PORT` in `.env` before starting.

## Develop with uv, run only Postgres in Docker

After copying and editing `.env`:

```bash
docker compose up -d db
uv venv --allow-existing
uv pip install -r requirements-dev.txt
source .venv/bin/activate
uvicorn main:app --reload
python -m pytest -q
ruff check .
```

The host-side API listens on port 8000 by default. Use `uvicorn main:app
--reload --port 8001` if that port is taken. `db.py` uses the published
Postgres port when the API runs on your host; Compose uses the service name
and port 5432 inside the network.

## Where to add code

- `main.py`: routes and application entry point.
- `db.py`: connection helper. Use `with connect() as conn:` for a short unit
  of work and pass query parameters separately from SQL.
- `tests/`: endpoint smoke tests. The default tests do not require a database.
- Add versioned migrations when the project needs application tables. No
  schema or sample data is imposed by this starter.
- Runtime and development dependencies are separate. Compile and commit a
  dependency lock when you need reproducible deployments.
EOF

    cat > tests/test_main.py <<'EOF'
import psycopg
from fastapi.testclient import TestClient

import main

client = TestClient(main.app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_docs():
    assert client.get("/docs").status_code == 200


def test_ready_when_database_is_down(monkeypatch):
    def offline():
        raise psycopg.OperationalError("internal connection details")

    monkeypatch.setattr(main, "connect", offline)
    response = client.get("/ready")
    assert response.status_code == 503
    assert response.json() == {"detail": "Database unavailable"}
EOF
fi

# Create VS Code settings
mkdir -p .vscode
cat > .vscode/settings.json << 'EOF'
{
    "python.defaultInterpreterPath": "${workspaceFolder}/.venv/bin/python",
    "python.terminal.activateEnvironment": true
}
EOF

# Initialize and stage the project. Don't change the user's Git identity.
git init -q
git add .
if git var GIT_AUTHOR_IDENT >/dev/null 2>&1 && git var GIT_COMMITTER_IDENT >/dev/null 2>&1; then
    git commit -qm "Initial commit: $PROJECT_FLAVOR project setup"
    GIT_STATUS="Git initialized with initial commit."
else
    GIT_STATUS="Git initialized and files staged. Set your Git identity before committing."
fi

printf '\nProject created: %s\n%s\n\nNext steps:\n  cd %q\n' \
    "$PROJECT_FLAVOR" "$GIT_STATUS" "$PROJECT_DIR"
if [[ "$PROJECT_TYPE" == "--web" ]]; then
    echo '  cp .env.example .env'
    echo '  # Edit POSTGRES_PASSWORD in .env'
    echo '  docker compose up --build'
    echo '  # Open http://localhost:8000/docs'
else
    echo '  source .venv/bin/activate'
    echo '  uv pip install -r requirements.txt'
    echo '  python main.py'
fi
