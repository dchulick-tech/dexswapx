# src/dexswapx/core/services/pool_service.py
from __future__ import annotations

import logging
from typing import Callable, Iterable, Optional

try:
    # typed import for the DTO; keep loose to avoid circulars
    from dexswapx.api.models import Pair as PairDTO  # type: ignore
except Exception:  # pragma: no cover
    PairDTO = object  # fall back for type hints

POOL_PLATFORMS = {
    "website",
    "whitepaper",
    "twitter",
    "reddit",
    "telegram",
    "discord",
    "medium",
    "instagram",
    "tiktok",
    "youtube",
    "linkedin",
    "twitch",
    "spotify",
    "naver",
    "wechat",
    "soundcloud",
    "dexscreener",
    "docs",
    "other",
}


class PoolService:
    """
    Persists pools from normalized Pair DTOs.
    - Creates pool if not found
    - Updates core metrics if exists
    - Upserts links/images from DTO "websites"/"socials"/"image_url"
    """

    def __init__(self, *, db, config, logger: Optional[logging.Logger] = None):
        self.db = db
        self.config = config
        self.logger = logger or logging.getLogger(__name__)
        self._dry_run = False
        # ✅ Use CRUD pattern instead of direct db calls
        if hasattr(db, "executor"):
            from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud

            self.crud = PoolRunnerCrud(db.executor)
        else:
            # Fallback for old manager
            self.crud = db

    def set_dry_run(self, dry: bool) -> None:
        self._dry_run = bool(dry)

    # ---- small DB wrappers -------------------------------------------------

    def _get_pool_key_by_address(self, address: str) -> Optional[int]:
        addr = (address or "").lower()
        # manager method name is pr_get_pool_by_clean_address_row
        row = None
        if hasattr(self.crud, "pr_get_pool_by_clean_address_row"):
            row = self.crud.pr_get_pool_by_clean_address_row(addr)

            try:
                po_key = None

                if row and isinstance(row, list):
                    row = row[0]  # get the first dict

                if isinstance(row, dict) and "PoKey" in row:
                    po_key = int(row["PoKey"])

                return po_key

            except Exception:
                return None
        return None

    def normalize_pool_platform(self, value: str) -> str:  # ✅ Add self parameter
        value = (value or "").strip().lower()
        if value in POOL_PLATFORMS:
            return str(value)
        else:
            return "other"

    def _create_pool(
        self,
        *,
        name: str,
        chain_id: int,
        dex_id: str,
        token0_key: Optional[int],
        token1_key: Optional[int],
        pool_address: str,
        tvl: Optional[float],
        volume_24h: Optional[float],
        price_change_24h: Optional[float],
        label: str,
    ) -> Optional[int]:
        if self._dry_run:
            self.logger.debug("[dry-run] pr_create_pool_basic(%s)", pool_address)
            return None

        # pr_create_pool_basic is present in manager
        return self.crud.pr_create_pool_basic(
            name=name,
            chain_id=chain_id,
            dex_id=dex_id,
            token0_key=token0_key,
            token1_key=token1_key,
            pool_address=pool_address,
            pool_address_clean=pool_address.lower(),
            tvl=tvl,
            volume_24h=volume_24h,
            price_change_24h=price_change_24h,
            is_active=True,
            label=label,
        )

    def _update_metrics(
        self,
        *,
        pool_key: int,
        tvl: Optional[float],
        volume_24h: Optional[float],
        price_change_24h: Optional[float],
    ) -> None:
        if self._dry_run:
            self.logger.debug("[dry-run] pr_update_pool_metrics(PoKey=%s)", pool_key)
            return
        # pr_update_pool_metrics is present in manager
        self.crud.pr_update_pool_metrics(
            pool_key=pool_key,
            tvl=tvl,
            volume_24h=volume_24h,
            price_change_24h=price_change_24h,
        )

    def _upsert_pool_links_images(self, pool_key: int, dto: PairDTO) -> tuple[int, int]:
        """
        Upsert PoolLinks and PoolImages; returns (links_added, images_added).
        """
        if not pool_key:
            return 0, 0

        # print(f"=== DEBUG POOL LINKS/IMAGES ===")
        # print(f"pool_key: {pool_key}")
        # print(f"dto.websites: {getattr(dto, 'websites', 'MISSING')}")
        # print(f"dto.socials: {getattr(dto, 'socials', 'MISSING')}")
        # print(f"dto.images: {getattr(dto, 'images', 'MISSING')}")
        # print(f"dto.image_url: {getattr(dto, 'image_url', 'MISSING')}")
        # print(f"dry_run: {self._dry_run}")
        # print(f"=== END DEBUG ===")

        links_added = 0
        images_added = 0

        # Wipe & insert links
        try:
            if not self._dry_run:
                # print(f"_____###########  Kind")
                if hasattr(self.crud, "pr_delete_pool_links"):
                    self.crud.pr_delete_pool_links(pool_key)
                # websites: list of {"label","url"} or strings

                # Always coerce lists outside any repo/dry-run checks
                websites = list(getattr(dto, "websites", []) or [])
                # print(f"[links] processing websites: count={len(websites)}")
                for idx, pair in enumerate(websites):
                    try:
                        kind, url = pair
                    except Exception as e:
                        print(f"[links:websites] malformed entry idx={idx}: {pair} err={e}")
                        continue
                    if not url or not str(url).strip():
                        print(f"[links:websites] skip empty url idx={idx} kind={kind!r}")
                        continue

                    # print(f"------------- kind {kind}")
                    kind_label = kind or "website"
                    # print(f"About to normalize: {kind_label!r}")
                    platform = self.normalize_pool_platform(str(kind_label))
                    # print(f"[links:websites] normalized platform: {platform!r}")

                    if hasattr(self.crud, "pr_insert_pool_link"):
                        # print(f"pr_insert_pool_link {kind_label} url {url}")
                        self.crud.pr_insert_pool_link(
                            pool_key=pool_key,
                            pl_type="website",
                            pl_platform=platform,
                            url=url,
                            label=platform,
                        )
                        links_added += 1

                socials = list(getattr(dto, "socials", []) or [])
                # print(f"[links] processing socials: count={len(socials)}")
                for idx, pair in enumerate(socials):
                    try:
                        kind, url = pair
                    except Exception as e:
                        print(f"[links:socials] malformed entry idx={idx}: {pair} err={e}")
                        continue
                    if not url or not str(url).strip():
                        print(f"[links:socials] skip empty url idx={idx} kind={kind!r}")
                        continue

                    kind_label = kind or "social"
                    # print(f"About to normalize: {kind_label!r}")
                    platform = self.normalize_pool_platform(str(kind_label))
                    # print(f"[links:socials] normalized platform: {platform!r}")

                    if hasattr(self.crud, "pr_insert_pool_link"):
                        # print(f"_____socials______Kind {kind} url {url}")
                        self.crud.pr_insert_pool_link(
                            pool_key=pool_key,
                            pl_type="social",
                            pl_platform=platform,
                            url=url,
                            label=platform,
                        )
                        links_added += 1

        except Exception as e:
            self.logger.debug("PoolLinks upsert skipped: %s", e)

        # Wipe & insert images
        try:
            if not self._dry_run:
                if hasattr(self.crud, "pr_delete_pool_images"):
                    self.crud.pr_delete_pool_images(pool_key)
                image_url = getattr(dto, "image_url", None)
                if image_url:
                    if hasattr(self.crud, "pr_insert_pool_image"):
                        self.crud.pr_insert_pool_image(
                            pool_key=pool_key, image_type="logo", image_url=image_url
                        )
                    images_added += 1

                w = getattr(dto, "images", None)
                for kind, url in w:
                    if not url or not str(url).strip():
                        continue  # skip empty or whitespace URLs

                    kind_label = kind or "other"  # fallback if kind is None/empty
                    sknd = kind_label.lower()  # normalized platform key

                    if hasattr(self.crud, "pr_insert_pool_image"):
                        # print(f"___images__ADDED_________Kind {kind_label} url {url}")
                        self.crud.pr_insert_pool_image(
                            pool_key=pool_key, image_type=sknd, image_url=image_url
                        )

                        images_added += 1

        except Exception as e:
            self.logger.debug("PoolImages upsert skipped: %s", e)

        return links_added, images_added

    # ---- public API --------------------------------------------------------

    def upsert_pairs_from_dto(
        self,
        *,
        token_key: int,
        token_address: str,
        pairs: Iterable[PairDTO],
        ensure_token_key_fn: Optional[
            Callable[
                [str, int, Optional[str], Optional[str], Optional[int], Optional[float]],
                Optional[int],
            ]
        ] = None,
        chain_id_int: Optional[int] = None,
    ) -> dict:
        """
        Create/update Pools for the given token's pairs and return stats:
        {"created": int, "updated": int, "links": int, "images": int}
        """
        created_n = 0
        updated_n = 0
        links_n = 0
        images_n = 0

        token_addr_l = (token_address or "").lower()
        chain_id = int(chain_id_int or int(self.config.get_int("gb_chain_number", 0)))

        for dto in pairs or []:
            try:
                # print(f"--------  dto {dto}")
                pair_addr = getattr(dto, "id", None) or getattr(dto, "pair_address", None)
                if not pair_addr:
                    continue
                pair_addr_l = str(pair_addr).lower()
                # print(f"--------  pair_addr_l {pair_addr_l}")

                # Basic naming/dex
                base_sym = getattr(dto, "base", None)
                quote_sym = getattr(dto, "quote", None)
                name = (
                    f"{base_sym}/{quote_sym}"
                    if base_sym and quote_sym
                    else (base_sym or quote_sym or "Pool")
                )
                dex_id = getattr(dto, "dex", None) or getattr(dto, "dex_id", None) or "unknown"

                # Existing pool?
                po_key = self._get_pool_key_by_address(pair_addr_l)
                # print(f"--------  po_key {po_key}")

                # Ensure token0/token1 keys
                base_addr = getattr(dto, "base_address", None) or ""
                quote_addr = getattr(dto, "quote_address", None) or ""
                tk0 = None
                tk1 = None
                # print(f"---------------- ensure_token_key_fn {ensure_token_key_fn}")
                if base_addr and base_addr.lower() == token_addr_l:
                    tk0 = int(token_key)
                elif ensure_token_key_fn and base_addr:
                    tk0 = ensure_token_key_fn(
                        base_addr, chain_id, getattr(dto, "base_name", None), base_sym, None, None
                    )
                if quote_addr and quote_addr.lower() == token_addr_l:
                    tk1 = int(token_key)
                elif ensure_token_key_fn and quote_addr:
                    tk1 = ensure_token_key_fn(
                        quote_addr,
                        chain_id,
                        getattr(dto, "quote_name", None),
                        quote_sym,
                        None,
                        None,
                    )

                # print(f" ------###################--------- tk0 {tk0} tk1 {tk1}")
                # Metrics from DTO
                tvl = getattr(dto, "liquidity_usd", None)
                vol24 = getattr(dto, "volume_24h", None)
                chg24 = getattr(dto, "price_change_24h", None)
                label = str(getattr(dto, "labels", ""))

                # print(f"-------$$$$$$$$$$$$--------- label {label}")

                if po_key:
                    # update metrics
                    # print(f"---------------- _update_metrics")
                    self._update_metrics(
                        pool_key=int(po_key), tvl=tvl, volume_24h=vol24, price_change_24h=chg24
                    )
                    # links/images
                    ln, im = self._upsert_pool_links_images(pool_key=int(po_key), dto=dto)
                    # print(f"---------------- _upsert_pool_links_images  link {ln} images {im}")
                    links_n += ln
                    images_n += im
                    updated_n += 1
                else:
                    # create
                    # print(f"---------------- _create_pool")
                    new_key = self._create_pool(
                        name=name,
                        chain_id=chain_id,
                        dex_id=dex_id,
                        token0_key=tk0,
                        token1_key=tk1,
                        pool_address=pair_addr,
                        tvl=tvl,
                        volume_24h=vol24,
                        price_change_24h=chg24,
                        label=label,
                    )
                    self.logger.info(f"✅ New Pool Created pokey {new_key} {name}")
                    # links/images
                    # print(f"---------------- _upsert_pool_links_images")
                    ln, im = self._upsert_pool_links_images(pool_key=new_key, dto=dto)
                    links_n += ln
                    images_n += im
                    self.logger.info(f"   🎯 New Links {ln}  Images {im}")
                    # If dry-run, new_key may be None; still count the intent
                    created_n += 1

            except Exception as e:
                self.logger.warning("Pool upsert failed for: %s", e)

        return {"created": created_n, "updated": updated_n, "links": links_n, "images": images_n}
