# src/dexswapx/api/http.py
from __future__ import annotations

import asyncio
import json
import os
import socket
import ssl
import urllib.error
import urllib.request
from typing import Any, Dict, Optional, Tuple, Union
from urllib.parse import urlencode, urljoin

# Error taxonomy used across the refactor API
from dexswapx.api.policies import ApiResponseError, RateLimitError, RetryableNetworkError


def _excerpt(s: str, n: int = 256) -> str:
    s = (s or "").strip()
    if len(s) <= n:
        return s
    return s[: n - 3] + "..."


def _status_code(resp) -> int:
    # urllib returns HTTPResponse with .status or getcode()
    return (
        getattr(resp, "status", None)
        or getattr(resp, "code", None)
        or getattr(resp, "getcode", lambda: 0)()
    )


def _is_json_ct(content_type: Optional[str]) -> bool:
    if not content_type:
        return False
    ct = content_type.split(";")[0].strip().lower()
    return ct in ("application/json", "application/ld+json", "application/problem+json")


def _join_url(base: str, path: str) -> str:
    """Join base URL with path."""
    if not base:
        return path
    if path.startswith("http://") or path.startswith("https://"):
        return path
    # force single leading slash
    if not path.startswith("/"):
        path = "/" + path
    from urllib.parse import urljoin

    return urljoin(base.rstrip("/") + "/", path.lstrip("/"))


class SimpleHttp:
    """
    Minimal HTTP helper used by adapters.
    - JSON-friendly (parses JSON automatically when Content-Type is JSON)
    - Raises domain-specific exceptions: RateLimitError / RetryableNetworkError / ApiResponseError
    - SSL robust: uses certifi bundle when available; optional insecure override via env var
    """

    def __init__(
        self,
        base_url: str,
        default_headers: Optional[Dict[str, str]] = None,
        timeout_s: float = 10.0,
    ):
        self.base_url = (base_url or "").rstrip("/")
        self.timeout_s = timeout_s

        # Keep runtime compatibility (code expects _headers)
        self._headers: Dict[str, str] = dict(default_headers or {})
        # Keep test compatibility (tests read default_headers)
        self.default_headers = self._headers  # alias, same dict

        # Ensure JSON by default (some callers do setdefault on _headers)
        self._headers.setdefault("Accept", "application/json")

        self.session = None

        # --- SSL context setup ---
        insecure_env = os.getenv("HTTP_INSECURE_SKIP_VERIFY", "").strip().lower() in (
            "1",
            "true",
            "yes",
            "on",
        )
        self._verify_ssl = not insecure_env

        # prefer certifi CA bundle if present
        self._ssl_context = None
        try:
            if self._verify_ssl:
                try:
                    import certifi  # type: ignore

                    self._ssl_context = ssl.create_default_context(cafile=certifi.where())
                except Exception:
                    self._ssl_context = ssl.create_default_context()
            else:
                # Insecure (for debugging only)
                self._ssl_context = ssl._create_unverified_context()
        except Exception:
            self._ssl_context = None

        # sane defaults
        self._headers.setdefault("Accept", "application/json")

    # ---------------- Public helpers ---------------- #
    def get(self, path: str, params: dict | None = None, headers: dict | None = None):
        return self._request("GET", path, params=params, json=None, headers=headers)

    def post(
        self, path: str = "", json: Optional[Dict[str, Any]] = None, headers: dict | None = None
    ) -> dict:
        return self._request("POST", path, params=None, json=json or {}, headers=headers)

    def _merge(self, url: str) -> str:
        if self.base_url and not url.startswith("http"):
            return f"{self.base_url}/{url.lstrip('/')}"
        return url

    # inside class SimpleHttp, replace the current stub:
    def post_json(
        self,
        url: str,
        json: dict | None = None,
        headers: dict | None = None,
        timeout: float | None = None,
    ):
        """
        Synchronous JSON POST. Delegates to the core _request method.
        Note: per-call headers/timeout are intentionally ignored by this minimal client,
        since _request uses the instance defaults. If you need per-call overrides later,
        extend _request to accept header overrides.
        """
        return self._request("POST", url, params=None, json=(json or {}))

    # ---------------- Core request ------------------ #

    def _request(
        self,
        method: str,
        path: str,
        params: dict | None = None,
        json: dict | None = None,
        headers: dict | None = None,
    ) -> dict:
        """
        Make an HTTP request with debug logging and return a parsed JSON dict (or {}).
        - For JSON-RPC (NowNodes), call post(path="", json={...}) and we'll POST to base_url.
        """

        # Build URL (for JSON-RPC, path is "" so this is just base_url)
        def _join(base: str, p: str) -> str:
            if not p:
                return base
            if p.startswith("http://") or p.startswith("https://"):
                return p
            from urllib.parse import urljoin

            return urljoin(base.rstrip("/") + "/", p.lstrip("/"))

        full_url = _join(self.base_url, path)
        if params:
            from urllib.parse import urlencode

            q = urlencode(params)
            sep = "&" if ("?" in full_url) else "?"
            full_url = f"{full_url}{sep}{q}"

        # Merge headers (instance defaults + per-call)
        hdrs: Dict[str, str] = dict(self.default_headers or {})
        if headers:
            hdrs.update(headers)
        # If we're sending JSON, ensure content-type
        if json is not None:
            hdrs.setdefault("Content-Type", "application/json")

        # print("🔍 DEBUG: HTTP Request Details:")
        # print(f"🔍 DEBUG:   Method: {method}")
        # print(f"🔍 DEBUG:   Full URL: {full_url}")
        # print(f"🔍 DEBUG:   Headers: {hdrs}")
        # print(f"🔍 DEBUG:   Params: {params or {}}")
        # print(f"🔍 DEBUG:   JSON body: {json if json is not None else None}")

        import ssl
        import urllib.error
        import urllib.request

        req = urllib.request.Request(full_url, method=method, headers=hdrs)

        if json is not None:
            import json as _json

            body_bytes = _json.dumps(json).encode("utf-8")
        else:
            body_bytes = None

        try:
            with urllib.request.urlopen(
                req, data=body_bytes, timeout=float(self.timeout_s), context=self._ssl_context
            ) as resp:
                status = getattr(resp, "status", None) or getattr(resp, "code", None) or 0
                ctype = resp.headers.get("Content-Type", "")
                raw = resp.read() or b""
                text = raw.decode("utf-8", errors="replace")
                if status < 200 or status >= 300:
                    from dexswapx.api.policies import ApiResponseError

                    raise ApiResponseError(
                        "http", f"{method} {full_url}", code=str(status), message=text
                    )

                # Parse JSON if content-type says so or body looks like JSON
                import json as _json

                data = {}
                try:
                    if "json" in (ctype or "").lower() or (
                        text.startswith("{") or text.startswith("[")
                    ):
                        data = _json.loads(text)
                except Exception:
                    data = {}

                # print(f"🔍 DEBUG: Request result: {('dict' if isinstance(data, dict) else type(data).__name__)}")
                return data if isinstance(data, dict) else {}
        except urllib.error.HTTPError as e:
            from dexswapx.api.policies import ApiResponseError

            msg = e.read().decode("utf-8", errors="replace") if hasattr(e, "read") else str(e)
            print(f"🔍 DEBUG: Exception details: HTTPError: {e} {msg}")
            raise ApiResponseError(
                "http", f"{method} {full_url}", code=str(getattr(e, "code", "0")), message=msg
            )
        except (urllib.error.URLError, TimeoutError, socket.timeout) as e:
            from dexswapx.api.policies import RetryableNetworkError

            print(f"🔍 DEBUG: Exception details: RetryableNetworkError: {e}")
            raise RetryableNetworkError("http", f"{method} {full_url}", str(e))

    # NEW: async wrapper around sync get()
    async def aget(
        self,
        path: str,
        params: Optional[Dict[str, Any]] = None,
        headers: Optional[Dict[str, str]] = None,
    ) -> Any:
        # headers are ignored by this minimal client, but kept for back-compat
        # signature
        return await asyncio.to_thread(self.get, path, params)

    # ---- NEW: convenience JSON helpers ----
    def get_json(self, path: str, params: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        data = self.get(path, params=params)
        if isinstance(data, dict):
            return data
        if isinstance(data, (bytes, bytearray)):
            try:
                return json.loads(data.decode("utf-8", errors="replace"))
            except Exception:
                return {}
        if isinstance(data, str):
            try:
                return json.loads(data)
            except Exception:
                return {}
        return {}

    async def aget_json(self, path: str, params: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return await asyncio.to_thread(self.get_json, path, params)
