package com.booknook.catalog;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.time.Duration;

/**
 * Tiny health probe with NO Spring and NO libraries, only the JDK.
 * Run it with:  java -cp <app jar or classes> com.booknook.catalog.HealthCheck
 * Exit code 0 = healthy, 1 = unhealthy. Handy in images with no shell or curl.
 */
public class HealthCheck {
    public static void main(String[] args) {
        String port = System.getenv().getOrDefault("SERVER_PORT", "8080");
        try {
            var client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build();
            var req = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/health"))
                    .timeout(Duration.ofSeconds(2)).build();
            int code = client.send(req, java.net.http.HttpResponse.BodyHandlers.discarding()).statusCode();
            System.exit(code == 200 ? 0 : 1);
        } catch (Exception e) {
            System.exit(1);
        }
    }
}
