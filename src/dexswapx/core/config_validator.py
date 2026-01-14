#!/usr/bin/env python3
from __future__ import annotations

import logging
import re
from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Dict, List, Optional, Tuple

# ======================================================================================
# SystemConfig Validator (pool_runner / pool_tx_runner / find_wallet_runner)
# ======================================================================================
# - Families (prefixes) now include: pr_, ptx_, fw_, lcw_, nn_, dex_, dd_, log_, va_, al_, pm_, hm_
# - Runner-aware required keys:
#     * POOL (pr_)       : pool_runner (Dexscreener/LCW heavy)
#     * POOL_TX (ptx_)   : pool_transaction_runner (eth_getLogs / NowNodes RPC)
#     * FIND_WALLET (fw_): find_wallet_runner (wallet extraction from transaction logs)
# - Suffix-based type rules and provider "if-enabled-then-require" checks
# - Cross-field sanity checks (adaptive sizing, concurrency, backoffs)
# - Env-only secrets guard (DB bootstrap must remain in .env)
# ======================================================================================


class RunnerType(Enum):
    POOL = "pool_runner"
    FIND_WALLET = "find_wallet_runner"  # Wallet extraction runner


# Keys that must live in .env only (DB/bootstrap)
ENV_ONLY_DB_SECRETS: Tuple[str, ...] = (
    "DB_HOST",
    "DB_PORT",
    "DB_USER",
    "DB_PASSWORD",
    "DB_NAME",
    "POOL_NAME",
    "POOL_SIZE",
    "AUTOCOMMIT",
    "ENVIRONMENT",
    "DEBUG",
    "dd_host",
    "dd_port",
    "dd_user",
    "dd_password",
    "dd_name",
)

# Allowed families (prefixes) - fw_ for find_wallet_runner
FAMILIES = (
    "al_",
    "api_",
    "ay_",
    "dd_",
    "dex_",
    "et_",
    "fw_",
    "ga_",
    "gb_",
    "lcw_",
    "log_",
    "nn_",
    "pm_",
    "pr_",
    "rt_",
    "va_",
)

# Runner required sets (minimal to run; extend as your runner evolves)
REQUIRED_RUNNER_KEYS: Dict[str, Tuple[str, ...]] = {
    # Pool runner (Dexscreener/LCW)
    "pr_": (
        "pr_enabled",
        "pr_interval_sec",
        "pr_batch_size",
        "pr_max_retries",
        "gb_chain_id",
        "gb_chain_dexid",
        "gb_chain_number",
        "dex_enabled",
        "dex_api_base_url",
        "dex_timeout_ms",
    ),
    # Find Wallet runner (wallet extraction from transaction logs)
    "fw_": (
        "fw_batch_size",  # Number of transaction logs to process in each batch
        "fw_confidence_threshold",  # Delay between processing batches in milliseconds
        "fw_max_workers",  # Maximum number of concurrent processing threads
        "fw_checkpoint_update_frequency",  # Update checkpoint every N batches
        "fw_min_confidence_threshold",  # Minimum confidence threshold for wallet validation
    ),
}

# Provider / subsystem bundles: if *_enabled is true, require the listed keys
IF_ENABLED_THEN_REQUIRE: Dict[str, Tuple[str, ...]] = {
    "lcw_": (
        "lcw_api_base_url",
        "lcw_timeout_ms",
        "lcw_max_retries",
        "lcw_rate_limit_per_minute",
        "lcw_api_key",
    ),
    "dex_": (
        "dex_api_base_url",
        "dex_timeout_ms",
    ),
    "nn_": (
        "nn_api_base_url",
        "nn_timeout_ms",
        "nn_max_retries",
    ),
    "log_": (
        "log_level",
        "log_to_db_enabled",
    ),
    "pm_": (
        "pm_enabled",
        "pm_interval_sec",
    ),
    "al_": (
        "al_enabled",
        "al_backoff_ms",
    ),
}

# Type/shape rules inferred from suffixes or full key patterns - UPDATED
# with fw_ patterns
TYPE_RULES = (
    # booleans
    (
        re.compile(r"_enabled$"),
        "bool",
        lambda v: v in ("true", "false", "1", "0", "yes", "no", "on", "off"),
    ),
    (
        re.compile(r"^[a-z0-9]+_enable_[a-z0-9_]+$"),
        "bool",
        lambda v: v in ("true", "false", "1", "0", "yes", "no", "on", "off"),
    ),
    (
        re.compile(r"_json_enabled$"),
        "bool",
        lambda v: v in ("true", "false", "1", "0", "yes", "no", "on", "off"),
    ),
    # time units / intervals
    (re.compile(r"_timeout_ms$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_timeout_sec$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_interval_sec$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    (re.compile(r"_backoff_ms$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_sleep_ms$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_sleep_sec$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_ttl_ms$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_ttl_seconds$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    # sizes/limits
    (re.compile(r"_batch_size$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_max_rps$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_max_retries$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_max_concurrency$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    (re.compile(r"_max_workers$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    # provider rate limits
    (re.compile(r"_rate_limit_per_minute$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    (re.compile(r"_rate_limit_per_hour$"), "int", lambda v: v.isdigit() and int(v) >= 0),
    # selection/scoping
    (re.compile(r"_chain_id$"), "str", lambda v: len(v) > 0),
    (re.compile(r"_chain_dexid$"), "str", lambda v: len(v) > 0),
    (re.compile(r"_network$"), "str", lambda v: len(v) > 0),
    # adaptive sizing (ptx)
    (re.compile(r"_min_blocks_per_request$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    (re.compile(r"_max_blocks_per_request$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    (
        re.compile(r"_increase_factor$"),
        "float",
        lambda v: _is_float_between(v, 0.0, 1.0, inclusive=False),
    ),
    (
        re.compile(r"_decrease_factor$"),
        "float",
        lambda v: _is_float_between(v, 0.0, 1.0, inclusive=False),
    ),
    # NEW: wallet finder specific patterns
    (
        re.compile(r"_confidence_threshold$"),
        "float",
        lambda v: _is_float_between(v, 0.0, 1.0, inclusive=True),
    ),
    (re.compile(r"_checkpoint_update_frequency$"), "int", lambda v: v.isdigit() and int(v) >= 1),
    (re.compile(r"_processing_delay_ms$"), "int", lambda v: v.isdigit() and int(v) >= 0),
)


def _is_float_between(value_str: str, lo: float, hi: float, inclusive: bool = True) -> bool:
    try:
        x = float(value_str)
        return (lo <= x <= hi) if inclusive else (lo < x < hi)
    except Exception:
        return False


# ---------------------- Reporting model ----------------------


@dataclass
class ValidationIssue:
    key: str
    message: str
    severity: str = "ERROR"  # ERROR | WARN | INFO


@dataclass
class ValidationReport:
    environment: str
    runner: RunnerType
    issues: List[ValidationIssue] = field(default_factory=list)

    def ok(self) -> bool:
        return not any(i.severity == "ERROR" for i in self.issues)

    def add(self, key: str, message: str, severity: str = "ERROR"):
        self.issues.append(ValidationIssue(key, message, severity))

    def summary(self) -> Dict[str, Any]:
        return {
            "environment": self.environment,
            "runner": self.runner.value,
            "ok": self.ok(),
            "counts": {
                "errors": sum(1 for i in self.issues if i.severity == "ERROR"),
                "warnings": sum(1 for i in self.issues if i.severity == "WARN"),
                "infos": sum(1 for i in self.issues if i.severity == "INFO"),
            },
            "issues": [i.__dict__ for i in self.issues],
        }


# ---------------------- Validator ----------------------


class ConfigValidator:
    """
    Validates SystemConfig for a specific runner type.
    """

    def __init__(self, db_manager, logger: Optional[logging.Logger] = None):
        self.db = db_manager
        self.logger = logger or logging.getLogger(__name__)

    # Public API
    def validate(self, environment: str, runner: RunnerType) -> ValidationReport:
        report = ValidationReport(environment=environment, runner=runner)

        sc = self._load_system_config(environment)
        if sc is None:
            report.add("SystemConfig", f"No rows returned for environment '{environment}'", "ERROR")
            return report

        self._validate_prefixes(sc, report)
        self._validate_types(sc, report)
        self._validate_runner_required(sc, report, runner)
        self._validate_env_only_secrets(sc, report)
        self._validate_if_enabled_then_require(sc, report)
        self._validate_cross_field_rules(sc, report, runner)

        return report

    # Load SystemConfig into a dict
    def _load_system_config(self, environment: str) -> Optional[Dict[str, str]]:
        rows = self.db.execute_query(
            """
            SELECT ScConfigKey AS k, ScConfigValue AS v
              FROM SystemConfig
             WHERE ScEnvironment = %s
            """,
            (environment,),
        )
        if not rows:
            return None
        out: Dict[str, str] = {}
        for r in rows.rows:
            k = (r.get("k") or "").strip()
            v = "" if r.get("v") is None else str(r.get("v")).strip()
            if k:
                out[k] = v
        return out

    def _validate_prefixes(self, sc: Dict[str, str], report: ValidationReport):
        for k in sc:
            if not k.startswith(FAMILIES):
                report.add(k, f"Key does not start with an approved prefix {FAMILIES}", "WARN")

    def _validate_types(self, sc: Dict[str, str], report: ValidationReport):
        for key, raw in sc.items():
            lower = raw.lower()
            for pattern, typename, predicate in TYPE_RULES:
                if pattern.search(key):
                    if not predicate(lower):
                        report.add(
                            key,
                            f"Type/shape mismatch for '{key}' (expected {typename}); got '{raw}'",
                            "ERROR",
                        )

    def _validate_runner_required(
        self, sc: Dict[str, str], report: ValidationReport, runner: RunnerType
    ):
        # Map runner types to configuration prefixes
        if runner == RunnerType.POOL:
            prefix = "pr_"
        elif runner == RunnerType.FIND_WALLET:
            prefix = "fw_"
        else:
            report.add("runner_type", f"Unknown runner type: {runner.value}", "ERROR")
            return

        required = REQUIRED_RUNNER_KEYS.get(prefix, ())
        for k in required:
            if k not in sc or str(sc[k]).strip() == "":
                report.add(k, f"Missing required key for {runner.value}", "ERROR")

        # Also sanity check boolean enable flags if present (both styles)
        for en_key in (f"{prefix}enabled", f"{prefix}enable_runner"):
            if en_key in sc:
                val = sc[en_key].lower()
                if val not in ("true", "false", "1", "0", "yes", "no", "on", "off"):
                    report.add(en_key, f"Boolean expected for '{en_key}'", "ERROR")

    def _validate_env_only_secrets(self, sc: Dict[str, str], report: ValidationReport):
        for k in ENV_ONLY_DB_SECRETS:
            if k in sc:
                report.add(k, "DB connection/bootstrap belongs in .env, not SystemConfig.", "ERROR")

    def _validate_if_enabled_then_require(self, sc: Dict[str, str], report: ValidationReport):
        for family, required in IF_ENABLED_THEN_REQUIRE.items():
            enabled_key = f"{family}enabled"
            if enabled_key in sc and str(sc[enabled_key]).lower() in ("true", "1", "yes", "on"):
                for rk in required:
                    if rk not in sc or str(sc[rk]).strip() == "":
                        report.add(rk, f"Missing required key because {enabled_key}=true", "ERROR")

    def _validate_cross_field_rules(
        self, sc: Dict[str, str], report: ValidationReport, runner: RunnerType
    ):
        # concurrency knobs (generic) - covers pr_, ptx_, fw_
        for k in (
            "pr_max_workers",
            "pr_max_concurrency",
            "ptx_max_workers",
            "ptx_max_concurrency",
            "fw_max_workers",
        ):
            if k in sc:
                try:
                    v = int(sc[k])
                    if v < 1:
                        report.add(k, "Must be >= 1", "ERROR")
                except Exception:
                    report.add(k, "Must be an integer", "ERROR")

        # Timeouts too small vs batch size (warn) - covers pr_, ptx_, fw_
        for pref in ("pr_", "fw_"):
            t_key_ms = f"{pref}timeout_ms"
            b_key = f"{pref}batch_size"
            if t_key_ms in sc and b_key in sc:
                try:
                    to = int(sc[t_key_ms])
                    bs = int(sc[b_key])
                    if to <= 1000 and bs >= 1000:
                        report.add(
                            t_key_ms,
                            f"Timeout ({to} ms) may be too small for batch_size={bs}",
                            "WARN",
                        )
                except Exception:
                    pass

        # fw_ specific validation rules for find_wallet_runner
        if runner == RunnerType.FIND_WALLET:
            # Validate confidence thresholds (0.0 to 1.0)
            confidence_keys = [
                "fw_min_confidence_threshold",
                "fw_technical_confidence_threshold",
                "fw_statistical_confidence_threshold",
            ]
            for conf_key in confidence_keys:
                if conf_key in sc:
                    try:
                        value = float(sc[conf_key])
                        if not (0.0 <= value <= 1.0):
                            report.add(
                                conf_key,
                                "Confidence threshold must be between 0.0 and 1.0",
                                "ERROR",
                            )
                    except ValueError:
                        report.add(conf_key, "Must be a valid float", "ERROR")

            # Validate processing delay (must be >= 0)
            if "fw_processing_delay_ms" in sc:
                try:
                    delay = int(sc["fw_processing_delay_ms"])
                    if delay < 0:
                        report.add("fw_processing_delay_ms", "Must be >= 0", "ERROR")
                except ValueError:
                    report.add("fw_processing_delay_ms", "Must be a valid integer", "ERROR")

            # Validate checkpoint frequency (must be >= 1)
            if "fw_checkpoint_update_frequency" in sc:
                try:
                    freq = int(sc["fw_checkpoint_update_frequency"])
                    if freq < 1:
                        report.add("fw_checkpoint_update_frequency", "Must be >= 1", "ERROR")
                except ValueError:
                    report.add("fw_checkpoint_update_frequency", "Must be a valid integer", "ERROR")

            # Validate batch size for wallet processing
            if "fw_batch_size" in sc:
                try:
                    batch_size = int(sc["fw_batch_size"])
                    if batch_size < 1:
                        report.add("fw_batch_size", "Must be >= 1", "ERROR")
                    elif batch_size > 10000:
                        report.add(
                            "fw_batch_size", "Batch size > 10000 may cause memory issues", "WARN"
                        )
                except ValueError:
                    report.add("fw_batch_size", "Must be a valid integer", "ERROR")


# Convenience entry point
def validate_system_config(db_manager, environment: str, runner: RunnerType) -> Dict[str, Any]:
    cv = ConfigValidator(db_manager)
    report = cv.validate(environment, runner)
    return report.summary()
