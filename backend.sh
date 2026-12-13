#!/bin/bash
# Backend process (run by supervisor through app-env.sh, as the `cloudron` user): apply pending
# database migrations, then start the API server. Mirrors upstream's docker/entrypoint.sh.
set -eu

cd /app/code/backend
# Fixed here, after env.sh, so operator settings cannot move the backend off its port.
export PORT=8080
# Both binaries share one startup budget for waiting on the database (upstream contract).
MULTICA_INTERNAL_DATABASE_STARTUP_STARTED_AT_UNIX="$(date +%s)"
export MULTICA_INTERNAL_DATABASE_STARTUP_STARTED_AT_UNIX
# GitHub App private key, copied by start.sh from /app/data/.secrets/github-app.pem (a multi-line
# PEM block, which env.sh cannot hold). Only this process gets it.
if [[ -f /run/multica/github-app.pem ]]; then
    GITHUB_APP_PRIVATE_KEY="$(cat /run/multica/github-app.pem)"
    export GITHUB_APP_PRIVATE_KEY
fi

echo "Running database migrations..."
./migrate up
echo "Starting server..."
exec ./server
