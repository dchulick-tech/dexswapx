
[![Tests](https://github.com/dchulick-tech/dexswapx/workflows/CI%2FCD%20Pipeline/badge.svg)](https://github.com/dchulick-tech/dexswapx/actions)
[![Coverage](https://codecov.io/gh/dchulick-tech/dexswapx/branch/main/graph/badge.svg)](https://codecov.io/gh/dchulick-tech/dexswapx)
[![Code Quality](https://img.shields.io/badge/quality-9.35%2F10-brightgreen)](https://github.com/dchulick-tech/dexswapx)

# DexSwapX - Blockchain Data Analytics Pipeline

[![Python Version](https://img.shields.io/badge/python-3.10%2B-blue)](https://www.python.org/downloads/)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Code style: black](https://img.shields.io/badge/code%20style-black-000000.svg)](https://github.com/psf/black)

**DexSwapX** is a comprehensive blockchain data aggregation and analytics pipeline that retrieves, processes, and stores data from multiple decentralized exchanges (DEXs) and blockchain data providers.

## 🎯 Project Overview

DexSwapX fetches data from various sources including DexScreener, Alchemy, NowNodes, LiveCoinWatch, and Etherscan to:

1. **Retrieve LP pairs** from DEX aggregators
2. **Extract token information** from liquidity pairs
3. **Gather blockchain data** for identified tokens
4. **Identify wallet addresses** from blockchain transactions
5. **Harvest complete transaction history** for wallets of interest
6. **Store and analyze** all data in a MySQL database

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                     API Layer                                │
├──────────┬──────────┬──────────┬──────────┬─────────────────┤
│DexScreener│ Alchemy  │NowNodes  │LiveCoin  │   Etherscan    │
│           │          │          │ Watch    │                │
└─────┬────┴────┬─────┴─────┬────┴────┬─────┴────┬───────────┘
      │         │           │         │          │
      └─────────┴───────────┴─────────┴──────────┘
                          │
              ┌───────────▼──────────┐
              │   API Facade Layer   │
              └───────────┬──────────┘
                          │
              ┌───────────▼──────────┐
              │    Processors        │
              │  (Data Transform)    │
              └───────────┬──────────┘
                          │
              ┌───────────▼──────────┐
              │      Services        │
              │  (Business Logic)    │
              └───────────┬──────────┘
                          │
              ┌───────────▼──────────┐
              │   Database Layer     │
              │    (MySQL 8.0+)      │
              └──────────────────────┘
```

## 🚀 Quick Start

### Prerequisites

- Python 3.10 or higher
- MySQL 8.0 or higher
- API keys for:
  - DexScreener
  - Alchemy
  - NowNodes
  - LiveCoinWatch
  - Etherscan (optional)

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/yourusername/dexswapx.git
   cd dexswapx
   ```

2. **Create virtual environment**
   ```bash
   python -m venv venv
   source venv/bin/activate  # On Windows: venv\Scripts\activate
   ```

3. **Install dependencies**
   ```bash
   pip install -r requirements.txt
   ```

4. **Set up database**
   ```bash
   mysql -u root -p < sql/DexSwapx/schemas/00-CreateDB.sql
   mysql -u root -p < sql/DexSwapx/DexSwapx.sql
   ```

5. **Configure environment**
   ```bash
   cp .env.example .env
   # Edit .env with your API keys and database credentials
   ```

6. **Run a test**
   ```bash
   python -m pytest tests/
   ```

## ⚙️ Configuration

### Environment Variables

Create a `.env` file in the project root:

```bash
# Database Configuration
DB_HOST=localhost
DB_PORT=3306
DB_USER=dexswapx_user
DB_PASSWORD=your_secure_password
DB_NAME=DexSwapx

# API Keys
DEXSCREENER_API_KEY=your_dexscreener_key
ALCHEMY_API_KEY=your_alchemy_key
NOWNODES_API_KEY=your_nownodes_key
LIVECOINWATCH_API_KEY=your_livecoinwatch_key
ETHERSCAN_API_KEY=your_etherscan_key

# Chain Configuration
GB_CHAIN_ID=sonic
GB_CHAIN_DEXID=swapx
GB_CHAIN_NUMBER=146

# Application Settings
LOG_LEVEL=INFO
DRY_RUN=false
BATCH_SIZE=100
ENVIRONMENT=development
```

### Configuration Files

- `config/config.yaml` - Main application configuration
- `config/dev.yaml` - Development environment overrides
- `config/production.yaml` - Production environment overrides

## 🏃 Running the Application

### Individual Runners

```bash
# Pool Runner - Fetch DEX liquidity pools
python -m src.runners.pool_runner --log-level INFO

# Pool Transaction Runner - Process pool transactions
python -m src.runners.pool_tx_runner --dry-run

# Wallet Finder - Identify wallet addresses
python -m src.runners.find_wallet_runner --limit 1000

# Wallet Harvester - Collect wallet transaction history
python -m src.runners.harvest_wallet_runner --offset 0

# GetLog ABI Runner - Retrieve contract ABIs and logs
python -m src.runners.getlog_abi_runner
```

### Common Options

```bash
--dry-run          # Run without making changes to database
--limit N          # Process only N items
--offset N         # Start processing from offset N
--log-level LEVEL  # Set logging level (DEBUG, INFO, WARNING, ERROR)
--once             # Run one cycle and exit
--log-to-db        # Write logs to database SystemLog table
```

## 📊 Database Schema

### Core Tables

- **Tokens** - Token metadata and market data
- **Pools** - Liquidity pool information
- **Transactions** - Blockchain transactions
- **Wallets** - Identified wallet addresses
- **WalletTransactions** - Complete wallet transaction history
- **SystemLog** - Application logs and events
- **SystemConfig** - Configuration parameters

### Key Relationships

```sql
Tokens (1) ──< (N) Pools
Pools (1) ──< (N) Transactions
Transactions (N) ──> (N) Wallets
Wallets (1) ──< (N) WalletTransactions
```

See [Database Documentation](docs/Database.txt) for detailed schema information.

## 🔧 Development

### Project Structure

```
dexswapx/
├── src/
│   └── dexswapx/
│       ├── api/              # API adapters for external services
│       │   ├── adapters/     # Individual service adapters
│       │   ├── facade.py     # Unified API interface
│       │   └── wrapper.py    # Backward compatibility wrapper
│       ├── core/             # Core utilities and configuration
│       ├── database/         # Database layer
│       │   ├── interfaces/   # Database interfaces
│       │   ├── mysql/        # MySQL implementation
│       │   └── connection/   # Connection management
│       ├── entities/         # Data models and DTOs
│       ├── processors/       # Data processing logic
│       ├── runners/          # Execution runners
│       ├── services/         # Business logic services
│       └── utils/            # Helper functions
├── sql/                      # Database schemas and migrations
│   └── DexSwapx/
│       ├── schemas/          # Table definitions
│       ├── functions/        # Stored functions
│       ├── procedures/       # Stored procedures
│       └── views/            # Database views
├── tests/                    # Test suite
│   ├── unit/                 # Unit tests
│   ├── integration/          # Integration tests
│   └── fixtures/             # Test fixtures
├── docs/                     # Documentation
├── scripts/                  # Utility scripts
└── config/                   # Configuration files
```

### Running Tests

```bash
# Run all tests
pytest

# Run with coverage
pytest --cov=src/dexswapx --cov-report=html

# Run specific test file
pytest tests/unit/test_api_adapters.py

# Run tests matching pattern
pytest -k "test_database"

# Run with verbose output
pytest -v
```

### Code Quality

```bash
# Format code with black
black src/ tests/

# Lint with flake8
flake8 src/ tests/

# Type checking with mypy
mypy src/

# Run all checks
make lint  # or: ./scripts/check_code.sh
```

### Pre-commit Hooks

```bash
# Install pre-commit hooks
pre-commit install

# Run manually
pre-commit run --all-files
```

## 🐳 Docker Deployment

### Using Docker Compose

```bash
# Build and start all services
docker-compose up -d

# View logs
docker-compose logs -f pool_runner

# Stop services
docker-compose down

# Rebuild after code changes
docker-compose up -d --build
```

### Individual Container

```bash
# Build image
docker build -t dexswapx:latest .

# Run container
docker run -d \
  --name dexswapx-pool-runner \
  --env-file .env \
  dexswapx:latest \
  python -m src.runners.pool_runner
```

## 📈 Monitoring

### Health Checks

```bash
# Check database connection
python -m src.utils.health_check --component database

# Check API connectivity
python -m src.utils.health_check --component apis

# Full health check
python -m src.utils.health_check --all
```

### Metrics

Application exposes Prometheus metrics on port 9090:

```
# HELP dexswapx_api_requests_total Total API requests
# TYPE dexswapx_api_requests_total counter

# HELP dexswapx_db_queries_total Total database queries
# TYPE dexswapx_db_queries_total counter

# HELP dexswapx_processing_duration_seconds Processing duration
# TYPE dexswapx_processing_duration_seconds histogram
```

### Logs

```bash
# View application logs
tail -f logs/dexswapx.log

# Search for errors
grep ERROR logs/dexswapx.log

# Database logs
SELECT * FROM SystemLog 
WHERE LogLevel = 'ERROR' 
ORDER BY LoggedAt DESC 
LIMIT 100;
```

## 🔒 Security

### Best Practices

1. **Never commit API keys or credentials**
   - Use `.env` file for local development
   - Use secrets management in production

2. **Database Security**
   - Use strong passwords
   - Limit database user permissions
   - Enable SSL for connections

3. **API Rate Limiting**
   - Respect provider rate limits
   - Implement exponential backoff
   - Use distributed rate limiting in production

4. **Input Validation**
   - Validate all external data
   - Use parameterized queries
   - Sanitize user inputs

## 🤝 Contributing

We welcome contributions! Please see [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

### Development Workflow

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Make your changes
4. Run tests (`pytest`)
5. Commit your changes (`git commit -m 'Add amazing feature'`)
6. Push to the branch (`git push origin feature/amazing-feature`)
7. Open a Pull Request

## 📝 API Documentation

### Example: Fetching Pairs

```python
from dexswapx.api.wrapper import ApiWrapper
from dexswapx.database.config import ConfigManager

# Initialize API
config = ConfigManager.from_environment()
api = ApiWrapper.from_config(config)

# Fetch pairs
pairs = await api.get_pairs(
    chain_id="sonic",
    dex_id="swapx",
    limit=100
)

# Process pairs
for pair in pairs:
    print(f"{pair.symbol}: ${pair.price_usd}")
```

### Example: Database Operations

```python
from dexswapx.database.factory import get_database_manager

# Get database manager
db = get_database_manager(runner_name='my_runner')

# Insert token
token_id = db.insert_row('Tokens', {
    'TkAddress': '0x123...',
    'TkChainId': 146,
    'TkSymbol': 'TOKEN',
    'TkName': 'My Token'
})

# Query tokens
tokens = db.select_rows(
    'Tokens',
    where="TkChainId = 146",
    limit=10
)

# Update token
db.update_rows(
    'Tokens',
    {'TkPriceUsd': 1.23},
    where=f"TkKey = {token_id}"
)
```

## 📚 Additional Documentation

- [Architecture Overview](docs/ARCHITECTURE.md)
- [Database Design](docs/Database.txt)
- [API Integration Guide](docs/API.md)
- [Deployment Guide](docs/DEPLOYMENT.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)

## 🐛 Troubleshooting

### Common Issues

**Database Connection Failed**
```bash
# Check MySQL is running
sudo systemctl status mysql

# Test connection
mysql -u your_user -p -h localhost DexSwapx
```

**API Rate Limit Exceeded**
```bash
# Adjust rate limits in config
vi config/config.yaml

# Enable rate limit backoff
export PR_DISABLE_RATE_LIMIT_WAITS=false
```

**Import Errors**
```bash
# Ensure virtual environment is activated
source venv/bin/activate

# Reinstall dependencies
pip install -r requirements.txt --force-reinstall
```

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- DexScreener for DEX data
- Alchemy for blockchain node access
- NowNodes for multi-chain support
- LiveCoinWatch for token pricing
- The Python community for excellent libraries

## 📞 Support

- **Documentation:** [https://docs.dexswapx.com](https://docs.dexswapx.com)
- **Issues:** [GitHub Issues](https://github.com/yourusername/dexswapx/issues)
- **Email:** support@dexswapx.com

## 🗺️ Roadmap

- [ ] v1.0 - Core functionality (current)
- [ ] v1.1 - Enhanced error handling and monitoring
- [ ] v1.2 - Multi-chain support expansion
- [ ] v2.0 - GraphQL API
- [ ] v2.1 - Real-time WebSocket streaming
- [ ] v3.0 - Machine learning price predictions

---

**Built with ❤️ by the DexSwapX Team**
