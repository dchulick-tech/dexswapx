#!/usr/bin/env python3
"""
================================================================================
Variable Locator - Find Variables in Project Source Code
================================================================================
Takes a list of variables and finds their locations in Python files.
Returns file, line number, and content for each match.

Usage:
    python variable_locator.py -v "var1,var2,var3"
    python variable_locator.py -f variables.txt
    python variable_locator.py -i  # Interactive mode

Features:
- Searches only .py files in project
- Ignores OldCode folder
- Shows file, line number, and content
- Multiple input methods

Author: DexSwapX Team
Version: 1.0.0
================================================================================
"""

import os
import re
import sys
import argparse
from pathlib import Path
from typing import List, Set, Tuple
from dataclasses import dataclass

@dataclass
class VariableLocation:
    """Represents a variable location in source code."""
    variable_name: str
    file_path: str
    line_number: int
    line_content: str

class VariableLocator:
    """Locates variables in Python source files."""
    
    def __init__(self, project_root: str = "."):
        self.project_root = Path(project_root).resolve()
        self.results = []
        
    def find_python_files(self) -> List[Path]:
        """Find all Python files in the project, excluding OldCode folder."""
        python_files = []
        
        for file_path in self.project_root.rglob("*.py"):
            # Skip OldCode folder
            if "OldCode" in file_path.parts:
                continue
                
            # Skip hidden directories and common build/cache directories
            skip_dirs = {".git", "__pycache__", ".pytest_cache", "build", "dist", ".venv", "venv"}
            if any(part.startswith('.') or part in skip_dirs for part in file_path.parts):
                continue
                
            python_files.append(file_path)
        
        return sorted(python_files)
    
    def search_variable_in_file(self, file_path: Path, variable_name: str) -> List[VariableLocation]:
        """Search for a variable in a single file."""
        matches = []
        
        try:
            with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
                lines = f.readlines()
                
            for line_num, line in enumerate(lines, 1):
                line_stripped = line.strip()
                
                # Skip empty lines and pure comments
                if not line_stripped or line_stripped.startswith('#'):
                    continue
                
                # Search for the variable using word boundary regex
                # This will match the variable as a whole word
                pattern = r'\b' + re.escape(variable_name) + r'\b'
                
                if re.search(pattern, line):
                    matches.append(VariableLocation(
                        variable_name=variable_name,
                        file_path=str(file_path.relative_to(self.project_root)),
                        line_number=line_num,
                        line_content=line_stripped
                    ))
                    
        except Exception as e:
            print(f"Error reading {file_path}: {e}")
        
        return matches
    
    def search_variables(self, variables: List[str]) -> List[VariableLocation]:
        """Search for all variables in all Python files."""
        print(f"🔍 Searching for {len(variables)} variables in Python files...")
        print(f"📁 Project root: {self.project_root}")
        
        # Find all Python files
        python_files = self.find_python_files()
        print(f"📄 Found {len(python_files)} Python files to search")
        
        if not python_files:
            print("❌ No Python files found!")
            return []
        
        all_matches = []
        
        # Search each variable in all files
        for variable in variables:
            variable = variable.strip()
            if not variable:
                continue
                
            print(f"🔎 Searching for: {variable}")
            variable_matches = []
            
            for file_path in python_files:
                matches = self.search_variable_in_file(file_path, variable)
                variable_matches.extend(matches)
            
            if variable_matches:
                print(f"   ✅ Found {len(variable_matches)} matches")
                all_matches.extend(variable_matches)
            else:
                print(f"   ❌ No matches found")
        
        return all_matches
    
    def load_variables_from_file(self, file_path: str) -> List[str]:
        """Load variables from a text file."""
        variables = []
        
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                for line in f:
                    line = line.strip()
                    # Skip empty lines and comments
                    if line and not line.startswith('#'):
                        variables.append(line)
            
            print(f"📋 Loaded {len(variables)} variables from {file_path}")
            
        except FileNotFoundError:
            print(f"❌ File not found: {file_path}")
            sys.exit(1)
        except Exception as e:
            print(f"❌ Error reading file {file_path}: {e}")
            sys.exit(1)
        
        return variables
    
    def load_variables_from_list(self, variables_str: str) -> List[str]:
        """Load variables from comma-separated string."""
        variables = [var.strip() for var in variables_str.split(',') if var.strip()]
        print(f"📋 Loaded {len(variables)} variables from command line")
        return variables
    
    def interactive_input(self) -> List[str]:
        """Get variables interactively from user."""
        print("🎯 Interactive Variable Input")
        print("Enter variables to search for (one per line, empty line to finish):")
        
        variables = []
        while True:
            try:
                var = input(f"Variable {len(variables) + 1}: ").strip()
                if not var:
                    break
                variables.append(var)
                print(f"   ✅ Added: {var}")
            except KeyboardInterrupt:
                print("\n❌ Cancelled by user")
                sys.exit(0)
        
        if not variables:
            print("❌ No variables entered")
            sys.exit(1)
        
        print(f"📋 Will search for {len(variables)} variables")
        return variables
    
    def print_results(self, matches: List[VariableLocation]):
        """Print search results in a formatted way."""
        if not matches:
            print("\n❌ No matches found for any variables")
            return
        
        print(f"\n{'='*80}")
        print(f"SEARCH RESULTS - {len(matches)} matches found")
        print(f"{'='*80}")
        
        # Group results by variable
        by_variable = {}
        for match in matches:
            if match.variable_name not in by_variable:
                by_variable[match.variable_name] = []
            by_variable[match.variable_name].append(match)
        
        # Print results for each variable
        for variable_name in sorted(by_variable.keys()):
            var_matches = by_variable[variable_name]
            print(f"\n🔍 Variable: {variable_name}")
            print(f"{'─'*60}")
            print(f"Found {len(var_matches)} matches:")
            
            for match in sorted(var_matches, key=lambda x: (x.file_path, x.line_number)):
                print(f"   📄 {match.file_path}:{match.line_number}")
                print(f"      {match.line_content}")
                print()
        
        # Summary
        print(f"{'='*80}")
        print(f"SUMMARY")
        print(f"{'='*80}")
        print(f"Variables searched: {len(by_variable)}")
        print(f"Variables found: {len([v for v in by_variable.values() if v])}")
        print(f"Total matches: {len(matches)}")
    
    def save_results(self, matches: List[VariableLocation], output_file: str = "variable_locations.csv"):
        """Save results to a CSV file."""
        try:
            with open(output_file, 'w', encoding='utf-8') as f:
                f.write("Variable_Name,File_Path,Line_Number,Line_Content\n")
                
                for match in sorted(matches, key=lambda x: (x.variable_name, x.file_path, x.line_number)):
                    # Escape quotes in content for CSV
                    content = match.line_content.replace('"', '""')
                    f.write(f'"{match.variable_name}","{match.file_path}",{match.line_number},"{content}"\n')
            
            print(f"💾 Results saved to: {output_file}")
            
        except Exception as e:
            print(f"❌ Error saving results: {e}")


def main():
    """Main execution function."""
    parser = argparse.ArgumentParser(
        description="Find variables in Python source files",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python variable_locator.py -v "batch_size,api_timeout,debug"
  python variable_locator.py -f variables.txt
  python variable_locator.py -i
  python variable_locator.py -v "config,logger" -p ./src -o results.csv
        """
    )
    
    # Input methods (mutually exclusive)
    input_group = parser.add_mutually_exclusive_group(required=True)
    input_group.add_argument("-v", "--variables", 
                           help="Comma-separated list of variables to search")
    input_group.add_argument("-f", "--file", 
                           help="File containing variables (one per line)")
    input_group.add_argument("-i", "--interactive", action="store_true",
                           help="Interactive mode - enter variables manually")
    
    # Optional arguments
    parser.add_argument("-p", "--project-root", default=".",
                       help="Project root directory (default: current directory)")
    parser.add_argument("-o", "--output", default="variable_locations.csv",
                       help="Output CSV file (default: variable_locations.csv)")
    parser.add_argument("--no-save", action="store_true",
                       help="Don't save results to file")
    
    args = parser.parse_args()
    
    # Initialize locator
    locator = VariableLocator(args.project_root)
    
    try:
        # Get variables list based on input method
        if args.variables:
            variables = locator.load_variables_from_list(args.variables)
        elif args.file:
            variables = locator.load_variables_from_file(args.file)
        elif args.interactive:
            variables = locator.interactive_input()
        
        if not variables:
            print("❌ No variables to search for")
            sys.exit(1)
        
        # Search for variables
        matches = locator.search_variables(variables)
        
        # Display results
        locator.print_results(matches)
        
        # Save results to file
        if not args.no_save and matches:
            locator.save_results(matches, args.output)
        
    except KeyboardInterrupt:
        print("\n❌ Search interrupted by user")
        sys.exit(1)
    except Exception as e:
        print(f"❌ Error during search: {e}")
        sys.exit(1)


if __name__ == "__main__":
    main()
