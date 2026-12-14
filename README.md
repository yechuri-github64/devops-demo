# BookNook - polyglot Docker lab (TEACHER SOLUTION v2)

Tested solution. Part 1 (class): plain `docker` commands. Part 2 (after the Compose class): `docker-compose.yml`.
Full explanations, real sizes and real outputs: `booknook-docker-lab-answer-key-v2.pdf`.

## Part 1 - by hand (no Compose)

    cp .env.example .env
    cp secrets/db_password.txt.example secrets/db_password.txt   # change the password; keep it chmod 644
    ./build-images.sh          # builds the 6 images one at a time
    ./run-manual.sh            # networks, volumes, then 8 containers in dependency order
    # open http://localhost:8088
    ./teardown-manual.sh       # keeps the data;  ./teardown-manual.sh --volumes  deletes it too

## Part 2 - with Compose (names differ: networks edge/backend, volumes booknook_*)

    docker compose up -d --wait
    docker compose down

## The product

| Service | Language | Port | What it does | Talks to |
|---|---|---|---|---|
| `frontend/` | Next.js 16 (Node 22) | 3000 | Web UI: list books, add a book, buy, see recommendations, sales and counters | the browser calls nginx `/api/*` |
| `catalog-java/` | Java 17, Spring Boot 3.5, Maven | 8080 | Owns the `books` table: list/add/delete, reserve stock | Postgres |
| `orders-dotnet/` | C# .NET 8 minimal API | 5000 | Owns the `orders` table; placing an order reserves stock in catalog-java | Postgres, catalog-java, stats-go |
| `insights-python/` | Python 3.11, Flask, gunicorn | 8000 | Recommendations and sales report (no DB of its own) | catalog-java, orders-dotnet |
| `stats-go/` | Go 1.26, net/http | 8081 | Event counters + per-IP rate limit | Redis |
| `nginx/` | nginx 1.29 | 8080 | The only public door: routes `/` and `/api/*` | all of the above |
| Postgres 17 | official image | 5432 | Database `booknook`; `db/init.sql` creates tables + seed data | - |
| Redis 8 | official image | 6379 | Counters and rate-limit keys | - |

Every service has `GET /health` (returns JSON with `"status":"ok"`) and `GET /` (a hello).

## nginx routes (see `nginx/default.conf`)

| URL on nginx | Goes to |
|---|---|
| `/` | frontend |
| `/api/books...` | catalog-java |
| `/api/orders...` | orders-dotnet |
| `/api/recommendations`, `/api/reports/...` | insights-python |
| `/api/stats`, `/api/events/...` | stats-go |
| `/java/`, `/dotnet/`, `/python/`, `/go/` | that service's own `/` |
| `/health` | nginx itself |
| `/health/frontend`, `/health/java`, `/health/dotnet`, `/health/python`, `/health/go` | that service's `/health` |

## Configuration (environment variables)

| Service | Variables (default) |
|---|---|
| catalog-java | `SERVER_PORT` (8080), `DB_HOST` (localhost), `DB_PORT` (5432), `DB_NAME` (booknook), `DB_USER` (booknook), password from file `/run/secrets/db_password` or `DB_PASSWORD` |
| orders-dotnet | `PORT` (5000), `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD_FILE` or `DB_PASSWORD`, `CATALOG_URL` (http://localhost:8080), `STATS_URL` (http://localhost:8081) |
| insights-python | `CATALOG_URL` (http://localhost:8080), `ORDERS_URL` (http://localhost:5000) |
| stats-go | `PORT` (8081), `REDIS_ADDR` (localhost:6379), `RATE_LIMIT` (120 per minute) |
| frontend | `PORT` (3000), `HOSTNAME` (the address Next listens on) |
| postgres | `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD_FILE` |

Built-in health probes (for images with no shell or curl):
- Go: `stats-go -healthcheck`
- .NET: `dotnet OrdersApi.dll --healthcheck`
- Java: `java -cp catalog.jar com.booknook.catalog.HealthCheck`

## Setup

    cp .env.example .env
    cp secrets/db_password.txt.example secrets/db_password.txt   # then change the password

`.env` and `secrets/*.txt` are in `.gitignore`. Never commit them.

## Pinned versions

All versions are pinned exactly: `package.json` + `package-lock.json`, `pom.xml` (Spring Boot parent 3.5.16),
`OrdersApi.csproj` (Npgsql 8.0.9), `requirements.txt`, `go.mod` + `go.sum`.
