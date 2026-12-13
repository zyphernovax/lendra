#!/usr/bin/env bash
# Stop hook: run forge test before Claude finishes; exit 2 sends failures back to Claude.
# Revised per docs/decisions.md (R-E) so tests-first work and questions are not trapped.
cd "$CLAUDE_PROJECT_DIR" || exit 0
input=$(cat)
# Second stop in a row: let Claude stop (for example to ask a question) instead of looping
printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true' && exit 0
# Deliberate red phase: touch .claude/wip to pause the hook, delete it when done
[ -f .claude/wip ] && exit 0
# Nothing to test before Foundry is set up (phase 1)
command -v forge >/dev/null 2>&1 || exit 0
[ -f foundry.toml ] || exit 0
# Skip when no contract, test or script file has changed since the last commit
[ -z "$(git status --porcelain -- src test script)" ] && exit 0
out=$(forge test 2>&1) || { echo "$out" | tail -40 >&2; exit 2; }
exit 0
