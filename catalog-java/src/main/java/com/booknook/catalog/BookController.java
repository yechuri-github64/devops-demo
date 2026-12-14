package com.booknook.catalog;

import java.math.BigDecimal;
import java.util.List;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.web.bind.annotation.*;

/**
 * REST API for books.
 *   GET    /api/books                 list all books
 *   GET    /api/books/{id}            one book
 *   POST   /api/books                 add a book  {"title","author","genre","price","stock"}
 *   DELETE /api/books/{id}            remove a book
 *   POST   /api/books/{id}/reserve    take stock for an order {"quantity": 2}
 *                                     (called by orders-dotnet, not by the browser)
 *   GET    /health                    {"status":"ok"} if the database answers
 */
@RestController
public class BookController {

    public record Book(long id, String title, String author, String genre, BigDecimal price, int stock) {}
    public record NewBook(String title, String author, String genre, BigDecimal price, int stock) {}
    public record Reserve(int quantity) {}

    private static final RowMapper<Book> MAPPER = (rs, i) -> new Book(
            rs.getLong("id"), rs.getString("title"), rs.getString("author"),
            rs.getString("genre"), rs.getBigDecimal("price"), rs.getInt("stock"));

    private final JdbcTemplate db;

    public BookController(JdbcTemplate db) {
        this.db = db;
    }

    @GetMapping("/")
    public Map<String, String> home() {
        return Map.of("service", "catalog-java", "hello", "Spring Boot + Postgres");
    }

    @GetMapping("/health")
    public ResponseEntity<Map<String, String>> health() {
        try {
            db.queryForObject("SELECT 1", Integer.class);
            return ResponseEntity.ok(Map.of("status", "ok", "service", "catalog-java"));
        } catch (Exception e) {
            return ResponseEntity.status(503).body(Map.of("status", "down", "db", e.getMessage()));
        }
    }

    @GetMapping("/api/books")
    public List<Book> list() {
        return db.query("SELECT * FROM books ORDER BY id", MAPPER);
    }

    @GetMapping("/api/books/{id}")
    public ResponseEntity<Book> one(@PathVariable long id) {
        List<Book> found = db.query("SELECT * FROM books WHERE id = ?", MAPPER, id);
        return found.isEmpty() ? ResponseEntity.notFound().build() : ResponseEntity.ok(found.get(0));
    }

    @PostMapping("/api/books")
    public ResponseEntity<Book> add(@RequestBody NewBook b) {
        if (b.title() == null || b.title().isBlank() || b.price() == null) {
            return ResponseEntity.badRequest().build();
        }
        Long id = db.queryForObject(
                "INSERT INTO books (title, author, genre, price, stock) VALUES (?, ?, ?, ?, ?) RETURNING id",
                Long.class, b.title(), b.author(), b.genre() == null ? "General" : b.genre(), b.price(), b.stock());
        Book created = db.queryForObject("SELECT * FROM books WHERE id = ?", MAPPER, id);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @DeleteMapping("/api/books/{id}")
    public ResponseEntity<Void> delete(@PathVariable long id) {
        return db.update("DELETE FROM books WHERE id = ?", id) == 1
                ? ResponseEntity.noContent().build()
                : ResponseEntity.notFound().build();
    }

    /** Atomic: only succeeds if enough stock is left (no overselling). */
    @PostMapping("/api/books/{id}/reserve")
    public ResponseEntity<?> reserve(@PathVariable long id, @RequestBody Reserve r) {
        if (r.quantity() <= 0) {
            return ResponseEntity.badRequest().body(Map.of("error", "quantity must be > 0"));
        }
        int changed = db.update("UPDATE books SET stock = stock - ? WHERE id = ? AND stock >= ?",
                r.quantity(), id, r.quantity());
        if (changed == 0) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("error", "not enough stock or no such book"));
        }
        return one(id);
    }
}
