# frontend (Next.js 16) - PRODUCTION image. 3 stages: deps -> build -> tiny runtime.
# Base images pinned by digest (fetched 28 Nov 2026). The tag is only for humans;
# when a digest is present Docker uses the digest.

# ---------- Stage 1: deps - install node_modules exactly as the lock file says ----------
FROM node:22-bookworm-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS deps
WORKDIR /app
# Copy ONLY the dependency files first: this layer is re-used until they change.
COPY package.json package-lock.json ./
# npm ci = clean install from package-lock.json; fails if the lock file is out of date.
RUN npm ci --no-audit --no-fund

# ---------- Stage 2: build - compile the app (output: 'standalone') ----------
FROM node:22-bookworm-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules ./node_modules
COPY . .
# Writes .next/standalone (server.js + only the needed node_modules) and .next/static
RUN npm run build

# ---------- Stage 3: runtime - distroless Node: no shell, no npm, runs as 65532 ----------
FROM gcr.io/distroless/nodejs22-debian12:nonroot@sha256:13593b7570658e8477de39e2f4a1dd25db2f836d68a0ba771251572d23bb4f8e
WORKDIR /app
# HOSTNAME=0.0.0.0 matters: Docker sets HOSTNAME to the container ID, and Next's
# server.js listens on $HOSTNAME. Without this it would not accept outside traffic.
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0
# Only the build output, nothing from the build tools.
COPY --from=build --chown=65532:65532 /app/.next/standalone ./
COPY --from=build --chown=65532:65532 /app/.next/static ./.next/static
USER 65532
EXPOSE 3000
# No curl in distroless: Node itself does the check (fetch is built into Node 22).
HEALTHCHECK --interval=30s --timeout=3s --start-period=15s --retries=3 \
  CMD ["/nodejs/bin/node", "-e", "fetch('http://127.0.0.1:3000/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
# The base ENTRYPOINT is /nodejs/bin/node, so CMD is only its argument.
CMD ["server.js"]
