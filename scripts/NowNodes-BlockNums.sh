curl -L \
  --request POST \
  --url 'https://ftm-sonic.nownodes.io/' \
  --header 'api-key: e6c6739f-bd94-4c40-9e16-3f22e8f75e3e' \
  --header 'Content-Type: application/json' \
  --data '[
  {"jsonrpc": "2.0","method": "eth_getBlockByNumber", "params": [ "0x1b754", true ], "id": 1},
  {"jsonrpc": "2.0","method": "eth_getBlockByNumber", "params": [ "0x1b764", true ], "id": 2},
  {"jsonrpc": "2.0","method": "eth_getBlockByNumber", "params": [ "0x1c774", true ], "id": 3}]'
