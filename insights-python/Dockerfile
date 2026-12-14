# insights-python (Flask + gunicorn) - PRODUCTION image.
# Distroless python3-debian12 ships Python 3.11, so the builder is 3.11 too:
# packages compiled for one Python version may not load on another.

# ---------- Stage 1: install packages into a plain folder ----------
FROM python:3.11-slim-bookworm@sha256:ef56ae98435cc40d8a27020b0b32a9941515acd5840f0fba34858bb34dd362d1 AS build
WORKDIR /build
COPY requirements.txt .
# --target puts packages in /install, which we copy into distroless (it has no pip).
RUN pip install --no-cache-dir --target /install -r requirements.txt

# ---------- Stage 2: runtime - distroless Python, user 65532 ----------
FROM gcr.io/distroless/python3-debian12:nonroot@sha256:7d1042ce588ab97019fe95c24ffca7bc5a82ccdac572511d5e09bda4435c89c5
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/install
WORKDIR /app
COPY --from=build /install /install
COPY app.py .
USER 65532
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["/usr/bin/python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]
# Base ENTRYPOINT is python3, so this runs: python3 -m gunicorn ...
CMD ["-m", "gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app:app"]
