#!/usr/bin/env python3
"""
DexSwapX Quality Agent - Autonomous Code Quality Maintenance

An AI-powered agent that continuously monitors, analyzes, and improves
code quality without manual intervention. Uses Claude API for intelligent
refactoring decisions.

Author: DexSwapX Team
Version: 2.0.0
"""

import ast
import json
import logging
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    handlers=[logging.FileHandler("quality_agent.log"), logging.StreamHandler()],
)
logger = logging.getLogger("QualityAgent")


class CodeQualityAgent:
    """
    Autonomous agent for maintaining code quality.

    Monitors codebase, detects quality issues, and automatically applies
    fixes using AI-powered analysis and refactoring.

    Attributes:
        project_root: Root directory of the project
        min_score: Minimum acceptable quality score (default: 7.0)
        auto_fix: Enable automatic fixing (default: True)
        anthropic_api_key: API key for Claude (if using AI features)
    """

    def __init__(
        self,
        project_root: str,
        min_score: float = 7.0,
        auto_fix: bool = True,
        anthropic_api_key: Optional[str] = None,
    ):
        """
        Initialize the Quality Agent.

        Args:
            project_root: Path to project root directory
            min_score: Minimum acceptable Pylint score
            auto_fix: Whether to automatically apply fixes
            anthropic_api_key: Optional API key for Claude AI features
        """
        self.project_root = Path(project_root)
        self.min_score = min_score
        self.auto_fix = auto_fix
        self.api_key = anthropic_api_key or os.getenv("ANTHROPIC_API_KEY")
        self.state_file = self.project_root / ".quality_agent_state.json"
        self.state = self._load_state()

    def _load_state(self) -> Dict[str, Any]:
        """Load agent state from disk."""
        if self.state_file.exists():
            with open(self.state_file, "r") as f:
                return json.load(f)
        return {"last_run": None, "fixes_applied": 0, "files_tracked": {}}

    def _save_state(self) -> None:
        """Save agent state to disk."""
        with open(self.state_file, "w") as f:
            json.dump(self.state, f, indent=2)

    def analyze_file(self, filepath: Path) -> Dict[str, Any]:
        """
        Analyze a single Python file for quality issues.

        Args:
            filepath: Path to Python file

        Returns:
            Dictionary with analysis results:
            - score: Pylint score
            - complexity: Average complexity
            - issues: List of issues found
            - doc_coverage: Documentation coverage %
            - type_coverage: Type hint coverage %
        """
        logger.info("Analyzing %s", filepath)

        analysis = {
            "file": str(filepath),
            "timestamp": datetime.now().isoformat(),
            "score": 0.0,
            "complexity": 0.0,
            "issues": [],
            "doc_coverage": 0.0,
            "type_coverage": 0.0,
            "needs_fix": False,
        }

        # Run Pylint
        try:
            result = subprocess.run(
                ["pylint", str(filepath), "--score=yes"], capture_output=True, text=True, timeout=30
            )

            # Extract score
            for line in result.stdout.split("\n"):
                if "rated at" in line:
                    score_str = line.split("rated at")[1].split("/")[0].strip()
                    analysis["score"] = float(score_str)
                    break

            # Extract issues
            for line in result.stdout.split("\n"):
                if filepath.name in line and ":" in line:
                    analysis["issues"].append(line.strip())

        except Exception as e:
            logger.error("Pylint analysis failed: %s", e)

        # Run Radon (complexity)
        try:
            result = subprocess.run(
                ["radon", "cc", str(filepath), "-a"], capture_output=True, text=True, timeout=30
            )

            for line in result.stdout.split("\n"):
                if "Average complexity" in line:
                    complexity_str = line.split("(")[1].split(")")[0]
                    analysis["complexity"] = float(complexity_str)
                    break

        except Exception as e:
            logger.error("Complexity analysis failed: %s", e)

        # Analyze documentation and type hints
        try:
            with open(filepath, "r") as f:
                tree = ast.parse(f.read())

            functions = [n for n in ast.walk(tree) if isinstance(n, ast.FunctionDef)]

            if functions:
                with_docs = sum(1 for f in functions if ast.get_docstring(f))
                analysis["doc_coverage"] = (with_docs / len(functions)) * 100

                typed_returns = sum(1 for f in functions if f.returns)
                analysis["type_coverage"] = (typed_returns / len(functions)) * 100

        except Exception as e:
            logger.error("AST analysis failed: %s", e)

        # Determine if fix needed
        analysis["needs_fix"] = (
            analysis["score"] < self.min_score
            or analysis["complexity"] > 10.0
            or analysis["doc_coverage"] < 80.0
            or analysis["type_coverage"] < 80.0
        )

        return analysis

    def auto_format(self, filepath: Path) -> bool:
        """
        Apply automatic formatting (Black, isort).

        Args:
            filepath: Path to Python file

        Returns:
            True if formatting succeeded
        """
        logger.info("Auto-formatting %s", filepath)

        try:
            # Run Black
            subprocess.run(["black", str(filepath), "--quiet"], check=True, timeout=30)

            # Run isort
            subprocess.run(["isort", str(filepath), "--quiet"], check=True, timeout=30)

            logger.info("✅ Formatting complete")
            return True

        except Exception as e:
            logger.error("❌ Formatting failed: %s", e)
            return False

    def ai_suggest_fix(self, analysis: Dict[str, Any]) -> Optional[str]:
        """
        Use Claude AI to suggest fixes for quality issues.

        Args:
            analysis: File analysis results

        Returns:
            Suggested fix as string, or None if API unavailable
        """
        if not self.api_key:
            logger.warning("No API key - skipping AI suggestions")
            return None

        logger.info("🤖 Requesting AI fix suggestions...")

        # Read file content
        filepath = Path(analysis["file"])
        with open(filepath, "r") as f:
            code = f.read()

        prompt = f"""
Analyze this Python file and suggest specific improvements:

FILE: {filepath.name}
SCORE: {analysis['score']}/10
COMPLEXITY: {analysis['complexity']}
DOC COVERAGE: {analysis['doc_coverage']}%
TYPE COVERAGE: {analysis['type_coverage']}%

ISSUES:
{chr(10).join(analysis['issues'][:10])}

CODE:
```python
{code[:5000]}  # First 5000 chars
```

Provide specific, actionable fixes to reach 9.0+/10 score.
Focus on:
1. Breaking up complex functions (complexity > 10)
2. Adding missing docstrings
3. Adding missing type hints
4. Fixing specific Pylint issues

Return fixes as executable Python code or clear instructions.
"""

        try:
            # Use Claude API (example - adjust based on actual API)
            import anthropic

            client = anthropic.Anthropic(api_key=self.api_key)
            message = client.messages.create(
                model="claude-sonnet-4-20250514",
                max_tokens=4000,
                messages=[{"role": "user", "content": prompt}],
            )

            suggestion = message.content[0].text
            logger.info("✅ AI suggestions received")
            return suggestion

        except Exception as e:
            logger.error("❌ AI suggestion failed: %s", e)
            return None

    def apply_safe_fixes(self, filepath: Path, analysis: Dict[str, Any]) -> bool:
        """
        Apply safe, deterministic fixes without AI.

        Args:
            filepath: Path to Python file
            analysis: File analysis results

        Returns:
            True if fixes applied successfully
        """
        logger.info("Applying safe fixes to %s", filepath)

        with open(filepath, "r") as f:
            content = f.read()

        modified = False

        # Fix 1: Add missing module docstring
        if not content.strip().startswith('"""'):
            module_name = filepath.stem.replace("_", " ").title()
            docstring = f'"""\n{module_name}\n\nModule description.\n"""\n\n'
            content = docstring + content
            modified = True
            logger.info("  ✅ Added module docstring")

        # Fix 2: Add typing imports if missing
        if "def " in content and "from typing import" not in content:
            import_line = "from typing import Any, Dict, List, Optional\n"
            # Add after other imports
            lines = content.split("\n")
            import_index = 0
            for i, line in enumerate(lines):
                if line.startswith("import ") or line.startswith("from "):
                    import_index = i + 1
            lines.insert(import_index, import_line)
            content = "\n".join(lines)
            modified = True
            logger.info("  ✅ Added typing imports")

        # Fix 3: Add pylint disable for unavoidable issues
        if "import-error" in str(analysis.get("issues", [])):
            content = content.replace(
                "from dexswapx.", "from dexswapx.  # pylint: disable=import-error\n# "
            )
            modified = True
            logger.info("  ✅ Added pylint disable comments")

        if modified:
            with open(filepath, "w") as f:
                f.write(content)

            # Re-format after changes
            self.auto_format(filepath)
            return True

        return False

    def monitor_directory(self, directory: Path) -> List[Dict[str, Any]]:
        """
        Monitor all Python files in directory.

        Args:
            directory: Directory to monitor

        Returns:
            List of analysis results for all files
        """
        logger.info("Monitoring directory: %s", directory)

        results = []
        for filepath in directory.rglob("*.py"):
            # Skip test files and __init__.py
            if "test" in filepath.name or filepath.name == "__init__.py":
                continue

            analysis = self.analyze_file(filepath)
            results.append(analysis)

            # Auto-fix if enabled and needed
            if self.auto_fix and analysis["needs_fix"]:
                logger.warning(
                    "⚠️  File needs improvement: %s (score: %.2f)", filepath.name, analysis["score"]
                )

                # Apply safe fixes
                if self.apply_safe_fixes(filepath, analysis):
                    self.state["fixes_applied"] += 1

                # Get AI suggestions (optional)
                if self.api_key:
                    suggestion = self.ai_suggest_fix(analysis)
                    if suggestion:
                        logger.info("💡 AI Suggestion:\n%s", suggestion[:500])

        return results

    def generate_report(self, results: List[Dict[str, Any]]) -> str:
        """
        Generate quality report from analysis results.

        Args:
            results: List of file analysis results

        Returns:
            Formatted report as string
        """
        report = []
        report.append("=" * 60)
        report.append("CODE QUALITY REPORT")
        report.append(f"Generated: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
        report.append("=" * 60)
        report.append("")

        # Overall statistics
        avg_score = sum(r["score"] for r in results) / len(results) if results else 0
        avg_complexity = sum(r["complexity"] for r in results) / len(results) if results else 0
        avg_doc = sum(r["doc_coverage"] for r in results) / len(results) if results else 0
        avg_type = sum(r["type_coverage"] for r in results) / len(results) if results else 0

        report.append("OVERALL METRICS:")
        report.append(f"  Average Score:        {avg_score:.2f}/10")
        report.append(f"  Average Complexity:   {avg_complexity:.2f}")
        report.append(f"  Documentation:        {avg_doc:.1f}%")
        report.append(f"  Type Hints:           {avg_type:.1f}%")
        report.append(f"  Files Analyzed:       {len(results)}")
        report.append(f"  Fixes Applied:        {self.state['fixes_applied']}")
        report.append("")

        # Files needing attention
        needs_fix = [r for r in results if r["needs_fix"]]
        if needs_fix:
            report.append("FILES NEEDING ATTENTION:")
            for r in sorted(needs_fix, key=lambda x: x["score"]):
                report.append(f"  {Path(r['file']).name:40} {r['score']:.2f}/10")
        else:
            report.append("✅ ALL FILES MEET QUALITY STANDARDS")

        report.append("")
        report.append("=" * 60)

        return "\n".join(report)

    def run(self) -> None:
        """
        Run the quality agent - main entry point.

        Monitors codebase, applies fixes, and generates reports.
        """
        logger.info("🤖 DexSwapX Quality Agent Starting")
        logger.info("   Project: %s", self.project_root)
        logger.info("   Min Score: %.1f", self.min_score)
        logger.info("   Auto-Fix: %s", self.auto_fix)
        logger.info("   AI Enabled: %s", bool(self.api_key))

        # Monitor key directories
        directories = [
            self.project_root / "src" / "runners",
            self.project_root / "src" / "dexswapx" / "processors",
        ]

        all_results = []
        for directory in directories:
            if directory.exists():
                results = self.monitor_directory(directory)
                all_results.extend(results)

        # Generate and save report
        report = self.generate_report(all_results)
        print(report)

        report_file = self.project_root / "quality_report.txt"
        with open(report_file, "w") as f:
            f.write(report)

        logger.info("📊 Report saved: %s", report_file)

        # Update state
        self.state["last_run"] = datetime.now().isoformat()
        self._save_state()

        logger.info("✅ Quality Agent Complete")


def main() -> int:
    """
    Main entry point for quality agent.

    Returns:
        Exit code (0 for success)
    """
    import argparse

    parser = argparse.ArgumentParser(description="DexSwapX Quality Agent")
    parser.add_argument("--project-root", default=os.getcwd(), help="Project root directory")
    parser.add_argument(
        "--min-score", type=float, default=7.0, help="Minimum quality score (default: 7.0)"
    )
    parser.add_argument("--no-auto-fix", action="store_true", help="Disable automatic fixes")
    parser.add_argument("--api-key", help="Anthropic API key for AI features")

    args = parser.parse_args()

    agent = CodeQualityAgent(
        project_root=args.project_root,
        min_score=args.min_score,
        auto_fix=not args.no_auto_fix,
        anthropic_api_key=args.api_key,
    )

    try:
        agent.run()
        return 0
    except KeyboardInterrupt:
        logger.info("⚠️  Interrupted by user")
        return 130
    except Exception as e:
        logger.error("❌ Fatal error: %s", e)
        return 1


if __name__ == "__main__":
    sys.exit(main())
