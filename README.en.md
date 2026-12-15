# ZhiweiPanel

[![CI](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml/badge.svg)](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/chinayury/ZhiweiPanel)](https://github.com/chinayury/ZhiweiPanel/releases)
[![Go](https://img.shields.io/badge/Go-1.26.11-00ADD8)](https://go.dev/)
[![License](https://img.shields.io/badge/License-AGPL--3.0--or--later-blue)](LICENSE)

[中文](README.md) · [Documentation](docs/) · [Releases](https://github.com/chinayury/ZhiweiPanel/releases)

> **A lightweight, self-hosted hosting panel for Linux VPS.**  
> Go single binary · SQLite · No cloud dependency · Bare metal or Docker

ZhiweiPanel focuses on website operations: domains, files, SSL, PHP, rate limits, anti-leech, tamper protection, logs, alerts, cron jobs, backups, and databases. It is designed for a single administrator who wants verifiable, reversible, and auditable site changes.

![Dashboard](docs/assets/dashboard.png)

## Why ZhiweiPanel

- **Single binary** with embedded frontend assets and no separate database service.
- **Safe configuration pipeline**: write → `nginx -t` → reload, with automatic rollback and bad-site isolation.
- **Automation-friendly**: REST API, `read` / `write` / `shell` token scopes, and an agent operation contract.
- **Site integrity**: file baselines, tamper detection, configuration drift alerts, and snapshots.
- **Clear scope**: no multi-tenant PaaS, web terminal, automatic app marketplace, or container orchestration.

Best for individual developers and small site operators managing 1–10 nginx/PHP/MySQL sites. See [limitations](#limitations) before adopting it for a team or hosting business.

## Quick start

### Bare metal

Requirements: Linux x86_64/arm64, root, at least 1 GB RAM. The installer installs nginx, PHP-FPM, and MariaDB, updates nginx configuration, and configures the firewall. Review it before running on a production host.

```bash
git clone https://github.com/chinayury/ZhiweiPanel.git
cd ZhiweiPanel

release=$(curl -fsSL https://api.github.com/repos/chinayury/ZhiweiPanel/releases/latest)
version=$(printf '%s' "$release" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')
case "$(uname -m)" in
  x86_64)  asset="zhiweipanel-${version#v}-linux-amd64" ;;
  aarch64|arm64) asset="zhiweipanel-${version#v}-linux-arm64" ;;
  *) echo "Unsupported architecture: $(uname -m)"; exit 1 ;;
esac
url=$(printf '%s' "$release" | python3 -c 'import json,sys; print(next(a["browser_download_url"] for a in json.load(sys.stdin)["assets"] if a["name"] == sys.argv[1]))' "$asset")
sha=$(curl -fsSL "https://github.com/chinayury/ZhiweiPanel/releases/download/$version/checksums.txt" | awk -v f="$asset" '$2 == f {print $1}')
test -n "$sha" || { echo "Checksum not found for $asset"; exit 1; }

sudo env BIN_URL="$url" BIN_SHA256="$sha" bash deploy/install.sh
```

Open `http://<server-ip>:8888` and sign in with the administrator account created during installation.

### Docker

No GHCR image is published yet; Docker deployment currently builds from source:

```bash
git clone https://github.com/chinayury/ZhiweiPanel.git
cd ZhiweiPanel/deploy
docker compose up -d --build
docker compose logs -f
```

The default compose file maps panel port 8888, HTTP 80, and HTTPS 443. Database import/export also requires a usable `mysql-root.cnf` and a database socket visible inside the container.

## Screenshots

### Site creation wizard

![Site creation wizard](docs/assets/create-site.gif)

### SSL settings

![SSL settings](docs/assets/ssl.gif)

## Core features

- Sites, files, archives, remote downloads, and batch operations
- SSL, ACME, DNS-01 providers, PHP versions, and per-site settings
- MySQL/MariaDB database lifecycle and SQL import/export
- Local backups, alerts, cron jobs, traffic statistics, and audit logs
- TOTP, recovery codes, API tokens, metrics, and configuration history

Full documentation:

- [Deployment and operations](docs/DEPLOYMENT.md)
- [Usage and API reference](docs/USAGE.md)
- [Migration guide](docs/MIGRATION.md)
- [Roadmap](docs/ROADMAP.md)
- [Agent operation contract](docs/AGENT.md)

## Quality

CI runs formatting, build, vet, and tests on Linux, Windows, and macOS. A Linux Docker job verifies the panel API, nginx process, `nginx -t`, and startup logs. Releases include Linux amd64/arm64 static binaries and checksums.

[View CI results](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml)

## Limitations

- The panel runs as root and does not provide a non-root reload channel.
- Single administrator only; no RBAC, SSO, or multi-tenancy.
- Shell cron jobs are not sandboxed.
- Backups are local, capped at 100 MB per file, and exclude site access logs.
- Site restore currently previews nginx configuration; data files require manual restoration.
- Configuration rollback does not roll back the database.
- Notification SSRF protection still has a DNS rebinding window.
- Remote download allows private-network destinations.
- Audit logs cover writes and sign-ins, retain 5,000 entries, and do not record read access.
- The database center manages only `site_*` databases.

## Contributing

Issues and pull requests are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) and follow [SECURITY.md](SECURITY.md) for security reports.

If ZhiweiPanel is useful to you, consider starring the repository.

## License

GNU Affero General Public License v3.0 or later. If you modify the program and provide it over a network to the public, you must offer the corresponding modified source code to its users.

See [LICENSE](LICENSE).
