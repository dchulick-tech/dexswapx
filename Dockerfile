# Multi-stage Dockerfile for DexSwapX

# Stage 1: Builder
FROM python:3.11-slim as builder

# Set working directory
WORKDIR /app

# Install system dependencies
RUN apt-get update && apt-get install -y \
    gcc \
    g++ \
    git \
    libmariadb-dev \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

# Copy requirements
COPY requirements.txt .

# Install Python dependencies
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

# Stage 2: Runtime
FROM python:3.11-slim

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Install runtime dependencies
RUN apt-get update && apt-get install -y \
    libmariadb3 \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Create non-root user
RUN useradd -m -u 1000 dexswapx && \
    mkdir -p /app/logs && \
    chown -R dexswapx:dexswapx /app

# Set working directory
WORKDIR /app

# Copy Python packages from builder
COPY --from=builder /usr/local/lib/python3.11/site-packages /usr/local/lib/python3.11/site-packages
COPY --from=builder /usr/local/bin /usr/local/bin

# Copy application code
COPY --chown=dexswapx:dexswapx src/ ./src/
COPY --chown=dexswapx:dexswapx sql/ ./sql/
COPY --chown=dexswapx:dexswapx docs/ ./docs/

# Switch to non-root user
USER dexswapx

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
    CMD python -c "import sys; from dexswapx.database.factory import get_database_manager; \
    db = get_database_manager(); \
    health = db.get_health_status(); \
    sys.exit(0 if health.get('healthy', False) else 1)" || exit 1

# Default command (can be overridden)
CMD ["python", "-m", "src.runners.pool_runner", "--log-level", "INFO"]
