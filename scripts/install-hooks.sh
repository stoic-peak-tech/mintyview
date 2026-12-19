#!/bin/sh
# Installs the pre-commit secret scan. Run once from the repo root: sh scripts/install-hooks.sh
set -e
root=$(git rev-parse --show-toplevel)
cp "$root/scripts/pre-commit" "$root/.git/hooks/pre-commit"
chmod +x "$root/.git/hooks/pre-commit"
echo "Installed pre-commit hook."
