"""Core module"""

# Type-only hint to avoid runtime import of TokenService (prevents
# circular import)
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from dexswapx.services.token_service import TokenService  # noqa: F401
