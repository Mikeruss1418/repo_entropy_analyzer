# ──────────────────────────────────────────────────────────────────────────────
# Stage 1: Build the native binary
# ──────────────────────────────────────────────────────────────────────────────
FROM dart:stable AS build

WORKDIR /app

# Copy manifest first so dependency layer is cached separately from source.
COPY pubspec.* ./
RUN dart pub get

# Copy source and compile to a native AOT binary.
COPY . .
RUN dart pub get --offline
RUN dart compile exe bin/main.dart -o /app/bin/rea

# ──────────────────────────────────────────────────────────────────────────────
# Stage 2: Minimal runtime image
# ──────────────────────────────────────────────────────────────────────────────
FROM alpine:3.19

LABEL org.opencontainers.image.title="Repo Entropy Analyzer" \
      org.opencontainers.image.description="CLI tool to identify hotspots in git repositories." \
      org.opencontainers.image.source="https://github.com/your-org/repo-entropy-analyzer"

# git is required at runtime; openssh enables SSH-based remote access.
RUN apk add --no-cache git openssh-client

COPY --from=build /app/bin/rea /usr/local/bin/rea

# Verify the binary runs correctly at image build time.
RUN rea --version

WORKDIR /repo

ENTRYPOINT ["rea"]
CMD ["--help"]
