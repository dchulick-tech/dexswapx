#!/bin/bash

# Database Test Migration Script
# Moves database tests from tests/database/ to tests/unit/dexswapx/database/
# Preserves git history and updates repository

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_ROOT="$(pwd)"
OLD_BASE="tests/database"
NEW_BASE="tests/unit/dexswapx/database"
DRY_RUN=false

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

print_error() {
    print_status $RED "❌ ERROR: $1"
}

print_success() {
    print_status $GREEN "✅ $1"
}

print_info() {
    print_status $BLUE "📋 $1"
}

print_warning() {
    print_status $YELLOW "⚠️  WARNING: $1"
}

# Function to show usage
show_usage() {
    cat << EOF
Database Test Migration Script

Usage: $0 [OPTIONS]

OPTIONS:
    --dry-run       Show what would be done without making changes
    --project-root  Specify project root directory (default: current directory)
    --help         Show this help message

EXAMPLES:
    $0                          # Run migration in current directory
    $0 --dry-run               # Show what would be done
    $0 --project-root /path/to/project  # Specify different root

This script will:
1. Check git repository status
2. Create new directory structure
3. Move files using 'git mv' to preserve history
4. Update import statements in Python files
5. Clean up empty directories
6. Show summary of changes

EOF
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --project-root)
            PROJECT_ROOT="$2"
            shift 2
            ;;
        --help)
            show_usage
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            show_usage
            exit 1
            ;;
    esac
done

# Change to project root
cd "$PROJECT_ROOT"

print_info "Starting database test migration..."
print_info "Project root: $(pwd)"
echo "============================================================"

# Function to check prerequisites
check_prerequisites() {
    print_info "Checking prerequisites..."
    
    # Check if we're in a git repository
    if [ ! -d ".git" ]; then
        print_error "Not in a git repository"
        return 1
    fi
    
    # Check if git is available
    if ! command -v git &> /dev/null; then
        print_error "Git is not installed or not in PATH"
        return 1
    fi
    
    # Check if source directory exists
    if [ ! -d "$OLD_BASE" ]; then
        print_error "Source directory $OLD_BASE does not exist"
        return 1
    fi
    
    print_success "Prerequisites check passed"
    return 0
}

# Function to check git status
check_git_status() {
    print_info "Checking git working directory status..."
    
    # Check if working directory is clean
    if ! git diff-index --quiet HEAD --; then
        print_warning "Git working directory is not clean"
        git status --porcelain
        
        if [ "$DRY_RUN" = false ]; then
            echo
            read -p "Continue anyway? (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                print_info "Migration cancelled by user"
                exit 0
            fi
        fi
    else
        print_success "Git working directory is clean"
    fi
}

# Function to create target directory structure
create_target_structure() {
    print_info "Creating target directory structure..."
    
    local dirs=(
        "$NEW_BASE"
        "$NEW_BASE/core"
        "$NEW_BASE/mysql"
    )
    
    for dir in "${dirs[@]}"; do
        if [ "$DRY_RUN" = true ]; then
            print_info "[DRY-RUN] Would create directory: $dir"
        else
            mkdir -p "$dir"
            print_success "Created directory: $dir"
        fi
    done
}

# Function to move a file with git mv
git_move_file() {
    local old_path="$1"
    local new_path="$2"
    local description="$3"
    
    if [ ! -f "$old_path" ]; then
        print_warning "File does not exist: $old_path"
        return 1
    fi
    
    print_info "Moving: $description"
    print_info "  From: $old_path"
    print_info "  To: $new_path"
    
    if [ "$DRY_RUN" = true ]; then
        print_info "[DRY-RUN] Would execute: git mv '$old_path' '$new_path'"
        return 0
    fi
    
    # Ensure parent directory exists
    mkdir -p "$(dirname "$new_path")"
    
    # Use git mv to preserve history
    if git mv "$old_path" "$new_path"; then
        print_success "Successfully moved $old_path"
        return 0
    else
        print_error "Failed to move $old_path"
        return 1
    fi
}

# Function to update imports in a Python file
update_imports_in_file() {
    local file_path="$1"
    
    if [[ "$file_path" != *.py ]]; then
        return 0
    fi
    
    if [ ! -f "$file_path" ]; then
        return 0
    fi
    
    if [ "$DRY_RUN" = true ]; then
        if grep -q "tests\.database" "$file_path" 2>/dev/null; then
            print_info "[DRY-RUN] Would update imports in: $file_path"
        fi
        return 0
    fi
    
    # Create a backup
    cp "$file_path" "$file_path.bak"
    
    # Update import statements
    local updated=false
    
    # Replace import patterns
    if sed -i.tmp \
        -e 's/from tests\.database\./from tests.unit.dexswapx.database./g' \
        -e 's/import tests\.database\./import tests.unit.dexswapx.database./g' \
        -e 's/tests\.database\.conftest/tests.unit.dexswapx.database.conftest/g' \
        "$file_path"; then
        
        # Check if file was actually modified
        if ! cmp -s "$file_path" "$file_path.bak"; then
            print_success "Updated imports in: $file_path"
            updated=true
        fi
    fi
    
    # Clean up temporary files
    rm -f "$file_path.tmp" "$file_path.bak"
    
    return 0
}

# Function to move all database test files
move_database_files() {
    print_info "Moving database test files..."
    
    local success_count=0
    local total_count=0
    
    # Define file mappings: "old_path:new_path:description"
    local file_mappings=(
        "$OLD_BASE/conftest.py:$NEW_BASE/conftest.py:Test configuration"
        "$OLD_BASE/test_connectivity.py:$NEW_BASE/test_connectivity.py:Database connectivity tests"
        "$OLD_BASE/test_runner_optimization.py:$NEW_BASE/test_runner_optimization.py:Runner optimization tests"
        "$OLD_BASE/test_chunk1_core/__init__.py:$NEW_BASE/core/__init__.py:Core module init"
        "$OLD_BASE/test_chunk1_core/test_basic.py:$NEW_BASE/core/test_basic.py:Basic database tests"
        "$OLD_BASE/test_chunk3_mysql/__init__.py:$NEW_BASE/mysql/__init__.py:MySQL module init"
        "$OLD_BASE/test_chunk3_mysql/test_mysql_complete.py:$NEW_BASE/mysql/test_mysql_complete.py:Complete MySQL tests"
    )
    
    for mapping in "${file_mappings[@]}"; do
        IFS=':' read -r old_path new_path description <<< "$mapping"
        total_count=$((total_count + 1))
        
        if git_move_file "$old_path" "$new_path" "$description"; then
            success_count=$((success_count + 1))
            
            # Update imports in the moved file
            if [ "$DRY_RUN" = false ]; then
                update_imports_in_file "$new_path"
            fi
        fi
    done
    
    print_info "File movement summary: $success_count/$total_count files processed"
    
    if [ $success_count -eq $total_count ]; then
        return 0
    else
        return 1
    fi
}

# Function to update imports in other test files
update_other_test_files() {
    print_info "Updating imports in other test files..."
    
    if [ "$DRY_RUN" = true ]; then
        print_info "[DRY-RUN] Would scan for files containing 'tests.database' imports"
        if command -v grep &> /dev/null; then
            grep -r "tests\.database" tests/ --include="*.py" | head -5
        fi
        return 0
    fi
    
    local updated_count=0
    
    # Find Python files in tests directory that might import the old structure
    while IFS= read -r -d '' file; do
        # Skip files in the new directory structure we just created
        if [[ "$file" == *"$NEW_BASE"* ]]; then
            continue
        fi
        
        if grep -q "tests\.database" "$file" 2>/dev/null; then
            update_imports_in_file "$file"
            updated_count=$((updated_count + 1))
        fi
    done < <(find tests -name "*.py" -type f -print0)
    
    if [ $updated_count -gt 0 ]; then
        print_success "Updated imports in $updated_count additional files"
    else
        print_success "No additional files needed import updates"
    fi
}

# Function to create missing __init__.py files
create_init_files() {
    print_info "Creating missing __init__.py files..."
    
    local init_file="$NEW_BASE/__init__.py"
    
    if [ "$DRY_RUN" = true ]; then
        print_info "[DRY-RUN] Would create: $init_file"
        return 0
    fi
    
    if [ ! -f "$init_file" ]; then
        echo '"""Database tests module."""' > "$init_file"
        print_success "Created: $init_file"
    fi
}

# Function to clean up empty directories
cleanup_empty_directories() {
    print_info "Cleaning up empty directories..."
    
    local dirs_to_check=(
        "$OLD_BASE/test_chunk3_mysql"
        "$OLD_BASE/test_chunk1_core"
        "$OLD_BASE"
    )
    
    for dir in "${dirs_to_check[@]}"; do
        if [ -d "$dir" ]; then
            if [ "$DRY_RUN" = true ]; then
                if [ -z "$(ls -A "$dir" 2>/dev/null)" ]; then
                    print_info "[DRY-RUN] Would remove empty directory: $dir"
                else
                    print_info "[DRY-RUN] Directory not empty, would skip: $dir"
                fi
            else
                if [ -z "$(ls -A "$dir")" ]; then
                    rmdir "$dir"
                    print_success "Removed empty directory: $dir"
                else
                    print_warning "Directory not empty, skipping: $dir"
                fi
            fi
        fi
    done
}

# Function to show migration summary
show_summary() {
    echo
    echo "============================================================"
    print_success "MIGRATION SUMMARY"
    echo "============================================================"
    print_info "Source: $OLD_BASE"
    print_info "Target: $NEW_BASE"
    echo
    print_info "New directory structure:"
    cat << EOF
   tests/unit/dexswapx/database/
   ├── __init__.py
   ├── conftest.py
   ├── test_connectivity.py
   ├── test_runner_optimization.py
   ├── core/
   │   ├── __init__.py
   │   └── test_basic.py
   └── mysql/
       ├── __init__.py
       └── test_mysql_complete.py
EOF
    echo
    if [ "$DRY_RUN" = false ]; then
        print_info "Next steps:"
        echo "   1. Run tests to verify everything works:"
        echo "      python -m pytest tests/unit/dexswapx/database/ -v"
        echo "   2. Update any CI/CD configurations if needed"
        echo "   3. Commit the changes:"
        echo "      git add -A"
        echo "      git commit -m 'Reorganize database tests to tests/unit/dexswapx/database/'"
    fi
}

# Main execution function
run_migration() {
    if [ "$DRY_RUN" = true ]; then
        print_warning "DRY RUN MODE - No changes will be made"
        echo "============================================================"
    fi
    
    # Run prerequisite checks
    if ! check_prerequisites; then
        exit 1
    fi
    
    if ! check_git_status; then
        exit 1
    fi
    
    # Execute migration steps
    create_target_structure
    
    if ! move_database_files; then
        print_error "Migration failed during file movement"
        exit 1
    fi
    
    update_other_test_files
    create_init_files
    cleanup_empty_directories
    show_summary
    
    if [ "$DRY_RUN" = false ]; then
        print_success "Migration completed successfully!"
        print_info "Don't forget to run tests and commit your changes!"
    else
        print_info "Dry run completed. Run without --dry-run to execute the migration."
    fi
}

# Execute the migration
run_migration
