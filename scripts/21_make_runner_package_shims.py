#!/usr/bin/env python3
import os
import pathlib
import sys
import textwrap

repo = os.popen("git rev-parse --show-toplevel").read().strip() or "."
root = pathlib.Path(repo)

pkg_dir = root / "src" / "dexswapx" / "runners"
pkg_dir.mkdir(parents=True, exist_ok=True)

init_py = pkg_dir / "__init__.py"
init_py.write_text("# re-exported shim package for test imports\n")

shim_tpl = textwrap.dedent(
    """
    # auto-generated shim so tests can `import dexswapx.runners.{name}`
    from importlib import import_module as _imp

    _m = _imp("runners.{name}")

    # expose common call points used in tests
    build_arg_parser = getattr(_m, "build_arg_parser", None)
    build_parser     = getattr(_m, "build_parser", build_arg_parser)
    parse_args       = getattr(_m, "parse_args", None)
    main             = getattr(_m, "main")

    if __name__ == "__main__":
        import sys
        sys.exit(main())
"""
).lstrip()

for name in ("getlog_abi_runner", "pool_runner"):
    (pkg_dir / f"{name}.py").write_text(shim_tpl.format(name=name))

os.system("git add -A")
os.system(
    'git commit -m "test(runners): add dexswapx.runners.* shims to import top-level runners" || true'
)
print("✅ dexswapx.runners shims written")
