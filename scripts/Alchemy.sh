curl -X POST https://sonic-mainnet.g.alchemy.com/v2/owZgBGtsfDiQHygqJU1hn \
     -H "Content-Type: application/json" \
     -d '{
  "jsonrpc": "2.0",
  "method": "eth_getLogs",
  "params": [
    {
      "fromBlock": "0x137d3c2",
      "toBlock": "0x137d3c3",
      "address": [ "0xA04BC7140c26fc9BB1F36B1A604C7A5a88fb0E70", "0xbcdbed4ac295de3ea173469fdb9cf5fd17ecf214", "0x3ccee9fd8258e47e16f5274ee539e8bff3d92c38", "0x70faf7bbe6aa4efb1762a6cef321ee7db90582fa", "0x840f694c04f13cacb292fc5278ada34eb94a9671", "0xedfa946815c5cdb14bf894aed1542d3049a7be0c" ],
      "topics": []
    }
  ],
  "id": 1
}'


curl -X POST https://sonic-mainnet.g.alchemy.com/v2/owZgBGtsfDiQHygqJU1hn \
     -H "Content-Type: application/json" \
     -d '{
  "jsonrpc": "2.0",
  "method": "eth_blockNumber",
  "params": [],
  "id": 1
}'

curl -X POST https://eth-mainnet.g.alchemy.com/v2/owZgBGtsfDiQHygqJU1hn  \
  -H "Content-Type: application/json" \
  -d '{
        "jsonrpc": "2.0",
        "id": 1,
        "method": "trace_call",
        "params": [
          {
            "from": "FROM",
            "to": "TO",
            "data": "0xYourEncodedCallData",
            "value": "0x0"
          },
          [ "trace" ],
          "latest"
        ]
      }' 
