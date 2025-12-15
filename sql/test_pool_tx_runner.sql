use DexSwapx;
select * from SystemEvents;
select * from SELECT
  w.WpsKey, w.WpsProvider, w.WpsAddress,
  w.WpsLastProcessedBlock, w.WpsTotalLogs,
  COUNT(g.GtlKey) AS GetTxLogsRows
FROM WalletProcessingState w
LEFT JOIN GetTxLogs g
  ON g.GtlAddress = w.WpsAddress
GROUP BY 1,2,3,4,5
ORDER BY 2,1; order by WpsStatus desc, WpsLastProcessedBlock desc ;

select 'WalletProcessingState', sum(WpsTotalLogs) from WalletProcessingState
UNION
select 'PairTransactionsLogs', count(*) from PairTransactionsLogs
UNION
select 'Block Processed', sum(WpsLastProcessedBlock) from WalletProcessingState;
select WpsName, WpsEndBlock - WpsLastProcessedBlock 
   from WalletProcessingState 
   where WpsEndBlock > 0 AND WpsLastProcessedBlock > 0
   ORDER BY WpsEndBlock - WpsLastProcessedBlock;
select WpsName, WpsEndBlock - WpsLastProcessedBlock 
   from WalletProcessingState 
   where (WpsEndBlock - WpsLastProcessedBlock) = 0;

select * from WalletProcessingState ;
select WpsAddress, WpsStatus, WpsSessionId from WalletProcessingState;
-- delete from WalletProcessingState where WpsWalletType = 'token' and WpsKey > 5;
-- select * from WalletProcessingState where WpsWalletType = 'token';
-- -delete from PairTransactionsLogs;
-- -delete from WalletProcessingState;
-- delete from ProcessingPerformanceLog where PplRunnerName = 'pool_tx_runner';

select WpsAddress from WalletProcessingState where WpsLastProcessedBlock > 0;