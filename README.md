# Multica for Cloudron

A [Cloudron](https://www.cloudron.io) community package for [Multica](https://multica.ai), the
platform that turns coding agents (Claude Code, Codex, Copilot, OpenCode and more) into teammates
on an issue board.

This is an **unofficial** package, not affiliated with or supported by Index Labs (Hong Kong) Limited or the Multica project.

| | |
|---|---|
| Package | `io.github.ravolar.multica` |
| Upstream | [multica-ai/multica](https://github.com/multica-ai/multica) (Multica License) |
| Install URL | `https://raw.githubusercontent.com/ravolar/cloudron-multica/main/CloudronVersions.json` |
| Image | `ghcr.io/ravolar/cloudron-multica` |

## Install (no CLI needed)

In your Cloudron dashboard open **App Store → Add custom app → Community app**, paste this URL and
click **Install**:

```
https://raw.githubusercontent.com/ravolar/cloudron-multica/main/CloudronVersions.json
```

New versions then show up in the dashboard (app → **Updates**), like App Store apps. First steps
after installing: [Installation](#installation).

## What you get

* The Multica server: issue board, agents and runtimes, chat, inbox, usage dashboards, REST API,
  real-time updates over WebSockets.
* Upstream's collab service for live co-editing of Docs (and, optionally, issue descriptions), run
  next to the server.
* PostgreSQL, Redis (sign-in rate limits), outgoing email and file storage provided by Cloudron and
  configured automatically.
* Cloudron backups, restore, clone and updates. New Multica releases are packaged automatically
  after a smoke test (PostgreSQL 16 and 18) and an upgrade test with real data.

**Agents do not run on the Cloudron server.** Each user who wants agents runs the `multica` CLI
daemon (or the desktop app) on their own machine, where Claude Code, Codex and so on are
installed; the daemon connects to this server and executes the tasks assigned to its agents. The
server stores and dispatches work; it never executes agent code.

## Requirements

* Cloudron 10.0 or later (PostgreSQL 16 on Cloudron 10.0, 18 on 10.1; both are tested).
* About 250–400 MB of RAM in use (the package's limit is 1.5 GB).

## Installation

1. In the Cloudron dashboard open **App Store → Add custom app → Community app** and enter:

   ```
   https://raw.githubusercontent.com/ravolar/cloudron-multica/main/CloudronVersions.json
   ```

   (Optional, with the Cloudron CLI instead: `cloudron install --versions-url <url> --location multica.example.com`)
2. Open the app's **File Manager**, set `ALLOWED_EMAILS` (or `ALLOWED_EMAIL_DOMAINS`) in
   `/app/data/env.sh` and **restart** the app. Until then nobody can sign up.
3. Sign in with the code sent to your email.

If your domain's DNS is not managed by Cloudron (provider "manual" or "no-op"), create the DNS
record for the app's hostname yourself **before** installing.

## Signing in

Multica signs users in with a one-time code sent by email (or with Google, if configured). There
is **no generic OpenID Connect**, so neither Cloudron user management nor another identity
provider can be used; the app does not use Cloudron's user directory.

Sign-up is closed by default (`ALLOW_SIGNUP="false"`; any value other than `"true"` counts as
closed): only addresses in `ALLOWED_EMAILS`, domains in `ALLOWED_EMAIL_DOMAINS` and people invited
to a workspace can create an account. Existing users can always sign in.

**Invitations bypass the lists**, and by default every signed-in user can create a workspace and
invite any address. Once your workspaces exist, set `DISABLE_WORKSPACE_CREATION="true"` so that
only owners and admins of existing workspaces can bring in new people.

Code requests and code attempts are rate-limited per client address (upstream's limits, which need
the Redis addon); a code is valid for 10 minutes and for 5 attempts. Redis holds only short-lived
data (rate-limit counters, caches, the realtime event relay); if it is unavailable, Multica keeps
working, with slower writes until it is back.

Google sign-in: create an OAuth client with the redirect URI `https://<app domain>/auth/callback`
and set `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` in `env.sh`.

## Connecting agents

On a machine with a coding agent CLI installed (`claude`, `codex`, ...):

```bash
brew install multica-ai/tap/multica
multica setup self-host --server-url https://<app domain>
multica daemon start
```

The daemon authenticates with a personal access token and keeps a WebSocket open to
`/api/daemon/ws`. See upstream's [CLI_INSTALL.md](https://github.com/multica-ai/multica/blob/main/CLI_INSTALL.md).

**Trust.** Anyone who can assign an issue to an agent can make that agent run code on the machine
where its daemon runs. Only add people you trust to workspaces with agents.

## Configuration

Operator settings live in `/app/data/env.sh` (File Manager); **restart** the app after editing.
The file is created on first start with the supported options. Only plain assignments are
accepted, one per line (`NAME="value"`; single quotes if the value contains `$`, `` ` `` or `\`).
A file with anything else (commands, `export`, CRLF line endings, control characters) is rejected
and the app does not start; the log names the offending lines.

Set by the package on every start (values in `env.sh` are ignored): `DATABASE_URL`, the public URLs
and allowed origins (`FRONTEND_ORIGIN`, `CORS_ALLOWED_ORIGINS`, `MULTICA_APP_URL`,
`MULTICA_PUBLIC_URL`, `MULTICA_DAEMON_SERVER_URL`, `GOOGLE_REDIRECT_URI`), the `SMTP_*` settings,
`LOCAL_UPLOAD_DIR`, `REDIS_URL`, `MULTICA_TRUSTED_PROXIES`, `RATE_LIMIT_TRUSTED_PROXIES`,
`APP_ENV`, `COOKIE_DOMAIN` (empty), `MULTICA_DEV_VERIFICATION_CODE` (empty), `DO_NOT_TRACK` and
`ANALYTICS_DISABLED` (telemetry off), `MULTICA_CLOUD_URL` (empty: no managed-cloud features),
`HOME`, `TMPDIR`, `COLLAB_INTERNAL_URL`, `COLLAB_CALLBACK_ADDR`, and the generated secrets (see below). The log names any of these found
in `env.sh` as ignored.

Everything else from upstream's [`.env.example`](https://github.com/multica-ai/multica/blob/main/.env.example)
can be set in `env.sh`: sign-up controls, Google sign-in, the GitHub App, Slack / Telegram / Lark /
DingTalk / WeCom bots (each enabled by its `MULTICA_*_SECRET_KEY`, a base64-encoded 32-byte key:
`openssl rand -base64 32`), the server-side LLM helpers.

**Docs** (workspace wiki pages with version history, comments, and `multica doc` for agents) are on
for everyone. People and agents edit a doc together in real time through the bundled collab service
(its shared `COLLAB_SECRET` is generated; open docs live in its memory and are stored through the
server a few seconds after the last change and on shutdown). `FF_ISSUE_DESCRIPTION_LIVE="true"`
additionally makes issue descriptions live-editable. Other upstream `FF_*` flags (`.env.example`)
can be set the same way. `ACCESS_ALLOWED_EMAILS` (exact addresses or `*@domain`) limits who may
sign in or use the API at all, including existing members, invited users and their tokens.

**GitHub App** (Settings → Code → Connect GitHub, pull request mirroring). Connect needs all six
GitHub variables of upstream's [GitHub integration guide](https://github.com/multica-ai/multica/blob/main/apps/docs/content/docs/github-integration.mdx).
Five go in `env.sh`: `GITHUB_APP_SLUG`, `GITHUB_WEBHOOK_SECRET`, `GITHUB_APP_CLIENT_ID`,
`GITHUB_APP_CLIENT_SECRET`, `GITHUB_APP_ID`. The private key is a multi-line PEM block, which
`env.sh` cannot hold: upload the `.pem` file from the App's **Private keys** to
`/app/data/.secrets/github-app.pem` and make it root-only from the web terminal
(`chown root:root /app/data/.secrets/github-app.pem && chmod 600 /app/data/.secrets/github-app.pem`),
then restart. The app does not start if the file is not root-owned with mode 600 (or 400) or is not
an unencrypted RSA key; only the backend process gets the key. In the App's settings, set the
Callback URL to `https://<app domain>/api/github/setup` with **Request user authorization (OAuth)
during installation** on, and the Webhook URL to `https://<app domain>/api/webhooks/github`.

**Marketing pages.** Multica's web app includes its own website (`/`, `/pricing`, `/blog`, …).
`PUBLIC_SITE_REDIRECT="https://example.com"` (or a path such as `"/login"`) sends logged-out
visitors of those pages there; signed-in users opening `/` still land in their workspace, and
sign-in, invitations and the app itself are unaffected. The list of pages is read from the web app
at build time.

**Self-hosted Forgejo / Gitea / GitLab** is off by default. `MULTICA_VCS_INTEGRATION_ENABLED="true"`
turns it on; its encryption key is already generated. When on, a workspace owner or admin enters
the address of their Git server and the Multica server sends requests to it. Upstream does not
restrict that address, so a workspace owner could point it at hosts on the Cloudron's internal
network. Enable it only if you trust every workspace owner, together with
`DISABLE_WORKSPACE_CREATION="true"`. (Plugins and remote MCP servers, by contrast, only reach
public HTTPS addresses.)

### Secrets

`JWT_SECRET` (sessions), `MULTICA_VCS_SECRET_KEY` (encrypts Forgejo / Gitea / GitLab access
tokens), `MULTICA_PLUGIN_SECRET_KEY` (encrypts plugin secrets) and `COLLAB_SECRET` (shared by the
server and the collab service) are generated into
`/app/data/.secrets/secrets.env` (root-only) when missing and never changed afterwards. They are
part of the app's backup.

### Email

Sign-in codes and invitations go through Cloudron's mail server on its internal STARTTLS port.
Multica refuses to send SMTP credentials over an unencrypted connection, and the certificate of
that port is issued for the Cloudron dashboard domain rather than the internal host name, so
certificate verification is disabled for this internal connection (it stays encrypted). If
outbound email is disabled for the app, Multica writes sign-in codes to the app's log instead: the
log then works as a credential.

### Files

Attachments are stored in `/app/data/uploads` and included in the backup. S3-compatible storage
can be configured with upstream's `S3_*` variables instead.

## Security model

* **Privilege separation.** `start.sh` runs as root, never sources a file and never acts on a path
  the app user can rename or replace: `/app/data` and `env.sh` are root-owned (the app can only
  read `env.sh` and write `uploads/`), `.secrets` is root-only, `/run/multica` is recreated on
  every start, and symlinks in place of these files make the app refuse to start. Operator
  settings are loaded by `app-env.sh` as the app user, right before each process starts.
* **Clean environments.** Supervisor starts with an empty environment, so Cloudron's addon
  credentials and the package's secrets reach only the backend (through `app-env.sh`). The web app
  (`web.sh`) gets only the handful of settings it reads, none of them secret.
* **Ports.** nginx owns the public port 8000; the web app listens on `127.0.0.1:3000`. The Go
  backend listens on port 8080 on all interfaces (upstream offers no bind address), which other
  containers on the Cloudron network can reach; it is the same API that is public anyway, and it
  trusts forwarded client addresses only from `127.0.0.1` (the local nginx). nginx takes the
  client address from Cloudron's reverse proxy only (`CLOUDRON_PROXY_IP`). The same applies to the
  sign-in rate limits (`RATE_LIMIT_TRUSTED_PROXIES`).
* Readiness and metrics endpoints (`/readyz`, `/healthz`, `/metrics`) are not served publicly.
* **Telemetry off**: `DO_NOT_TRACK=1`, `ANALYTICS_DISABLED=true`.
* **Sensitive data.** Agents' custom environment (for example `ANTHROPIC_API_KEY`) is stored by
  Multica in the database in plain text, as are pending sign-in codes (valid for 10 minutes).
  Treat the app's backups as secret.

## Operations

### Logs

Dashboard → app → Logs. A healthy start shows the package steps (`==> …`), `Running database
migrations...` with a list of `skip … (already applied)` / `up …` lines, then `Starting server...`
and the Next.js `Ready` line.

### Updates

New Multica releases are packaged automatically (see [Development and releasing](#development-and-releasing))
and offered in the app's **Updates** view; Cloudron backs up the app first. Multica migrates the
database forward on start and does not support downgrades: to go back, restore the pre-update
backup from **Backups**.

### Backups and restore

Cloudron backs up `/app/data` (`env.sh`, `.secrets/`, `uploads/`) and a dump of the PostgreSQL
database; restore, clone and import work as for any app.

## Troubleshooting

| Symptom | Check |
|---|---|
| App does not start, log says `env.sh ... Offending lines` | fix those lines in `/app/data/env.sh`, restart |
| "Sign-up is not allowed" | add the address to `ALLOWED_EMAILS` (or its domain to `ALLOWED_EMAIL_DOMAINS`), restart |
| Sign-in code does not arrive / "failed to send" | app → Email: outbound mail must be enabled; Cloudron's mail logs |
| Real-time updates stop, agents show offline | the daemon must use the app's exact URL (`https://<app domain>`); check `/api/daemon/ws` in the logs |
| "Failed to fetch dynamically imported module" after an update | the browser cached Cloudron's "app is down" page during the update; clear the site's data |

## Migrating an existing Multica installation

1. Install this package at a temporary location; open the web terminal.
2. Stop the old installation and dump its database (`pg_dump --no-owner --no-acl`).
3. In the app: stop the backend (`supervisorctl stop backend`), replace the empty database
   (`DROP SCHEMA public CASCADE; CREATE SCHEMA public;` with `psql "$CLOUDRON_POSTGRESQL_URL"`) and
   load the dump.
4. Copy the old uploads into `/app/data/uploads`. Put the old `JWT_SECRET`,
   `MULTICA_VCS_SECRET_KEY` and `MULTICA_PLUGIN_SECRET_KEY` into `/app/data/.secrets/secrets.env`
   (replacing the generated values; `NAME="value"` lines only), and any other
   `MULTICA_*_SECRET_KEY` you used (Slack, Telegram, ...) into `env.sh`. Otherwise users sign in
   again and stored integration tokens and plugin secrets must be re-entered.
5. Restart: Multica migrates the schema to its version. Move the app to its final domain and point
   the daemons at the new URL.

The old installation must not be newer than the package's Multica version.

## How it works

* The `Dockerfile` copies `/app` from `ghcr.io/multica-ai/multica-backend:<version>@<digest>`
  (static Go binaries: `server`, `migrate`, CLI, maintenance tools, and the SQL migrations) and
  from `ghcr.io/multica-ai/multica-web:<version>@<digest>` (Next.js standalone) onto
  `cloudron/node-base:24`. The web image only carries the Alpine build of `sharp`; the glibc build
  of the same version is added and checked by encoding an image at build time.
* `start.sh` (root) secures `/app/data`, generates secrets on first start, validates `env.sh`,
  derives the platform settings and starts supervisor.
* Supervisor runs `backend.sh` (`migrate up`, then the API server on 8080), `web.sh` (the Next.js
  app on `127.0.0.1:3000`) and nginx (port 8000), all as the `cloudron` user via `app-env.sh`. nginx implements upstream's same-origin layout: `/ws`, `/api/daemon/ws`,
  `/api/`, `/v1/`, `/uploads/`, `/health` and `/auth/*` (except the web app's OAuth callback pages)
  go to the backend, everything else to the web app.

## Development and releasing

Build and run a working copy on a test Cloudron (on-server build, no registry needed):

```bash
cloudron install --location multica.example.com
```

* `test/smoke.sh <image>` runs an image the way Cloudron does (read-only root filesystem, data,
  runtime and `.next` volumes) next to PostgreSQL (`PG_IMAGE`, default 16) and checks start-up,
  migrations, routing (web, API, WebSocket), a real email-code sign-in, a personal access token and
  the daemon WebSocket upgrade, sign-up restrictions (including a non-boolean `ALLOW_SIGNUP`), the
  sign-in rate limit (with Redis), file ownership, process users, the absence of credentials in
  supervisor's and the web app's environment, and a restart.
* `test/upgrade.sh <old image> <new image>` does what a Cloudron update does: it creates an
  account, a workspace, an issue, an uploaded file and a token on the old image, replaces the
  container with the new one on the same data and database, and checks that all of it survived.

| Workflow | When | What |
|---|---|---|
| `ci.yml` | every PR and push to main | lint, build with the build-time checks, smoke test on PostgreSQL 16 and 18, upgrade test from the last published version |
| `update.yml` (**Update Multica**) | every 3 hours, and by hand | automatic releases, below |

**Releasing is automatic.** `update.yml` looks up Multica's latest GitHub release, pins the
digests of both images for that tag, bumps the patch version, sets `upstreamVersion`, writes the
CHANGELOG entry, builds, runs both smoke tests and the upgrade test, and only then pushes
`ghcr.io/ravolar/cloudron-multica:X.Y.Z`, adds it to `CloudronVersions.json` as published, commits
and tags `vX.Y.Z`. To release package changes without a new Multica version, run it by hand with
*release package changes* ticked and a CHANGELOG line in *notes*. If any step fails, nothing is
published and the run opens a GitHub issue. A release whose images are not on GHCR yet is skipped
until a later run.

Repository settings needed once: Actions → General → Workflow permissions **Read and write**; the
GHCR package must be public.

## Support

This is an unofficial package, maintained on a best-effort basis by its author, who runs it in
production. There is no guaranteed response time and no warranty (see the license).

* **Package problems** (installation, configuration, updates, the package's scripts): open an
  issue in this repository with the app's version (app → Updates), what you did, and the relevant
  lines of the app's log (remove personal data and secrets).
* **Security issues in the package**: please report them privately through GitHub (Security →
  Report a vulnerability), not in a public issue.
* **Bugs or features of Multica itself**: report them upstream at <https://github.com/multica-ai/multica>. Upstream releases reach
  this package automatically after the tests described in [Development and releasing](#development-and-releasing).
* Questions and discussion: the [Cloudron forum](https://forum.cloudron.io)
  (community apps category).

## License

Multica is © Index Labs (Hong Kong) Limited and contributors, licensed under the
[Multica License](https://github.com/multica-ai/multica/blob/main/LICENSE) (Apache License 2.0
with additional conditions). In short: use within your own organisation is permitted; providing
Multica as a hosted service to third parties, or embedding it in a commercial offering, requires a
commercial license from the producer; the Multica name, logo and attribution in the interface must
not be removed or changed. The image ships Multica unmodified (except adding the glibc build of
`sharp`) together with upstream's `LICENSE` and `NOTICE` (in `/app/code/backend` and
`/app/code/web`).

The packaging files in this repository (Dockerfile, scripts, configuration, tests, workflows) are
MIT licensed; see `LICENSE`.
