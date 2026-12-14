# nginx reverse proxy - PRODUCTION image, MULTI-STAGE (v2).
# nginx-unprivileged = official nginx build that runs as user 101 and listens on 8080.
#
# Why two stages for a config file? Stage 1 TESTS the config while building ("nginx -t").
# A typo in default.conf then breaks the BUILD (in CI), not the production deploy.
# Only a config that passed the test is copied into the final image.

# ---------- Stage 1: check - validate the config at build time ----------
FROM nginxinc/nginx-unprivileged:1.29-alpine@sha256:0c79d56aee561a1d81c63f00eee5fb5fe29279560cdc55e91425133104c7fbe6 AS check
USER root
# Keep the ORIGINAL file here; this is the one that will be shipped.
COPY default.conf /tmp/default.conf
# "nginx -t" looks up every upstream name ("server frontend:3000;"), and those containers do
# not exist at build time (and /etc/hosts is read-only during a build). So we TEST a copy in
# which every upstream host is replaced by 127.0.0.1. Routes, locations and syntax are
# unchanged, so a typo still fails the test. If nginx -t fails, the whole build stops.
RUN sed -E 's/server [a-z-]+:/server 127.0.0.1:/' /tmp/default.conf > /etc/nginx/conf.d/default.conf \
 && nginx -t

# ---------- Stage 2: runtime - same base image, plus the checked config ----------
FROM nginxinc/nginx-unprivileged:1.29-alpine@sha256:0c79d56aee561a1d81c63f00eee5fb5fe29279560cdc55e91425133104c7fbe6
# The original file, now proven valid. Owned by root, readable by everyone: the nginx
# user can read it but NOT change it.
COPY --from=check /tmp/default.conf /etc/nginx/conf.d/default.conf
USER 101
EXPOSE 8080
# Alpine has busybox wget, so we can use it here.
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/health"]
# "daemon off" keeps nginx in the foreground as PID 1, so Docker can stop it cleanly.
CMD ["nginx", "-g", "daemon off;"]
