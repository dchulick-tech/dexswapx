with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "r") as f:
    content = f.read()

old_block = """        try:
            pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))"""

new_block = """        with self.executor.transaction():
            pre = self.executor.execute_query(pre_sql, (provider, int(batch_size)))"""

content = content.replace(old_block, new_block)

with open("src/dexswapx/database/mysql/runners/getlog_abi_runner_crud.py", "w") as f:
    f.write(content)

print("Applied transaction wrapper")
