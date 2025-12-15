# Contributing to DexSwapX

Thank you for your interest in contributing to DexSwapX! This document provides guidelines and instructions for contributing to the project.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Process](#development-process)
- [Coding Standards](#coding-standards)
- [Testing Guidelines](#testing-guidelines)
- [Submitting Changes](#submitting-changes)
- [Review Process](#review-process)

## Code of Conduct

### Our Pledge

We are committed to providing a welcoming and inspiring community for all. Please be respectful and constructive in your interactions.

### Expected Behavior

- Be respectful and inclusive
- Welcome newcomers and help them get started
- Be collaborative and open to feedback
- Focus on what is best for the community

### Unacceptable Behavior

- Harassment, discrimination, or offensive comments
- Personal attacks or trolling
- Publishing others' private information
- Other conduct that is inappropriate in a professional setting

## Getting Started

### Prerequisites

- Python 3.10 or higher
- MySQL 8.0 or higher
- Git
- Basic understanding of async Python and SQL

### Setting Up Development Environment

1. **Fork and clone the repository**
   ```bash
   git clone https://github.com/yourusername/dexswapx.git
   cd dexswapx
   ```

2. **Create a virtual environment**
   ```bash
   python -m venv venv
   source venv/bin/activate  # On Windows: venv\Scripts\activate
   ```

3. **Install dependencies**
   ```bash
   pip install -r requirements.txt
   pip install -r requirements-dev.txt
   ```

4. **Set up pre-commit hooks**
   ```bash
   pre-commit install
   ```

5. **Configure environment**
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

6. **Initialize database**
   ```bash
   mysql -u root -p < sql/DexSwapx/DexSwapx.sql
   ```

7. **Run tests to verify setup**
   ```bash
   pytest
   ```

## Development Process

### Branching Strategy

We use Git Flow branching model:

- `main` - Production-ready code
- `develop` - Integration branch for features
- `feature/*` - New features
- `bugfix/*` - Bug fixes
- `hotfix/*` - Urgent production fixes
- `release/*` - Release preparation

### Creating a Feature Branch

```bash
git checkout develop
git pull origin develop
git checkout -b feature/your-feature-name
```

### Making Changes

1. Make your changes in logical commits
2. Write or update tests
3. Update documentation
4. Ensure all tests pass
5. Follow coding standards

## Coding Standards

### Python Style Guide

We follow PEP 8 with some modifications:

- **Line length**: 100 characters (not 79)
- **Imports**: Grouped and sorted (use `isort`)
- **Formatting**: Use `black` for consistent formatting
- **Type hints**: Required for all function signatures
- **Docstrings**: Google style for all public functions/classes

### Example

```python
from typing import List, Optional
import logging


logger = logging.getLogger(__name__)


def fetch_tokens(
    chain_id: str,
    limit: int = 100,
    offset: int = 0
) -> List[dict]:
    """
    Fetch tokens from the database.
    
    Args:
        chain_id: Blockchain identifier
        limit: Maximum number of tokens to return
        offset: Number of tokens to skip
        
    Returns:
        List of token dictionaries
        
    Raises:
        DatabaseError: If database query fails
        ValueError: If parameters are invalid
        
    Example:
        >>> tokens = fetch_tokens("sonic", limit=10)
        >>> len(tokens)
        10
    """
    if limit < 1:
        raise ValueError("limit must be positive")
    
    logger.info(f"Fetching {limit} tokens for chain {chain_id}")
    # Implementation here
    return []
```

### Code Organization

- **One class per file** (except for simple related classes)
- **Clear module hierarchy** with `__init__.py`
- **Meaningful names** - descriptive, not abbreviated
- **Small functions** - aim for < 50 lines
- **DRY principle** - don't repeat yourself

### Running Code Quality Checks

```bash
# Format code
black src/ tests/

# Sort imports
isort src/ tests/

# Lint
flake8 src/ tests/

# Type check
mypy src/

# Security check
bandit -r src/

# Run all checks
make lint  # or ./scripts/check_code.sh
```

## Testing Guidelines

### Test Structure

```
tests/
├── unit/                    # Unit tests (fast, isolated)
│   ├── test_api/
│   ├── test_database/
│   └── test_processors/
├── integration/            # Integration tests (slower, with DB)
│   ├── test_api_integration.py
│   └── test_database_integration.py
├── e2e/                   # End-to-end tests
│   └── test_full_pipeline.py
└── fixtures/              # Test data and fixtures
    ├── api_responses.json
    └── database_fixtures.sql
```

### Writing Tests

```python
import pytest
from unittest.mock import Mock, AsyncMock, patch


class TestTokenService:
    """Test suite for TokenService."""
    
    @pytest.fixture
    def db_manager(self):
        """Mock database manager."""
        return Mock()
    
    @pytest.fixture
    def token_service(self, db_manager):
        """Create TokenService instance with mock db."""
        return TokenService(db=db_manager)
    
    def test_get_token_by_address(self, token_service):
        """Test fetching token by address."""
        # Arrange
        address = "0x123"
        expected_token = {"address": address, "symbol": "TEST"}
        token_service.db.select_rows.return_value = [expected_token]
        
        # Act
        result = token_service.get_token_by_address(address)
        
        # Assert
        assert result == expected_token
        token_service.db.select_rows.assert_called_once()
    
    @pytest.mark.asyncio
    async def test_fetch_token_async(self, token_service):
        """Test async token fetching."""
        # Test implementation
        pass
    
    def test_get_token_not_found(self, token_service):
        """Test handling of missing token."""
        # Test implementation
        pass
```

### Test Coverage

- **Minimum coverage**: 70%
- **Critical paths**: 90%+
- **Run coverage report**:
  ```bash
  pytest --cov=src/dexswapx --cov-report=html
  open htmlcov/index.html
  ```

### Running Tests

```bash
# All tests
pytest

# Specific test file
pytest tests/unit/test_token_service.py

# Specific test
pytest tests/unit/test_token_service.py::TestTokenService::test_get_token

# With coverage
pytest --cov=src/dexswapx

# Verbose output
pytest -v

# Stop on first failure
pytest -x

# Parallel execution
pytest -n auto
```

## Submitting Changes

### Commit Messages

Follow the [Conventional Commits](https://www.conventionalcommits.org/) specification:

```
<type>(<scope>): <subject>

<body>

<footer>
```

**Types:**
- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation changes
- `style`: Code style changes (formatting, etc.)
- `refactor`: Code refactoring
- `test`: Test additions or modifications
- `chore`: Build process or auxiliary tool changes

**Examples:**
```
feat(api): add DexScreener rate limiting

Implement exponential backoff for DexScreener API
requests to prevent rate limit errors.

Closes #123
```

```
fix(database): resolve connection pool leak

Connection pool was not properly releasing connections
after failed queries, causing pool exhaustion.

Fixes #456
```

### Pull Request Process

1. **Update your branch**
   ```bash
   git checkout develop
   git pull origin develop
   git checkout feature/your-feature
   git rebase develop
   ```

2. **Run all checks**
   ```bash
   black src/ tests/
   flake8 src/ tests/
   mypy src/
   pytest
   ```

3. **Push your changes**
   ```bash
   git push origin feature/your-feature
   ```

4. **Create Pull Request**
   - Go to GitHub and create a PR from your branch to `develop`
   - Fill in the PR template
   - Link related issues
   - Request reviewers

### Pull Request Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Breaking change
- [ ] Documentation update

## Testing
- [ ] Unit tests added/updated
- [ ] Integration tests added/updated
- [ ] All tests pass locally

## Checklist
- [ ] Code follows project style guidelines
- [ ] Self-review completed
- [ ] Comments added for complex logic
- [ ] Documentation updated
- [ ] No new warnings generated

## Related Issues
Closes #(issue number)

## Screenshots (if applicable)
```

## Review Process

### Reviewer Guidelines

- **Be constructive** - Suggest improvements, don't just criticize
- **Be thorough** - Check logic, tests, and documentation
- **Be timely** - Try to review within 24-48 hours
- **Ask questions** - If something is unclear, ask

### Code Review Checklist

- [ ] Code follows project conventions
- [ ] Tests are comprehensive and pass
- [ ] Documentation is clear and complete
- [ ] No obvious bugs or security issues
- [ ] Performance considerations addressed
- [ ] Error handling is appropriate
- [ ] Database queries are optimized

### Approval Process

- Requires **2 approvals** for `main` branch
- Requires **1 approval** for `develop` branch
- All CI checks must pass
- No unresolved conversations

## Questions?

- **General questions**: Open a Discussion on GitHub
- **Bug reports**: Create an Issue with bug template
- **Feature requests**: Create an Issue with feature template
- **Security issues**: Email security@dexswapx.com

## Recognition

Contributors will be recognized in:
- README.md contributors section
- Release notes
- Project documentation

Thank you for contributing to DexSwapX! 🚀
