# syntax=docker/dockerfile:1.7
# Base pinned by digest for reproducible builds — Dependabot (docker ecosystem) bumps it.
FROM python:3.15-alpine3.24@sha256:0f9552bb28711333da16915ec146f5e6bb44a7fdac9ced15dc17c2e0206346dd AS base

# Pull in OS security fixes released after the base image was published
RUN apk upgrade --no-cache

# ── Build stage: install dependencies into an isolated venv ───────────────────
FROM base AS builder

WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ── Final stage: minimal runtime image ────────────────────────────────────────
FROM base AS final

# Non-root user; drop pip/ensurepip — not needed at runtime and their vendored
# libraries (urllib3, msgpack, setuptools) are a recurring source of CVEs
RUN addgroup -S -g 10001 appgroup && adduser -S -u 10001 -G appgroup appuser \
 && rm -rf /usr/local/lib/python3.13/site-packages/pip* \
           /usr/local/lib/python3.13/ensurepip \
           /usr/local/bin/pip*

COPY --from=builder /opt/venv /opt/venv
RUN rm -rf /opt/venv/lib/python3.13/site-packages/pip* /opt/venv/bin/pip*

WORKDIR /app
COPY gunicorn.conf.py .
COPY src/ ./src/

USER 10001

ENV PATH=/opt/venv/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PROMETHEUS_MULTIPROC_DIR=/tmp/prometheus

EXPOSE 5000

# No HEALTHCHECK: Kubernetes ignores it — liveness/readiness probes live in the Helm chart.
CMD ["gunicorn", "--config", "gunicorn.conf.py", "src.app:create_app()"]
