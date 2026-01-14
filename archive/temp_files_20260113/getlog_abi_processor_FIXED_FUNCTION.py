    async def _create_session_workers(self):
        """Create workers WITHOUT pre-assignment (let atomic slot assignment handle it)."""
        try:
            # Initialize _worker_ids if not already done (defensive programming)
            if not hasattr(self, '_worker_ids'):
                self._worker_ids = []

            max_workers = int(self.config.get("ga_max_workers", 5))
            nn_w = int(self.nn_weight or 0)
            ay_w = int(self.ay_weight or 0)
            total_w = max(nn_w + ay_w, 1)
    
            # proportional allocation that sums to max_workers
            nn_workers = round(max_workers * nn_w / total_w) if nn_w else 0
            ay_workers = max_workers - nn_workers if ay_w else 0
    
            # ensure at least 1 worker if a provider has nonzero weight
            if nn_w > 0 and nn_workers == 0:
                nn_workers, ay_workers = 1, max(0, max_workers - 1)
            if ay_w > 0 and ay_workers == 0 and max_workers - nn_workers > 0:
                ay_workers = 1
                nn_workers = max(0, max_workers - 1)
    
            workers = []            
            workers_created = 0
    
            # AY first or NN first doesn't matter; both get appended to the same list
            if ay_workers:
                for i in range(ay_workers):
                    worker_id = f"AY-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1
    
            if nn_workers:
                for i in range(nn_workers):
                    worker_id = f"NN-{i:02d}"
                    if self.create_enhanced_worker(worker_id):
                        workers.append(worker_id)
                        workers_created += 1
            
            # persist and report
            self._worker_ids = workers
            self._workers_created = True  # Mark workers as created                        
            self.logger.info(f"✅ Created {workers_created} workers")
        
            # DISABLED: Pre-assignment conflicts with atomic slot assignment
            # The bulk_assign_batches() marks addresses as "processing" which prevents
            # the later assign_exclusive_addresses_to_slot() from claiming them.
            # Let each slot claim its own addresses atomically instead.
            
            # COMMENTED OUT - DO NOT USE:
            # address_per_slot = int(self.config.get("ga_getlog_address_number", 2))
            # slots_per_worker = int(self.config.get("ga_parallel_requests_per_worker", 2))
            # per_slot_limit   = int(self.config.get("ga_getlog_address_number", 5))
            # lease_seconds = int(self.config.get("ga_worker_timeout_sec", 120))
            # 
            # summary = self.crud.bulk_assign_batches(
            #     session_id=self.session_id,
            #     provider=self.provider,
            #     worker_ids=workers,
            #     slots_per_worker=slots_per_worker,
            #     addr_per_slot=address_per_slot,
            #     lease_seconds=lease_seconds,
            # )
            # self.logger.info(
            #     f"Pre-assigned {summary.get('assigned', 0)} addresses "
            #     f"across {len(workers) * slots_per_worker} slots "
            #     f"(avg ~{summary.get('avg_per_slot', 0):.2f}/slot)"
            # )
            
            # NEW: Log that we're using atomic assignment instead
            slots_per_worker = int(self.config.get("ga_parallel_requests_per_worker", 2))
            self.logger.info(
                f"✅ Workers created: {workers_created} workers × {slots_per_worker} slots each "
                f"= {workers_created * slots_per_worker} total slots"
            )
            self.logger.info("✅ Using atomic slot assignment (no pre-assignment)")
        
            return workers
        
        except Exception as e:
            self.logger.error(f"❌ Worker creation failed: {e}")
            # Ensure _worker_ids is at least an empty list even on failure
            if not hasattr(self, '_worker_ids'):
                self._worker_ids = []
            raise
