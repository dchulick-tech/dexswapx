-- FK-safe reset for a tiny smoke test
SET FOREIGN_KEY_CHECKS=0;

-- Child tables first
TRUNCATE TABLE WalletValidation;
TRUNCATE TABLE WalletInteractions;
TRUNCATE TABLE ExtractedWallets;
TRUNCATE TABLE DecodedLogs;
TRUNCATE TABLE EventSignatureMap;
TRUNCATE TABLE WorkerAddressAssignments;

-- Core processing / cache
TRUNCATE TABLE SideCarProcess;
TRUNCATE TABLE Transactions;

-- Heuristics & facts (OPTIONAL: skip truncating Facts if you won't repopulate them)
TRUNCATE TABLE EventHeuristics;
TRUNCATE TABLE FunctionHeuristics;
-- COMMENT OUT the next two if you are not immediately running indexers:
-- TRUNCATE TABLE EventSignatureFacts;
-- TRUNCATE TABLE FunctionSignatureFacts;

-- Address classifications / exclusions (optional to keep)
TRUNCATE TABLE AddressDirectory;
TRUNCATE TABLE ExcludedAddresses;

-- Block-level caches
TRUNCATE TABLE Blocks;
TRUNCATE TABLE BlockFetch;
-- If you created BlockTx (optional normalized cache), clear it too:
-- TRUNCATE TABLE BlockTx;

-- Scheduling / ordering
TRUNCATE TABLE BlockOrder;
TRUNCATE TABLE ProcessingGates;

-- Optional auxiliaries if present
-- TRUNCATE TABLE ProviderCooldown;
-- TRUNCATE TABLE ProcessingHealthStats;
-- TRUNCATE TABLE ErrorLog;
-- TRUNCATE TABLE SystemEvents;

SET FOREIGN_KEY_CHECKS=1;

-- Re-seed Event Heuristics (as you had)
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
(UNHEX('40d0efd1a53d60ecbf40971b9daf7dc90178c3aadc7aab1765632738fa8b8f01'), 'CollectNFT', 10, 1, 1, 'Uniswap V3 NFT position collect'),
(UNHEX('8d83e324303a2f547eb8572fb6b42fb04620c4a95f09c9a1c8c6e5ac8f4624ed'), 'Mint_Sonic', 10, 1, 1, 'Sonic: Mint liquidity or token issuance'),
(UNHEX('5e2aa66efd74cce82b21852e317e5490d9ecc9e6bb953ae24d90851258cc2f5c'), 'Burn_Sonic', 10, 1, 1, 'Sonic: Burn liquidity or token withdrawal'),
(UNHEX('ff04ccafc360e16b67d682d17bd9503c4c6b9a131f6be6325762dc9ffc7de624'), 'Swap_Sonic', 10, 1, 1, 'Sonic: Swap tokens (sender/to wallet addresses)'),
(UNHEX('7f26b83ff96e1f2b6a682f133852f6798a09c465da95921460cefb3847402498'), 'ERC721.Transfer', 1, 1, 10, 'Sonic: Swap Reward payout veNFT'),
(UNHEX('c3d58168c5ae7397731d063d5bbf3d657854427343f4c083240f7aacaa2d0f62'), 'ERC1155.TransferSingle', 1, 1, 10, 'Sonic: Swap NFT single Transfer'),
(UNHEX('4a39dc06d4c0dbc64b70b04d0ede27c94f1f5aeb1b4a2a39e6f8b9c4c3b6d02b'), 'ERC1155.TransferBatch', 1, 1, 10, 'Sonic: Swap NFT Transfer')
ON DUPLICATE KEY UPDATE 
    EhEventName = VALUES(EhEventName),
    EhQueue = VALUES(EhQueue), 
    EhHasAddr = VALUES(EhHasAddr), 
    EhLikelyWallet = VALUES(EhLikelyWallet), 
    EhNote = VALUES(EhNote);

-- ABI barrier: set to 1 if you are NOT running indexers before the smoke test.
INSERT INTO ProcessingGates (PgKeyID, PgKeyValue)
VALUES ('abi_ready','1')
ON DUPLICATE KEY UPDATE PgKeyValue=VALUES(PgKeyValue);

-- Function heuristics (as you had) …
INSERT INTO FunctionHeuristics 
    (FhSelector, FhName, FhSignature, FhParamCount, FhHasRecipient, FhRecipientPos, FhIsRouterLike, FhLikelyWallet, FhNote, FhQueue)
VALUES
    (UNHEX('38ed1739'), 'swapExactTokensForTokens', 'swapExactTokensForTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap exact tokens', 20),
    (UNHEX('8803dbee'), 'swapTokensForExactTokens', 'swapTokensForExactTokens(uint256,uint256,address[],address,uint256)', 5, 1, '[3]', 1, 1, 'UniswapV2: Swap for exact tokens', 20),
    (UNHEX('e8e33700'), 'addLiquidity', 'addLiquidity(address,address,uint256,uint256,uint256,uint256,address,uint256)', 8, 1, '[6]', 1, 1, 'UniswapV2: Add liquidity', 20),
    (UNHEX('baa2abde'), 'removeLiquidity', 'removeLiquidity(address,address,uint256,uint256,uint256,address,uint256)', 7, 1, '[5]', 1, 1, 'UniswapV2: Remove liquidity', 20),
    (UNHEX('04e45aaf'), 'exactInputSingle', 'exactInputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactInputSingle (recipient at tuple[3])', 20),
    (UNHEX('b858183f'), 'exactInput', 'exactInput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactInput (recipient)', 20),
    (UNHEX('f28c0498'), 'exactOutputSingle', 'exactOutputSingle((address,address,uint24,address,uint256,uint256,uint256,uint160))', 1, 1, '[3]', 1, 1, 'V3Router: exactOutputSingle', 20),
    (UNHEX('5023b4df'), 'exactOutput', 'exactOutput((bytes,address,uint256,uint256))', 1, 1, '[1]', 1, 1, 'V3Router: exactOutput', 20),
    (UNHEX('88316456'), 'mint', 'mint((address,address,uint24,int24,int24,uint256,uint256,uint256,uint256,address,uint256))', 1, 1, '[9]', 1, 1, 'V3 NFPM: mint position', 20),
    (UNHEX('0c49ccbe'), 'increaseLiquidity', 'increaseLiquidity((uint256,uint256,uint256,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: increaseLiquidity', 20),
    (UNHEX('0b26089c'), 'decreaseLiquidity', 'decreaseLiquidity((uint256,uint128,uint256,uint256,uint256))', 1, 0, NULL, 1, 0, 'V3 NFPM: decreaseLiquidity', 20),
    (UNHEX('fc6f7865'), 'collect', 'collect((uint256,address,uint128,uint128))', 1, 1, '[1]', 1, 1, 'V3 NFPM: collect fees', 20),
    (UNHEX('5ae401dc'), 'multicall', 'multicall(bytes[])', 1, 0, NULL, 1, 0, 'Router facade: multicall', 20),
    (UNHEX('a9059cbb'), 'transfer', 'transfer(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: transfer', 20),
    (UNHEX('23b872dd'), 'transferFrom', 'transferFrom(address,address,uint256)', 3, 1, '[1]', 0, 1, 'ERC20: transferFrom (recipient=to)', 20),
    (UNHEX('095ea7b3'), 'approve', 'approve(address,uint256)', 2, 1, '[0]', 0, 1, 'ERC20: approve (spender can be infra)', 20),
    (UNHEX('d505accf'), 'permit', 'permit(address,address,uint256,uint256,uint8,bytes32,bytes32)', 7, 1, '[1]', 0, 1, 'EIP-2612 permit (spender at idx 1)', 20)
ON DUPLICATE KEY UPDATE
    FhName = VALUES(FhName),
    FhSignature =
    VALUES(FhSignature),
    FhParamCount = VALUES(FhParamCount),
    FhHasRecipient = VALUES(FhHasRecipient),
    FhRecipientPos = VALUES(FhRecipientPos),
    FhIsRouterLike = VALUES(FhIsRouterLike),
    FhLikelyWallet = VALUES(FhLikelyWallet),
    FhNote = VALUES(FhNote);

-- Load 10 rows into SideCarProcess from GetTxLogs (adjust proc args as needed)
CALL sp_load_sidecar_from_gtl(100000, 1, 100000);

-- Quick check
SELECT * FROM SideCarProcess;
