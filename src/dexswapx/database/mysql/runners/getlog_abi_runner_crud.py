# =============================================================================
# src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py
# =============================================================================
"""
GetLog ABI Runner CRUD Operations - Enhanced with Worker Lane Isolation
======================================================================
Focused exclusively on database operations for GetLog ABI Runner.
Enhanced with worker lane isolation, bulk operations, and buffer protection.

Key Features:
- Worker lane isolation (no address sharing)
- Safeguarded worker cleanup (preserves historical data)
- Configurable address batch sizes
- Enhanced worker assignment tracking

Author: acg
Version: 3.0.0 - Complete Implementation
"""

import hashlib
import os      # MISSING - needed for os.getpid()
import json  
import logging
import time
from typing import Dict, Any, List, Optional, Tuple

from ..executor import MySQLQueryExecutor
from dexswapx.database.exceptions import QueryExecutionError
from contextlib import contextmanager
from dexswapx.core.config_interface import ConfigurationInterface


class GetLogAbiRunnerCrud:
    """CRUD operations for GetLog ABI Runner with worker lane isolation."""
    
    # DB-allowed tokens (exactly as your ENUM allows)
    DB_ALLOWED_STATUSES = {"active", "idle", "stopped", "failed", "cleaned"}
    
    # App → DB alias map for convenience
    STATUS_ALIAS_MAP = {
        "processing": "active",   # app says "processing", DB stores "active"
        "completed": "cleaned",   # app says "completed", DB stores "cleaned" (or "stopped" if you prefer)
    }
    
    def __init__(self, query_executor: MySQLQueryExecutor):
        """UPDATED: Initialize with standardized error handling."""
        self.executor = query_executor
        self.runner_name = query_executor.runner_name
        self.logger = logging.getLogger(f"{__name__}.{self.runner_name}")
        self.db = query_executor
        
        # Initialize standardized error tracking
        self._operation_errors = {}
        self._last_error_time = {}

    def _normalize_status(self, status: str) -> str | None:
        """Map application statuses to DB-allowed tokens; return None if invalid."""
        if not status:
            return None
        norm = str(status).strip().lower()
        mapped = self.STATUS_ALIAS_MAP.get(norm, norm)
        return mapped if mapped in self.DB_ALLOWED_STATUSES else None
    
    @contextmanager
    def _conn_ctx(self):
        """
        Enhanced connection context that handles multiple executor patterns.
        Preferred order:
          1) db.get_connection()
          2) db.connection()
          3) db.connection_manager.get_connection()
          4) db.pool.get_connection()      (legacy)
        """
        # 1) Executor exposes get_connection()
        if hasattr(self.db, "get_connection") and callable(self.db.get_connection):
            with self.db.get_connection() as conn:
                yield conn
            return
    
        # 2) Executor exposes connection()
        if hasattr(self.db, "connection") and callable(self.db.connection):
            with self.db.connection() as conn:
                yield conn
            return
    
        # 3) Executor has a connection_manager with get_connection()
        if hasattr(self.db, "connection_manager"):
            cm = self.db.connection_manager
            if hasattr(cm, "get_connection") and callable(cm.get_connection):
                with cm.get_connection() as conn:
                    yield conn
                return
    
        # 4) Legacy: db.pool.get_connection()
        if hasattr(self.db, "pool"):
            pool = self.db.pool
            if hasattr(pool, "get_connection") and callable(pool.get_connection):
                with pool.get_connection() as conn:
                    yield conn
                return
    
        attrs = [a for a in dir(self.db) if not a.startswith("_")]
        raise AttributeError(
            f"No supported connection provider for CRUD db object {type(self.db)}. "
            f"Available attrs sample: {attrs[:10]}"
        )


    # =========================================================================
    # SESSION CRUD OPERATIONS
    # =========================================================================

    def update_session_status(self, session_id: str, status: str) -> int:
        """Update session status."""
        if not session_id or not status:
            raise ValueError("session_id and status must be non-empty")
            
        sql = """
            UPDATE GetLogSessions 
            SET GlsStatus = %s, GlsEndedAt = NOW(), GlsLastCheckpointAt = NOW()
            WHERE GlsSessionId = %s
        """
        return self.executor.execute_non_query(sql, (status, session_id))
    
    def update_session_checkpoint(self, session_id: str) -> int:
        """Update session checkpoint timestamp."""
        if not session_id:
            raise ValueError("session_id must be non-empty")
            
        sql = "UPDATE GetLogSessions SET GlsLastCheckpointAt = NOW() WHERE GlsSessionId = %s"
        return self.executor.execute_non_query(sql, (session_id,))
    
    def select_active_sessions(self) -> List[Dict[str, Any]]:
        sql = """
            SELECT GlsSessionId, GlsStatus, GlsCreatedAt, GlsHost, 
                   COALESCE(GlsWorkersCount, 0) as GlsWorkersCount
              FROM GetLogSessions 
             WHERE GlsStatus = 'running'
             ORDER BY GlsCreatedAt DESC
        """
        result = self.executor.execute_query(sql)
        return result.rows if result and result.rows else []

    # =========================================================================
    # WORKER LANE ISOLATION - ADDRESS ASSIGNMENT TRACKING
    # =========================================================================
    def complete_worker_slot_assignment(self, worker_id: str, slot_id: int, wps_key: int) -> int:
        """
        Clear worker/slot assignment for a given WPS row.
        Uses proper WalletProcessingState column names.
        """
        sql = """
            UPDATE WalletProcessingState
               SET WpsAssignedWorkerId = NULL,
                   WpsAssignedSlot = NULL,
                   WpsAssignedAt = NULL
             WHERE WpsKey = %s
               AND WpsAssignedWorkerId = %s
               AND WpsAssignedSlot = %s
        """
        return self.executor.execute_non_query(sql, (int(wps_key), worker_id, int(slot_id)))
            
    def get_worker_lane_assignments(self) -> List[Dict[str, Any]]:
        """Get all active worker lane assignments for monitoring."""
        sql = """
            SELECT 
                waa.WaaWorkerId,
                waa.WaaConcurrencySlot,
                COUNT(*) as assigned_addresses,
                COUNT(CASE WHEN waa.WaaStatus = 'processing' THEN 1 END) as processing_addresses,
                COUNT(CASE WHEN waa.WaaStatus = 'completed' THEN 1 END) as completed_addresses,
                MIN(waa.WaaAssignedAt) as first_assigned,
                MAX(waa.WaaAssignedAt) as last_assigned
            FROM WorkerAddressAssignments waa
            WHERE waa.WaaStatus IN ('assigned', 'processing', 'completed')
            GROUP BY waa.WaaWorkerId, waa.WaaConcurrencySlot
            ORDER BY waa.WaaWorkerId, waa.WaaConcurrencySlot
        """
        result = self.executor.execute_query(sql)
        return result.rows if result and result.rows else []

    # =========================================================================
    # WPS CRUD OPERATIONS - ENHANCED WITH CONFIGURABLE BATCH SIZES
    # =========================================================================
  
    def update_wps_claimed(self, wps_keys: List[int], session_id: str) -> int:
        """Mark WPS rows as claimed by session with processing started timestamp."""
        if not wps_keys:
            return 0
            
        placeholders = ",".join(["%s"] * len(wps_keys))
        sql = f"""
            UPDATE WalletProcessingState
            SET WpsStatus = 'processing', 
                WpsSessionId = %s, 
                WpsProcessingStarted = NOW(),
                WpsLastCheckpoint = NOW()
            WHERE WpsKey IN ({placeholders}) AND WpsStatus = 'pending'
        """
        params = [session_id] + wps_keys
        return self.executor.execute_non_query(sql, params)
    
    def reset_all_wps_end_blocks(self, chain_tip: int) -> int:
        """Reset all WpsEndBlock values to NULL for fresh chain tip update."""
        sql = """
            UPDATE WalletProcessingState 
            SET WpsEndBlock = %s, 
            WpsLastUpdated = NOW(), 
            WpsSessionId = Null,
            WpsProvider = Null,
            WpsAssignedWorkerId = Null,
            WpsProcessingStarted = Now(),
            WpsRetryCount = 0,
            WpsLastError = Null,
            WpsErrorMessage = Null,
            WpsAssignedSlot = Null,
            WpsAssignedAt = Null,
            WpsStatus = 'pending'
        """
        rows = self.executor.execute_non_query(sql, (chain_tip,))
        return rows

    # =========================================================================
    # BULK OPERATIONS - ENHANCED PERFORMANCE
    # =========================================================================
    
    def select_all_wps_addresses(self) -> List[str]:
        """Get all WPS addresses for bulk ABI processing."""
        sql = """
            SELECT DISTINCT WpsAddress 
            FROM WalletProcessingState 
            WHERE WpsAddress IS NOT NULL
        """
        result = self.executor.execute_query(sql)
        return [row['WpsAddress'] for row in result.rows] if result and result.rows else []

    # =========================================================================
    # LOGS CRUD OPERATIONS - ENHANCED WITH STREAMING OPTIMIZATION
    # =========================================================================
 
    def execute_stored_procedure(self, proc_name: str, params: List = None) -> Any:
        """Execute stored procedure with enhanced error handling."""
        if params is None:
            params = []
        
        try:
            sql = f"CALL {proc_name}({', '.join(['%s'] * len(params))})"
            result = self.executor.execute_query(sql, tuple(params))
            
            self.logger.info(f"✅ Stored procedure {proc_name} executed successfully")
            return result.rows if result and hasattr(result, 'rows') else []
            
        except Exception as e:
            self.logger.error(f"Stored procedure {proc_name} failed: {e}")
            raise QueryExecutionError(f"Stored procedure execution failed: {e}")

    # =========================================================================
    # CHAIN TIP AND CONFIGURATION OPERATIONS
    # =========================================================================
    
    def ensure_chain_tip_updated(self, chain_tip: int) -> bool:
        """
        Ensure chain tip is properly updated with validation.
        
        Returns True if successful, False if chain tip is invalid.
        """
        if not isinstance(chain_tip, int) or chain_tip <= 0:
            self.logger.error(f"❌ Invalid chain tip: {chain_tip}")
            return False
        
        try:
            update_count = self.reset_all_wps_end_blocks(chain_tip)
            self.logger.info(f"✅ Chain tip update successful: updated {update_count} WPS rows to end_block={chain_tip}")
            return True
            
        except Exception as e:
            self.logger.error(f"❌ Chain tip update failed: {e}")
            return False

    # =============================================================================
    # COMPLETE CRUD UPDATES FOR WORKER LANE ISOLATION
    # =============================================================================
    """
    These are the COMPLETE CRUD method updates needed to properly implement
    the worker lane isolation architecture with the new DDL fields.
    
    CRITICAL CHANGES:
    1. Fix assign_exclusive_addresses_to_slot() - Add missing WaaCompletedAt column
    2. Add WpsSessionId and WpsProvider updates in WalletProcessingState operations
    3. Add new methods for provider assignment
    4. Add proper worker lifecycle management with new GetLogWorkers columns
    5. Fix all SELECT statements to include new fields
    """
    
    # =============================================================================
    # 1. FIXED: assign_exclusive_addresses_to_slot() Method
    # =============================================================================
    def assign_exclusive_addresses_to_slot(
        self, 
        worker_id: str, 
        slot_id: int, 
        provider: str, 
        batch_size: int,
    ) -> List[Dict[str, Any]]:
        """
        DEBUG VERSION: Log every step to find where it's failing.
        """
        print(f"🔍 DEBUG: Starting assignment for {worker_id}-{slot_id}, provider={provider}, batch_size={batch_size}")
        
        cols = (
            "WpsKey, WpsAddress, "
            "COALESCE(WpsLastProcessedBlock, 0) AS WpsLastProcessedBlock, "
            "COALESCE(WpsStartBlock, 1) AS WpsStartBlock, "
            "COALESCE(WpsEndBlock, 0) AS WpsEndBlock, "
            "WpsAssignedSlot, "
            "WpsSlotHeartbeat, "
            "WpsSlotLeaseExpiry"
        )
    
        # 1) FIXED: Multi-slot preselect query
        pre_sql = f"""
            SELECT {cols}
            FROM WalletProcessingState
            WHERE WpsProvider = %s
              AND (
                  (WpsAssignedWorkerId IS NULL)
                  OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                  OR (WpsSlotLeaseExpiry < NOW())
              )
              AND WpsStatus = 'pending'
              AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
            ORDER BY WpsPriority DESC, WpsKey
            LIMIT %s
        """
        
        # print(f"🔍 DEBUG: Executing preselect SQL: {pre_sql}")
        # print(f"🔍 DEBUG: Parameters: provider={provider}, batch_size={batch_size}")
        
        try:
            pre = self.executor.execute_query(pre_sql, (provider, worker_id, worker_id, slot_id, int(batch_size)))
            rows = pre.rows or []
            # print(f"🔍 DEBUG: Preselect returned {len(rows)} rows")
            
            if not rows:
                print(f"🔍 DEBUG: No rows found - returning empty list")
                return []
            
            # Debug first few rows
            # for i, row in enumerate(rows[:3]):
            #    print(f"🔍 DEBUG: Row {i}: {dict(row)}")
            
            wps_keys = [int(r["WpsKey"]) if isinstance(r, dict) else int(r[0]) for r in rows]
            # print(f"🔍 DEBUG: Extracted WPS keys: {wps_keys[:5]}...")  # Show first 5
            
            if not wps_keys:
                print(f"❌ DEBUG: No WPS keys extracted")
                return []
            
            placeholders = ",".join(["%s"] * len(wps_keys))
            
            # 2) Debug update query - MAKE SURE slot_id is converted to int
            upd_sql = f"""
                UPDATE WalletProcessingState
                SET WpsAssignedWorkerId = %s,
                    WpsAssignedSlot = %s,
                    WpsAssignedAt = NOW(),
                    WpsSlotHeartbeat = NOW(),
                    WpsSlotLeaseExpiry = DATE_ADD(NOW(), INTERVAL 30 MINUTE)
                WHERE WpsKey IN ({placeholders})
                  AND (
                      (WpsAssignedWorkerId IS NULL)
                      OR (WpsAssignedWorkerId != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsAssignedWorkerId = %s AND WpsAssignedSlot != %s AND WpsSlotLeaseExpiry < NOW())
                      OR (WpsSlotLeaseExpiry < NOW())
                  )
            """
            
            # CRITICAL: Ensure slot_id is properly converted to int
            slot_id_int = int(slot_id)
            update_params = (worker_id, slot_id_int, *wps_keys, worker_id, worker_id, slot_id_int)
            
            # print(f"🔍 DEBUG: Executing update SQL with {len(wps_keys)} keys")
            # print(f"🔍 DEBUG: Update SQL: {upd_sql}")
            # print(f"🔍 DEBUG: Update parameters: worker_id={worker_id}, slot_id={slot_id_int} (type: {type(slot_id_int)}), keys={wps_keys}")
            
            try:
                update_result = self.executor.execute_non_query(upd_sql, update_params)
                # print(f"🔍 DEBUG: Update affected {update_result} rows")
                
                if update_result == 0:
                    # print(f"❌ DEBUG: Update affected 0 rows - checking current state of these keys")
                    # Debug: Check current state of these keys
                    check_sql = f"""
                        SELECT WpsKey, WpsAssignedWorkerId, WpsAssignedSlot, WpsProvider, WpsStatus
                        FROM WalletProcessingState 
                        WHERE WpsKey IN ({placeholders})
                    """
                    check_result = self.executor.execute_query(check_sql, wps_keys)
                    # print(f"🔍 DEBUG: Current state of keys:")
                    for check_row in (check_result.rows or [])[:3]:
                        print(f"🔍 DEBUG:   Key {check_row['WpsKey']}: WorkerId={check_row['WpsAssignedWorkerId']}, Slot={check_row['WpsAssignedSlot']}, Provider={check_row['WpsProvider']}, Status={check_row['WpsStatus']}")
                    return []
                    
            except Exception as update_error:
                print(f"❌ DEBUG: Update failed: {update_error}")
                return []
            
            # 3) Debug reread query - use same parameter types
            reread_sql = f"""
                SELECT {cols}
                FROM WalletProcessingState
                WHERE WpsKey IN ({placeholders})
                  AND WpsAssignedWorkerId = %s
                  AND WpsAssignedSlot = %s
            """
            
            # CRITICAL: Use same parameter types as update
            reread_params = (*wps_keys, worker_id, slot_id_int)
            
            # print(f"🔍 DEBUG: Executing reread SQL")
            # print(f"🔍 DEBUG: Reread SQL: {reread_sql}")
            # print(f"🔍 DEBUG: Reread parameters: keys={wps_keys}, worker_id={worker_id}, slot_id={slot_id_int} (type: {type(slot_id_int)})")
            
            try:
                reread = self.executor.execute_query(reread_sql, reread_params)
                final_rows = reread.rows or []
                # print(f"🔍 DEBUG: Reread returned {len(final_rows)} rows")
                
                if len(final_rows) == 0:
                    # print(f"❌ DEBUG: Reread returned 0 rows - checking what happened")
                    # Debug: Check what happened to our assignments
                    verify_sql = f"""
                        SELECT WpsKey, WpsAssignedWorkerId, WpsAssignedSlot, 
                               WpsProvider, WpsSlotLeaseExpiry > NOW() as LeaseValid, WpsStatus
                        FROM WalletProcessingState 
                        WHERE WpsKey IN ({placeholders})
                    """
                    verify_result = self.executor.execute_query(verify_sql, wps_keys)
                    # print(f"🔍 DEBUG: Verification of assignments:")
                    # for verify_row in (verify_result.rows or [])[:5]:
                    #    print(f"🔍 DEBUG:   Key {verify_row['WpsKey']}: WorkerId={verify_row['WpsAssignedWorkerId']}, Slot={verify_row['WpsAssignedSlot']}, Provider={verify_row['WpsProvider']}, LeaseValid={verify_row['LeaseValid']}, Status={verify_row['WpsStatus']}")
                    return []
                
                # *** THIS IS WHERE THE BUG IS: RESULT CONVERSION ***
                # Convert to results - FIXED VERSION
                results = []
                
                # Add debug logging for the conversion process
                # print(f"🔍 DEBUG: Converting {len(final_rows)} rows to result format")
                
                for i, r in enumerate(final_rows):
                    try:
                        # print(f"🔍 DEBUG: Processing row {i}: {dict(r) if hasattr(r, 'keys') else r}")
                        
                        # FIXED: Robust field extraction that handles both dict and tuple formats
                        if hasattr(r, 'keys') and hasattr(r, '__getitem__'):
                            # Dict-like access (preferred)
                            WpsKey = r["WpsKey"] 
                            Addr = r["WpsAddress"]
                            Last = r["WpsLastProcessedBlock"]
                            Start = r["WpsStartBlock"] 
                            End = r["WpsEndBlock"]
                            Slot = r["WpsAssignedSlot"]
                            Heartbeat = r["WpsSlotHeartbeat"]
                            LeaseExpiry = r["WpsSlotLeaseExpiry"]
                        else:
                            # Tuple/list access (fallback)
                            WpsKey = r[0]
                            Addr = r[1] 
                            Last = r[2]
                            Start = r[3]
                            End = r[4]
                            Slot = r[5]
                            Heartbeat = r[6]
                            LeaseExpiry = r[7]
                        
                        # Build result record with proper type conversion
                        result_record = {
                            "WpsKey": int(WpsKey),
                            "WpsAddress": str(Addr),
                            "WpsLastProcessedBlock": int(Last or 0),
                            "WpsStartBlock": int(Start or 1),
                            "WpsEndBlock": int(End or 0),
                            "WpsAssignedSlot": Slot,  # Keep as-is, could be int or None
                            "WpsSlotHeartbeat": Heartbeat,
                            "WpsSlotLeaseExpiry": LeaseExpiry,
                        }
                        
                        results.append(result_record)
                        # print(f"🔍 DEBUG: Converted row {i} -> WpsKey={result_record['WpsKey']}, Address={result_record['WpsAddress'][:10]}...")
                        
                    except Exception as row_error:
                        print(f"❌ DEBUG: Failed to convert row {i}: {row_error}")
                        print(f"❌ DEBUG: Row data: {r}")
                        continue  # Skip this row but continue with others
                
                # print(f"🔍 DEBUG: Successfully converted {len(results)} out of {len(final_rows)} rows")
                # print(f"🔍 DEBUG: Returning {len(results)} assignments")
                return results
                
            except Exception as reread_error:
                print(f"❌ DEBUG: Reread query failed: {reread_error}")
                import traceback
                traceback.print_exc()
                return []
            
        except Exception as e:
            print(f"❌ DEBUG: Preselect query failed: {e}")
            import traceback
            traceback.print_exc()
            return []

    def release_worker_assignment(self, worker_id: str, slot_id: int, wps_key: int) -> bool:
        """Release worker assignment so address can be reassigned for continued processing."""
        sql = """
            UPDATE WalletProcessingState 
            SET WpsAssignedWorkerId = NULL,
                WpsAssignedSlot = NULL,
                WpsSlotLeaseExpiry = NULL,
                WpsAssignedAt = NULL,
                WpsStatus = 'pending'
            WHERE WpsKey = %s 
              AND WpsAssignedWorkerId = %s
              AND WpsAssignedSlot = %s
              AND WpsLastProcessedBlock < WpsEndBlock
              AND WpsStatus != 'completed'
        """
        result = self.executor.execute_non_query(sql, (wps_key, worker_id, slot_id))
        return result > 0
    
    # ALSO ADD THIS DEBUG METHOD to help troubleshoot
    def debug_wps_assignments_detail(self) -> None:
        """Detailed debugging of current WPS assignment state."""
        sql = """
            SELECT WpsKey, WpsAddress, WpsProvider, WpsStatus, 
                   WpsAssignedWorkerId, WpsAssignedSlot, WpsAssignedAt,
                   WpsSlotHeartbeat, WpsSlotLeaseExpiry,
                   WpsSlotLeaseExpiry > NOW() as LeaseValid
            FROM WalletProcessingState 
            WHERE WpsAssignedWorkerId IS NOT NULL
            ORDER BY WpsAssignedWorkerId, WpsAssignedSlot, WpsKey
            LIMIT 20
        """
        
        result = self.executor.execute_query(sql)
        rows = result.rows or []
        
        print(f"🔍 DEBUG: Current WPS assignments ({len(rows)} total):")
        
        for row in rows:
            print(f"🔍   Key:{row['WpsKey']} -> Worker:{row['WpsAssignedWorkerId']}-{row['WpsAssignedSlot']}")
            print(f"🔍     Address:{row['WpsAddress'][:15]}... Provider:{row['WpsProvider']} Status:{row['WpsStatus']}")
            print(f"🔍     AssignedAt:{row['WpsAssignedAt']} LeaseValid:{row['LeaseValid']}")
            print("---")

    def update_processing_progress(self, wps_key, last_processed_block, logs_processed=0) -> bool:
        """
        COMPATIBILITY: Update processing progress (alias for update_wps_progress).
        Accepts int-like values and defers coercion to update_wps_progress.
        """
        return self.update_wps_progress(
            wps_key=wps_key,
            last_processed_block=last_processed_block,
            blocks_processed=0,
            logs_count=logs_processed
        )

    
    def debug_wps_state(self, provider: str = None) -> None:
        """Debug method to see the current state of WPS assignments."""
        sql = """
            SELECT WpsKey, WpsAddress, WpsProvider, WpsStatus, WpsAssignedWorkerId, WpsAssignedSlot,
                   WpsSlotLeaseExpiry, WpsSlotLeaseExpiry > NOW() as LeaseValid,
                   WpsLastProcessedBlock, WpsEndBlock
            FROM WalletProcessingState
        """
        
        params = []
        if provider:
            sql += " WHERE WpsProvider = %s"
            params.append(provider)
        
        sql += " ORDER BY WpsKey LIMIT 20"
        
        result = self.executor.execute_query(sql, params)
        
        print(f"🔍 DEBUG: WPS State Summary:")
        print(f"🔍 DEBUG: Found {len(result.rows or [])} total WPS rows")
        
        for row in (result.rows or [])[:10]:
            print(f"🔍 DEBUG: Key:{row['WpsKey']}, Addr:{row['WpsAddress'][:10]}..., Provider:{row['WpsProvider']}, Status:{row['WpsStatus']}")
            print(f"🔍 DEBUG:   WorkerId:{row['WpsAssignedWorkerId']}, Slot:{row['WpsAssignedSlot']}, LeaseValid:{row['LeaseValid']}")
            print(f"🔍 DEBUG:   LastBlock:{row['WpsLastProcessedBlock']}, EndBlock:{row['WpsEndBlock']}")
            print("---")
            
    # =============================================================================
    # 2. NEW: Provider Assignment Logic
    # =============================================================================
    
    def update_wps_provider_assignment(self, nn_weight: int = 50) -> int:
        """Assign providers based on weights with proper cleanup first."""
        if nn_weight < 0 or nn_weight > 100:
            raise ValueError("nn_weight must be between 0 and 100")
        
        try:
            # First, ensure all addresses are in pending state
            reset_sql = """
                UPDATE WalletProcessingState 
                SET WpsStatus = 'pending',
                    WpsProvider = NULL,
                    WpsAssignedWorkerId = NULL,
                    WpsAssignedSlot = NULL,
                    WpsSessionId = NULL,
                    WpsLastUpdated = NOW()
                WHERE WpsStatus IN ('processing', 'failed') 
                   OR WpsProvider IS NULL
            """
            self.executor.execute_non_query(reset_sql)
            
            # Then assign providers based on weights
            if nn_weight == 100:
                sql = """
                    UPDATE WalletProcessingState 
                    SET WpsProvider = 'NN', WpsLastUpdated = NOW()
                    WHERE WpsStatus = 'pending' AND WpsProvider IS NULL
                """
                rows_updated = self.executor.execute_non_query(sql)
            elif nn_weight == 0:
                sql = """
                    UPDATE WalletProcessingState 
                    SET WpsProvider = 'AY', WpsLastUpdated = NOW()
                    WHERE WpsStatus = 'pending' AND WpsProvider IS NULL
                """
                rows_updated = self.executor.execute_non_query(sql)
            else:
                sql = """
                    UPDATE WalletProcessingState 
                    SET WpsProvider = CASE 
                        WHEN (CRC32(WpsAddress) MOD 100) < %s THEN 'NN'
                        ELSE 'AY'
                    END,
                    WpsLastUpdated = NOW()
                    WHERE WpsStatus = 'pending' AND WpsProvider IS NULL
                """
                rows_updated = self.executor.execute_non_query(sql, (nn_weight,))             
            
            self.logger.info(f"Assigned providers to {rows_updated} addresses (NN weight: {nn_weight}%)")
            return rows_updated
            
        except Exception as e:
            self.logger.error(f"Provider assignment failed: {e}")
            raise
    
    def get_provider_distribution(self) -> Dict[str, int]:
        """Get current provider distribution for monitoring."""
        sql = """
            SELECT WpsProvider, COUNT(*) as count
            FROM WalletProcessingState 
            WHERE WpsStatus = 'pending'
            GROUP BY WpsProvider
        """
        result = self.executor.execute_query(sql)
        
        distribution = {'NN': 0, 'AY': 0, 'Unassigned': 0}
        for row in (result.rows or []):
            provider = row['WpsProvider'] or 'Unassigned'
            distribution[provider] = row['count']
        
        return distribution
    
    # =============================================================================
    # 3. ENHANCED: Worker Management with New Columns
    # =============================================================================
    
    def create_worker(self, worker_id: str, session_id: str, concurrency_slots: int = 2, 
                      addresses_per_slot: int = 5) -> int:
        sql = """
            INSERT INTO GetLogWorkers 
                (GlwWorkerId, GlwSessionId, GlwStatus, GlwPid,
                 GlwLastHeartbeatAt, GlwLeaseUntil,
                 GlwConcurrencySlots, GlwAddressesPerSlot, GlwActiveSlots)
            VALUES (%s, %s, 'active', %s, NOW(), DATE_ADD(NOW(), INTERVAL 5 MINUTE),
                    %s, %s, %s)
        """
        active_slots_json = json.dumps([])
        result = self.executor.execute_non_query(
            sql, (worker_id, session_id, os.getpid(),
                  concurrency_slots, addresses_per_slot, active_slots_json)
        )
        self.logger.info(f"✅ Created worker {worker_id} with {concurrency_slots} slots, {addresses_per_slot} addresses per slot")
        return result

    
    def update_worker_active_slots(self, worker_id: str, active_slots: List[int]) -> int:
        """
        NEW METHOD: Update worker's active slot tracking.
        """
        active_slots_json = json.dumps(active_slots)
        sql = """
            UPDATE GetLogWorkers 
            SET GlwActiveSlots = %s,
                GlwLastHeartbeatAt = NOW()
            WHERE GlwWorkerId = %s
        """
        return self.executor.execute_non_query(sql, (active_slots_json, worker_id))
    
    def get_worker_concurrency_info(self, worker_id: str) -> Optional[Dict[str, Any]]:
        """
        NEW METHOD: Get worker concurrency configuration.
        """
        sql = """
            SELECT GlwWorkerId, GlwConcurrencySlots, GlwAddressesPerSlot, GlwActiveSlots
            FROM GetLogWorkers 
            WHERE GlwWorkerId = %s
        """
        result = self.executor.execute_query(sql, (worker_id,))
        
        if result.rows:
            row = result.rows[0]
            # Parse JSON active slots
            try:
                active_slots = json.loads(row['GlwActiveSlots'] or '[]')
            except (json.JSONDecodeError, TypeError):
                active_slots = []
            
            return {
                'worker_id': row['GlwWorkerId'],
                'concurrency_slots': row['GlwConcurrencySlots'],
                'addresses_per_slot': row['GlwAddressesPerSlot'],
                'active_slots': active_slots
            }
        
        return None
    
    def bulk_assign_batches(
        self,
        session_id: str,
        provider: str,
        worker_ids: list[str],
        slots_per_worker: int,
        addr_per_slot: int,
        lease_seconds: int,
    ) -> dict:
        if addr_per_slot <= 0:
            return {"assigned": 0}
 
    
        lease_expr = "DATE_ADD(UTC_TIMESTAMP(), INTERVAL %s SECOND)"
        total_slots = len(worker_ids) * slots_per_worker
        claim_n = addr_per_slot * total_slots
        assigned = 0
    
        with self.db.transaction() as conn:
            with conn.cursor() as cur:
                # 1) Claim exactly enough keys for all slots, locked & ordered
                cur.execute(
                    f"""
                    SELECT WpsKey
                    FROM WalletProcessingState
                    WHERE WpsProvider = %s
                      AND WpsLastProcessedBlock < WpsEndBlock
                      AND (
                            WpsStatus = 'pending'
                         OR (WpsStatus = 'processing' AND (WpsSlotLeaseExpiry IS NULL OR WpsSlotLeaseExpiry <= UTC_TIMESTAMP()))
                      )
                    ORDER BY WpsPriority DESC, WpsKey ASC
                    LIMIT {int(claim_n)}
                    FOR UPDATE SKIP LOCKED
                    """,
                    (provider,),
                )
                all_keys = [r["WpsKey"] for r in cur.fetchall()]
                if not all_keys:
                    return {"assigned": 0}
    
                # 2) Build the slots list in a fair order (round-robin by worker & slot)
                slots = [(wid, sid) for sid in range(slots_per_worker) for wid in worker_ids]
    
                # 3) Partition keys and assign per slot
                idx = 0
                for (wid, sid) in slots:
                    batch = all_keys[idx : idx + addr_per_slot]
                    print(f" wid {wid}  sid {sid} session_id {session_id} keys {all_keys[idx : idx + addr_per_slot]}")
                    
                    if not batch:
                        break
                    idx += addr_per_slot
    
                    cur.execute(
                        f"""
                        UPDATE WalletProcessingState
                        SET
                            WpsAssignedWorkerId = %s,
                            WpsAssignedSlot     = %s,
                            WpsStatus           = 'processing',
                            WpsSessionId        = %s,
                            WpsSlotHeartbeat    = UTC_TIMESTAMP(),
                            WpsSlotLeaseExpiry  = {lease_expr}
                        WHERE WpsKey IN ({",".join(["%s"] * len(batch))})
                        """,
                        (wid, sid, session_id, lease_seconds, *batch),
                    )
                    assigned += cur.rowcount or 0
        return {"assigned": assigned}

    
    # =============================================================================
    # 5. LOCK: Worker Assignment Queries with New Fields
    # =============================================================================    
    def claim_slot_batch_locked(
        self,
        session_id: str,
        provider: str,
        worker_id: str,
        slot_id: int,
        per_slot_limit: int,
        lease_seconds: int,
    ) -> list[dict]:
        """
        Atomically claim up to per_slot_limit addresses for a specific worker/slot
        using row-level locks. Only rows that still need work are taken:
          - WpsProvider = provider
          - WpsLastProcessedBlock < WpsEndBlock
          - WpsStatus in ('pending') OR ('processing' with expired/NULL lease)
    
        Returns the claimed rows (fields needed by the worker).
        """
        if per_slot_limit <= 0:
            return []
    
        cols = (
            "WpsKey, WpsAddress, "
            "COALESCE(WpsLastProcessedBlock, 0) AS WpsLastProcessedBlock, "
            "COALESCE(WpsStartBlock, 1)        AS WpsStartBlock, "
            "COALESCE(WpsEndBlock, 0)          AS WpsEndBlock, "
            "WpsAssignedSlot, WpsSlotHeartbeat, WpsSlotLeaseExpiry, WpsStatus"
        )
    
        results: list[dict] = []
        slot_id = int(slot_id)
    
        with self.db.transaction() as conn:
            with conn.cursor() as cur:
                # 1) Lock candidates for this provider that still need work
                cur.execute(
                    f"""
                    SELECT WpsKey
                    FROM WalletProcessingState
                    WHERE WpsProvider = %s
                      AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
                      AND (
                            WpsStatus = 'pending'
                         OR (WpsStatus = 'processing' AND (WpsSlotLeaseExpiry IS NULL OR WpsSlotLeaseExpiry <= NOW()))
                      )
                    ORDER BY WpsPriority DESC, WpsKey ASC
                    LIMIT %s
                    FOR UPDATE SKIP LOCKED
                    """,
                    (provider, per_slot_limit),
                )
                keys = [row["WpsKey"] for row in cur.fetchall()]
                if not keys:
                    return []
        
                # 2) Assign them to this worker/slot and set a fresh lease
                placeholders = ",".join(["%s"] * len(keys))
                cur.execute(
                    f"""
                    UPDATE WalletProcessingState
                       SET WpsAssignedWorkerId = %s,
                           WpsAssignedSlot     = %s,
                           WpsSessionId        = %s,
                           WpsStatus           = 'processing',
                           WpsSlotHeartbeat    = NOW(),
                           WpsAssignedAt       = NOW(),
                           WpsSlotLeaseExpiry  = DATE_ADD(NOW(), INTERVAL %s SECOND)
                     WHERE WpsKey IN ({placeholders})
                    """,
                    (worker_id, slot_id, session_id, lease_seconds, *keys),
                )
        
                # 3) Return the freshly assigned rows for this worker/slot
                cur.execute(
                    f"""
                    SELECT {cols}
                    FROM WalletProcessingState
                    WHERE WpsKey IN ({placeholders})
                      AND WpsAssignedWorkerId = %s
                      AND WpsAssignedSlot     = %s
                    ORDER BY WpsKey
                    """,
                    (*keys, worker_id, slot_id),
                )
                rows = cur.fetchall() or []
                results = [dict(r) for r in rows]
    
        return results

    def release_slot_keys_locked(
        self,
        worker_id: str,
        slot_id: int,
        wps_keys: list[int],
        reset_to_pending: bool = True,
    ) -> int:
        """
        Release a provided list of keys for this worker/slot.
        If reset_to_pending=True, rows go back to 'pending' so another worker can pick them up.
        """
        if not wps_keys:
            return 0
    
        status_sql = "WpsStatus = 'pending'," if reset_to_pending else ""
        placeholders = ",".join(["%s"] * len(wps_keys))
    
        with self.db.transaction() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    f"""
                    UPDATE WalletProcessingState
                       SET {status_sql}
                           WpsAssignedWorkerId = NULL,
                           WpsAssignedSlot     = NULL,
                           WpsAssignedAt       = NULL,
                           WpsSlotHeartbeat    = NULL,
                           WpsSlotLeaseExpiry  = NULL
                     WHERE WpsKey IN ({placeholders})
                       AND WpsAssignedWorkerId = %s
                       AND WpsAssignedSlot     = %s
                    """,
                    (*wps_keys, worker_id, int(slot_id)),
                )
                return cur.rowcount or 0

    
    def refresh_lease_and_fetch(
        self,
        worker_id: str,
        slot_id: int,
        extend_seconds: int = 300,
        limit: int | None = None,
    ) -> list[dict]:
        """
        Atomically extend the lease for the worker/slot and return the current assignments.
        Helpful to keep rows leased while the worker is still active.
        """
        slot_id = int(slot_id)
        with self.db.transaction() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    UPDATE WalletProcessingState
                       SET WpsSlotHeartbeat = NOW(),
                           WpsSlotLeaseExpiry = DATE_ADD(NOW(), INTERVAL %s SECOND)
                     WHERE WpsAssignedWorkerId = %s
                       AND WpsAssignedSlot     = %s
                       AND WpsStatus IN ('pending','processing')
                    """,
                    (extend_seconds, worker_id, slot_id),
                )
        
                sql = """
                    SELECT
                        WpsKey,
                        WpsAddress,
                        COALESCE(WpsLastProcessedBlock, 0) AS WpsLastProcessedBlock,
                        COALESCE(WpsStartBlock, 1)        AS WpsStartBlock,
                        COALESCE(WpsEndBlock, 0)          AS WpsEndBlock,
                        WpsAssignedSlot,
                        WpsSlotHeartbeat,
                        WpsSlotLeaseExpiry,
                        WpsStatus
                    FROM WalletProcessingState
                    WHERE WpsAssignedWorkerId = %s
                      AND WpsAssignedSlot     = %s
                      AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
                      AND WpsStatus IN ('pending','processing')
                      AND (WpsSlotLeaseExpiry IS NULL OR WpsSlotLeaseExpiry > NOW())
                    ORDER BY WpsKey
                """
                params: list = [worker_id, slot_id]
                if limit and limit > 0:
                    sql += " LIMIT %s"
                    params.append(int(limit))
        
                cur.execute(sql, tuple(params))
                rows = cur.fetchall() or []
                return [dict(r) for r in rows]
    
    # =============================================================================
    # 5. ENHANCED: Worker Assignment Queries with New Fields
    # =============================================================================
    def get_worker_slot_assignments(
        self,
        worker_id: str,
        slot_id: int,
        limit: int | None = None,
    ) -> list[dict]:
        """
        Read rows already assigned to this worker/slot **and still under a valid lease**.
        """
        sql = """
            SELECT
                WpsKey,
                WpsAddress,
                COALESCE(WpsLastProcessedBlock, 0) AS WpsLastProcessedBlock,
                COALESCE(WpsStartBlock, 1)        AS WpsStartBlock,
                COALESCE(WpsEndBlock, 0)          AS WpsEndBlock,
                WpsAssignedSlot,
                WpsSlotHeartbeat,
                WpsSlotLeaseExpiry,
                WpsStatus
            FROM WalletProcessingState
            WHERE WpsAssignedWorkerId = %s
              AND WpsAssignedSlot     = %s
              AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
              AND WpsStatus IN ('pending','processing')
              AND (WpsSlotLeaseExpiry IS NULL OR WpsSlotLeaseExpiry > NOW())
            ORDER BY WpsKey
        """
        params: list = [worker_id, int(slot_id)]
        if limit and limit > 0:
            sql += " LIMIT %s"
            params.append(int(limit))
    
        res = self.executor.execute_query(sql, tuple(params))
        return [dict(r) for r in (res.rows or [])]



    def update_slot_heartbeat(self, worker_id: str, slot_id: int) -> int:
        """New method following existing update pattern."""
        from datetime import datetime, timedelta
        
        new_expiry = datetime.utcnow() + timedelta(minutes=5)
        
        sql = """
            UPDATE WalletProcessingState 
            SET WpsSlotHeartbeat = NOW(),
                WpsSlotLeaseExpiry = %s
            WHERE WpsAssignedWorkerId = %s 
              AND WpsAssignedSlot = %s
        """
        
        return self.executor.execute_non_query(sql, (new_expiry, worker_id, slot_id))
    
    def get_all_worker_assignments(self, session_id: str) -> List[Dict[str, Any]]:
        """
        NEW METHOD: Get all worker assignments for a session.
        """
        sql = """
            SELECT w.GlwWorkerId, w.GlwStatus, w.GlwConcurrencySlots, w.GlwActiveSlots,
                   COUNT(waa.WaaKey) as total_assignments,
                   COUNT(CASE WHEN waa.WaaStatus = 'processing' THEN 1 END) as processing_assignments,
                   COUNT(CASE WHEN waa.WaaStatus = 'completed' THEN 1 END) as completed_assignments
            FROM GetLogWorkers w
            LEFT JOIN WorkerAddressAssignments waa ON w.GlwWorkerId = waa.WaaWorkerId
            WHERE w.GlwSessionId = %s
            GROUP BY w.GlwWorkerId, w.GlwStatus, w.GlwConcurrencySlots, w.GlwActiveSlots
            ORDER BY w.GlwWorkerId
        """
        result = self.executor.execute_query(sql, (session_id,))
        return result.rows if result and result.rows else []
    
    # =============================================================================
    # 6. ENHANCED: Session Management with New Tracking
    # =============================================================================
    
    def get_session_summary(self, session_id: str) -> Dict[str, Any]:
        """
        NEW METHOD: Get comprehensive session summary with new fields.
        """
        # Get session info
        session_sql = """
            SELECT GlsSessionId, GlsStatus, GlsCreatedAt, GlsEndedAt, GlsHost
            FROM GetLogSessions 
            WHERE GlsSessionId = %s
        """
        session_result = self.executor.execute_query(session_sql, (session_id,))
        
        if not session_result.rows:
            return {}
        
        session_info = session_result.rows[0]
        
        # Get WPS statistics
        wps_sql = """
            SELECT 
                COUNT(*) as total_addresses,
                COUNT(CASE WHEN WpsStatus = 'pending' THEN 1 END) as pending_addresses,
                COUNT(CASE WHEN WpsStatus = 'processing' THEN 1 END) as processing_addresses,
                COUNT(CASE WHEN WpsStatus = 'completed' THEN 1 END) as completed_addresses,
                SUM(WpsTotalLogs) as total_logs,
                SUM(WpsApiCallCount) as total_api_calls,
                COUNT(CASE WHEN WpsRetryCount > 0 THEN 1 END) as addresses_with_retries
            FROM WalletProcessingState 
            WHERE WpsSessionId = %s
        """
        wps_result = self.executor.execute_query(wps_sql, (session_id,))
        wps_stats = wps_result.rows[0] if wps_result.rows else {}
        
        # Get worker statistics
        worker_sql = """
            SELECT 
                COUNT(*) as total_workers,
                COUNT(CASE WHEN GlwStatus = 'active' THEN 1 END) as active_workers,
                SUM(GlwConcurrencySlots) as total_slots,
                AVG(GlwAddressesPerSlot) as avg_addresses_per_slot
            FROM GetLogWorkers 
            WHERE GlwSessionId = %s
        """
        worker_result = self.executor.execute_query(worker_sql, (session_id,))
        worker_stats = worker_result.rows[0] if worker_result.rows else {}
        
        return {
            'session': session_info,
            'wps_stats': wps_stats,
            'worker_stats': worker_stats
        }
    
    # =============================================================================
    # 7. FIXED: select_wps_batch with Proper Field Selection
    # =============================================================================
    
    def check_abi_exists(self, address: str) -> bool:
        """Check if ABI already exists for address."""
        try:
            check_sql = "SELECT COUNT(*) as count FROM ContractABIs WHERE CaAddress = %s"
            result = self.executor.execute_query(check_sql, (address,))
            
            exists = result.rows and result.rows[0]['count'] > 0
            # print(f"[DEBUG] CRUD: ABI exists for {address}: {exists}")
            return exists
            
        except Exception as e:
            # print(f"[DEBUG] CRUD: Error checking ABI existence: {e}")
            return False
    
    def _store_abi(self, address: str, abi_data: Dict):
        """Store ABI in ContractABIs table."""
        sql = """
            INSERT INTO ContractABIs 
                (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaCreatedAt)
            VALUES (%s, %s, %s, %s, NOW())
            ON DUPLICATE KEY UPDATE
                CaAbiJson = VALUES(CaAbiJson),
                CaSource = VALUES(CaSource),
                CaIsVerified = VALUES(CaIsVerified),
                CaUpdatedAt = NOW()
        """
        
        self.crud.executor.execute_non_query(sql, (
            address,
            abi_data.get("abi_json"),
            abi_data.get("source", "etherscan"),
            abi_data.get("is_verified", True)
        ))
        
        logger.debug(f"✅ Stored ABI for {address}")
    
    def _store_empty_abi(self, address: str):
        """Store empty ABI record to avoid repeated fetching."""
        sql = """
            INSERT INTO ContractABIs 
                (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaErrorCount, CaCreatedAt)
            VALUES (%s, NULL, 'etherscan', FALSE, 1, NOW())
            ON DUPLICATE KEY UPDATE
                CaErrorCount = CaErrorCount + 1,
                CaUpdatedAt = NOW()
        """
        
        self.crud.executor.execute_non_query(sql, (address,))
        logger.debug(f"📝 Stored empty ABI record for {address}")

    def create_worker_record(self, worker_id: str, session_id: str, provider: str) -> bool:
        """Create worker record in GetLogWorkers table."""
        try:
            # print(f"[DEBUG] CRUD: Creating worker {worker_id}")
            
            sql = """
                INSERT INTO GetLogWorkers 
                    (GlwWorkerId, GlwSessionId, GlwStatus, GlwPid,
                     GlwLastHeartbeatAt, GlwLeaseUntil, GlwProvider)
                VALUES (%s, %s, 'active', %s, NOW(), DATE_ADD(NOW(), INTERVAL 5 MINUTE), %s)
                ON DUPLICATE KEY UPDATE
                    GlwStatus = 'active',
                    GlwLastHeartbeatAt = NOW(),
                    GlwLeaseUntil = DATE_ADD(NOW(), INTERVAL 5 MINUTE)
            """
            
            import os
            result = self.executor.execute_non_query(
                sql, (worker_id, session_id, os.getpid(), provider)
            )
            
            # print(f"[DEBUG] CRUD: Worker insert result: {result}")
            self.logger.info(f"✅ Created worker {worker_id}")
            return result > 0
            
        except Exception as e:
            # print(f"[DEBUG] CRUD: Worker creation exception: {e}")
            self.logger.error(f"Worker creation failed for {worker_id}: {e}")
            return False


    
    async def _process_single_abi(self, address: str):
        """Process ABI for a single address."""
        try:
            # print(f"[DEBUG] Processing ABI for address: {address}")
            
            # Check if ABI already exists
            check_sql = "SELECT COUNT(*) as count FROM ContractABIs WHERE CaAddress = %s"
            result = self.crud.executor.execute_query(check_sql, (address,))
            
            if result.rows and result.rows[0]['count'] > 0:
                print(f"[DEBUG] ABI already exists for {address}")
                return
            
            # Try to fetch ABI (simplified for now - just insert placeholder)
            insert_sql = """
                INSERT INTO ContractABIs 
                    (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaCreatedAt)
                VALUES (%s, %s, %s, %s, NOW())
            """
            
            result = self.crud.executor.execute_non_query(
                insert_sql, (address, '[]', 'placeholder', False)
            )
            
            #print(f"[DEBUG] ABI insert result for {address}: {result}")
            
        except Exception as e:
            print(f"[DEBUG] ABI processing failed for {address}: {e}")
            
            
    def get_provider_addresses(self, provider: str, limit: int = 10) -> List[str]:
        """Get addresses assigned to a specific provider."""
        try:
            # print(f"[DEBUG] CRUD: Getting addresses for provider {provider}")
            
            sql = """
                SELECT DISTINCT WpsAddress 
                FROM WalletProcessingState 
                WHERE WpsProvider = %s 
                  AND WpsAddress IS NOT NULL
                LIMIT %s
            """
            
            result = self.executor.execute_query(sql, (provider, limit))
            addresses = [row['WpsAddress'] for row in (result.rows or [])]
            
            # print(f"[DEBUG] CRUD: Found {len(addresses)} addresses for provider {provider}")
            return addresses
            
        except Exception as e:
            print(f"[DEBUG] CRUD: Error getting provider addresses: {e}")
            self.logger.error(f"Error getting provider addresses: {e}")
            return []
        
    def cleanup_worker_assignments(self, worker_id: str) -> int:
        """
        ENHANCED: Clean up worker assignments when worker stops using hybrid approach.
        
        This resets assigned addresses back to pending so they can be picked up
        by other workers.
        """
        try:
            # Reset WPS assignments back to pending (hybrid approach)
            reset_sql = """
                UPDATE WalletProcessingState 
                SET WpsStatus = 'pending',
                    WpsAssignedWorkerId = NULL,
                    WpsAssignedSlot = NULL,
                    WpsAssignedAt = NULL,
                    WpsSlotHeartbeat = NULL,
                    WpsSlotLeaseExpiry = NULL
                WHERE WpsAssignedWorkerId = %s
                  AND WpsStatus = 'processing'
            """
            
            wps_reset = self.executor.execute_non_query(reset_sql, (worker_id,))
            
            self.logger.info(f"Cleaned up worker {worker_id}: {wps_reset} WPS assignments reset to pending")
            
            return wps_reset
            
        except Exception as e:
            self.logger.error(f"Worker cleanup failed for {worker_id}: {e}")
            return 0
    
    def _abi_version(self, abi_json: str) -> str:
        try:
            normalized = json.dumps(json.loads(abi_json), separators=(",", ":"), sort_keys=True)
        except Exception:
            normalized = (abi_json or "").strip()
        return hashlib.sha256(normalized.encode("utf-8")).hexdigest()
    
    def _table_has_column(self, table: str, column: str) -> bool:
        try:
            q = f"SHOW COLUMNS FROM {table} LIKE %s"
            res = self.executor.execute_query(q, (column,))
            return bool(res and res.rows)
        except Exception:
            return False
    
    def upsert_contract_abi_versioned(self, address: str, abi_json: str, source: str, is_verified: bool) -> int:
        """Upsert ABI with versioning. Returns affected rows."""
        # Compute version hash from ABI content
        version = self._abi_version(abi_json)
        # Ensure version fits actual column constraints (if present)
        version = self._fit_to_column("ContractABIs", "CaVersion", version)
    
        # Check if version column exists (for backward compatibility)
        has_version = self._table_has_column("ContractABIs", "CaVersion")
    
        # First check if a row exists for the address
        exists_sql = "SELECT 1 FROM ContractABIs WHERE CaAddress = %s LIMIT 1"
        exists_result = self.executor.execute_query(exists_sql, (address,))
        exists = bool(exists_result and exists_result.rows)
    
        if exists:
            sql = """
                UPDATE ContractABIs
                   SET CaAbiJson = %s,
                       CaSource = %s,
                       CaIsVerified = %s,
                       CaUpdatedAt = NOW()
            """ + (", CaVersion = %s" if has_version else "") + """
                 WHERE CaAddress = %s
            """
            params = (abi_json, source, is_verified) + ((version,) if has_version else tuple()) + (address,)
            return self.executor.execute_non_query(sql, params)
    
        if has_version:
            insert_sql = """
                INSERT INTO ContractABIs 
                    (CaAddress, CaAbiJson, CaVersion, CaSource, CaIsVerified, CaCreatedAt)
                VALUES (%s, %s, %s, %s, %s, NOW())
            """
            insert_params = (address, abi_json, version, source, is_verified)
        else:
            insert_sql = """
                INSERT INTO ContractABIs 
                    (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaCreatedAt)
                VALUES (%s, %s, %s, %s, NOW())
            """
            insert_params = (address, abi_json, source, is_verified)
    
        return self.executor.execute_non_query(insert_sql, insert_params)

    def _column_max_length(self, table: str, column: str) -> Optional[int]:
        """Return CHARACTER_MAXIMUM_LENGTH for a VARCHAR/TEXT column, or None."""
        try:
            sql = """
                SELECT CHARACTER_MAXIMUM_LENGTH AS max_len
                  FROM information_schema.COLUMNS
                 WHERE TABLE_SCHEMA = DATABASE()
                   AND TABLE_NAME = %s
                   AND COLUMN_NAME = %s
            """
            res = self.executor.execute_query(sql, (table, column))
            if res and getattr(res, "rows", None):
                val = res.rows[0].get("max_len")
                return int(val) if val is not None else None
            return None
        except Exception as e:
            self.logger.warning(f"Could not read max length for {table}.{column}: {e}")
            return None

    def _fit_to_column(self, table: str, column: str, value: Optional[str]) -> Optional[str]:
        """Trim value to the column length to avoid 'Data too long' errors."""
        if value is None:
            return None
        max_len = self._column_max_length(table, column)
        if max_len and len(value) > max_len:
            self.logger.debug(f"Truncating {table}.{column} from {len(value)} to {max_len}")
            return value[:max_len]
        return value
    
    def mark_contract_abi_unavailable(self, address: str, source: str = "etherscan") -> int:
        """
        Increment error counter and timestamp when Etherscan returns no data.
        """
        sql = """
            INSERT INTO ContractABIs (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaErrorCount, CaCreatedAt)
            VALUES (%s, NULL, %s, FALSE, 1, NOW())
            ON DUPLICATE KEY UPDATE CaErrorCount = COALESCE(CaErrorCount,0) + 1, CaUpdatedAt = NOW()
        """
        return self.executor.execute_non_query(sql, (address, source))
    
    def get_pending_address_count(self, provider: str) -> int:
        """Get count of addresses that haven't reached WpsEndBlock and can be processed."""
        sql = """
            SELECT COUNT(*) as pending_count
            FROM WalletProcessingState 
            WHERE WpsProvider = %s 
              AND WpsStatus != 'completed'
              AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
              AND (WpsAssignedWorkerId IS NULL OR WpsSlotLeaseExpiry < NOW())
        """
        result = self.executor.execute_query(sql, (provider,))
        return result.rows[0]['pending_count'] if result and result.rows else 0
    
    def complete_address_processing(self, wps_key: int, end_block: int = None, logs_count: int = 0) -> bool:
        """
        COMPATIBILITY: Complete address processing (alias for complete_wps_processing).
        
        Args:
            wps_key: WPS record key
            end_block: Final block processed (optional, for logging)
            logs_count: Total logs processed (optional, for logging)
            
        Returns:
            bool: Success status
        """
        try:
            # Update final stats if provided
            if end_block is not None:
                self.update_wps_progress(
                    wps_key=wps_key,
                    last_processed_block=end_block,
                    blocks_processed=0,  # Not tracking blocks processed separately
                    logs_count=logs_count
                )
            
            # Mark as completed
            return self.complete_wps_processing(wps_key)
            
        except Exception as e:
            self.logger.error(f"Address completion failed: {e}")
            return False    
    
    def insert_get_tx_logs(self, session_id: str, logs_data: List[Dict]) -> int:
        """
        STREAMLINED: Direct insertion with minimal processing.
        
        Pass logs directly to database with minimal conversion overhead.
        """
        if not logs_data:
            return 0
        
        try:
            session_id_bytes = session_id.encode('utf-8')
            
            # Direct conversion - no validation, let database handle errors
            rows = []
            for log in logs_data:
                try:
                    # Quick field extraction
                    block_number = log.get("blockNumber", "0x0")
                    address = log.get("address", "")
                    tx_hash = log.get("transactionHash", "")
                    log_index = log.get("logIndex", "0x0")
                    data = log.get("data", "")
                    topics = log.get("topics", [])
                    removed = log.get("removed", False)
                    
                    # Fast conversions
                    block_num = int(block_number, 16) if block_number.startswith('0x') else int(block_number)
                    log_idx = int(log_index, 16) if log_index.startswith('0x') else int(log_index)
                    
                    # Direct hex to bytes conversion
                    address_bytes = self._hex_to_bytes_fast(address)
                    if not address_bytes or len(address_bytes) != 20:
                        continue
                    
                    data_bytes = self._hex_to_bytes_fast(data)
                    
                    # Topics - direct conversion, no padding
                    topic0 = self._hex_to_bytes_fast(topics[0]) if len(topics) > 0 else None
                    topic1 = self._hex_to_bytes_fast(topics[1]) if len(topics) > 1 else None
                    topic2 = self._hex_to_bytes_fast(topics[2]) if len(topics) > 2 else None
                    topic3 = self._hex_to_bytes_fast(topics[3]) if len(topics) > 3 else None
                    
                    row = (
                        block_num, address_bytes, data_bytes, session_id_bytes,
                        topic0, topic1, topic2, topic3,
                        tx_hash, log_idx, 1 if removed else 0
                    )
                    
                    rows.append(row)
                    
                except Exception:
                    # Skip bad rows silently for maximum throughput
                    continue
            
            if not rows:
                return 0
            
            # Direct batch insert
            return self.batch_insert_logs_chunked(rows)
            
        except Exception as e:
            self.logger.error(f"❌ Log insertion failed: {e}")
            return 0

    def batch_insert_logs_chunked(self, log_rows: List[Tuple], chunk_size: int = 8000, 
                                  max_bytes: int = 16777216) -> int:
        """
        STREAMLINED: Fast batch insert with minimal overhead.
        """
        if not log_rows:
            return 0
        
        sql = """
            INSERT INTO GetTxLogs
                (GtlBlockNumber, GtlAddress, GtlData, GtlSessionId,
                 GtlTopic0, GtlTopic1, GtlTopic2, GtlTopic3,
                 GtlTxHash, GtlLogIndex, GtlRemoved)
            VALUES
                (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """
        
        total_inserted = 0
        
        # Process in chunks
        for i in range(0, len(log_rows), chunk_size):
            chunk = log_rows[i:i + chunk_size]
            
            try:
                result = self.executor.execute_many(sql, chunk, commit=True)
                
                if result and hasattr(result, 'successful_rows'):
                    chunk_inserted = result.successful_rows
                elif result and hasattr(result, 'rowcount'):
                    chunk_inserted = result.rowcount
                else:
                    chunk_inserted = len(chunk)
                
                total_inserted += chunk_inserted
                
            except Exception as e:
                self.logger.error(f"❌ Chunk insert failed: {e}")
                # Continue with next chunk instead of failing completely
        
        return total_inserted

    # =========================================================================
    # STREAMLINED HEX CONVERSION - FAST AND MINIMAL
    # =========================================================================
    
    def _hex_to_bytes_fast(self, hex_str: Optional[str]) -> Optional[bytes]:
        """Fast hex conversion - no validation, no padding."""
        if not hex_str:
            return b"" if hex_str == "" else None
        
        if hex_str.startswith("0x"):
            hex_str = hex_str[2:]
        
        try:
            return bytes.fromhex(hex_str)
        except:
            return None

    # =========================================================================
    # OTHER CRUD METHODS (keeping existing functionality)
    # =========================================================================

    def complete_wps_processing(self, wps_key: int) -> bool:
        """Mark WPS record as completed."""
        try:
            sql = """
                UPDATE WalletProcessingState 
                SET WpsStatus = 'completed',
                    WpsProcessingCompleted = NOW()
                WHERE WpsKey = %s
            """
            
            result = self.executor.execute_non_query(sql, (wps_key,))
            return result > 0
            
        except Exception as e:
            self.logger.error(f"❌ WPS completion failed: {e}")
            return False

    def insert_placeholder_abi(self, address: str) -> bool:
        """Insert placeholder ABI record."""
        try:
            insert_sql = """
                INSERT INTO ContractABIs 
                    (CaAddress, CaAbiJson, CaSource, CaIsVerified, CaCreatedAt)
                VALUES (%s, %s, %s, %s, NOW())
                ON DUPLICATE KEY UPDATE
                    CaUpdatedAt = NOW()
            """
            
            result = self.executor.execute_non_query(
                insert_sql, (address, '[]', 'placeholder', False)
            )
            
            return result > 0
            
        except Exception as e:
            self.logger.error(f"❌ ABI insertion failed for {address}: {e}")
            return False
        
    # Updated methods for GetLogAbiRunnerCrud class in getlog_abi_runner_crud.py
    

    
    def _handle_crud_error(self, operation: str, error: Exception, context: str = "") -> Any:
        """
        Standardized CRUD error handling.
        
        Args:
            operation: Database operation being performed
            error: Exception that occurred
            context: Additional context about the operation
            
        Returns:
            Appropriate default value based on operation type
        """
        error_key = f"{operation}_{context}" if context else operation
        current_time = time.time()
        
        # Track error frequency
        self._operation_errors[error_key] = self._operation_errors.get(error_key, 0) + 1
        self._last_error_time[error_key] = current_time
        
        # Log with appropriate level based on error frequency
        error_count = self._operation_errors[error_key]
        if error_count == 1:
            self.logger.error(f"CRUD {operation} failed: {error}")
        elif error_count <= 5:
            self.logger.warning(f"CRUD {operation} failed (#{error_count}): {error}")
        else:
            self.logger.debug(f"CRUD {operation} failed (#{error_count}): {error}")
        
        # Return appropriate default based on operation type
        if operation.startswith('select_') or operation.startswith('get_'):
            return [] if 'list' in operation.lower() or 'batch' in operation.lower() else None
        elif operation.startswith('update_') or operation.startswith('insert_') or operation.startswith('delete_'):
            return 0
        elif operation.startswith('check_') or operation.startswith('exists_'):
            return False
        else:
            return None
    
    def _validate_wps_key(self, wps_key: int) -> bool:
        """Validate WPS key parameter."""
        if not isinstance(wps_key, int) or wps_key <= 0:
            self.logger.error(f"Invalid WPS key: {wps_key}")
            return False
        return True
    
    def _validate_session_id(self, session_id: str) -> bool:
        """Validate session ID parameter."""
        if not isinstance(session_id, str) or not session_id.strip():
            self.logger.error(f"Invalid session ID: {session_id}")
            return False
        return True
    
    def update_wps_progress(self, wps_key, last_processed_block,
                            blocks_processed=0, logs_count=0) -> bool:
        """
        Update WPS progress fields (last block, counts, status), keeping lease valid.
        Accepts int-like inputs (e.g., '50000') and coerces them to integers.
        """
        # Coercion helpers
        def _as_int(val, name, allow_none=False, default=0):
            if val is None:
                if allow_none:
                    return None
                return default
            try:
                # Accept bool/int/str/decimal-like values
                iv = int(val)
                if iv < 0:
                    self.logger.warning(f"{name} < 0; clamping to 0 (got {val})")
                    iv = 0
                return iv
            except Exception:
                self.logger.error(f"Invalid {name}: {val}")
                return None
    
        wps_key_i            = _as_int(wps_key, "wps_key")
        last_block_i         = _as_int(last_processed_block, "last_processed_block")
        blocks_processed_i   = _as_int(blocks_processed, "blocks_processed", allow_none=True, default=0)
        logs_count_i         = _as_int(logs_count, "logs_count", allow_none=True, default=0)
    
        if wps_key_i is None or wps_key_i <= 0:
            return False
        if last_block_i is None:
            return False
        if blocks_processed_i is None:
            blocks_processed_i = 0
        if logs_count_i is None:
            logs_count_i = 0
    
        sql = """
            UPDATE WalletProcessingState
            SET
                WpsLastProcessedBlock = LEAST(%s, WpsEndBlock),
                WpsBlocksProcessed    = WpsBlocksProcessed + %s,
                WpsTotalLogs          = WpsTotalLogs + %s,
                WpsStatus             = CASE
                                            WHEN LEAST(%s, WpsEndBlock) >= WpsEndBlock THEN 'completed'
                                            ELSE 'processing'
                                        END,
                WpsLastUpdated          = NOW(),
                WpsLastSuccessfulUpdate = NOW()
            WHERE WpsKey = %s
            LIMIT 1
        """
        params = (
            last_block_i,
            blocks_processed_i,
            logs_count_i,
            last_block_i,
            wps_key_i
        )
        affected = self.executor.execute_non_query(sql, params)
        return int(affected or 0) == 1

    
    def update_wps_error(self, wps_key: int, error_code: str, error_message: str) -> int:
        """
        UPDATED: Update WPS error with standardized validation and handling.
        """
        try:
            # Validate inputs
            if not self._validate_wps_key(wps_key):
                return 0
            
            if not error_code or not isinstance(error_code, str):
                error_code = "UNKNOWN_ERROR"
            
            if not error_message or not isinstance(error_message, str):
                error_message = "No error message provided"
            
            # Parse error code to integer if possible
            try:
                code_int = int(error_code)
            except (ValueError, TypeError):
                code_int = None
                # Prepend original code into message for visibility
                error_message = f"[code={error_code}] {error_message}"
         
            # Truncate long error messages
            if len(error_message) > 1000:
                error_message = error_message[:997] + "..."
         
            sql = """
                UPDATE WalletProcessingState 
                   SET WpsRetryCount  = WpsRetryCount + 1,
                       WpsLastError   = %s,
                       WpsErrorMessage= %s,
                       WpsLastUpdated = NOW()
                 WHERE WpsKey = %s
            """
            
            result = self.executor.execute_non_query(sql, (code_int, error_message, wps_key))
            
            if result > 0:
                self.logger.debug(f"Recorded error for WPS {wps_key}: {error_code}")
            else:
                self.logger.warning(f"Error recording affected 0 rows for WPS key {wps_key}")
            
            return result
            
        except Exception as e:
            return self._handle_crud_error("update_wps_error", e, f"wps_key={wps_key}")
    
    def select_wps_batch(self, provider: str, batch_size: int) -> List[Dict[str, Any]]:
        """
        UPDATED: Select batch of WPS records with standardized error handling.
        """
        try:
            # Validate inputs
            if not provider or not isinstance(provider, str):
                self.logger.error(f"Invalid provider: {provider}")
                return []
            
            if not isinstance(batch_size, int) or batch_size <= 0:
                self.logger.error(f"Invalid batch_size: {batch_size}")
                return []
            
            sql = """
                SELECT WpsKey, WpsAddress, WpsStartBlock, WpsLastProcessedBlock, WpsEndBlock,
                       WpsAssignedWorkerId, WpsAssignedSlot, WpsProvider, WpsSessionId,
                       WpsRetryCount, WpsLastError, WpsErrorMessage
                FROM WalletProcessingState
                WHERE WpsStatus = 'pending' 
                  AND WpsProvider = %s
                  AND WpsAssignedWorkerId IS NULL
                ORDER BY WpsPriority DESC, WpsKey ASC
                LIMIT %s
            """
            
            result = self.executor.execute_query(sql, (provider, batch_size))
            
            if result and result.rows:
                self.logger.debug(f"Selected {len(result.rows)} WPS records for provider {provider}")
                return result.rows
            else:
                self.logger.debug(f"No pending WPS records found for provider {provider}")
                return []
                
        except Exception as e:
            return self._handle_crud_error("select_wps_batch", e, f"provider={provider}")

    def release_worker_slot_assignment(self, worker_id: str, slot_id: int, wps_key: int) -> int:
        sql = """
            UPDATE WalletProcessingState
            SET WpsAssignedWorkerId = NULL,
                WpsAssignedSlot = NULL,
                WpsAssignedAt = NULL,
                WpsSlotHeartbeat = NULL
            WHERE WpsKey = %s
              AND WpsAssignedWorkerId = %s
              AND WpsAssignedSlot = %s
        """
        return self.executor.execute_non_query(sql, (wps_key, worker_id, slot_id))
    
    def demote_stale_processing_to_pending(self, *, session_id: str, provider: str) -> int:
        # any 'processing' row with no active lease should become pending
        sql = """
          UPDATE WalletProcessingState
             SET WpsStatus = 'pending',
                 WpsAssignedWorkerId = NULL,
                 WpsAssignedSlot = NULL,
                 WpsAssignedAt = NULL,
                 WpsSlotHeartbeat = NULL,
                 WpsSlotLeaseExpiry = NULL
           WHERE WpsSessionId = %s
             AND WpsProvider = %s
             AND WpsStatus = 'processing'
             AND (WpsSlotLeaseExpiry IS NULL OR WpsSlotLeaseExpiry < NOW())
             AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
        """
        return self.executor.execute_non_query(sql, (session_id, provider))
    
    def count_incomplete_processing(self, session_id: str, provider: str) -> int:
        sql = """
          SELECT COUNT(*) AS n
            FROM WalletProcessingState
           WHERE WpsSessionId = %s
             AND WpsProvider   = %s
             AND (WpsStatus IN ('pending','processing'))
             AND (WpsLastProcessedBlock IS NULL OR WpsLastProcessedBlock < WpsEndBlock)
        """
        row = self.executor.fetch_one(sql, (session_id, provider))
        return int(row["n"] if row and "n" in row else 0)


    
    def bulk_insert_get_tx_logs(self, session_id: str, logs: List[Dict[str, Any]]) -> int:
        """
        UPDATED: Bulk insert logs with standardized error handling and validation.
        """
        try:
            # Validate inputs
            if not self._validate_session_id(session_id):
                return 0
            
            if not logs or not isinstance(logs, list):
                self.logger.debug("No logs provided for bulk insert")
                return 0
    
            rows = []
            skipped_count = 0
            
            for log in logs:
                try:
                    if not isinstance(log, dict):
                        skipped_count += 1
                        continue
                    
                    topics = list(log.get("topics", [])) if isinstance(log, dict) else []
                    topics += [None] * (4 - len(topics))  # Pad to 4 topics
    
                    # Extract and validate required fields
                    block_num_raw = log.get("blockNumber") or log.get("block_number") or 0
                    try:
                        if isinstance(block_num_raw, str) and block_num_raw.startswith('0x'):
                            block_num = int(block_num_raw, 16)
                        else:
                            block_num = int(block_num_raw)
                    except (ValueError, TypeError):
                        skipped_count += 1
                        continue
    
                    if block_num <= 0:
                        skipped_count += 1
                        continue
    
                    addr = str(log.get("address") or log.get("address_hex") or "")
                    if not addr:
                        skipped_count += 1
                        continue
    
                    tx_hash = str(log.get("transactionHash") or log.get("txHash") or "")
                    if not tx_hash:
                        skipped_count += 1
                        continue
    
                    log_index_raw = log.get("logIndex", "0x0")
                    try:
                        if isinstance(log_index_raw, str) and log_index_raw.startswith('0x'):
                            log_index = int(log_index_raw, 16)
                        else:
                            log_index = int(log_index_raw)
                    except (ValueError, TypeError):
                        log_index = 0
    
                    row = (
                        block_num,
                        addr,
                        log.get("data"),
                        session_id,
                        topics[0], topics[1], topics[2], topics[3],
                        tx_hash,
                        log_index,
                        1 if (log.get("removed") or False) else 0,
                    )
                    rows.append(row)
                    
                except Exception as log_error:
                    self.logger.debug(f"Skipping malformed log: {log_error}")
                    skipped_count += 1
                    continue
    
            if not rows:
                if skipped_count > 0:
                    self.logger.warning(f"All {skipped_count} logs were malformed and skipped")
                return 0
    
            if skipped_count > 0:
                self.logger.warning(f"Skipped {skipped_count} malformed logs out of {len(logs)} total")
    
            # Use existing chunked bulk insert with error handling
            inserted = self.batch_insert_logs_chunked(rows)
            
            if inserted > 0:
                self.logger.debug(f"Successfully inserted {inserted} logs for session {session_id}")
            else:
                self.logger.warning(f"Bulk insert returned 0 for {len(rows)} prepared rows")
            
            return inserted
    
        except Exception as e:
            return self._handle_crud_error("bulk_insert_get_tx_logs", e, f"session={session_id}")
    
    def get_crud_health_stats(self) -> Dict[str, Any]:
        """
        NEW: Get CRUD layer health statistics for monitoring.
        
        Returns:
            Dict with error counts and health metrics
        """
        try:
            current_time = time.time()
            
            # Calculate error rates for recent operations
            recent_errors = {}
            for error_key, last_time in self._last_error_time.items():
                if current_time - last_time < 300:  # Last 5 minutes
                    recent_errors[error_key] = self._operation_errors.get(error_key, 0)
            
            # Calculate total error counts
            total_errors = sum(self._operation_errors.values())
            total_operations = len(self._operation_errors)
            
            health_stats = {
                'total_error_types': total_operations,
                'total_error_count': total_errors,
                'recent_errors': recent_errors,
                'most_common_errors': dict(sorted(
                    self._operation_errors.items(), 
                    key=lambda x: x[1], 
                    reverse=True
                )[:5]),
                'health_status': 'healthy' if len(recent_errors) == 0 else 'degraded' if len(recent_errors) < 5 else 'unhealthy',
                'last_check': current_time
            }
            
            return health_stats
            
        except Exception as e:
            self.logger.error(f"Failed to get CRUD health stats: {e}")
            return {'health_status': 'unknown', 'error': str(e)}
        
        
    # =============================================================================
    # CRUD Schema Compatibility Fixes - Only Modified Functions
    # =============================================================================
    # These functions need updates to match the actual database schema
    def create_session(self, session_id: str, host: str = "localhost", args_json: str = "{}") -> int:
        """Create session with timing delay but no explicit transactions."""
        try:
            # Input validation
            if not session_id or len(session_id.strip()) == 0:
                self.logger.error("Session ID cannot be empty")
                return 0
                
            if len(session_id) > 64:
                self.logger.error(f"Session ID too long: {len(session_id)} > 64")
                return 0
            
            # Validate host
            if not host or len(host.strip()) == 0:
                host = "localhost"
            if len(host) > 255:
                host = host[:255]
            
            # Validate JSON
            try:
                import json
                json.loads(args_json)
            except (json.JSONDecodeError, TypeError):
                self.logger.warning("Invalid JSON in args_json, using default")
                args_json = "{}"
            
            # Check if session already exists
            check_sql = "SELECT COUNT(*) as count FROM GetLogSessions WHERE GlsSessionId = %s"
            result = self.executor.execute_query(check_sql, (session_id,))
            
            if result.rows and result.rows[0]['count'] > 0:
                self.logger.warning(f"Session {session_id} already exists")
                return 1
            
            # Create session (let executor handle transactions automatically)
            sql = """
                INSERT INTO GetLogSessions 
                    (GlsSessionId, GlsHost, GlsArgsJson, GlsStatus, GlsStartedAt, GlsCreatedAt)
                VALUES (%s, %s, %s, 'running', NOW(), NOW())
            """
            
            result = self.executor.execute_non_query(sql, (session_id, host, args_json))
            
            if result > 0:
                self.logger.info(f"Created session {session_id}")
                
                # Allow time for session to be available for foreign key references
                time.sleep(2)
                
                # Verify session exists
                verify_sql = "SELECT COUNT(*) as count FROM GetLogSessions WHERE GlsSessionId = %s"
                verify_result = self.executor.execute_query(verify_sql, (session_id,))
                
                if not verify_result.rows or verify_result.rows[0]['count'] == 0:
                    self.logger.error(f"Session {session_id} not found after creation")
                    return 0
                    
                self.logger.debug(f"Session {session_id} verified in database")
            
            return result
            
        except Exception as e:
            self.logger.error(f"Session creation failed for {session_id}: {e}")
            return 0
    
    def insert_worker(self, worker_id: str, session_id: str, provider: str, pid: int,
                      concurrency_slots: int = 2, addresses_per_slot: int = 5) -> int:
        """Insert worker with timing and verification."""
        try:
            # Input validation
            if not worker_id or len(worker_id.strip()) == 0:
                self.logger.error("Worker ID cannot be empty")
                return 0
    
            if not session_id or len(session_id.strip()) == 0:
                self.logger.error("Session ID cannot be empty")
                return 0
    
            if not provider or provider not in ['NN', 'AY']:
                self.logger.error(f"Invalid provider: {provider}")
                return 0
    
            if concurrency_slots <= 0:
                self.logger.error(f"Invalid concurrency_slots: {concurrency_slots}")
                return 0
    
            if addresses_per_slot <= 0:
                self.logger.error(f"Invalid addresses_per_slot: {addresses_per_slot}")
                return 0
    
            # Field length validation
            if len(worker_id) > 64:
                self.logger.error(f"Worker ID too long: {len(worker_id)} > 64")
                return 0
    
            if len(session_id) > 64:
                self.logger.error(f"Session ID too long: {len(session_id)} > 64")
                return 0
    
            # Wait for session to be available (with retries)
            max_retries = 3
            session_found = False
    
            for attempt in range(max_retries):
                session_check_sql = "SELECT COUNT(*) as count FROM GetLogSessions WHERE GlsSessionId = %s"
                session_result = self.executor.execute_query(session_check_sql, (session_id,))
    
                if session_result.rows and session_result.rows[0]['count'] > 0:
                    session_found = True
                    self.logger.debug(f"Session {session_id} found on attempt {attempt + 1}")
                    break
    
                if attempt < max_retries - 1:
                    self.logger.warning(f"Session {session_id} not found, waiting... (attempt {attempt + 1})")
                    time.sleep(1)
    
            if not session_found:
                self.logger.error(f"Session {session_id} does not exist after {max_retries} attempts")
                return 0
    
            # Use safe status value
            status = 'active'
    
            sql = """
                INSERT INTO GetLogWorkers 
                    (GlwWorkerId, GlwSessionId, GlwPid, GlwProvider, 
                     GlwConcurrencySlots, GlwAddressesPerSlot,
                     GlwLeaseUntil, GlwStatus, GlwLastHeartbeatAt, GlwCreatedAt)
                VALUES (%s, %s, %s, %s, %s, %s, DATE_ADD(NOW(), INTERVAL 5 MINUTE), 
                        %s, NOW(), NOW())
                ON DUPLICATE KEY UPDATE
                    GlwSessionId = VALUES(GlwSessionId),
                    GlwPid = VALUES(GlwPid),
                    GlwConcurrencySlots = VALUES(GlwConcurrencySlots),
                    GlwAddressesPerSlot = VALUES(GlwAddressesPerSlot),
                    GlwStatus = VALUES(GlwStatus),
                    GlwLastHeartbeatAt = NOW(),
                    GlwRestartCount = GlwRestartCount + 1
            """
    
            result = self.executor.execute_non_query(sql, (
                worker_id, session_id, pid, provider, 
                concurrency_slots, addresses_per_slot, status
            ))
    
            if result > 0:
                self.logger.info(f"Created/updated worker {worker_id}")
    
                # Allow time for worker to be fully committed
                time.sleep(1)
    
                # Verify worker exists
                verify_sql = "SELECT COUNT(*) as count FROM GetLogWorkers WHERE GlwWorkerId = %s"
                verify_result = self.executor.execute_query(verify_sql, (worker_id,))
    
                if not verify_result.rows or verify_result.rows[0]['count'] == 0:
                    self.logger.error(f"Worker {worker_id} not found after creation")
                    return 0
    
                self.logger.debug(f"Worker {worker_id} verified in database")
    
            return result
    
        except Exception as e:
            self.logger.error(f"Worker creation failed for {worker_id}: {e}")
            return 0
    
    def cleanup_stale_workers_with_safeguards(self, session_id: str = None) -> int:
        """
        FIXED: Cleanup stale workers with proper status mapping.
        """
        try:
            if session_id:
                # Session-specific cleanup
                sql = """
                    UPDATE GetLogWorkers 
                       SET GlwStatus = 'stopped',
                           GlwLastHeartbeatAt = NOW()
                     WHERE GlwSessionId = %s 
                       AND ((GlwLeaseUntil < NOW() AND GlwStatus IN ('active','idle'))
                            OR GlwStatus = 'failed')
                """
                result = self.executor.execute_non_query(sql, (session_id,))
            else:
                # Global cleanup
                sql = """
                    UPDATE GetLogWorkers 
                       SET GlwStatus = 'stopped',
                           GlwLastHeartbeatAt = NOW()
                     WHERE (GlwLeaseUntil < NOW() AND GlwStatus IN ('active','idle'))
                        OR GlwStatus = 'failed'
                """
                result = self.executor.execute_non_query(sql)
            
            if result > 0:
                self.logger.info(f"Marked {result} stale workers as stopped (preserved for history)")
            
            return result
            
        except Exception as e:
            self.logger.error(f"Worker cleanup failed: {e}")
            return 0
    
    def get_worker_info(self, worker_id: str) -> Optional[Dict[str, Any]]:
        """
        FIXED: Get worker information with proper field mapping.
        """
        try:
            if not worker_id:
                return None
            
            sql = """
                SELECT GlwWorkerId, GlwSessionId, GlwPid, GlwProvider,
                       GlwConcurrencySlots, GlwAddressesPerSlot, GlwStatus,
                       GlwLastHeartbeatAt, GlwLeaseUntil, GlwRestartCount,
                       GlwCreatedAt
                FROM GetLogWorkers 
                WHERE GlwWorkerId = %s
            """
            
            result = self.executor.execute_query(sql, (worker_id,))
            
            if result.rows:
                row = result.rows[0]
                return {
                    'worker_id': row['GlwWorkerId'],
                    'session_id': row['GlwSessionId'],
                    'pid': row['GlwPid'],
                    'provider': row['GlwProvider'],
                    'concurrency_slots': row['GlwConcurrencySlots'],
                    'addresses_per_slot': row['GlwAddressesPerSlot'],
                    'status': row['GlwStatus'],
                    'last_heartbeat': row['GlwLastHeartbeatAt'],
                    'lease_until': row['GlwLeaseUntil'],
                    'restart_count': row['GlwRestartCount'],
                    'created_at': row['GlwCreatedAt']
                }
            
            return None
            
        except Exception as e:
            self.logger.error(f"Failed to get worker info for {worker_id}: {e}")
            return None
    
    def list_workers_for_session(self, session_id: str) -> List[Dict[str, Any]]:
        """
        FIXED: List all workers for a session.
        """
        try:
            if not session_id:
                return []
            
            sql = """
                SELECT GlwWorkerId, GlwSessionId, GlwProvider, GlwStatus,
                       GlwConcurrencySlots, GlwAddressesPerSlot,
                       GlwLastHeartbeatAt, GlwCreatedAt
                FROM GetLogWorkers 
                WHERE GlwSessionId = %s
                ORDER BY GlwCreatedAt ASC
            """
            
            result = self.executor.execute_query(sql, (session_id,))
            
            workers = []
            for row in (result.rows or []):
                workers.append({
                    'worker_id': row['GlwWorkerId'],
                    'session_id': row['GlwSessionId'],
                    'provider': row['GlwProvider'],
                    'status': row['GlwStatus'],
                    'concurrency_slots': row['GlwConcurrencySlots'],
                    'addresses_per_slot': row['GlwAddressesPerSlot'],
                    'last_heartbeat': row['GlwLastHeartbeatAt'],
                    'created_at': row['GlwCreatedAt']
                })
            
            return workers
            
        except Exception as e:
            self.logger.error(f"Failed to list workers for session {session_id}: {e}")
            return []
    
    # ADDITIONAL: Add schema validation method
    def validate_database_schema(self) -> Dict[str, Any]:
        """
        NEW: Validate that required tables and fields exist with correct types.
        """
        validation_result = {
            'valid': True,
            'errors': [],
            'warnings': [],
            'missing_tables': [],
            'missing_columns': [],
            'enum_mismatches': []
        }
        
        try:
            # Check required tables exist
            required_tables = ['GetLogSessions', 'GetLogWorkers', 'GetTxLogs', 'ContractABIs']
            
            for table in required_tables:
                sql = """
                    SELECT 1 FROM information_schema.tables 
                    WHERE table_schema = DATABASE() AND table_name = %s
                """
                result = self.executor.execute_query(sql, (table,))
                
                if not result.rows:
                    validation_result['missing_tables'].append(table)
                    validation_result['valid'] = False
                    validation_result['errors'].append(f"Table {table} does not exist")
            
            # Check GetLogSessions columns
            if 'GetLogSessions' not in validation_result['missing_tables']:
                required_session_columns = [
                    'GlsSessionId', 'GlsHost', 'GlsArgsJson', 'GlsStatus', 
                    'GlsStartedAt', 'GlsCreatedAt'
                ]
                
                for column in required_session_columns:
                    if not self._check_column_exists('GetLogSessions', column):
                        validation_result['missing_columns'].append(f"GetLogSessions.{column}")
                        validation_result['warnings'].append(f"Column GetLogSessions.{column} missing")
            
            # Check GetLogWorkers columns and ENUM values
            if 'GetLogWorkers' not in validation_result['missing_tables']:
                required_worker_columns = [
                    'GlwWorkerId', 'GlwSessionId', 'GlwPid', 'GlwProvider',
                    'GlwStatus', 'GlwLastHeartbeatAt', 'GlwLeaseUntil'
                ]
                
                for column in required_worker_columns:
                    if not self._check_column_exists('GetLogWorkers', column):
                        validation_result['missing_columns'].append(f"GetLogWorkers.{column}")
                        validation_result['warnings'].append(f"Column GetLogWorkers.{column} missing")
                
                # Check ENUM values for GlwStatus
                try:
                    enum_sql = """
                        SELECT COLUMN_TYPE 
                        FROM information_schema.columns 
                        WHERE table_schema = DATABASE() 
                        AND table_name = 'GetLogWorkers' 
                        AND column_name = 'GlwStatus'
                    """
                    enum_result = self.executor.execute_query(enum_sql)
                    
                    if enum_result.rows:
                        column_type = enum_result.rows[0]['COLUMN_TYPE']
                        self.logger.info(f"GlwStatus column type: {column_type}")
                        
                        # Check if problematic values exist
                        problematic_values = ['processing', 'completed', 'cleaned']
                        for value in problematic_values:
                            if value in column_type:
                                validation_result['enum_mismatches'].append(
                                    f"GlwStatus ENUM includes potentially problematic value: {value}"
                                )
                    
                except Exception as e:
                    validation_result['warnings'].append(f"Could not validate ENUM values: {e}")
            
            return validation_result
            
        except Exception as e:
            validation_result['valid'] = False
            validation_result['errors'].append(f"Schema validation failed: {e}")
            return validation_result
    
    def _check_column_exists(self, table: str, column: str) -> bool:
        """Helper to check if column exists in table."""
        try:
            sql = """
                SELECT 1 FROM information_schema.columns 
                WHERE table_schema = DATABASE() 
                AND table_name = %s AND column_name = %s
            """
            result = self.executor.execute_query(sql, (table, column))
            return len(result.rows) > 0
        except Exception:
            return False
    
    # =============================================================================
    # Alternative: Debug version to understand what's happening
    # =============================================================================
    
    def update_worker_heartbeat_debug(self, worker_id: str) -> bool:
        """
        DEBUG VERSION: Update worker heartbeat with extensive logging.
        
        Use this temporarily to understand why the heartbeat update is failing.
        """
        try:
            if not worker_id or len(worker_id.strip()) == 0:
                self.logger.error("Worker ID cannot be empty")
                return False
            
            # Step 1: Check if worker exists
            check_sql = "SELECT GlwWorkerId, GlwStatus, GlwLastHeartbeatAt, GlwLeaseUntil FROM GetLogWorkers WHERE GlwWorkerId = %s"
            check_result = self.executor.execute_query(check_sql, (worker_id,))
            
            if not check_result.rows:
                self.logger.error(f"DEBUG: Worker {worker_id} does not exist in database")
                return False
            
            worker_info = check_result.rows[0]
            self.logger.info(f"DEBUG: Worker {worker_id} found - Status: {worker_info['GlwStatus']}, LastHeartbeat: {worker_info['GlwLastHeartbeatAt']}")
            
            # Step 2: Try the update with explicit logging
            sql = """
                UPDATE GetLogWorkers 
                SET GlwLastHeartbeatAt = NOW(),
                    GlwLeaseUntil = DATE_ADD(NOW(), INTERVAL 5 MINUTE)
                WHERE GlwWorkerId = %s
            """
            
            self.logger.info(f"DEBUG: Executing heartbeat update for {worker_id}")
            result = self.executor.execute_non_query(sql, (worker_id,))
            self.logger.info(f"DEBUG: Heartbeat update result: {result} rows affected")
            
            # Step 3: Verify the update worked
            verify_sql = "SELECT GlwLastHeartbeatAt, GlwLeaseUntil FROM GetLogWorkers WHERE GlwWorkerId = %s"
            verify_result = self.executor.execute_query(verify_sql, (worker_id,))
            
            if verify_result.rows:
                verify_info = verify_result.rows[0]
                self.logger.info(f"DEBUG: After update - LastHeartbeat: {verify_info['GlwLastHeartbeatAt']}, LeaseUntil: {verify_info['GlwLeaseUntil']}")
            
            success = result > 0
            if success:
                self.logger.debug(f"Updated heartbeat for worker {worker_id}")
            else:
                self.logger.error(f"Heartbeat update returned 0 rows for existing worker {worker_id}")
            
            return success
            
        except Exception as e:
            self.logger.error(f"Worker heartbeat update failed for {worker_id}: {e}")
            return False
    
    # =============================================================================
    # Also fix the concurrent test - check worker creation
    # =============================================================================
    
    def create_worker_for_concurrent_test(self, worker_id: str, session_id: str, provider: str = "NN") -> bool:
        """
        Helper method for concurrent tests to ensure workers are properly created.
        """
        try:
            result = self.insert_worker(
                worker_id=worker_id,
                session_id=session_id,
                provider=provider,
                pid=os.getpid(),
                concurrency_slots=2,
                addresses_per_slot=5
            )
            
            if result > 0:
                # Verify the worker was actually created
                check_sql = "SELECT GlwWorkerId FROM GetLogWorkers WHERE GlwWorkerId = %s"
                check_result = self.executor.execute_query(check_sql, (worker_id,))
                
                created = len(check_result.rows) > 0
                if created:
                    self.logger.info(f"Successfully created worker {worker_id} for concurrent test")
                else:
                    self.logger.error(f"Worker {worker_id} creation returned success but worker not found in database")
                
                return created
            else:
                self.logger.error(f"Worker {worker_id} creation failed")
                return False
                
        except Exception as e:
            self.logger.error(f"Worker creation failed for {worker_id}: {e}")
            return False
        
    def update_worker_heartbeat(self, worker_id: str) -> int:
        """Update worker heartbeat and lease (idempotent success)."""
        if not worker_id:
            raise ValueError("worker_id must be non-empty")
    
        sql = """
            UPDATE GetLogWorkers
               SET GlwLastHeartbeatAt = NOW(),
                   GlwLeaseUntil = DATE_ADD(NOW(), INTERVAL 5 MINUTE)
             WHERE GlwWorkerId = %s
        """
        affected = int(self.executor.execute_non_query(sql, (worker_id,)) or 0)
        if affected > 0:
            return affected
    
        # If 0 rows affected, verify existence and treat as success if the row is there.
        exists_sql = "SELECT 1 FROM GetLogWorkers WHERE GlwWorkerId = %s LIMIT 1"
        exists = self.executor.execute_query(exists_sql, (worker_id,))
        return 1 if exists and getattr(exists, "rows", None) else 0
    
    

    # Place near top of file (module-level or inside the class)
    # App → DB mapping, adjust the 'processing' target to match your actual column (ENUM/VARCHAR) value.

    def update_worker_status(self, worker_id: str, status: str) -> int:
        """
        Update worker status, normalizing to DB-allowed tokens and returning:
          > 0 on success (idempotent: success even if row already had that value),
          0 on failure or missing row.
        """
        # Validate input
        if not worker_id or not status:
            return 0
    
        # Normalize *before* any DB call; ensures db_status is always defined downstream
        db_status = self._normalize_status(status)
        if not db_status:
            # Unknown/unsupported value for your ENUM
            self.logger.error(
                f"update_worker_status rejected invalid status '{status}' "
                f"(allowed={sorted(self.DB_ALLOWED_STATUSES)}) for worker {worker_id}"
            )
            return 0
    
        # Perform the update
        sql = """
            UPDATE GetLogWorkers
               SET GlwStatus = %s,
                   GlwLastHeartbeatAt = NOW()
             WHERE GlwWorkerId = %s
        """
        try:
            affected = self.executor.execute_non_query(sql, (db_status, worker_id)) or 0
            affected = int(affected)
    
            if affected > 0:
                return affected  # updated
    
            # Idempotent fallback: if row exists and already equals target, treat as success
            verify_sql = "SELECT GlwStatus FROM GetLogWorkers WHERE GlwWorkerId = %s LIMIT 1"
            rs = self.executor.execute_query(verify_sql, (worker_id,))
            rows = getattr(rs, "rows", None) if rs else None
            if rows:
                cur = rows[0].get("GlwStatus") if isinstance(rows[0], dict) else rows[0][0]
                if str(cur) == db_status:
                    return 1  # already in desired state -> success
                # Row exists but value differs and UPDATE reported 0 -> treat as failure
                self.logger.warning(
                    f"update_worker_status no-change anomaly for {worker_id}: "
                    f"wanted='{db_status}', current='{cur}'"
                )
                return 0
    
            # Row truly missing
            self.logger.error(f"update_worker_status failed: worker not found: {worker_id}")
            return 0
    
        except Exception as e:
            # Note: db_status is ALWAYS defined if we got here (we validated above)
            self.logger.error(
                f"update_worker_status failed for {worker_id}: {e} (status='{db_status}')"
            )
            return 0
    
    def mark_wps_completed(self, wps_key: int) -> int:
        """Mark WPS as completed and update any assignment rows."""
        wps_sql = """
            UPDATE WalletProcessingState 
               SET WpsStatus = 'completed',
                   WpsProcessingCompleted = NOW(),
                   WpsLastCheckpoint = NOW(),
                   WpsLastUpdated = NOW(),
                   WpsLastError = NULL,
                   WpsErrorMessage = NULL
             WHERE WpsKey = %s
        """
        self.executor.execute_non_query(wps_sql, (wps_key,))
        try:
            waa_sql = """
                UPDATE WorkerAddressAssignments 
                   SET WaaStatus = 'completed',
                       WaaCompletedAt = NOW()
                 WHERE WaaWpsKey = %s
                   AND WaaStatus IN ('assigned','processing')
            """
            self.executor.execute_non_query(waa_sql, (wps_key,))
        except Exception:
            pass
        self.logger.info(f"✅ Marked WPS {wps_key} as completed")
        return 1
    
    def update_wps_completed(self, wps_key: int) -> int:
        """
        Back-compat alias: some callers still use update_wps_completed.
        """
        return self.mark_wps_completed(wps_key)

    def get_contract_abi(self, address: str):
        """Get contract ABI for the given address."""
        try:
            sql = "SELECT CaAbiJson FROM ContractABIs WHERE CaAddress = %s"
            result = self.executor.execute_query(sql, (address,))
            
            if result.rows:
                return result.rows[0]['CaAbiJson']
            return None
            
        except Exception as e:
            self.logger.error(f"Failed to get contract ABI for {address}: {e}")
            return None
        """Get contract ABI for the given address."""
        try:
            sql = "SELECT CaAbiJson FROM ContractABIs WHERE CaAddress = %s"
            result = self.executor.execute_query(sql, (address,))
            
            if result.rows:
                return result.rows[0]['CaAbiJson']
            return None
            
        except Exception as e:
            self.logger.error(f"Failed to get contract ABI for {address}: {e}")
            return None


    def insert_session(self, session_id: str, host: str, args_json: str) -> int:
        """Alias for create_session for backward compatibility."""
        return self.create_session(session_id, host, args_json)

    def get_wps_status_summary(self) -> Dict[str, Any]:
        """Get summary of WPS table status for debugging."""
        try:
            sql = """
                SELECT 
                    WpsStatus,
                    WpsProvider,
                    COUNT(*) as count
                FROM WalletProcessingState 
                GROUP BY WpsStatus, WpsProvider
                ORDER BY WpsStatus, WpsProvider
            """
            result = self.executor.execute_query(sql)
            
            total_sql = "SELECT COUNT(*) as total FROM WalletProcessingState"
            total_result = self.executor.execute_query(total_sql)
            
            return {
                'status_breakdown': result.rows if result and result.rows else [],
                'total_addresses': total_result.rows[0]['total'] if total_result and total_result.rows else 0
            }
            
        except Exception as e:
            self.logger.error(f"Failed to get WPS status summary: {e}")
            return {'status_breakdown': [], 'total_addresses': 0}