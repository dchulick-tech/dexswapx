with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "r") as f:
    content = f.read()

old_block = """        try:
            pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))
            rows = pre.rows or []"""

new_block = """        with self.executor.transaction():
            try:
                pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))
                rows = pre.rows or []"""

content = content.replace(old_block, new_block)

old_except = """        except Exception as e:"""
new_except = """            except Exception as e:"""

content = content.replace(old_except, new_except, 1)

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "w") as f:
    f.write(content)

print("Applied transaction wrapper correctly")
