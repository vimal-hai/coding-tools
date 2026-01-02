#!/bin/bash

# sync_from_superpowers.sh - Sync a path from superpowers repo to coding-tools
#
# Usage: ./sync_from_superpowers.sh <path> [--force]
#
# This script syncs a specific path from ~/Repos/superpowers to ~/Repos/coding-tools.
# The sync happens immediately if the destination doesn't exist, otherwise it fails
# unless --force flag is provided.
#
# Examples:
#   ./sync_from_superpowers.sh skills/subagent-driven-development
#   ./sync_from_superpowers.sh skills/brainstorming --force

set -e  # Exit on any error

# Configuration
SUPERPOWERS_DIR="$HOME/Repos/superpowers"
CODING_TOOLS_DIR="$HOME/Repos/coding-tools"

# Parse arguments
FORCE=false
PATH_ARG=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --force)
            FORCE=true
            shift
            ;;
        *)
            if [[ -z "$PATH_ARG" ]]; then
                PATH_ARG="$1"
            else
                echo "Error: Multiple paths provided. Only one path argument allowed."
                echo "Usage: $0 <path> [--force]"
                exit 1
            fi
            shift
            ;;
    esac
done

# Validate path argument
if [[ -z "$PATH_ARG" ]]; then
    echo "Error: No path provided."
    echo "Usage: $0 <path> [--force]"
    echo "Example: $0 skills/subagent-driven-development"
    exit 1
fi

# Construct source and destination paths
SOURCE_PATH="$SUPERPOWERS_DIR/$PATH_ARG"
DEST_PATH="$CODING_TOOLS_DIR/$PATH_ARG"

echo "Source: $SOURCE_PATH"
echo "Destination: $DEST_PATH"

# Check if source exists
if [[ ! -e "$SOURCE_PATH" ]]; then
    echo "Error: Source path '$SOURCE_PATH' does not exist."
    exit 1
fi

# Check if destination exists
if [[ -e "$DEST_PATH" ]]; then
    if [[ "$FORCE" != true ]]; then
        echo "Error: Destination path '$DEST_PATH' already exists."
        echo "Use --force to overwrite existing files."
        exit 1
    else
        echo "Warning: Overwriting existing destination '$DEST_PATH' (--force specified)"
    fi
fi

# Create destination directory if it doesn't exist
DEST_DIR=$(dirname "$DEST_PATH")
mkdir -p "$DEST_DIR"

# Perform the sync using rsync
# -a: archive mode (preserves permissions, timestamps, etc.)
# -v: verbose output
# --delete: remove files from dest that no longer exist in source (only for directories)
if [[ -d "$SOURCE_PATH" ]]; then
    # For directories, use --delete to sync completely
    rsync -av --delete "$SOURCE_PATH/" "$DEST_PATH/"
else
    # For files, just copy
    rsync -av "$SOURCE_PATH" "$DEST_PATH"
fi

echo "Sync complete: $PATH_ARG synced from superpowers to coding-tools"
