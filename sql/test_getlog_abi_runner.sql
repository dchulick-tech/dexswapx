
USE DexSwapx;
select * from GetLogSessions;
select * from GetLogWorkers;
select count(*) from GetTxLogs;
select * from ContractABIs;
select * from WallGtlAddressetProcessingState;

select WpsAddress, WpsStatus, WpsBlocksProcessed, WpsAssignedWorkerId, WpsTotalLogs, WpsApiCallCount,
		WpsAssignedSlot, WpsSlotHeartbeat, WpsSlotLeaseExpiry, WpsLastSuccessfulUpdate, WpsAssignedAt
from WalletProcessingState limit 150;

