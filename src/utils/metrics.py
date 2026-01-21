"""
Prometheus Metrics
"""

from prometheus_client import Counter, Gauge, Histogram, start_http_server

# Define metrics
pool_runner_requests = Counter("pool_runner_requests_total", "Total pool runner requests")

pool_runner_duration = Histogram("pool_runner_duration_seconds", "Pool runner request duration")

active_tokens = Gauge("active_tokens", "Number of active tokens")


def start_metrics_server(port: int = 8000):
    """Start Prometheus metrics server."""
    start_http_server(port)


# Usage in pool_runner.py:
# from utils.metrics import pool_runner_requests, pool_runner_duration
# pool_runner_requests.inc()
# with pool_runner_duration.time():
#     # your code
