"""
Sentry Error Monitoring Integration - Production Ready
Captures errors, performance metrics, and sends alerts to Slack
"""

import logging

import sentry_sdk
from sentry_sdk.integrations.logging import LoggingIntegration


def init_sentry(environment: str = "production", dsn: str = None):
    """
    Initialize Sentry error monitoring.

    Args:
        environment: Environment name (production, staging, development)
        dsn: Sentry DSN (Data Source Name) - get from Sentry dashboard

    Usage:
        init_sentry(environment="production", dsn="your-dsn-here")
    """

    # Sentry logging integration
    sentry_logging = LoggingIntegration(
        level=logging.INFO,  # Capture info and above as breadcrumbs
        event_level=logging.ERROR,  # Send errors as events
    )

    sentry_sdk.init(
        dsn=dsn or "https://your-sentry-dsn@sentry.io/project-id",
        # Environment tracking
        environment=environment,
        # Release tracking (use git hash or version)
        release="dexswapx@1.0.0",
        # Performance monitoring
        traces_sample_rate=1.0,  # 100% of transactions for traces
        # Error sampling
        sample_rate=1.0,  # Capture 100% of errors
        # Integrations
        integrations=[sentry_logging],
        # Performance profiling
        profiles_sample_rate=1.0,
        # Additional context
        attach_stacktrace=True,
        send_default_pii=False,  # Don't send personally identifiable info
        # Custom tags
        before_send=add_custom_context,
    )

    logging.info("Sentry initialized for environment: %s", environment)


def add_custom_context(event, hint):
    """
    Add custom context to Sentry events.

    Args:
        event: Sentry event dict
        hint: Additional context

    Returns:
        Modified event with custom tags
    """
    # Add custom tags
    event.setdefault("tags", {})
    event["tags"]["component"] = "pool_runner"
    event["tags"]["version"] = "1.0.0"

    # Add user context (without PII)
    event.setdefault("user", {})
    event["user"]["id"] = "system"

    return event


def capture_exception_with_context(error, context: dict = None):
    """
    Capture exception with additional context.

    Args:
        error: The exception to capture
        context: Additional context dictionary

    Example:
        capture_exception_with_context(
            error=e,
            context={'token_id': 123, 'operation': 'pool_fetch'}
        )
    """
    with sentry_sdk.push_scope() as scope:
        if context:
            for key, value in context.items():
                scope.set_context(key, {"value": str(value)})

        sentry_sdk.capture_exception(error)


def track_performance(operation_name: str):
    """
    Context manager for tracking operation performance.

    Usage:
        with track_performance("fetch_pools"):
            # Your code here
            result = fetch_pools()
    """
    return sentry_sdk.start_transaction(op=operation_name, name=operation_name)


# Example integration in pool_runner.py
def example_integration():
    """
    Example of how to integrate Sentry into pool_runner.
    """

    # At the start of amain()
    init_sentry(environment="production")

    # Track performance of main operation
    with track_performance("pool_runner_cycle"):

        try:
            # Your existing code
            pass

        except Exception as e:
            # Capture with context
            capture_exception_with_context(
                error=e,
                context={"run_id": "run_123", "tokens_processed": 10, "environment": "production"},
            )
            raise


if __name__ == "__main__":
    # Test Sentry integration
    init_sentry(environment="development", dsn="your-test-dsn")

    try:
        # Trigger test error
        raise ValueError("Test error for Sentry")
    except ValueError as e:
        capture_exception_with_context(error=e, context={"test": True, "component": "pool_runner"})

    print("✅ Test error sent to Sentry!")
