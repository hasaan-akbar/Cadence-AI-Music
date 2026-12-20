# ==============================================================================
# Cadence AI Dart Backend - Production Multi-Stage Dockerfile
# Compiles an AOT native executable for low memory usage and fast cold starts
# on Render, Railway, Fly.io, Google Cloud Run, or any OCI container host.
# ==============================================================================

FROM dart:stable AS build

WORKDIR /app

# Resolve dependencies first for better Docker layer caching.
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get --offline || dart pub get

# Copy backend source and compile AOT server binary.
COPY bin ./bin
COPY lib ./lib
RUN dart compile exe bin/server.dart -o /app/bin/server

# Minimal runtime stage with CA certificates (required for MongoDB Atlas TLS).
FROM debian:bookworm-slim AS runtime

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --create-home --shell /usr/sbin/nologin cadence

WORKDIR /app

COPY --from=build /app/bin/server /app/bin/server

RUN chown -R cadence:cadence /app
USER cadence

ENV APP_ENV=production
ENV APP_HOST=0.0.0.0
ENV PORT=8080

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD curl --fail --silent "http://127.0.0.1:${PORT:-8080}/health" || exit 1

ENTRYPOINT ["/app/bin/server"]
