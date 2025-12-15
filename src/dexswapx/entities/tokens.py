#!/usr/bin/env python3
"""
Token-related entities for DexSwapX.
Contains Token, TokenImage, and LiveCoinWatchData models.
"""

import hashlib
import re
from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from typing import Any, Dict, Optional

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.enums import SyncStatus, ImageType, ImageSource


@dataclass
class Token(BaseEntity):
    """Enhanced Token data model matching DDL schema with improved functionality."""
    
    TkKey: Optional[int] = None
    TkAddress: str = ""
    TkChainId: int = 146
    TkName: str = ""
    TkSymbol: str = ""
    TkDecimals: int = 18
    TkLogoUrl: Optional[str] = None
    
    # Supply and market data
    TkTotalSupply: Optional[Decimal] = None
    TkCirculatingSupply: Optional[Decimal] = None
    TkMaxSupply: Optional[Decimal] = None
    TkMarketCap: Optional[Decimal] = None
    TkPriceUsd: Optional[Decimal] = None
    TkVolume24h: Optional[Decimal] = None
    TkVolumeChange24h: Optional[Decimal] = None
    TkPriceChange1h: Optional[Decimal] = None
    TkPriceChange24h: Optional[Decimal] = None
    TkPriceChange7d: Optional[Decimal] = None
    
    # DexScreener integration
    TkDexscreenerUrl: Optional[str] = None
    TkDexscreenerPairAddress: Optional[str] = None
    TkDexscreenerLastSync: Optional[datetime] = None
    TkDexscreenerSyncStatus: SyncStatus = SyncStatus.PENDING
    
    # LiveCoinWatch integration
    TkLcwCoinId: Optional[str] = None
    TkLcwLastSync: Optional[datetime] = None
    TkLcwSyncStatus: SyncStatus = SyncStatus.PENDING
    TkLcwRank: Optional[int] = None
    TkLcwAge: Optional[int] = None
    TkLcwRate: Optional[Decimal] = None
    TkLcwVolume: Optional[Decimal] = None
    TkLcwCap: Optional[Decimal] = None
    
    # Social and metadata
    TkWebsite: Optional[str] = None
    TkTwitter: Optional[str] = None
    TkTelegram: Optional[str] = None
    TkDiscord: Optional[str] = None
    TkDescription: Optional[str] = None
    TkTags: Optional[str] = None
    
    # Status and metadata
    TkIsActive: bool = True
    TkIsVerified: bool = False
    TkRiskScore: Optional[Decimal] = None
    TkQualityScore: Optional[Decimal] = None
    TkLastUpdated: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    TkCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    TkUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def __post_init__(self):
        """Post-initialization processing."""
        if self.TkAddress:
            self.TkAddress = self.TkAddress.lower()
        
        # Validate address format
        if self.TkAddress and not re.match(r'^0x[a-fA-F0-9]{40}$', self.TkAddress):
            raise ValueError(f"Invalid token address format: {self.TkAddress}")

    def is_stablecoin(self) -> bool:
        """Check if token is likely a stablecoin."""
        stablecoin_symbols = ['USDT', 'USDC', 'DAI', 'BUSD', 'UST', 'FRAX', 'MIM']
        return self.TkSymbol.upper() in stablecoin_symbols

    def has_recent_sync(self, hours: int = 24) -> bool:
        """Check if token has been synced recently."""
        if not self.TkLastUpdated:
            return False
        
        cutoff = datetime.now(timezone.utc) - timedelta(hours=hours)
        return self.TkLastUpdated > cutoff

    def calculate_market_cap(self) -> Optional[Decimal]:
        """Calculate market cap from price and circulating supply."""
        if self.TkPriceUsd and self.TkCirculatingSupply:
            return self.TkPriceUsd * self.TkCirculatingSupply
        return None

    def get_age_days(self) -> Optional[int]:
        """Get token age in days."""
        if self.TkCreatedAt:
            delta = datetime.now(timezone.utc) - self.TkCreatedAt
            return delta.days
        return None

    def mark_completed(
        self, records_processed: int = 0, duration: Optional[float] = None
    ):
        """Mark sync as completed."""
        self.TsrSyncStatus = SyncStatus.COMPLETED
        self.TsrLastSyncAt = datetime.now(timezone.utc)
        self.TsrRecordsProcessed = records_processed
        if duration:
            self.TsrSyncDurationSeconds = duration

    def mark_failed(self, error_message: str):
        """Mark sync as failed."""
        self.TsrSyncStatus = SyncStatus.FAILED
        self.TsrErrorMessage = error_message
        self.TsrLastSyncAt = datetime.now(timezone.utc)
        
@dataclass
class TokenImage(BaseEntity):
    """Token image data matching DDL."""
    
    TiKey: Optional[int] = None
    TiTkKey: int = 0
    TiImageType: ImageType = ImageType.PNG64
    TiImageSource: ImageSource = ImageSource.DEXSCREENER
    TiImageUrl: str = ""
    TiImageData: Optional[bytes] = None
    TiImageHash: Optional[str] = None
    TiImageSize: Optional[int] = None
    TiIsActive: bool = True
    TiCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    TiUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def generate_hash(self, content: bytes) -> str:
        """Generate hash for image content."""
        self.TiImageHash = hashlib.md5(content).hexdigest()
        return self.TiImageHash

    def get_priority(self) -> int:
        """Get image priority for selection (higher = better)."""
        priorities = {
            ImageType.WEBP64: 4,
            ImageType.PNG64: 3,
            ImageType.WEBP32: 2,
            ImageType.PNG32: 1,
            ImageType.SVG: 5,
            ImageType.CUSTOM: 3,
        }
        return priorities.get(self.TiImageType, 1)


@dataclass
class LiveCoinWatchData(BaseEntity):
    """Live Coin Watch historical data snapshot matching DDL."""

    LcwKey: Optional[int] = None
    LcwTkKey: int = 0

    # Core LCW data
    LcwRank: Optional[int] = None
    LcwAge: Optional[int] = None
    LcwRate: Optional[Decimal] = None
    LcwVolume: Optional[Decimal] = None
    LcwCap: Optional[Decimal] = None
    LcwLiquidity: Optional[Decimal] = None
    LcwExchanges: Optional[int] = None
    LcwMarkets: Optional[int] = None
    LcwPairs: Optional[int] = None

    # Supply data
    LcwAllTimeHighUSD: Optional[Decimal] = None
    LcwCirculatingSupply: Optional[Decimal] = None
    LcwTotalSupply: Optional[Decimal] = None
    LcwMaxSupply: Optional[Decimal] = None

    # Price deltas
    LcwDeltaHour: Optional[Decimal] = None
    LcwDeltaDay: Optional[Decimal] = None
    LcwDeltaWeek: Optional[Decimal] = None
    LcwDeltaMonth: Optional[Decimal] = None
    LcwDeltaQuarter: Optional[Decimal] = None
    LcwDeltaYear: Optional[Decimal] = None

    # Metadata
    LcwDataSource: str = "live_coin_watch_api"
    LcwRawData: Optional[Dict[str, Any]] = None
    LcwTimestamp: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))

    def get_best_delta(self) -> Optional[Decimal]:
        """Get the most significant price delta."""
        deltas = [self.LcwDeltaDay, self.LcwDeltaWeek, self.LcwDeltaMonth, self.LcwDeltaQuarter, self.LcwDeltaYear]

        valid_deltas = [d for d in deltas if d is not None]
        if not valid_deltas:
            return None

        return max(valid_deltas, key=abs)


# Export token-related classes
__all__ = [
    'Token',
    'TokenImage', 
    'LiveCoinWatchData'
]