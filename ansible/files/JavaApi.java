import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Instant;

/**
 * Minimal zero-dependency Java API.
 *
 * Uses the JDK's built-in com.sun.net.httpserver.HttpServer so it can be
 * compiled with `javac` and run with `java` — no Maven, Gradle, or Spring
 * needed. This keeps the Ansible deployment simple: install a JDK, copy
 * the file, compile, and run as a systemd-style background service.
 *
 * Endpoints:
 *   GET /api/java/hello   -> JSON greeting + timestamp
 *   GET /api/java/health  -> JSON health check
 *
 * CORS headers are sent on every response so the browser-based frontend
 * (served from a different origin/port) can call this API.
 */
public class JavaApi {

    private static final int PORT =
            Integer.parseInt(System.getenv().getOrDefault("JAVA_API_PORT", "8080"));

    public static void main(String[] args) throws IOException {
        HttpServer server = HttpServer.create(new InetSocketAddress(PORT), 0);

        server.createContext("/api/java/hello", JavaApi::handleHello);
        server.createContext("/api/java/health", JavaApi::handleHealth);

        server.setExecutor(null); // default executor
        server.start();
        System.out.println("Java API listening on port " + PORT);
    }

    private static void handleHello(HttpExchange ex) throws IOException {
        String body = "{"
                + "\"service\":\"java-api\","
                + "\"message\":\"Hello from the Java API running on Rocky Linux!\","
                + "\"language\":\"Java\","
                + "\"timestamp\":\"" + Instant.now() + "\""
                + "}";
        send(ex, 200, body);
    }

    private static void handleHealth(HttpExchange ex) throws IOException {
        String body = "{\"service\":\"java-api\",\"status\":\"UP\"}";
        send(ex, 200, body);
    }

    /** Write a JSON response with permissive CORS headers. */
    private static void send(HttpExchange ex, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().add("Content-Type", "application/json");
        ex.getResponseHeaders().add("Access-Control-Allow-Origin", "*");
        ex.getResponseHeaders().add("Access-Control-Allow-Methods", "GET, OPTIONS");
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream os = ex.getResponseBody()) {
            os.write(bytes);
        }
    }
}
