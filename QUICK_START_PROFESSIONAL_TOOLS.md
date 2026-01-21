# Quick Start: Professional Tools

## Just Installed

1. **pytest-benchmark** - Performance testing
2. **responses** - API mocking  
3. **pytest-timeout** - Test timeouts
4. **aioresponses** - Async API mocking
5. **Alembic** - Database migrations

## How to Use

### pytest-benchmark
```python
def test_performance(benchmark):
    result = benchmark(my_function)
    assert result is not None
```

### responses (API mocking)
```python
import responses

@responses.activate
def test_api_call():
    responses.add(
        responses.GET,
        'https://api.example.com/data',
        json={'result': 'success'},
        status=200
    )
    # Your test code here
```

### pytest-timeout
```python
@pytest.mark.timeout(5)  # 5 second timeout
def test_slow_function():
    # Test code
    pass
```

### Alembic Setup
```bash
# Initialize
alembic init alembic

# Create migration
alembic revision --autogenerate -m "description"

# Apply migration
alembic upgrade head
```

## Next: Read PROFESSIONAL_TOOLS_RECOMMENDATIONS.md
