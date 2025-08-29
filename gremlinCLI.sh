#!/usr/bin/env bash
# Script: gremlinCLI.sh
# Usage:
#   ./gremlinCLI.sh file1 file2 ...           # clean invisibles (prompt, no backup unless BOM by intent)
#   ./gremlinCLI.sh -b file1 file2 ...        # clean invisibles with backup
#   ./gremlinCLI.sh -f file1 file2 ...        # clean invisibles without prompt
#   ./gremlinCLI.sh -b -f file1 file2 ...     # backup + no prompt
#   ./gremlinCLI.sh -e file1 file2 ...        # evaluate BOM / gremlins, no changes
#   ./gremlinCLI.sh -r REGEX DIR              # recursively process files matching REGEX in DIR

BACKUP=false
FORCE=false
EVAL=false
RECURSIVE=false
REGEX=""
FILES=()

check_bom() {
    local file="$1"
    local sig
    sig=$(head -c 3 "$file" | xxd -p | tr -d '\n')

    if [[ "$sig" == "efbbbf" ]]; then
        case "$file" in
            *.csv)    echo "⚠️  $file contains BOM (likely intentional: Excel CSV export)"; return 2 ;;
            *.txt)    echo "⚠️  $file contains BOM (possibly intentional: Windows Notepad compatibility)"; return 2 ;;
            *.xml|*.html) echo "⚠️  $file contains BOM (allowed, may be intentional)"; return 2 ;;
            *.yml|*.yaml) echo "⚠️  $file contains BOM (YAML spec allows it, may be intentional)"; return 2 ;;
            *.json|*.js|*.ts|*.php|*.sh|*.c|*.cpp|*.py) echo "❌  $file contains BOM (problematic in source code!)"; return 1 ;;
            *)        echo "⚠️  $file contains BOM (unknown case — review manually)"; return 2 ;;
        esac
    else
        echo "✅ $file has no BOM"
        return 0
    fi
}

# Parse flags and files
while [[ $# -gt 0 ]]; do
    case "$1" in
        -e) EVAL=true; shift ;;
        -b|--bak) BACKUP=true; shift ;;
        -f|--force) FORCE=true; shift ;;
        -r|--recursive)
            RECURSIVE=true
            shift
            if [[ $# -gt 0 ]]; then
                REGEX="$1"
                shift
            fi
            ;;
        -*)
            echo "Unknown option: $1"
            exit 1 ;;
        *)
            FILES+=("$1")
            shift ;;
    esac
done

# Handle recursive mode with regex
if [[ "$RECURSIVE" == true ]]; then
    TMPFILES=()
    for f in "${FILES[@]}"; do
        if [[ -d "$f" ]]; then
            if [[ -n "$REGEX" ]]; then
                while IFS= read -r file; do
                    TMPFILES+=("$file")
                done < <(find "$f" -type f -regextype posix-extended -regex "$REGEX")
            else
                while IFS= read -r file; do
                    TMPFILES+=("$file")
                done < <(find "$f" -type f)
            fi
        else
            TMPFILES+=("$f")
        fi
    done
    FILES=("${TMPFILES[@]}")
fi

if [[ ${#FILES[@]} -eq 0 ]]; then
    echo "Usage: $0 [flags] file1 file2 ..."
    echo "       $0 -e file1 file2 ...   # evaluation mode"
    exit 1
fi

# Evaluation mode
if [[ "$EVAL" == true ]]; then
    for file in "${FILES[@]}"; do
        if [ ! -f "$file" ]; then
            echo "Error: File '$file' not found."
            continue
        fi
        check_bom "$file"
        bom_status=$?
        if [[ $bom_status -ne 0 ]]; then
            read -p "Do you want to create a backup of '$file'? (yes/no): " create_backup
            if [[ "$create_backup" == "yes" ]]; then
                cp "$file" "$file.bak"
                echo "✅ Backup created: $file.bak"
            fi
        fi
    done
    exit 0
fi

# Cleaning mode
# Prompt once for all files only if no flags (neither -f nor -b)
if [[ "$FORCE" != true && "$BACKUP" != true ]]; then
    echo "⚠️ WARNING: The following files will be modified in-place:"
    for f in "${FILES[@]}"; do
        echo " - $f"
    done
    read -p "Are you sure you want to continue? (yes/no): " confirm_all
    if [[ "$confirm_all" != "yes" ]]; then
        echo "Aborted."
        exit 0
    fi
fi

# Sed patterns for invisible characters (UTF-8 byte sequences)
INVISIBLES='s/[\xC2\xA0]//g; s/[\xE2\x80\x8B]//g; s/[\xE2\x80\x8C]//g; s/[\xE2\x80\x8D]//g; s/[\xE2\x80\x8E]//g; s/[\xE2\x80\x8F]//g; s/[\xE2\x81\x9F]//g; s/[\xE2\x81\xA0]//g; s/[\xE2\x81\xA1]//g; s/[\xEF\xBB\xBF]//g'

# Iterate over files
for file in "${FILES[@]}"; do
    if [ ! -f "$file" ]; then
        echo "Error: File '$file' not found."
        continue
    fi

    check_bom "$file"
    bom_status=$?

    # Determine per-file backup
    current_backup=false
    if [[ $bom_status -eq 2 ]]; then
        # BOM by intent → always backup, prompt to proceed
        read -p "File '$file' has BOM by intent. Cleaning will modify the file in-place but a backup will be created. Continue? (yes/no): " confirm_bom
        if [[ "$confirm_bom" != "yes" ]]; then
            echo "Skipped $file"
            continue
        fi
        current_backup=true
    elif [[ $bom_status -eq 1 ]]; then
        read -p "File '$file' contains BOM that may be problematic. Continue cleaning? (yes/no): " confirm_bom
        if [[ "$confirm_bom" != "yes" ]]; then
            echo "Skipped $file"
            continue
        fi
    elif [[ "$FORCE" == true && "$BACKUP" == true ]]; then
        current_backup=true
    elif [[ "$BACKUP" == true ]]; then
        current_backup=true
    fi

    # Perform cleaning
    if [[ "$current_backup" == true ]]; then
        LC_ALL=C sed -i.bak -E "$INVISIBLES" "$file"
        echo "✅ $file cleaned. Backup created: $file.bak"
    else
        LC_ALL=C sed -i -E "$INVISIBLES" "$file"
        echo "✅ $file cleaned."
    fi
done

patos@DESKTOP-77DL268:~
