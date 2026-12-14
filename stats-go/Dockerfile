# stats-go (Go + Redis) - PRODUCTION image. Go compiles to ONE static file,
# so the runtime image needs almost nothing.

# ---------- Stage 1: build ----------
FROM golang:1.26-bookworm@sha256:ea47ee45f1284d60f9cc09cb2c3bb4f508c256b640bd8bb30342ff13d1adcb52 AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
# CGO_ENABLED=0 -> pure Go, no C library needed = truly static binary
# -trimpath      -> no local file paths inside the binary
# -ldflags "-s -w" -> strip debug symbols (smaller file)
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/stats-go .

# ---------- Stage 2: runtime - distroless "static": CA certs + tzdata + passwd, ~2 MB ----------
FROM gcr.io/distroless/static-debian12:nonroot@sha256:afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab
COPY --from=build /out/stats-go /stats-go
USER 65532:65532
EXPOSE 8081
# The binary checks itself ("-healthcheck" flag in main.go): no shell, no curl needed.
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["/stats-go", "-healthcheck"]
ENTRYPOINT ["/stats-go"]
