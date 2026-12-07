# syntax=docker/dockerfile:1

# Build stage: resolve the locked dependencies and install the server into a
# virtualenv with uv. Nothing from this stage but the virtualenv is kept.
FROM python:3.15-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS build
COPY --from=ghcr.io/astral-sh/uv:0.13.5@sha256:32a7bb39b496babbd997b0a39a4d66c126bdaf5661b302bf6f06abda8deca6ff /uv /bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/app/.venv
WORKDIR /src
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project
COPY src ./src
RUN uv sync --locked --no-dev --no-editable

# Runtime stage: the same slim Python, the virtualenv and a non-root user.
FROM python:3.15-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e
LABEL org.opencontainers.image.title="hevy-mcp" \
      org.opencontainers.image.description="MCP server for Hevy workout and body-measurement data, read-only unless writes are enabled" \
      org.opencontainers.image.source="https://github.com/thedownwardspiral/hevy-mcp"
# /var/lib/hevy-mcp is where a volume for the write journal mounts. A new named
# volume takes this directory's owner and mode, so the server can write to it.
RUN groupadd --system --gid 10001 hevy \
 && useradd --system --uid 10001 --gid hevy --no-create-home --home-dir /nonexistent \
      --shell /usr/sbin/nologin hevy \
 && install --directory --owner 10001 --group 10001 --mode 0700 /var/lib/hevy-mcp
COPY --from=build /app/.venv /app/.venv
ENV PATH=/app/.venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    MCP_HOST=0.0.0.0 \
    MCP_PORT=8000
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --start-interval=2s --retries=3 \
  CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen(f\"http://127.0.0.1:{os.environ.get('MCP_PORT', '8000')}/health\", timeout=4)"]
ENTRYPOINT ["hevy-mcp"]
