#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export STEEL_HOME="$tmp/steel"
mkdir -p "$STEEL_HOME/cogs" "$tmp/fixture"
ln -s "$repo" "$STEEL_HOME/cogs/mermaid"
ln -s "$repo/tests" "$STEEL_HOME/cogs/tests"
cd "$tmp/fixture"
steel "$repo/tests/run.scm"
