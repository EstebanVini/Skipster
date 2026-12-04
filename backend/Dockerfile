# syntax=docker/dockerfile:1

FROM node:22-slim AS base
# OpenSSL lo requiere el query engine de Prisma.
RUN apt-get update && apt-get install -y --no-install-recommends openssl && rm -rf /var/lib/apt/lists/*
WORKDIR /app

# Build de Flutter Web. El contexto "frontend" (frontend/skipster_app) lo aporta docker-compose (additional_contexts)
# o `docker build --build-context frontend=../frontend/skipster_app`. API_URL vacío = mismo origen que el backend.
# Flutter fijado por tag git (las imágenes públicas de cirruslabs van retrasadas respecto al SDK que exige pubspec).
FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.50.1
ARG API_URL=""
RUN apt-get update && apt-get install -y --no-install-recommends git curl ca-certificates unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}" FLUTTER_SUPPRESS_ANALYTICS=true CI=true
RUN git config --global --add safe.directory /opt/flutter && flutter config --no-analytics && flutter precache --web
WORKDIR /src
COPY --from=frontend pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY --from=frontend . .
# Sin CDN: CanvasKit se sirve desde el propio origen (CSP estricta, sin depender de gstatic).
RUN flutter build web --release --no-web-resources-cdn --dart-define=API_URL=${API_URL}
# main.dart.js y flutter_bootstrap.js no llevan hash y Cloudflare los guarda 4 h en el navegador
# (su Browser Cache TTL pisa el no-cache del backend). index.html sí llega fresco, así que se
# versionan sus URLs con el hash del build: tras un despliegue nadie corre el JS anterior.
RUN cd build/web && V=$(sha256sum main.dart.js | cut -c1-12) \
 && sed -i "s|\"mainJsPath\":\"main.dart.js\"|\"mainJsPath\":\"main.dart.js?v=$V\"|" flutter_bootstrap.js \
 && sed -i "s|src=\"flutter_bootstrap.js\"|src=\"flutter_bootstrap.js?v=$V\"|" index.html \
 && grep -q "main.dart.js?v=$V" flutter_bootstrap.js && grep -q "flutter_bootstrap.js?v=$V" index.html

FROM base AS build
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json ./
COPY prisma ./prisma
COPY src ./src
COPY test ./test
RUN npx prisma generate && npx tsc

# Instalación limpia sin devDependencies (npm prune dejaba prisma/typescript como peers de @prisma/client).
FROM base AS prod-deps
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --omit=optional --ignore-scripts
COPY --from=build /app/node_modules/.prisma ./node_modules/.prisma

FROM base AS runtime
ENV NODE_ENV=production
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=build /app/dist/src ./dist/src
COPY package.json ./
COPY --from=web --chown=node:node /src/build/web /app/public
ENV STATIC_DIR=/app/public
USER node
EXPOSE 3001
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD node -e "fetch('http://127.0.0.1:3001/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"
CMD ["node", "dist/src/server.js"]
