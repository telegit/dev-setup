# dev-setup

Personal developer reference site and local environment setup scripts.

- **Docs site:** https://telegit.github.io/dev-setup — cheat sheets (Python, Lua, PostgreSQL, Linux CLI, Astro/Jinja), deployment guides, and project templates. Built with MkDocs Material from the `docs/` folder and published to the `gh-pages` branch.
- **Local setup:** see [README-SETUP.txt](README-SETUP.txt) for the Python project generator, dotfiles repo, and automated software installation.

## Working on the docs site

```bash
source .venv/bin/activate
mkdocs serve          # preview locally at http://127.0.0.1:8000
mkdocs build           # build into site/ (gitignored)
```

Pushing to `main` triggers the `Deploy to GitHub Pages` GitHub Actions workflow (`.github/workflows/deploy.yml`), which builds the site and deploys it to `gh-pages`.
