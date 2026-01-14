
USE DexSwapx;

-- ============================================================================
-- CHAIN CONFIGURATIONS
-- ============================================================================
INSERT INTO ChainConfig (CcChainId, CcChainName, CcRpcUrl, CcNativeCurrency, CcDexScreenerSlug, CcIsActive) VALUES
(146, 'Sonic', 'https://rpc.sonic.fantom.network/', 'S', 'sonic', TRUE);

-- ============================================================================
-- DATA SOURCES
-- ============================================================================
INSERT INTO DataSources (DsSourceName, DsSourceUrl, DsChainId, DsIsActive, DsFetchIntervalMinutes) VALUES
('DexScreener API', 'https://api.dexscreener.com/latest', NULL, TRUE, 5),
('Live Coin Watch', 'https://api.livecoinwatch.com', NULL, TRUE, 60),
('Sonic Network RPC', 'https://rpc.sonic.fantom.network/', 146, TRUE, 1);


-- ============================================================================
-- INIT TOKENS
-- ============================================================================
INSERT INTO Tokens (TkAddress, TkName, TkSymbol, TkChainId) VALUES 
('0xA04BC7140c26fc9BB1F36B1A604C7A5a88fb0E70', 'SwapX', 'SWPx', 146),
('0x039e2fB66102314Ce7b64Ce5Ce3E5183bc94aD38', 'Wrapped Sonic', 'wS', 146),
('0x05F0c7Ca7B90e3786603108D42cA8DFd28d72075', 'GEMSx Token', 'GEMSx', 146),
('0x29219dd400f2Bf60E5a23d13Be72B486D4038894', 'USD Coin', 'USDC', 146),
('0x6047828dc181963ba44974801FF68e538dA5eaF9', 'Tether USD', 'USDT', 146),
('0xd3DCe716f3eF535C5Ff8d041c1A41C3bd89b97aE', 'Sonic USD', 'scUSD', 146),
('0x3bcE5CB273F0F148010BbEa2470e7b5df84C7812', 'Sonic ETH', 'scETH', 146),
('0xE5DA20F15420aD15DE0fa650600aFc998bbE3955', 'Staked Sonic', 'stS', 146),
('0x50c42dEAcD8Fc9773493ED674b675bE577f2634b', 'Wrapped Ether', 'WETH', 146),
('0x6202B9f02E30E5e1c62Cc01E4305450E5d83b926', 'xUSD Token', 'xUSD', 146),
('0x16af6b1315471Dc306D47e9CcEfEd6e5996285B6', 'xETH Token', 'xETH', 146),
('0xB88fF15ae5f82c791e637b27337909BcF8065270', 'xBTC Token', 'xBTC', 146),
('0x4D85bA8c3918359c78Ed09581E5bc7578ba932ba', 'Staked scUSD', 'stkscUSD', 146),
('0x9fb76f7ce5FCeAA2C42887ff441D46095E494206', 'Wrapped Staked scUSD', 'wstkscUSD', 146),
('0x871A101Dcf22fE4fE37be7B654098c801CBA1c88', 'Beets Sonic', 'beS', 146),
('0x578Ee1ca3a8E1b54554Da1Bf7C583506C4CD11c6', 'Aave Sonic USDC', 'aSonUSDC', 146),
('0xb1e25689D55734FD3ffFc939c4C3Eb52DFf8A794', 'Opera Sonic', 'OS', 146),
('0x6C5E14A212c1C3e4Baf6f871ac9B1a969918c131', 'Aave Sonic wS', 'aSonwS', 146),
('0xf26Ff70573ddc8a90Bd7865AF8d7d70B8Ff019bC', 'Eggs Token', 'EGGS', 146),
('0x5Bff88cA1442c2496f7E475E9e7786383Bc070c0', 'Staked Frax USD', 'sfrxUSD', 146),
('0x3Ec3849C33291a9eF4c5dB86De593EB4A37fDe45', 'Staked Frax ETH', 'sfrxETH', 146),
('0xf1eF7d2D4C0c881cd634481e0586ed5d2871A74B', 'Pendle', 'PENDLE', 146),
('0x4772D2e014F9fC3a820C444e3313968e9a5C8121', 'Yield USD', 'yUSD', 146),
('0xE5Fb2Ed6832deF99ddE57C0b9d9A56537C89121D', 'MetaStreet USD', 'msUSD', 146),
('0x6c9B3A74ae4779da5Ca999371eE8950e8DB3407f', 'Fly Token', 'FLY', 146),
('0x261DFA2528dfa19011F10B168c856E02baaF0eb6', 'Fox Token', 'FOX', 146),
('0xEdF8b632b537d5993Adb5e2E15882CD791c284cB', 'Fantom Bomb', 'fBOMB', 146),
('0xBC0d0650412EF353D672c0Bbd12eFFF90591B251', 'Fantom Sonic', 'FS', 146),
('0xAaAaaAAac311D0572Bffb4772fe985A750E88805', 'Wrapped Meta USD', 'wmetaUSD', 146),
('0xbbbbbbBBbd0aE69510cE374A86749f8276647B19', 'Wrapped Meta Sonic', 'wmetaS', 146),
('0xCb119265AA1195ea363D7A243aD56c73EA42Eb59', 'Sonic USD', 'sonicUSD', 146),
('0x0555E30da8f98308EdB960aa94C0Db47230d2B9c', 'Wrapped Bitcoin', 'WBTC', 146),
('0xBb30e76d9Bb2CC9631F7fC5Eb8e87B5Aff32bFbd', 'Sonic BTC', 'scBTC', 146),
('0x94B999e05D1361A802aD6690c1b1aE3426A4e1a6', 'Fantom Six', 'fSIX', 146),
('0xF97d438BC03aD0F75B83ce5714c9619880B305bc', 'Fiery Token', 'FIERY', 146),
('0xab478cb1c351253d5b76265826EB72b059432EE4', 'Knight Token', 'KNIGHT', 146),
('0x6706Adb93117C0a7235dCBe639E12ed13fa5752f', 'Shield Token', 'SHIELD', 146),
('0x81F44B5F09E3bb302FA22aabf967D8dE0aFA2a41', 'Good Game', 'GG', 146),
('0x61647882acF21792e577a963D320d51e2c8f6194', 'Origin Token', 'OGN', 146),
('0x31E2eed04a62b232DA964A097D8C171584e3C3Bd', 'Oil Token', 'OIL', 146),
('0x38628cb4cc74cbDFB6dDD877B17c1F60fCAE7C2C', 'Bol Token', 'BOL', 146),
('0x43eDD7f3831b08FE70B7555ddD373C8bF65a9050', 'Frax ETH', 'frxETH', 146),
('0x80Eede496655FB9047dd39d9f418d5483ED600df', 'Frax USD', 'frxuSd', 146),
('0x44E23B1F3f4511b3a7e81077Fd9F2858dF1B7579', 'MetaCLB', 'MCLB', 146),
('0xB3804bF38bD170ef65b4De8536d19a8e3600C0A9', 'Hedgehog', 'HOG', 146),
('0x0e899dA2aD0817ed850ce68f7f489688E4D42D9D', 'Golden Hedgehog', 'GHOG', 146),
('0x78a76316F66224CBaCA6e70acB24D5ee5b2Bd2c7', 'Stable Token', 'STBL', 146),
('0x39838b880BA948C49aaB7253f61Ce1e00C30c014', 'Fantom Multi', 'fMULTI', 146),
('0x64445f0aecC51E94aD52d8AC56b7190e764E561a', 'Wrapped Frax', 'WFRAX', 146),
('0x53f753E4B17F4075D6fa2c6909033d224b81e698', 'Silo Finance', 'Silo', 146),
('0x322e1d5384aa4ED66AeCa770B95686271de61dc3', 'Balancer USDC', 'bUSDC-20', 146),
('0x89F0462e56930CfEa4a481C1b9a0d26fA8BD94E6', 'Barren X', 'BRNx', 146),
('0x79bbF4508B1391af3A0F4B30bb5FC4aa9ab0E07C', 'Anonymous', 'Anon', 146),
('0x53a6aBb52B2F968fA80dF6A894e4f1b1020DA975', 'Delta USD', 'dUSD', 146),
('0x614914B028A7D1fD4Fab1E5a53a3E2dF000bcB0e', 'Delta Sonic', 'dS', 146),
('0x97a10beEbB25e0eBfA55Ca0A7d00E37AFe957DEa', 'STTX Token', 'STTX', 146),
('0x17Af1Df44444AB9091622e4Aa66dB5BB34E51aD5', 'THC Token', 'THC', 146),
('0x7A08Bf5304094CA4C7b4132Ef62b5EDc4a3478B7', 'Eco Token', 'ECO', 146),
('0x56192E94434c4fd3278b4Fa53039293fB00DE3DB', 'TYSG Token', 'TYSG', 146),
('0x486B6Fa0419b33a0c7A6e4698c231D7E2f2D5299', 'Moon Token', 'MOON', 146),
('0xD8794eeE1bC5A883d42c737E653a237adb6aCDcc', 'Shiba Token', 'SHIBA', 146),
('0x7F883dA3B0d77978075f7C9c03E1B9F461CA1B8d', 'Woof Token', 'WOOF', 146),
('0x50Bc6e1DfF8039A4b967c1BF507ba5eA13fa18B6', 'Sonic Dog', 'sDOG', 146),
('0x9fDbC3f8Abc05Fa8f3Ad3C17D2F806c1230c4564', 'Goggles Token', 'GOGLZ', 146),
('0x6fB9897896Fe5D05025Eb43306675727887D0B7c', 'Hedgy Token', 'HEDGY', 146),
('0xf6C0094570D974bC8E09ADfA45190c8aF68521c1', 'Bound Token', 'BOUND', 146);


-- =====================================================================================
-- WALLET PROCESSING STATE DATA FROM CSV (94 records)
-- =====================================================================================
INSERT INTO WalletProcessingState (WpsAddress,WpsName,WpsWalletType,WpsSymbol,WpsStatus,WpsLastProcessedBlock,WpsTotalLogs,WpsStartBlock,WpsRetryCount,WpsPriority) VALUES
('0xa04bc7140c26fc9bb1f36b1a604c7a5a88fb0e70', 'Token SWPx', 'token', 'SWPx', 'pending', 0, 0, 1, 0, 50),
('0xAA30F0977620D4d46B3Bb3Cf0794Fe645d576CA3', 'Token veSWPx', 'token', 'veSWPx', 'pending', 0, 0, 1, 0, 50),
('0xc83f364827b9f0d7b27a9c48b2419e4a14e72f78', 'Token xNFT', 'token', 'xNFT', 'pending', 0, 0, 1, 0, 50),
('0x05f0c7ca7b90e3786603108d42ca8dfd28d72075', 'Token GEMSx', 'token', 'GEMSx', 'pending', 0, 0, 1, 0, 50),
('0xbeca246a76942502f61bfe88f60bbc87dafefe80', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x467865e7ce29e7ed8f362d51fd7141117b234b44', 'SwapX / USDC', 'pool', 'SwapX / USDC', 'pending', 0, 0, 1, 0, 100),
('0x9c2a7bb01951be15fe835886188fa13255ef9486', 'SwapX / Wrapped Ether on Sonic', 'pool', 'SwapX / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0x3d67c89ffd3351bdcb6c763444924e61e6771275', 'SwapX / Wrapped BTC', 'pool', 'SwapX / Wrapped BTC', 'pending', 0, 0, 1, 0, 100),
('0x70faf7bbe6aa4efb1762a6cef321ee7db90582fa', 'SwapX / Beets Staked Sonic', 'pool', 'SwapX / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x9cb484fad38d953bc79e2a39bbc93655256f0b16', 'SwapX / Origin Sonic', 'pool', 'SwapX / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xf5d31549b9a1e5b8228f49542684ee97b707840e', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x550c5ffe85c84fa1fd981f0aefa0473f349cebcb', 'SwapX / Wrapped Sonic', 'pool', 'SwapX / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcb30c203dfeea1ec0060085e1fa31f5a2024a9a3', 'BurnX / SwapX', 'pool', 'BurnX / SwapX', 'pending', 0, 0, 1, 0, 100),
('0x5c4b7d607aaf7b5cde9f09b5f03cf3b5c923aeea', 'Wrapped Sonic / USDC', 'pool', 'Wrapped Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xedfa946815c5cdb14bf894aed1542d3049a7be0c', 'SwapX GEMS / Origin Sonic', 'pool', 'SwapX GEMS / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x5ddbef774488cc68266d5f15bfb08eaa7cd513f9', 'Beets Staked Sonic / USDC', 'pool', 'Beets Staked Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xbcdbed4ac295de3ea173469fdb9cf5fd17ecf214', 'Search for Animera / USDC', 'pool', 'Search for Animera / USDC', 'pending', 0, 0, 1, 0, 100),
('0x84ea9fafd41abaec5a53248f79fa05ada0058a96', 'Origin Sonic / USDC', 'pool', 'Origin Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0x3ccee9fd8258e47e16f5274ee539e8bff3d92c38', 'Wrapped BTC / USDC', 'pool', 'Wrapped BTC / USDC', 'pending', 0, 0, 1, 0, 100),
('0x840f694c04f13cacb292fc5278ada34eb94a9671', 'Brunch USD / USDC', 'pool', 'Brunch USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x0d13400cc7c46d77a43957fe614ba58c827dfde6', 'Tether USD / USDC', 'pool', 'Tether USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xdd35c88b1754879ef86bbf3a24f81fcca5eb6b5d', 'Sonic USD / USDC', 'pool', 'Sonic USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xbb8ae5b889243561ac9261f22f592b72250afd1f', 'Sonic USD / USDC', 'pool', 'Sonic USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x370428430503b3b5970ccaf530cbc71d02c3b61a', 'Sonic USD / Origin Sonic', 'pool', 'Sonic USD / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x512aa29adde642ad6ca71b8f8214113c0bf8bcbe', 'Sonic USD / Staked Stream USD', 'pool', 'Sonic USD / Staked Stream USD', 'pending', 0, 0, 1, 0, 100),
('0xfc64bd7c84f7dc1387d6e752679a533f22f6f1db', 'Sonic ETH / Wrapped Sonic', 'pool', 'Sonic ETH / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x77bf14037d3f72c65cbaea92fa3f09f2f8978cbe', 'Frax Ether / Sonic ETH', 'pool', 'Frax Ether / Sonic ETH', 'pending', 0, 0, 1, 0, 100),
('0xd760791b29e7894fb827a94ca433254bb5afb653', 'Beets Staked Sonic / Wrapped Sonic', 'pool', 'Beets Staked Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xec4ee7d6988ab06f7a8daaf8c5fdffde6321be68', 'Wrapped Ether on Sonic / USDC', 'pool', 'Wrapped Ether on Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0xf58fc088c33ad46113940173cb0da3dd08c4aa88', 'Wrapped Ether on Sonic / Wrapped Sonic', 'pool', 'Wrapped Ether on Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xda2fddeb3d654e1f32e2664d8d95c9329e34e5c8', 'Wrapped Ether on Sonic / Sonic ETH', 'pool', 'Wrapped Ether on Sonic / Sonic ETH', 'pending', 0, 0, 1, 0, 100),
('0xa3eb618dd4789f2086deef81c0e2fcb4c2d9b3ba', 'Staked Stream USD / USDC', 'pool', 'Staked Stream USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xb2532a1ea9486544f1e3720b6aa1651e395609b2', 'Aave Sonic USDC / Staked Stream USD', 'pool', 'Aave Sonic USDC / Staked Stream USD', 'pending', 0, 0, 1, 0, 100),
('0x8c51ddb04f4a6caa42992f43618c4d08bf44b6bf', 'Staked Sonic USD / Sonic USD', 'pool', 'Staked Sonic USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x151283befa4301619b1ec2bdaa23a2e49b41d8e7', 'Wrapped stkscUSD / Aave Sonic USDC', 'pool', 'Wrapped stkscUSD / Aave Sonic USDC', 'pending', 0, 0, 1, 0, 100),
('0x85279f76f6ce5bb26f721931ba4e3188cd28ad51', 'Silo Finance Borrowable USDC Deposit, SiloId: 20 / Wrapped stkscUSD', 'pool', 'Silo Finance Borrowable USDC Deposit, SiloId: 20 / Wrapped stkscUSD', 'pending', 0, 0, 1, 0, 100),
('0xed08f5cad599e7f523d6b3fd598005b43aa003bb', 'Wrapped stkscUSD / Sonic USD', 'pool', 'Wrapped stkscUSD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x7dcd97092acac4a4e0a47fe26a81435fac23cc5d', 'Staked msUSD / Wrapped stkscUSD', 'pool', 'Staked msUSD / Wrapped stkscUSD', 'pending', 0, 0, 1, 0, 100),
('0x97fe831cc56da84321f404a300e2be81b5bd668a', 'Beefy Sonic / Origin Sonic', 'pool', 'Beefy Sonic / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x71c59c8a34dd5fae33cf82cebed359f195b3978a', 'Beefy Sonic / USDC', 'pool', 'Beefy Sonic / USDC', 'pending', 0, 0, 1, 0, 100),
('0x18155a5d818f2537dd4205f9e5e8ce6b012cb1cc', 'Aave Sonic USDC / USDC', 'pool', 'Aave Sonic USDC / USDC', 'pending', 0, 0, 1, 0, 100),
('0xa76beaf111bad5dd866fa4835d66b9aa2eb1fdec', 'Origin Sonic / Wrapped Sonic', 'pool', 'Origin Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcfe67b6c7b65c8d038e666b3241a161888b7f2b0', 'Origin Sonic / Wrapped Sonic', 'pool', 'Origin Sonic / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x798b291c430e58a3a9c62cfac2838297ed60bc25', 'Origin Sonic / Beets Staked Sonic', 'pool', 'Origin Sonic / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x39eb1bc6657048f7132dd97ab3cedaafd2bd1236', 'OriginToken / Origin Sonic', 'pool', 'OriginToken / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xd1cb1622a50506f0fddf329cb857a0935c7fbbf9', 'GHOG / Origin Sonic', 'pool', 'GHOG / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x414bd8652882d0f127691e151c589b4518d949bf', 'GOGGLES / Origin Sonic', 'pool', 'GOGGLES / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xc3a185226d594b56d3e5cf52308d07fe972ca769', 'FIERY / Origin Sonic', 'pool', 'FIERY / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x25163aff28810de41df601e7f1519000550386fd', 'Rezerve.money / Origin Sonic', 'pool', 'Rezerve.money / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x784dd93f3c42dcbf88d45e6ad6d3cc20da169a60', 'HOG / Origin Sonic', 'pool', 'HOG / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x9255f31ef9b35d085ced6fe29f9e077eb1f513c6', 'Staked Frax USD / Origin Sonic', 'pool', 'Staked Frax USD / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x5a48c7f8e9d21f10ccda9aa9ccd65698899808bc', 'Pendle / Origin Sonic', 'pool', 'Pendle / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x6feae13b486a225fb2247ccfda40bf8f1dd9d4b1', 'Eggs / Origin Sonic', 'pool', 'Eggs / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x2ab09e10f75965ccc369c8b86071f351141dc0a1', 'Silo Governance Token / Origin Sonic', 'pool', 'Silo Governance Token / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x0666b11a59f02781854e778687ce312d6b306ce4', 'BLACKHOLE / Origin Sonic', 'pool', 'BLACKHOLE / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0x10182785566793b2d0c340be7c0954aadc98a874', 'FantomSonicInu / Origin Sonic', 'pool', 'FantomSonicInu / Origin Sonic', 'pending', 0, 0, 1, 0, 100),
('0xebeec250676833b96505d8e2967215e91c74e477', 'Eggs / Fantom Bomb', 'pool', 'Eggs / Fantom Bomb', 'pending', 0, 0, 1, 0, 100),
('0x7d709a567ba2fdbbb92e94e5fe74b9cbbc590835', 'Staked Frax USD / Frax USD', 'pool', 'Staked Frax USD / Frax USD', 'pending', 0, 0, 1, 0, 100),
('0x07de4ec5fcbc5f0b60f700155c13417d69b548fe', 'Staked Frax USD / USDC', 'pool', 'Staked Frax USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0x8818ad7294962263e7d5fede2fa2e9cfe231ed0d', 'dTRINITY USD / Staked Frax USD', 'pool', 'dTRINITY USD / Staked Frax USD', 'pending', 0, 0, 1, 0, 100),
('0x586c118d62664c5d253272357359a14349219eba', 'Staked Frax Ether / Frax Ether', 'pool', 'Staked Frax Ether / Frax Ether', 'pending', 0, 0, 1, 0, 100),
('0x299490f77551b6b4a16910014b874776fe72dca9', 'Main Street USD / USDC', 'pool', 'Main Street USD / USDC', 'pending', 0, 0, 1, 0, 100),
('0xa346185ed9f61c8067cec9ffeb9d1e1f40268b48', 'Main Street USD / Sonic USD', 'pool', 'Main Street USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0x58663acb260eaa3c2c9813609fcd873db63aca23', 'fly.trade / Beets Staked Sonic', 'pool', 'fly.trade / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x67ca49bb3dc6aaa6617847c105e4934ea187559e', 'Foxify / Wrapped Ether on Sonic', 'pool', 'Foxify / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8f4de95be00e90e82cf387292ec4263ee4a5d5c9', 'Foxify / USDC', 'pool', 'Foxify / USDC', 'pending', 0, 0, 1, 0, 100),
('0xe47f6e1951cf3abf8f5f4e366054597cc3b8cdf3', 'Fantom Bomb / USDC', 'pool', 'Fantom Bomb / USDC', 'pending', 0, 0, 1, 0, 100),
('0x88d6723d94178804cad66a158e46103f11f25a52', 'Fantom Bomb / Wrapped Sonic', 'pool', 'Fantom Bomb / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8452998d652758e344c4aaaa6b50f6430c98d473', 'Wrapped BTC / Wrapped Ether on Sonic', 'pool', 'Wrapped BTC / Wrapped Ether on Sonic', 'pending', 0, 0, 1, 0, 100),
('0xcd531dafd592be3ca9bef79cdb4c0df8a5104b81', 'Sonic BTC / Wrapped Sonic', 'pool', 'Sonic BTC / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb96f401f789271bc14ade2229e6189084805c50c', 'Sonic BTC / Wrapped BTC', 'pool', 'Sonic BTC / Wrapped BTC', 'pending', 0, 0, 1, 0, 100),
('0x9d74f2ef561f4ac212424b9c2b8cf1ef026a4ac1', 'Sonic BTC / USDC', 'pool', 'Sonic BTC / USDC', 'pending', 0, 0, 1, 0, 100),
('0x25ae75fa999e00f5b02d01c94dd2b8070565f1e7', 'BLACKHOLE / Beets Staked Sonic', 'pool', 'BLACKHOLE / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x7432d8e46d1e72f7af15247b36909e3eb6319931', 'BLACKHOLE / Wrapped Sonic', 'pool', 'BLACKHOLE / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x3f74c162e4b2baeba31ac1698feb7c5db3affe4a', 'Frax Ether / Wrapped Frax', 'pool', 'Frax Ether / Wrapped Frax', 'pending', 0, 0, 1, 0, 100),
('0x63a66dd60b0f2812249802477ada8a890a030eca', 'Frax USD / Sonic USD', 'pool', 'Frax USD / Sonic USD', 'pending', 0, 0, 1, 0, 100),
('0xb13f3ba660489f447186518e393b9c96e27af5d5', 'Frax USD / Wrapped Sonic', 'pool', 'Frax USD / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xe36fd664c99ed50e6c6321bccaf22fbcea1ab43d', 'HOG / USDC', 'pool', 'HOG / USDC', 'pending', 0, 0, 1, 0, 100),
('0x4d864c2cfb4c11a2cee4c2d5cbfa318c7b7e14f8', 'Stability / USDC', 'pool', 'Stability / USDC', 'pending', 0, 0, 1, 0, 100),
('0x1d64b681315839c83bf545b7a041f4e5111bee39', 'FUCKMULTI / Wrapped Sonic', 'pool', 'FUCKMULTI / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb73a4d63fa27eb0ded5305c5d4d1ce488edfe2a1', 'HeyAnon / Wrapped Sonic', 'pool', 'HeyAnon / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x6f7c5f531024216cd8156d0b4e271e0c92a8a4e6', 'HeyAnon / USDC', 'pool', 'HeyAnon / USDC', 'pending', 0, 0, 1, 0, 100),
('0xef7c3a862f08491846443029d9f718672ccb026f', 'HeyAnon / Wrapped Sonic', 'pool', 'HeyAnon / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xb1c1a961a6619289f035a5ea413f8dcc53433061', 'dTRINITY USD / dTRINITY S', 'pool', 'dTRINITY USD / dTRINITY S', 'pending', 0, 0, 1, 0, 100),
('0x0373eb61c0a7d225b62a9d1db571b39c4952f0f8', 'dTRINITY S / Beets Staked Sonic', 'pool', 'dTRINITY S / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0xd6bf90dafbaf0b9f069d4e11091bd619410618c3', 'dTRINITY S / Beets Staked Sonic', 'pool', 'dTRINITY S / Beets Staked Sonic', 'pending', 0, 0, 1, 0, 100),
('0x775e672e00a7845449e238d7de6df1ad578c2d0e', 'Tin Hat Cat / Wrapped Sonic', 'pool', 'Tin Hat Cat / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x03281b6f11d943157a973cdb6b39b747501bdbba', 'SonicEco / Wrapped Sonic', 'pool', 'SonicEco / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x24f5cd888057a721f1acd7cba1afa7a8384c3e12', 'ThankYouSonicGod / Wrapped Sonic', 'pool', 'ThankYouSonicGod / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x8218825e5964e17d872adcefa4c72d73c0d44021', 'Moon Bay / Wrapped Sonic', 'pool', 'Moon Bay / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x61974f520630b11e2af36e2c92cf0c0920dd487a', 'Muttski / Wrapped Sonic', 'pool', 'Muttski / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xbf23e7fc58b7094d17fe52ef8bde979aa06b8916', 'sDOG / Wrapped Sonic', 'pool', 'sDOG / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xe6aa7ca47ddb6203e71d4d1497959da51f87aa98', 'GOGGLES / Wrapped Sonic', 'pool', 'GOGGLES / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0x4e541a6184a60a4f68853f1b4a68c50867cc27da', 'Farm / GOGGLES', 'pool', 'Farm / GOGGLES', 'pending', 0, 0, 1, 0, 100),
('0x36e0c9ee4da91101b6509586b820190015e9114f', 'HEDGY the hedgehog / Wrapped Sonic', 'pool', 'HEDGY the hedgehog / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100),
('0xca9391b2fe9fa37595053e0125c442793b9c019a', 'HEDGY the hedgehog / Wrapped Sonic', 'pool', 'HEDGY the hedgehog / Wrapped Sonic', 'pending', 0, 0, 1, 0, 100);

INSERT INTO EventHeuristics (EhTopic0, EhEventName, EhQueue, EhHasAddr, EhLikelyWallet, EhNote) VALUES
(UNHEX('ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef'), 'Transfer', 10, 1, 1, 'ERC20/ERC721 Transfer event'),
(UNHEX('d78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822'), 'Swap', 10, 1, 1, 'Uniswap V2 Swap event'),
(UNHEX('4c209b5fc8ad50758f13e2e1088ba56a560dff690a1c6fef26394f4c03821c4f'), 'Mint', 10, 1, 1, 'Uniswap V2 Mint (LP add)'),
(UNHEX('dccd412f0b1252819cb1fd330b93224ca42612892bb3f4f789976e6d81936496'), 'Burn', 10, 1, 1, 'Uniswap V2 Burn (LP remove)'),
(UNHEX('e1fffcc4923d04b559f4d29a8bfc6cda04eb5b0d3c460751c2402c5c5cc9109c'), 'Deposit', 10, 1, 1, 'WETH Deposit (wrap ETH)'),
(UNHEX('7fcf532c15f0a6db0bd6d0e038bea71d30d808c7d98cb3bf7268a95bf5081b65'), 'Withdrawal', 10, 1, 1, 'WETH Withdrawal (unwrap to ETH)'),
(UNHEX('8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925'), 'Approval', 20, 1, 0, 'ERC20 Approval (often contracts)'),
(UNHEX('1c411e9a96e071241c2f21f7726b17ae89e3cab4c78be50e062b03a9fffbbad1'), 'Sync', 20, 0, 0, 'Uniswap V2 Sync (skip for wallets)'),
(UNHEX('0d3648bd0f6ba80134a33ba9275ac585d9d315f0ad8355cddefde31afa28d0e9'), 'PairCreated', 20, 1, 0, 'Uniswap V2 Factory pair creation'),
(UNHEX('c42079f94a6350d7e6235f29174924f928cc2ac818eb64fed8004e115fbcca67'), 'SwapV3', 10, 1, 1, 'Uniswap V3 Swap'),
(UNHEX('7a53080ba414158be7ec69b987b5fb7d07dee101fe85488f0853ae16239d0bde'), 'MintV3', 10, 1, 1, 'Uniswap V3 Mint (LP)'),
(UNHEX('0c396cd989a39f4459b5fa1aed6a9a8dcdbc45908acfd67e028cd568da98982c'), 'BurnV3', 10, 1, 1, 'Uniswap V3 Burn (LP)'),
(UNHEX('70935338e69775456a85ddef226c395fb668b63fa0115f5f20610b388e6ca9c0'), 'CollectV3', 10, 1, 1, 'Uniswap V3 Collect fees'),
(UNHEX('3067048beee31b25b2f1681f88dac838c8bba36af25bfb2b7cf7473a5847e35f'), 'IncreaseLiquidity', 20, 0, 0, 'Uniswap V3 NFT LP increase (need owner)'),
(UNHEX('26f6a048ee9138f2c0ce266f322cb99228e8d619ae2bff30c67f8dcf9d2377b4'), 'DecreaseLiquidity', 20, 0, 0, 'Uniswap V3 NFT LP decrease (need owner)'),
(UNHEX('40d0efd1a53d60ecbf40971b9daf7dc90178c3aadc7aab1765632738fa8b8f01'), 'CollectNFT', 10, 1, 1, 'Uniswap V3 NFT position collect')
ON DUPLICATE KEY UPDATE 
    EhEventName = VALUES(EhEventName),
    EhQueue = VALUES(EhQueue), 
    EhHasAddr = VALUES(EhHasAddr), 
    EhLikelyWallet = VALUES(EhLikelyWallet), 
    EhNote = VALUES(EhNote);


INSERT INTO FunctionHeuristics 
    (FhSelector, FhName, FhSignature, FhParamCount, FhHasRecipient, FhRecipientPos, FhIsRouterLike, FhLikelyWallet, FhNote, FhQueue)
VALUES
    -- Uniswap V2 Router
    (UNHEX('38ed1739'), 'swapExactTokensForTokens', 'swapExactTokensForTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap exact tokens', 20),
    (UNHEX('8803dbee'), 'swapTokensForExactTokens', 'swapTokensForExactTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap for exact tokens', 20),
    (UNHEX('e8e33700'), 'addLiquidity', 'addLiquidity(address,address,uint256,uint256,uint256,uint256,address,uint256)', 8, 1, '[6]', 1, 1, 'UniswapV2: Add liquidity', 20),
    (UNHEX('baa2abde'), 'removeLiquidity', 'removeLiquidity(address,address,uint256,uint256,uint256,address,uint256)', 7, 1, '[5]', 1, 1, 'UniswapV2: Remove liquidity', 20),

    -- Uniswap V3 Router (exact* families)
    (UNHEX('04e45aaf'), 'exactInputSingle', 'exactInputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactInputSingle (recipient at tuple[3])', 20),
    (UNHEX('b858183f'), 'exactInput', 'exactInput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactInput (recipient)', 20),
    (UNHEX('f28c0498'), 'exactOutputSingle', 'exactOutputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactOutputSingle', 20),
    (UNHEX('5023b4df'), 'exactOutput', 'exactOutput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactOutput', 20),

    -- NonfungiblePositionManager (V3 LP)
    (UNHEX('88316456'), 'mint', 'mint((address,address,uint24,int24,int24,uint256,uint256,uint256,uint256,address,uint256))', 1, 1, '[9]', 1, 1, 'V3 NFPM: mint position', 20),
    (UNHEX('0c49ccbe'), 'increaseLiquidity', 'increaseLiquidity((uint256,uint256,uint256,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: increaseLiquidity', 20),
    (UNHEX('0b26089c'), 'decreaseLiquidity', 'decreaseLiquidity((uint256,uint128,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: decreaseLiquidity', 20),
    (UNHEX('fc6f7865'), 'collect', 'collect((uint256,address,uint128,uint128))', 1, 1, '[1]', 1, 1, 'V3 NFPM: collect fees', 20),

    -- Common helper/multicall
    (UNHEX('5ae401dc'), 'multicall', 'multicall(bytes[])', 1, 0, NULL, 1, 0, 'Router facade: multicall', 20),

    -- ERC20 / approvals / permits
    (UNHEX('a9059cbb'), 'transfer', 'transfer(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: transfer', 20),
    (UNHEX('23b872dd'), 'transferFrom', 'transferFrom(address,address,uint256)', 3, 1, '[1]', 0, 1, 'ERC20: transferFrom (recipient=to)', 20),
    (UNHEX('095ea7b3'), 'approve', 'approve(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: approve (spender can be infra)', 20),
    (UNHEX('d505accf'), 'permit', 'permit(address,address,uint256,uint256,uint8,bytes32,bytes32)', 7, 1, '[1]', 0, 1, 'EIP-2612 permit (spender at idx 1)', 20)
ON DUPLICATE KEY UPDATE
    FhName = VALUES(FhName),
    FhSignature = VALUES(FhSignature),
    FhParamCount = VALUES(FhParamCount),
    FhHasRecipient = VALUES(FhHasRecipient),
    FhRecipientPos = VALUES(FhRecipientPos),
    FhIsRouterLike = VALUES(FhIsRouterLike),
    FhLikelyWallet = VALUES(FhLikelyWallet),
    FhNote = VALUES(FhNote);


INSERT INTO ProcessingGates (PgKeyID, PgKeyValue)
VALUES ('abi_ready','0')
ON DUPLICATE KEY UPDATE PgKeyValue=VALUES(PgKeyValue);-- ============================================================================
-- ALERT RULES INITIAL DATA
-- ============================================================================

USE DexSwapx;

-- ============================================================================
-- DEFAULT ALERT RULES
-- ============================================================================
INSERT INTO AlertRules (ArRuleName, ArDescription, ArRuleType, ArMetricName, ArThresholdValue, ArComparisonOperator, ArIsActive, ArActions) VALUES

-- TVL Alerts
('High TVL Alert', 'Alert when pool TVL exceeds $10M', 'threshold', 'PoTvl', 10000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Very High TVL Alert', 'Alert when pool TVL exceeds $50M', 'threshold', 'PoTvl', 50000000, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Low TVL Warning', 'Warning when pool TVL drops below $1000', 'threshold', 'PoTvl', 1000, '<', TRUE, '{"email": false, "slack": false, "webhook": false}'),

-- Price Movement Alerts
('Price Spike Alert', 'Alert when token price increases >50% in 1h', 'change_percentage', 'TkPriceUsd', 50, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('Major Price Drop', 'Alert when token price drops >30% in 1h', 'change_percentage', 'TkPriceUsd', -30, '<', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Extreme Price Movement', 'Alert for extreme price movements >100%', 'change_percentage', 'TkPriceUsd', 100, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Volume Alerts
('Volume Surge Alert', 'Alert when pool volume increases >200% in 24h', 'change_percentage', 'PoVolume24h', 200, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('High Volume Alert', 'Alert when daily volume exceeds $1M', 'threshold', 'PoVolume24h', 1000000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Volume Spike 5min', 'Alert for sudden 5-minute volume spikes', 'threshold', 'PoVolume5m', 100000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- APR/Yield Alerts
('High APR Alert', 'Alert when pool APR exceeds 100%', 'threshold', 'PoApr', 100, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Extreme APR Alert', 'Alert when pool APR exceeds 500% (potential risk)', 'threshold', 'PoApr', 500, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Suspicious APR', 'Alert for extremely high APR (>1000%)', 'threshold', 'PoApr', 1000, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Live Coin Watch Sync Alerts
('LCW Sync Failure', 'Alert when LCW sync fails for >10 tokens', 'threshold', 'lcw_sync_failures', 10, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('LCW Sync Delay', 'Alert when LCW sync is delayed >2 hours', 'threshold', 'lcw_sync_delay_hours', 2, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('LCW Data Stale', 'Alert when significant portion of LCW data is stale', 'threshold', 'lcw_stale_percentage', 30, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),

-- System Health Alerts
('System Error Rate', 'Alert when error rate exceeds 5%', 'threshold', 'error_rate_percent', 5, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('High Error Count', 'Alert when unresolved errors exceed 50', 'threshold', 'unresolved_errors', 50, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Performance Degradation', 'Alert when average response time exceeds 5000ms', 'threshold', 'avg_response_time_ms', 5000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Low Cache Hit Rate', 'Alert when cache hit rate drops below 80%', 'threshold', 'cache_hit_rate', 80, '<', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- New Token/Pool Detection
('New High-Value Token', 'Alert when new token with market cap >$10M is detected', 'threshold', 'TkMarketCap', 10000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('New High-TVL Pool', 'Alert when new pool with TVL >$1M is detected', 'threshold', 'PoTvl', 1000000, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Suspicious New Token', 'Alert for new tokens with extreme price movements', 'change_percentage', 'TkPriceChange24h', 500, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Transaction Activity Alerts
('High Transaction Activity', 'Alert when pool transactions exceed 1000 in 24h', 'threshold', 'PoTxCount24h', 1000, '>', TRUE, '{"email": false, "slack": false, "webhook": false}'),
('Unusual Buy/Sell Ratio', 'Alert when buy/sell ratio is extremely skewed', 'custom', 'buy_sell_ratio', 10, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Large Transaction Alert', 'Alert for individual transactions >$100k', 'threshold', 'transaction_amount_usd', 100000, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),

-- Address Validation Alerts
('Invalid Address Detected', 'Alert when invalid addresses are detected', 'custom', 'invalid_addresses', 1, '>', TRUE, '{"email": false, "slack": true, "webhook": false}'),
('Address Cleaning Required', 'Alert when many addresses need cleaning', 'threshold', 'addresses_to_clean', 100, '>', TRUE, '{"email": false, "slack": false, "webhook": false}'),

-- DEX-Specific Alerts
('New DEX Integration', 'Alert when pools from new DEX are detected', 'custom', 'new_dex_detected', 1, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),
('DEX Performance Issue', 'Alert when specific DEX shows performance issues', 'custom', 'dex_error_rate', 20, '>', TRUE, '{"email": true, "slack": true, "webhook": false}'),

-- Risk Management Alerts
('High Risk Pool Alert', 'Alert when pool risk score exceeds 8', 'threshold', 'PoRiskScore', 8, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Low Quality Pool', 'Alert when pool quality score drops below 3', 'threshold', 'PoQualityScore', 3, '<', TRUE, '{"email": false, "slack": false, "webhook": false}'),
('Potential Scam Token', 'Alert for tokens flagged as potential scams', 'threshold', 'TkIsScam', 1, '=', TRUE, '{"email": true, "slack": true, "webhook": true}'),

-- Market Anomaly Alerts
('Flash Crash Detection', 'Alert for rapid, large price drops across multiple tokens', 'anomaly', 'market_crash_indicator', 5, '>', TRUE, '{"email": true, "slack": true, "webhook": true}'),
('Unusual Market Activity', 'Alert for unusual patterns in trading activity', 'anomaly', 'market_anomaly_score', 0.8, '>', TRUE, '{"email": true, "slack": false, "webhook": false}'),
('Liquidity Drain Alert', 'Alert when pool liquidity drops rapidly', 'change_percentage', 'PoLiquidityUsd', -50, '<', TRUE, '{"email": true, "slack": true, "webhook": true}');
