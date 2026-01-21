# Database Migrations with Alembic

## Create Migration
```bash
alembic revision --autogenerate -m "description"
```

## Apply Migration
```bash
alembic upgrade head
```

## Rollback
```bash
alembic downgrade -1
```
