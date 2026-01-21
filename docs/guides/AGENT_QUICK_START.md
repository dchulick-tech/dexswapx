# Agent Quick Start Guide

## 🚀 Instant Commands

### Interactive Dashboard (Recommended)
```bash
.automation/agent_dashboard.sh
```

### Individual Agents

**Monitor Coverage:**
```bash
.automation/monitor_coverage.sh
```

**Check Quality Gate:**
```bash
.automation/quality_gate.sh
```

**Generate Documentation:**
```bash
.automation/generate_docs.sh
```

**Find Dead Code:**
```bash
.automation/clean_dead_code.sh
```

**Check Dependencies:**
```bash
.automation/update_dependencies.sh
```

### Development Workflow

**Option 1: Simple (Recommended)**
```bash
# Before commit
.automation/quality_gate.sh

# Weekly
.automation/monitor_coverage.sh
```

**Option 2: Advanced (Requires fswatch)**
```bash
# Terminal 1: Auto-formatter
.automation/auto_format_on_change.sh

# Terminal 2: Test watcher  
.automation/test_on_change.sh
```

## 📊 Current Status

- ✅ 62/62 tests passing
- ✅ 88% coverage
- ✅ 14 automation agents
- ✅ 30 professional tools

## 🎯 Recommended Workflow

### Daily:
1. Code as normal
2. Run `.automation/quality_gate.sh` before commit

### Weekly:
1. `.automation/monitor_coverage.sh` - Check trends
2. `.automation/clean_dead_code.sh` - Clean unused code
3. `.automation/update_dependencies.sh` - Check updates

### Monthly:
1. `.automation/generate_docs.sh` - Update documentation
2. Review dead code findings
3. Update dependencies

## ✅ All Agents

1. Pre-commit hooks ✅
2. Pre-push hooks ✅
3. GitHub CI/CD ✅
4. Coverage Badge ✅
5. Security Scanner ✅
6. Dependabot ✅
7. Sentry ✅
8. Auto-Formatter ✅
9. Test Watcher ✅
10. Coverage Monitor ✅
11. Quality Gate ✅
12. Dead Code Cleaner ✅
13. Documentation Generator ✅
14. Dependency Updater ✅

**TOTAL: 14 AGENTS**
