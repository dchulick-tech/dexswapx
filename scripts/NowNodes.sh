curl -X POST "https://ftm-sonic.nownodes.io" \
  -H "Content-Type: application/json" \
  -H "api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e" \
  -d '{
    "jsonrpc": "2.0",
    "method": "eth_getLogs",
    "params": [{
      "fromBlock": "0x27F1779",
      "toBlock": "0x27F2789",
      "address": [ "0xA04BC7140c26fc9BB1F36B1A604C7A5a88fb0E70", "0xbcdbed4ac295de3ea173469fdb9cf5fd17ecf214", "0x3ccee9fd8258e47e16f5274ee539e8bff3d92c38", "0x70faf7bbe6aa4efb1762a6cef321ee7db90582fa", "0x840f694c04f13cacb292fc5278ada34eb94a9671", "0xedfa946815c5cdb14bf894aed1542d3049a7be0c" 
      ]
    }],
    "id": 1
  }'
curl -X POST "https://ftm-sonic.nownodes.io" \
  -H "Content-Type: application/json" \
  -H "api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e" \
  -d '{
    "jsonrpc": "2.0",
    "method": "eth_blockNumber",
    "params": [],
    "id": 1
  }'

 curl -X POST "https://ftm-sonic.nownodes.io"   -H "Content-Type: application/json"   -H "api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e"   -d '{
    "jsonrpc": "2.0",
    "method": "eth_getCode",
    "params": ["0xa04bc7140c26fc9bb1f36b1a604c7a5a88fb0e70", "latest"],
    "id": 1
  }'

 curl -X POST "https://ftm-sonic.nownodes.io"   -H "Content-Type: application/json"   -H "api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e"   -d '{
    "jsonrpc": "2.0",
    "method": "eth_getTransactionByHash",
    "params": ["0x88df016429689c079f3b2f6ad39fa052532c56795b733da78a91ebe6a713944b"],
    "id": 1
  }'


curl -L \
  --request POST \tm-sonic.nownodes.io/' \
  --url 'https://ftm-sonic.nownodes.io/' \16-3f22e8f75e3e' \
  --header 'api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e' \
  --header 'Content-Type: application/json' \
  --data '[
    { "jsonrpc": "2.0",
      "jsonrpc": "2.0",tBlockByNumber",
      "method": "eth_getBlockByNumber",
      "params": [ "0x1b754", true ],
      "id": 1
    },
    { "jsonrpc": "2.0",
      "jsonrpc": "2.0",tBlockByNumber",
      "method": "eth_getBlockByNumber",
      "params": [ "0x1b755", true ],
      "id": 2
    },
    { "jsonrpc": "2.0",
      "jsonrpc": "2.0",tBlockByNumber",
      "method": "eth_getBlockByNumber",
      "params": [ "0x1b756", true ],
      "id": 3
    }
  ]'
