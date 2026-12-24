# ==============================================================================
# Cadence AI Python Lyrics Service - Production Dockerfile (Phase 5, Stage 1)
# Lightweight, non-root Python 3.11 container ready for independent deployment.
# ==============================================================================

FROM python:3.11-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    SERVICE_ENV=production \
    SERVICE_HOST=0.0.0.0 \
    SERVICE_PORT=8001

WORKDIR /app

# Create a dedicated non-root system user.
RUN useradd --system --create-home --shell /usr/sbin/nologin cadence

# Install pinned runtime dependencies from requirements.lock for deterministic builds.
COPY requirements.lock ./
RUN pip install --no-cache-dir --no-deps -r requirements.lock

# Copy application source code only.
COPY app ./app

RUN chown -R cadence:cadence /app
USER cadence

EXPOSE 8001

# Probe liveness using Python stdlib so no extra curl/wget binary is required.
# Honor cloud-injected PORT first, falling back to SERVICE_PORT, then 8001.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import os, urllib.request; port = os.getenv('PORT') or os.getenv('SERVICE_PORT') or '8001'; urllib.request.urlopen(f'http://127.0.0.1:{port}/health/live', timeout=3)" || exit 1

CMD ["sh", "-c", "uvicorn app.main:app --host ${SERVICE_HOST:-0.0.0.0} --port ${PORT:-${SERVICE_PORT:-8001}} --proxy-headers"]
