"""
================================================================================
DexSwapX Logging Enhancements
================================================================================
This module provides enhanced logging support including:
- Structured logging
- Optional DB sink (SystemLog) via a logging.Handler
- Memory-based in-process log buffering (optional, via configure)
- Performance tracking helpers (kept minimal here)
Author: acg
License: MIT
================================================================================
"""

import json
import logging
import sys
import time
from logging.handlers import MemoryHandler, RotatingFileHandler
from typing import Any, Dict, Optional

# Optional: load defaults from a config manager if present
try:
    from dexswapx.core.integration import get_config_manager

    # may be None in some contexts
except Exception:
    get_config_manager = None


class RunnerTagFilter(logging.Filter):
    """Injects active runner name into all log records as `runner`."""

    def filter(self, record: logging.LogRecord) -> bool:
        if get_config_manager:
            try:
                cfg = get_config_manager()
                record.runner = cfg.get_active_runner(default="unknown")
            except Exception:
                record.runner = "unknown"
        else:
            record.runner = "unknown"
        return True


# -----------------------------------------------------------------------------
# DB log handler (perf change 3) — the missing piece
# -----------------------------------------------------------------------------
class _DBLogHandler(logging.Handler):
    """
    Logging handler that writes records to the database via DatabaseManager.insert_system_log.
    """

    def __init__(self, db_manager, *, component=None, run_id=None):
        super().__init__()
        if db_manager is not None:
            self.db = db_manager
        else:
            try:
                from dexswapx.core.manager import get_database_manager

                self.db = get_database_manager()
            except Exception:
                self.db = None
        self.component = component
        self.run_id = run_id

    def emit(self, record: logging.LogRecord) -> None:
        try:
            msg = self.format(record)
            extra = {}
            if record.args and isinstance(record.args, dict):
                extra.update(record.args)
            # collect common fields we use in diagnostics
            for k in (
                "address",
                "TkKey",
                "PoKey",
                "pairAddress",
                "error",
                "runner",
                "operation",
            ):
                if k in record.__dict__:
                    extra[k] = record.__dict__[k]
            self.db.insert_system_log(
                level=record.levelname,
                logger_name=record.name,
                message=msg,
                extra=extra or None,
            )
        except Exception:
            # never crash the app because of logging
            pass


# -----------------------------------------------------------------------------
# Public logging manager API
# -----------------------------------------------------------------------------
class LoggingManager:

    def __init__(
        self,
        name: str = "dexswapx",
        level: int = logging.INFO,
        log_file: str | None = None,
        json_format: bool = False,
        rotation: bool = True,
    ):
        """
        Initialize a LoggingManager instance.

        Args:
            name: Logger name
            level: Logging level
            log_file: Optional path for file logging
            json_format: Whether to use JSON formatting
            rotation: Whether to use rotating file handler
        """
        self.logger = logging.getLogger(name)
        self.logger.setLevel(level)
        self.log_file = log_file
        self.json_format = json_format
        self.rotation = rotation

        # Only configure once
        if not self.logger.handlers:
            self._configure_handlers()

        # used by warn_rl()
        self._last_log: Dict[str, float] = {}
        self._suppress_window_sec: float = 60.0

    def warn_rl(self, key: str, message: str) -> None:
        """Rate-limited warning helper (suppresses duplicates for N seconds per key)."""
        now = time.time()
        last = self._last_log.get(key, 0.0)
        if (now - last) >= self._suppress_window_sec:
            self.logger.warning(message)
            self._last_log[key] = now

    @staticmethod
    def configure(
        name: Optional[str] = None,
        level: int = logging.INFO,
        *,
        stream=sys.stdout,
        fmt: str = "%(asctime)s - %(levelname)s - %(name)s - %(message)s",
        datefmt: str = "%Y-%m-%d %H:%M:%S",
        force: bool = True,
        # optional file/memory targets
        file_path: Optional[str] = None,
        file_max_bytes: int = 5 * 1024 * 1024,
        file_backup_count: int = 3,
        memory_capacity: int = 0,
    ) -> logging.Logger:
        """
        Configure ROOT logging (console + optional rotating file + optional memory buffer).
        Returns a named logger for convenience.
        """
        logging.basicConfig(level=level, stream=stream, format=fmt, datefmt=datefmt, force=force)

        logger_name = name or "DexSwapx"
        logger = logging.getLogger(logger_name)
        logger.setLevel(level)

        # console handler is already attached via basicConfig, but we can add
        # runner tag globally
        for handler in logger.handlers:
            handler.addFilter(RunnerTagFilter())
            handler.setFormatter(
                logging.Formatter(
                    "%(asctime)s - %(levelname)s - %(runner)s - %(message)s",
                    datefmt=datefmt,
                )
            )

        # Optional rotating file
        if file_path:
            fh = RotatingFileHandler(
                file_path, maxBytes=file_max_bytes, backupCount=file_backup_count
            )
            # ensure runner tag exists on file logs, too
            fh.addFilter(RunnerTagFilter())
            fh.setFormatter(
                logging.Formatter(
                    "%(asctime)s - %(levelname)s - %(runner)s - %(message)s",
                    datefmt=datefmt,
                )
            )
            logger.addHandler(fh)

            if memory_capacity and memory_capacity > 0:
                mh = MemoryHandler(capacity=memory_capacity, target=fh)
                logger.addHandler(mh)

    @staticmethod
    def get_logger(
        name: str,
        *,
        db: Optional["DatabaseManager"] = None,
        component: Optional[str] = None,
        run_id: Optional[str] = None,
        to_db: bool = False,
        level: Optional[int] = None,
        fmt: str = "%(message)s",
    ) -> logging.Logger:
        """
        Get a named logger and (optionally) attach a DB sink handler.
        This is the function pool_runner.py uses.
        """
        logger = logging.getLogger(name)
        if level is not None:
            logger.setLevel(level)

        if to_db and db:
            dbh = _DBLogHandler(db, component=component, run_id=run_id)
            dbh.addFilter(RunnerTagFilter())
            dbh.setFormatter(
                logging.Formatter("%(asctime)s - %(levelname)s - %(runner)s - %(message)s")
            )
            logger.addHandler(dbh)

        return logger


def get_logging_manager():
    """
    Legacy accessor kept for compatibility with older modules that do:
        from dexswapx.core.logging_manager import get_logging_manager
    Simply returns the LoggingManager class.
    """
    return LoggingManager


# -----------------------------------------------------------------------------
# Optional: convenience function to build from SystemConfig (kept simple)
# -----------------------------------------------------------------------------
def build_default_logger_from_config() -> logging.Logger:
    file_path = None
    memory_capacity = 0
    level = logging.INFO

    if get_config_manager:
        cfg = get_config_manager()
        level = getattr(logging, str(cfg.get_string("log_level", "INFO")).upper(), logging.INFO)
        file_path = cfg.get_string("log_file", None)
        memory_capacity = int(cfg.get_int("log_memory_capacity", 0))

    return LoggingManager.configure(
        level=level,
        file_path=file_path,
        memory_capacity=memory_capacity,
    )
