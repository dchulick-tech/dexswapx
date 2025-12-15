delete from PoolLinks;
delete from PoolImages ;
delete from Pools;


delete from TokenPriceHistory;
delete from TokenImages;
delete from TokenSocialLinks;
delete from  LiveCoinWatchData;
update Tokens set TkIsLcw = True;
