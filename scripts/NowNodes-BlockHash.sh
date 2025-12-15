
 curl -X POST "https://ftm-sonic.nownodes.io"   -H "Content-Type: application/json"   -H "api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e" \
 -d '[{"jsonrpc": "2.0", "method": "eth_getTransactionByHash", "params": ["0xff08600947bb356f4ed45cd8efe967375c224d146fdea14884fc87ab92a3d0f3"], "id": 1}, 
     {"jsonrpc": "2.0", "method": "eth_getTransactionByHash", "params": ["0x9765270e4389a0ea7d2b1ef5083e5d8d1b19739e073b2eb70b00706e4bf2f3c3"], "id": 2}]' 

