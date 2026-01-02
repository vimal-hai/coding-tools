#!/bin/bash

# sync_codex.sh - Sync skills from coding-tools repo to ~/.codex/skills
#
# This script ensures that ~/.codex/skills matches the contents of
# ~/Repos/coding-tools/skills/

set -e  # Exit on any error

SOURCE_DIR="skills"
DEST_DIR="$HOME/.codex/skills"

echo "Syncing skills from $SOURCE_DIR/ to $DEST_DIR/"

# Create destination directory if it doesn't exist
mkdir -p "$DEST_DIR"

# Use rsync to sync the directories
# -a: archive mode (preserves permissions, timestamps, etc.)
# -v: verbose output
# --delete: remove files from dest that no longer exist in source
rsync -av "$SOURCE_DIR/" "$DEST_DIR/"

echo "Sync complete. $DEST_DIR now matches $SOURCE_DIR/"
