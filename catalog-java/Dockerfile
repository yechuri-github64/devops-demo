# catalog-java (Spring Boot 3.5, Java 17) - PRODUCTION image.
# Stage 1 builds with Maven + full JDK; stage 2 runs on a JRE-only distroless image.

# ---------- Stage 1: build ----------
FROM maven:3.9-eclipse-temurin-17@sha256:1a352420f7aba21f5ad08df31bab55f74c013fb491f1ae8ab1dd7ff9ed698584 AS build
WORKDIR /src
# 1) Only pom.xml first, then download all dependencies -> cached layer.
#    Editing Java code later does NOT re-download the internet.
COPY pom.xml .
RUN mvn -B -q dependency:go-offline
# 2) Now the source code, then build the fat jar target/catalog.jar
COPY src ./src
RUN mvn -B -q package -DskipTests
# 3) Split the fat jar into layers (libraries change rarely, our code changes often).
#    Result: /extracted/dependencies, spring-boot-loader, snapshot-dependencies, application
RUN java -Djarmode=tools -jar target/catalog.jar extract --layers --destination /extracted

# ---------- Stage 2: runtime - distroless Java 17 (JRE only, no shell), user 65532 ----------
FROM gcr.io/distroless/java17-debian12:nonroot@sha256:06484c2a9dcc9070aeafbc0fe752cb9f73bc0cea5c311f6a516e9010061998ad
WORKDIR /app
# Least-changing layer first, our own code last -> small pushes/pulls on each release.
COPY --from=build /extracted/dependencies/ ./
COPY --from=build /extracted/spring-boot-loader/ ./
COPY --from=build /extracted/snapshot-dependencies/ ./
COPY --from=build /extracted/application/ ./
USER 65532
EXPOSE 8080
# HealthCheck is a plain JDK class inside our jar (no Spring started, no curl needed).
# Small heap so the probe itself stays cheap.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD ["/usr/bin/java", "-Xmx16m", "-XX:TieredStopAtLevel=1", "-cp", "/app/catalog.jar", "com.booknook.catalog.HealthCheck"]
# MaxRAMPercentage: JVM sizes its heap from the CONTAINER memory limit, not the host's RAM.
ENTRYPOINT ["/usr/bin/java", "-XX:MaxRAMPercentage=75", "-jar", "/app/catalog.jar"]
