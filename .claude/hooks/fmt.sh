#!/usr/bin/env bash
# PostToolUse hook: format Solidity after every edit. Never blocks.
cd "$CLAUDE_PROJECT_DIR" || exit 0
command -v forge >/dev/null 2>&1 || exit 0
[ -f foundry.toml ] || exit 0
forge fmt >/dev/null 2>&1 || true
