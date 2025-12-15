# =============================================================================
# src/dexswapx/database/factory.py
# =============================================================================
from dotenv import load_dotenv, find_dotenv
load_dotenv(find_dotenv(), override=True)
import threading
from typing import Optional, Dict, Any
from .config import DatabaseConfig
from dexswapx.database.interfaces.database_interface import DatabaseInterface
from .exceptions import ConfigurationError

class DatabaseFactory:
    """Factory class for creating database manager instances with runner context."""
    
    @staticmethod
    def create_mysql_manager(config: Optional[DatabaseConfig] = None, 
                            runner_name: str = 'default') -> DatabaseInterface:
        """Create MySQL database manager instance with runner context."""
        if config is None:
            config = DatabaseConfig.from_environment()
            
        from .mysql.manager import MySQLDatabaseManager
        return MySQLDatabaseManager(config, runner_name)
    
    @staticmethod  
    def create_from_connection_string(connection_string: str, 
                                    runner_name: str = 'default') -> DatabaseInterface:
        """Create database manager from connection string with runner context."""
        config = DatabaseConfig.from_connection_string(connection_string)
        return DatabaseFactory.create_mysql_manager(config, runner_name)
    
    @staticmethod
    def create_test_instance(test_config: Dict[str, Any], 
                           runner_name: str = 'test') -> DatabaseInterface:
        """Create database manager for testing with runner context."""
        config = DatabaseConfig.from_dict(test_config)
        return DatabaseFactory.create_mysql_manager(config, runner_name)

# Per-runner singleton map
_instances: dict[str, DatabaseInterface] = {}
_instance_lock = threading.RLock()

#def get_database_manager(force_new: bool = False, runner_name: str = 'default') -> DatabaseInterface:
#    """Get a per-runner singleton database manager instance."""
#    global _instances
#    with _instance_lock:
#        if force_new or runner_name not in _instances:
#            _instances[runner_name] = DatabaseFactory.create_mysql_manager(runner_name=runner_name)
#        return _instances[runner_name]
def get_database_manager(runner_name: str = 'default') -> DatabaseInterface:
    """Always returns new-style manager with executor"""
    return DatabaseFactory.create_mysql_manager(runner_name=runner_name)
    
def reset_database_manager() -> None:
    """Reset all per-runner instances (used by tests)."""
    global _instances
    with _instance_lock:
        for inst in list(_instances.values()):
            try:
                inst.close()
            except Exception:
                pass
        _instances.clear()

# ---- Convenience: get PoolRunner CRUD for a runner ----
def get_pool_runner_crud(runner_name: str = "pool_runner"):
    """
    Returns a PoolRunnerCrud bound to the manager's executor.
    """
    from dexswapx.database.mysql.runners.pool_runner_crud import PoolRunnerCrud
    mgr = get_database_manager(runner_name=runner_name)
    return PoolRunnerCrud(mgr.executor)

def get_getlog_abi_runner_crud(runner_name: str = "getlog_abi_runner"):
    from dexswapx.database.mysql.runners.getlog_abi_runner_crud import GetLogAbiRunnerCrud
    mgr = get_database_manager(runner_name=runner_name)
    return GetLogAbiRunnerCrud(mgr.executor)

def get_global_crud(runner_name: str = "pool_runner"):
    from dexswapx.database.mysql.runners.global_crud import GlobalCrud
    mgr = get_database_manager(runner_name=runner_name)
    return GlobalCrud(mgr.executor)