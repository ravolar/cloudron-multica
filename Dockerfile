# Multica for Cloudron.
#
# Thin packaging layer: the Go backend (API, WebSockets, migrations) and the Next.js web app are
# copied unmodified from Multica's official images, pinned by version and digest (bump both to the
# same release together), and run under supervisor on the Cloudron base image:
#
#   backend  ghcr.io/multica-ai/multica-backend  static Go binaries + SQL migrations, port 8080
#   web      ghcr.io/multica-ai/multica-web      Next.js standalone (Alpine), 127.0.0.1:3000
#   collab   ghcr.io/multica-ai/multica-collab   live co-editing of Docs and issue descriptions
#            (Node + tsx, pure JS), 8095; reached by editors only through the backend's /collab
#   nginx    port 8000 (public): WebSockets and API paths to the backend, the rest to the web app

FROM ghcr.io/multica-ai/multica-backend:v0.16.1@sha256:97de62659632bbf05b6a97d5ae150e02a5ffa8a5abd70c3fd5bf4fb66a11794c AS backend
FROM ghcr.io/multica-ai/multica-web:v0.16.1@sha256:5146f51a87fdff5a5eb6d78a4ea3ed76f09334637dc31ea3ebfe4f8d8f0147b5 AS web
FROM ghcr.io/multica-ai/multica-collab:v0.16.1@sha256:e94ac0a7ece10fffe1bcaa92a04a639f6c13c41fe2123c637943ba24ac5271ef AS collab

FROM cloudron/node-base:24-20260920@sha256:d984683ec59bf2379130bf41cf3c2b6bc0453f327297d7183525cb05424e7b34

COPY --from=backend /app /app/code/backend
COPY --from=web /app /app/code/web
COPY --from=collab /app /app/code/collab

# The web image only ships the Alpine (musl) build of sharp, which Next.js uses for image
# optimisation; this base image is glibc. Add the glibc build of the exact versions sharp asks for,
# next to it in the pnpm store.
RUN set -eux; \
    sharp_dir=$(ls -d /app/code/web/node_modules/.pnpm/sharp@*/node_modules/sharp | head -1); \
    v=$(node -p "require('${sharp_dir}/package.json').optionalDependencies['@img/sharp-linux-x64']"); \
    lv=$(node -p "require('${sharp_dir}/package.json').optionalDependencies['@img/sharp-libvips-linux-x64']"); \
    npm install --prefix /tmp/sharp --no-save --no-package-lock --no-audit --no-fund \
        "@img/sharp-linux-x64@${v}" "@img/sharp-libvips-linux-x64@${lv}"; \
    mkdir -p "${sharp_dir}/../@img"; \
    cp -a /tmp/sharp/node_modules/@img/. "${sharp_dir}/../@img/"; \
    rm -rf /tmp/sharp /root/.npm

# Build-time gates: fail here, not on a user's server.
RUN set -eux; \
    cd /app/code/backend; \
    for b in server migrate; do \
        test -x "$b"; \
        if ldd "$b" >/dev/null 2>&1; then echo "$b is dynamically linked"; exit 1; fi; \
    done; \
    ls migrations/*.up.sql >/dev/null; \
    test -f LICENSE -a -f NOTICE; \
    test -f /app/code/web/apps/web/server.js; \
    test -d /app/code/web/apps/web/.next/static; \
    next_dir=$(ls -d /app/code/web/node_modules/.pnpm/next@*/node_modules/next | head -1); \
    node -e "const s = require(require.resolve('sharp', { paths: [process.argv[1]] })); \
      s({ create: { width: 4, height: 4, channels: 3, background: '#f00' } }).webp().toBuffer() \
        .then(b => console.log('sharp ok, libvips', s.versions.vips, b.length, 'bytes'))" "${next_dir}"; \
    if find /app/code/collab/node_modules -name '*.node' | grep -q .; then \
        echo "collab ships native modules built for Alpine; they need a glibc build here"; exit 1; \
    fi; \
    (cd /app/code/collab/apps/collab && COLLAB_SECRET=x MULTICA_API_URL=http://127.0.0.1:8096 \
        node --import tsx -e "await import('./src/dom.ts'); \
          const { loadConfig } = await import('./src/config.ts'); \
          const { createDocumentCodec } = await import('@multica/views/editor/schema/codec'); \
          const { createCollabServer } = await import('./src/server.ts'); \
          const c = loadConfig(); createCollabServer(c, createDocumentCodec({ cdnDomain: '' }), console); \
          console.log('collab loads, port', c.port)"); \
    node -v

# Supervisor's own log and child logs default to /var/log, which is read-only on Cloudron.
RUN sed -e 's,^logfile=.*$,logfile=/run/supervisord.log,' \
        -e 's,^childlogdir=.*$,childlogdir=/run,' \
        -e 's,^\[supervisord\]$,[supervisord]\nuser=root,' \
        -i /etc/supervisor/supervisord.conf

COPY start.sh app-env.sh backend.sh web.sh collab.sh nginx.conf /app/pkg/
COPY supervisor/ /etc/supervisor/conf.d/
# Set modes explicitly: the build context can arrive with 0600 files (seen with Cloudron's
# on-server build), and the processes run as `cloudron`.
RUN chmod 0755 /app/pkg /app/pkg/start.sh /app/pkg/app-env.sh /app/pkg/backend.sh /app/pkg/web.sh /app/pkg/collab.sh \
    && chmod 0644 /app/pkg/nginx.conf /etc/supervisor/conf.d/*.conf

# The web app's marketing pages (its "(landing)" route group), for PUBLIC_SITE_REDIRECT: taken from
# the build so new pages upstream are covered without a package change.
RUN set -eux; \
    node -e "const m = require('/app/code/web/apps/web/.next/server/app-paths-manifest.json'); \
      const s = new Set(Object.keys(m).map(k => k.match(/^\/\(landing\)\/([a-z0-9-]+)\//)).filter(Boolean).map(x => x[1])); \
      console.log([...s].sort().join('\n'))" > /app/pkg/landing-routes.txt; \
    grep -qx pricing /app/pkg/landing-routes.txt; grep -qx blog /app/pkg/landing-routes.txt; \
    if grep -qvE '^[a-z0-9-]+$' /app/pkg/landing-routes.txt; then echo "unexpected landing route name"; exit 1; fi; \
    if grep -qxE 'login|api|auth|invite|join|docs|onboarding|workspaces|uploads|ws' /app/pkg/landing-routes.txt; then \
        echo "an app route is in the landing group"; exit 1; fi; \
    chmod 0644 /app/pkg/landing-routes.txt; \
    paste -sd' ' /app/pkg/landing-routes.txt

# nginx config check, with and without the PUBLIC_SITE_REDIRECT block.
RUN mkdir -p /run/multica/nginx \
    && echo 'set_real_ip_from 172.18.0.1;' > /run/multica/nginx-http.conf \
    && : > /run/multica/nginx-server.conf \
    && nginx -e stderr -t -c /app/pkg/nginx.conf \
    && printf 'location ~ ^/(?:(?:zh|ko|ja)(?:/|$))?(?:(?:%s)(?:/.*)?)?$ {\n absolute_redirect off;\n if ($cookie_multica_logged_in = "") { return 302 https://example.com/x; }\n proxy_pass http://web;\n}\n' \
        "$(paste -sd'|' /app/pkg/landing-routes.txt)" > /run/multica/nginx-server.conf \
    && nginx -e stderr -t -c /app/pkg/nginx.conf \
    && rm -rf /run/multica

CMD [ "/app/pkg/start.sh" ]
