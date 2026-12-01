# 🧩 Warden Extensions

[![CI](https://github.com/EcomDev/warden-extensions/actions/workflows/ci.yml/badge.svg)](https://github.com/EcomDev/warden-extensions/actions/workflows/ci.yml)

User-level (`~/.warden`) extensions for [Warden](https://warden.dev) that add `.env`-driven Tideways APM support, APM-aware Nginx routing (powered by [`EcomDev/warden-extra-images`](https://github.com/EcomDev/warden-extra-images)), optional Traefik v3 routing rules, and handy Magento/Varnish/Tideways CLI shortcuts — without modifying your Warden installation or duplicating per-project `.warden/` files.

## ✨ Features

- ⚡ **Native `.env` toggles**: Enable Tideways with `WARDEN_TIDEWAYS=1` in `.env` (or `.env.local`), just like `WARDEN_BLACKFIRE=1` or `WARDEN_PHP_SPX=1`.
- 🐳 **Pre-built multi-arch images**: Uses `ghcr.io/ecomdev/warden-extra-images/php-fpm:<ver>-magento2-tideways` and `ghcr.io/ecomdev/warden-extra-images/nginx:<ver>` 
- 🔀 **Upgrade-safe `env` wrapper**: Wraps Warden's `appendEnvPartialIfExists` and delegates to upstream `env.cmd`, so Warden updates work cleanly without conflicts.
- 🛠️ **Global Warden commands**: Adds `warden tideways`, `warden magento`, `warden composer`, `warden mr`, `warden varnishadm`, and `warden varnishlog` across all projects.
- 🍎 **Linux & macOS (Mutagen) support**: Includes Linux/Darwin SSH agent socket mounts and Magento 2 Mutagen compose partials.

## 📦 Installation

Clone into `~/.warden/extensions/` (or any directory) and run `./install.sh`:

```bash
git clone https://github.com/EcomDev/warden-extensions.git ~/.warden/extensions/ecomdev
~/.warden/extensions/ecomdev/install.sh
```

By default, `install.sh` symlinks files into `${WARDEN_HOME_DIR:-$HOME/.warden}` so `git pull` updates everything automatically. Existing non-managed user files (such as custom `~/.warden/environments/includes/nginx.base.yml`) are never overwritten unless `--force` is passed.

### Installer Options

```bash
./install.sh --copy                # copy files instead of symlinking
./install.sh --dry-run             # preview changes without modifying disk
./install.sh --force               # replace existing conflicting files
./install.sh --warden-home <dir>   # install into a custom WARDEN_HOME_DIR
./uninstall.sh                     # remove symlinks/files managed by this repo
```

## ⚙️ Configuration (`.env` / `.env.local` / `~/.warden/.env`)

### Enable Tideways APM

Add to your project's `.env` (or `.env.local`):

```dotenv
WARDEN_TIDEWAYS=1
TIDEWAYS_APIKEY=your-api-key
TIDEWAYS_CLI_TOKEN=your-cli-token  # optional: auto-imported into ~/.tideways/settings.json on startup

# Optional overrides:
NGINX_APM=tideways                 # force all non-static requests through php-tideways
TIDEWAYS_SERVICE=app
TIDEWAYS_SAMPLERATE=25
TIDEWAYS_ENVIRONMENT=staging
TIDEWAYS_HOSTNAME=tideways-daemon
```

> **Tip:** Put your personal `TIDEWAYS_CLI_TOKEN` (or `TIDEWAYS_INIT_API_TOKEN`) once in `~/.warden/.env` and keep per-project secrets (`TIDEWAYS_APIKEY`, `TIDEWAYS_INIT_PROJECT`) in git-ignored `.env.local`. Precedence is `~/.warden/.env` → `.env` → `.env.local`.
>
> `php-tideways` automatically runs `tideways import` on container startup when a token is configured and `~/.tideways/settings.json` does not exist yet. You can also re-import into a running container anytime with `warden tideways import` (token argument is optional when `TIDEWAYS_CLI_TOKEN` or `TIDEWAYS_INIT_API_TOKEN` is set).

When `WARDEN_TIDEWAYS=1` is set:
- Starts `php-tideways` using `ghcr.io/ecomdev/warden-extra-images/php-fpm:${PHP_VERSION}-magento2-tideways`
- Starts `tideways-daemon` using `ghcr.io/tideways/daemon:latest`
- Switches `nginx` to `ghcr.io/ecomdev/warden-extra-images/nginx:${NGINX_VERSION:-1.31}` with `NGINX_APM` support

### Enable APM Nginx Only (without Tideways)

To use the APM-aware Nginx image with Blackfire or SPX (`NGINX_APM=blackfire` or `NGINX_APM=spx`) without starting Tideways containers:

```dotenv
WARDEN_NGINX_APM=1
NGINX_APM=spx
```

### Optional Global Settings (`~/.warden/.env`)

| Variable | Default | Description |
| --- | --- | --- |
| `WARDEN_EXTRA_IMAGE_REPOSITORY` | `ghcr.io/ecomdev/warden-extra-images` | Override image repository for Tideways PHP-FPM and APM Nginx |
| `WARDEN_TIDEWAYS_DAEMON_IMAGE` | `ghcr.io/tideways/daemon:latest` | Override Tideways daemon image |
| `WARDEN_TRAEFIK_V3` | `0` | Set to `1` to apply Traefik v3 `HostRegexp` rules to `nginx` and `varnish` |

## 🛠️ Available Commands

All commands work in any Warden project and support container/binary overrides via `.env`:

| Command | Default Container | Default Binary | Override Variables |
| --- | --- | --- | --- |
| `warden tideways [args]` | `php-tideways` | `tideways` | `WARDEN_ENV_TIDEWAYS_CONTAINER`, `WARDEN_ENV_TIDEWAYS_COMMAND` |
| `warden magento [args]` | `php-fpm` | `bin/magento` | `WARDEN_ENV_MAGENTO_CONTAINER`, `WARDEN_ENV_MAGENTO_COMMAND` |
| `warden composer [args]` | `php-fpm` | `composer` | `WARDEN_ENV_COMPOSER_CONTAINER`, `WARDEN_ENV_COMPOSER_COMMAND` |
| `warden mr [args]` | `php-fpm` | `mr` | `WARDEN_ENV_MR_CONTAINER`, `WARDEN_ENV_MR_COMMAND` |
| `warden varnishadm [args]` | `varnish` | `varnishadm` | `WARDEN_ENV_VARNISHADM_CONTAINER`, `WARDEN_ENV_VARNISHADM_COMMAND` |
| `warden varnishlog [args]` | `varnish` | `varnishlog` | `WARDEN_ENV_VARNISHLOG_CONTAINER`, `WARDEN_ENV_VARNISHLOG_COMMAND` |

## 🧪 Testing

Run the full test suite (syntax check, installer/uninstaller tests, and live `warden env config` integration tests):

```bash
./tests/test-extension.sh
```

## License

Licensed under the [Apache License, Version 2.0](./LICENSE). Copyright © EcomDev B.V.
