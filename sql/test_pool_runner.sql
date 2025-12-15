SELECT * FROM DexSwapx.Tokens;
SELECT * FROM DexSwapx.TokenPriceHistory;
SELECT * FROM DexSwapx.TokenImages;
SELECT * FROM DexSwapx.TokenSocialLinks;
SELECT * FROM DexSwapx.Pools;
SELECT * FROM DexSwapx.PoolLinks;
SELECT * FROM DexSwapx.PoolImages;
SELECT * FROM DexSwapx.LiveCoinWatchData;
select * from DexSwapx.SystemEvents;
SELECT * FROM  DexSwapx.SystemLogs;
SELECT * FROM  DexSwapx.ProcessingPerformanceLog;
SELECT * FROM  DexSwapx.ProcessingStatistics;
select * from DexSwapx.LiveCoinWatchData;
SELECT 'DexSwapx.Tokens' AS table_name, COUNT(*) AS row_count FROM DexSwapx.Tokens
UNION ALL
SELECT 'DexSwapx.TokenPriceHistory', COUNT(*) FROM DexSwapx.TokenPriceHistory
UNION ALL
SELECT 'DexSwapx.TokenImages', COUNT(*) FROM DexSwapx.TokenImages
UNION ALL
SELECT 'DexSwapx.TokenSocialLinks', COUNT(*) FROM DexSwapx.TokenSocialLinks
UNION ALL
SELECT 'DexSwapx.Pools', COUNT(*) FROM DexSwapx.Pools
UNION ALL
SELECT 'DexSwapx.PoolLinks', COUNT(*) FROM DexSwapx.PoolLinks
UNION ALL
SELECT 'DexSwapx.PoolImages', COUNT(*) FROM DexSwapx.PoolImages
UNION ALL
SELECT 'DexSwapx.LiveCoinWatchData', COUNT(*) FROM DexSwapx.LiveCoinWatchData
UNION ALL
SELECT 'DexSwapx.SystemEvents', COUNT(*) FROM DexSwapx.SystemEvents
UNION ALL
SELECT 'DexSwapx.SystemLogs', COUNT(*) FROM  DexSwapx.SystemLogs
UNION ALL
SELECT 'DexSwapx.ProcessingPerformanceLog', COUNT(*) FROM  DexSwapx.ProcessingPerformanceLog
UNION ALL
SELECT 'DexSwapx.ProcessingStatistics', COUNT(*) FROM  DexSwapx.ProcessingStatistics
ORDER BY table_name;

