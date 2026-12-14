// stats-go: a small, fast "stats + rate limit" service backed by Redis.
//
//	POST /api/events/{name}  -> count one event (page_view, order_placed, ...)
//	GET  /api/stats          -> all counters as JSON
//	GET  /health             -> {"status":"ok"} only if Redis answers PING
//
// Every /api/* request also passes a simple rate limiter:
// max RATE_LIMIT requests per client IP per minute (Redis INCR + EXPIRE).
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/redis/go-redis/v9"
)

func env(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(v)
}

func main() {
	port := env("PORT", "8081")

	// "-healthcheck" mode: the binary checks itself and exits 0 (healthy) or 1.
	// Useful in images that have no shell and no curl.
	healthcheck := flag.Bool("healthcheck", false, "call /health on localhost and exit")
	flag.Parse()
	if *healthcheck {
		c := http.Client{Timeout: 2 * time.Second}
		resp, err := c.Get("http://127.0.0.1:" + port + "/health")
		if err != nil || resp.StatusCode != http.StatusOK {
			os.Exit(1)
		}
		os.Exit(0)
	}

	rdb := redis.NewClient(&redis.Options{Addr: env("REDIS_ADDR", "localhost:6379")})
	limit, _ := strconv.Atoi(env("RATE_LIMIT", "120"))

	mux := http.NewServeMux()

	mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), time.Second)
		defer cancel()
		if err := rdb.Ping(ctx).Err(); err != nil {
			writeJSON(w, 503, map[string]string{"status": "down", "redis": err.Error()})
			return
		}
		writeJSON(w, 200, map[string]string{"status": "ok", "service": "stats-go"})
	})

	mux.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, 200, map[string]string{"service": "stats-go", "hello": "Go + Redis"})
	})

	mux.HandleFunc("POST /api/events/{name}", func(w http.ResponseWriter, r *http.Request) {
		name := r.PathValue("name")
		n, err := rdb.HIncrBy(r.Context(), "booknook:events", name, 1).Result()
		if err != nil {
			writeJSON(w, 500, map[string]string{"error": err.Error()})
			return
		}
		writeJSON(w, 200, map[string]any{"event": name, "count": n})
	})

	mux.HandleFunc("GET /api/stats", func(w http.ResponseWriter, r *http.Request) {
		m, err := rdb.HGetAll(r.Context(), "booknook:events").Result()
		if err != nil {
			writeJSON(w, 500, map[string]string{"error": err.Error()})
			return
		}
		out := map[string]int64{}
		for k, v := range m {
			out[k], _ = strconv.ParseInt(v, 10, 64)
		}
		writeJSON(w, 200, out)
	})

	log.Printf("stats-go listening on :%s (rate limit %d/min)", port, limit)
	log.Fatal(http.ListenAndServe(":"+port, rateLimit(rdb, limit, mux)))
}

// rateLimit allows `limit` requests per client IP per minute on /api/* paths.
func rateLimit(rdb *redis.Client, limit int, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !strings.HasPrefix(r.URL.Path, "/api/") {
			next.ServeHTTP(w, r)
			return
		}
		ip := r.Header.Get("X-Real-IP") // set by nginx
		if ip == "" {
			ip, _, _ = net.SplitHostPort(r.RemoteAddr)
		}
		key := fmt.Sprintf("booknook:rl:%s:%d", ip, time.Now().Unix()/60)
		n, err := rdb.Incr(r.Context(), key).Result()
		if err == nil && n == 1 {
			rdb.Expire(r.Context(), key, time.Minute)
		}
		if err == nil && n > int64(limit) {
			writeJSON(w, 429, map[string]string{"error": "rate limit exceeded"})
			return
		}
		next.ServeHTTP(w, r)
	})
}
