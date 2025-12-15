#!/usr/bin/env python3
"""
Pool-related entities for DexSwapX.
Contains Pool and pool-related data models.
"""

from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from typing import Any, Dict, Optional

from dexswapx.entities.base import BaseEntity
from dexswapx.entities.enums import PoolType, SyncStatus

@dataclass
class PoolSyncResult:
    """Result of pool synchronization operation"""

    pool_key: Optional[int]
    pool_address: str
    pair_name: str
    sync_status: SyncStatus
    tvl_updated: bool = False
    volume_updated: bool = False
    tokens_processed: int = 0
    error_message: Optional[str] = None
    sync_timestamp: Optional[datetime] = None
    
@dataclass
class Pool(BaseEntity):
    """Enhanced Pool data model matching DDL schema."""
    
    PoKey: Optional[int] = None
    PoPairAddress: str = ""
    PoChainId: int = 146
    PoDexId: str = "swapx"
    PoToken0Key: Optional[int] = None
    PoToken1Key: Optional[int] = None
    PoToken0Address: str = ""
    PoToken1Address: str = ""
    PoPairName: str = ""
    PoPoolType: PoolType = PoolType.V2
    PoFeeTier: Optional[Decimal] = None
    
    # Volume and transaction metrics
    PoVolume5m: Optional[Decimal] = None
    PoVolume6h: Optional[Decimal] = None
    PoVolume1h: Optional[Decimal] = None
    PoVolume24h: Optional[Decimal] = None
    PoVolume7d: Optional[Decimal] = None
    PoVolume30d: Optional[Decimal] = None
    PoVolumeChange24h: Optional[Decimal] = None
    
    # Price data
    PoPriceUsd: Optional[Decimal] = None
    PoPriceNative: Optional[Decimal] = None
    PoPriceChange5m: Optional[Decimal] = None
    PoPriceChange1h: Optional[Decimal] = None
    PoPriceChange6h: Optional[Decimal] = None
    PoPriceChange24h: Optional[Decimal] = None
    
    # Liquidity metrics
    PoTvl: Optional[Decimal] = None
    PoTvlToken0: Optional[Decimal] = None
    PoTvlToken1: Optional[Decimal] = None
    PoTvlChange1h: Optional[Decimal] = None
    PoTvlChange24h: Optional[Decimal] = None
    PoTvlChange7d: Optional[Decimal] = None
    
    # Yield metrics
    PoApr: Optional[Decimal] = None
    PoApy: Optional[Decimal] = None
    PoBaseApr: Optional[Decimal] = None
    PoRewardApr: Optional[Decimal] = None
    
    # Transaction counts
    PoTxCount5m: Optional[int] = None
    PoTxCount1h: Optional[int] = None
    PoTxCount6h: Optional[int] = None
    PoTxCount24h: Optional[int] = None
    PoTxBuys5m: Optional[int] = None
    PoTxBuys6h: Optional[int] = None
    PoTxBuys24h: Optional[int] = None
    PoTxSells5m: Optional[int] = None
    PoTxSells6h: Optional[int] = None
    PoTxSells24h: Optional[int] = None
    
    # Market data
    PoFdv: Optional[Decimal] = None
    PoMarketCap: Optional[Decimal] = None
    
    # Social and metadata
    PoImageUrl: Optional[str] = None
    PoWebsites: Optional[Dict[str, Any]] = None
    PoSocials: Optional[Dict[str, Any]] = None
    PoDexscreenerUrl: Optional[str] = None
    
    # Contract addresses
    PoFarmAddress: Optional[str] = None
    PoRouterAddress: Optional[str] = None
    PoFactoryAddress: Optional[str] = None
    
    # Quality and risk assessment
    PoRiskScore: Optional[Decimal] = None
    PoQualityScore: Optional[Decimal] = None
    PoLiquidityScore: Optional[Decimal] = None
    PoVolumeScore: Optional[Decimal] = None
    
    # Status and metadata
    PoIsActive: bool = True
    PoIsVerified: bool = False
    PoIsFeatured: bool = False
    PoCreatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    PoUpdatedAt: Optional[datetime] = field(default_factory=lambda: datetime.now(timezone.utc))
    PoLastSyncAt: Optional[datetime] = None

    def __post_init__(self):
        """Post-initialization processing."""
        # Normalize addresses
        if self.PoPairAddress:
            self.PoPairAddress = self.PoPairAddress.lower()
        if self.PoToken0Address:
            self.PoToken0Address = self.PoToken0Address.lower()
        if self.PoToken1Address:
            self.PoToken1Address = self.PoToken1Address.lower()

    def get_volume_to_tvl_ratio(self) -> Optional[Decimal]:
        """Calculate volume to TVL ratio (turnover)."""
        if self.PoVolume24h and self.PoTvl and self.PoTvl > 0:
            return self.PoVolume24h / self.PoTvl
        return None

    def calculate_estimated_apr(self) -> Optional[Decimal]:
        """Calculate estimated APR based on fees and volume."""
        if self.PoVolume24h and self.PoTvl and self.PoTvl > 0:
            # Assume 0.3% fee rate
            daily_fees = self.PoVolume24h * Decimal("0.003")
            daily_yield = daily_fees / self.PoTvl
            return daily_yield * 365 * 100  # Convert to percentage
        return None

    def is_recently_created(self, days: int = 7) -> bool:
        """Check if pool was created recently."""
        if not self.PoCreatedAt:
            return False
        
        cutoff = datetime.now(timezone.utc) - timedelta(days=days)
        return self.PoCreatedAt > cutoff

    def get_liquidity_health_score(self) -> int:
        """Calculate liquidity health score (0-10)."""
        score = 5  # Start neutral
        
        if self.PoTvl:
            if self.PoTvl > Decimal("1000000"):  # > $1M
                score += 2
            elif self.PoTvl > Decimal("100000"):  # > $100K
                score += 1
            elif self.PoTvl < Decimal("10000"):  # < $10K
                score -= 2
        
        if self.PoVolume24h and self.PoTvl:
            turnover = self.get_volume_to_tvl_ratio()
            if turnover and turnover > Decimal("1"):  # High turnover
                score += 1
            elif turnover and turnover < Decimal("0.1"):  # Low turnover
                score -= 1
        
        return max(0, min(10, score))


# Export pool-related classes
__all__ = [
    'Pool'
]