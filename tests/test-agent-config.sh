#!/usr/bin/env bash

set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
installer="$repo_root/installation/agent-config.sh"
test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT

python_bin=$(command -v python3)
codex_bin_dir="$test_root/with-codex"
mkdir -p "$codex_bin_dir"
cat >"$codex_bin_dir/codex" <<'SH'
#!/usr/bin/env bash
exit 0
SH
chmod +x "$codex_bin_dir/codex"
export PATH="$codex_bin_dir:$PATH"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

mode_of() {
  if stat -f '%Lp' "$1" >/dev/null 2>&1; then
    stat -f '%Lp' "$1"
  else
    stat -c '%a' "$1"
  fi
}

test_home="$test_root/home"
mkdir -p "$test_home/.claude" "$test_home/.codex"

# The optional wrapper must not abort bootstrap under a system Python that lacks
# tomllib. The explicit override makes the minimum-interpreter path deterministic
# on CI hosts whose /usr/bin/python3 version varies.
incompatible_python="$test_root/python-without-tomllib"
cat >"$incompatible_python" <<'SH'
#!/usr/bin/env bash
if [ "${1:-}" = "-c" ]; then
  exit 1
fi
echo "incompatible interpreter was invoked after the capability check" >&2
exit 99
SH
chmod +x "$incompatible_python"
deferred_home="$test_root/deferred-home"
deferred_output=$(HOME="$deferred_home" PYTHON3_BIN="$incompatible_python" \
  "$installer" 2>&1) || fail "incompatible Python made the optional installer fail"
grep -F 'Python 3.11+ with tomllib is unavailable' <<<"$deferred_output" >/dev/null || \
  fail "incompatible Python did not produce the deferral notice"
[ ! -e "$deferred_home/.claude/settings.json" ] || \
  fail "deferred install wrote Claude settings"
[ ! -e "$deferred_home/.codex/config.toml" ] || \
  fail "deferred install wrote Codex config"

cat >"$test_home/.claude/settings.json" <<'JSON'
{
  "permissions": {
    "allow": ["Bash(git status:*)"]
  },
  "hooks": {
    "SessionStart": [{
      "matcher": "startup|resume",
      "hooks": [
        {"type": "command", "command": "keep-start", "timeout": 7},
        {"type": "command", "command": "bash '/Users/example person/.claude/hooks/herdr-agent-state.sh' session", "timeout": 13}
      ]
    }],
    "Stop": [{"hooks": [{"type": "command", "command": "keep-me"}]}]
  },
  "statusLine": {
    "type": "command",
    "command": "old-status-command"
  },
  "sentinel": "claude-settings-survived"
}
JSON

cat >"$test_home/.codex/config.toml" <<'TOML'
# preserve-this-comment
model = "sentinel-model"

[features]
hooks = true

[tui]
pet = "null-signal"
status_line = [
  "current-dir",
]
notifications = ["approval-requested"]
notification_condition = "always"

[projects."/tmp/sentinel"]
trust_level = "trusted"
TOML

printf '%s\n' 'local-renderer-that-must-be-backed-up' \
  >"$test_home/.claude/statusline-command.sh"

HOME="$test_home" "$installer"

jq -e '.sentinel == "claude-settings-survived"' \
  "$test_home/.claude/settings.json" >/dev/null
jq -e '.permissions.allow[0] == "Bash(git status:*)"' \
  "$test_home/.claude/settings.json" >/dev/null || \
  fail "profile-shared permission rules replaced the local allow list instead of adding to it"
jq -e '(.permissions.allow | index("Bash(prrq:*)")) != null and
       (.permissions.deny | index("Bash(git push --force:*)")) != null and
       .autoMode.allow[0] == "$defaults"' \
  "$test_home/.claude/settings.json" >/dev/null || \
  fail "publication grant (claude-profiles/45-publication.json) missing from ~/.claude/settings.json"
jq -e '.hooks.Stop[0].hooks[0].command == "keep-me"' \
  "$test_home/.claude/settings.json" >/dev/null
jq -e '.hooks.SessionStart == [{
  "matcher": "startup|resume",
  "hooks": [
    {"type": "command", "command": "keep-start", "timeout": 7},
    {"type": "command", "command": "bash \"$HOME/.claude/hooks/herdr-agent-state.sh\" session", "timeout": 13}
  ]
}]' "$test_home/.claude/settings.json" >/dev/null || \
  fail "Herdr migration replaced a local SessionStart hook or its options"
jq -e '.statusLine.command == "bash \"$HOME/.claude/statusline-command.sh\""' \
  "$test_home/.claude/settings.json" >/dev/null

python3 - "$test_home/.codex/config.toml" <<'PY'
import sys
import tomllib

with open(sys.argv[1], "rb") as handle:
    config = tomllib.load(handle)

expected = [
    "model",
    "reasoning",
    "fast-mode",
    "context-used",
    "five-hour-limit",
    "weekly-limit",
    "pull-request-number",
    "branch-changes",
    "project-name",
]
assert config["model"] == "sentinel-model"
assert config["features"]["hooks"] is True
assert config["tui"]["pet"] == "null-signal"
assert config["tui"]["notifications"] == ["agent-turn-complete"]
assert config["tui"]["notification_condition"] == "unfocused"
assert config["tui"]["status_line"] == expected
assert config["projects"]["/tmp/sentinel"]["trust_level"] == "trusted"
PY

grep -F '# preserve-this-comment' "$test_home/.codex/config.toml" >/dev/null
[ -L "$test_home/.claude/statusline-command.sh" ] || fail "renderer is not a symlink"
[ "$(readlink "$test_home/.claude/statusline-command.sh")" = \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" ] || \
  fail "renderer symlink points to the wrong source"
grep -F 'local-renderer-that-must-be-backed-up' \
  "$test_home/.claude/statusline-command.sh.pre-agent-config" >/dev/null

# Seed a regular copy, then leave Herdr's own future updates alone.
herdr_hook="$test_home/.claude/hooks/herdr-agent-state.sh"
[ -f "$herdr_hook" ] && [ ! -L "$herdr_hook" ] || \
  fail "Herdr hook was not installed as a regular file"
cmp "$repo_root/dotfiles/agent-config.d/claude/hooks/herdr-agent-state.sh" \
  "$herdr_hook" || fail "installed Herdr hook differs from the supplied script"
printf '%s\n' '# newer Herdr integration: keep this version' >"$herdr_hook"

cp "$test_home/.claude/settings.json" "$test_root/claude-first.json"
cp "$test_home/.codex/config.toml" "$test_root/codex-first.toml"
HOME="$test_home" "$installer"
cmp "$test_root/claude-first.json" "$test_home/.claude/settings.json" || \
  fail "second run changed Claude settings"
cmp "$test_root/codex-first.toml" "$test_home/.codex/config.toml" || \
  fail "second run changed Codex config"
grep -Fx '# newer Herdr integration: keep this version' "$herdr_hook" >/dev/null || \
  fail "second run overwrote Herdr's updated hook"
[ ! -e "$herdr_hook.pre-agent-config" ] || fail "existing Herdr hook was backed up or replaced"

# A missing [tui] table is appended without changing existing top-level data.
no_tui_home="$test_root/no-tui-home"
mkdir -p "$no_tui_home/.claude" "$no_tui_home/.codex"
printf '%s\n' '{"sentinel": "keep"}' >"$no_tui_home/.claude/settings.json"
printf '%s\n' 'model = "keep-me"' >"$no_tui_home/.codex/config.toml"
HOME="$no_tui_home" "$installer" >/dev/null
python3 - "$no_tui_home/.codex/config.toml" <<'PY'
import sys
import tomllib
with open(sys.argv[1], "rb") as handle:
    config = tomllib.load(handle)
assert config["model"] == "keep-me"
assert config["tui"]["status_line"][0] == "model"
assert config["tui"]["notifications"] == ["agent-turn-complete"]
assert config["tui"]["notification_condition"] == "unfocused"
PY

# Codex config is left entirely alone when the codex executable is unavailable.
no_codex_path="$test_root/path-without-codex"
mkdir -p "$no_codex_path"
ln -s "$(command -v dirname)" "$no_codex_path/dirname"

no_codex_home="$test_root/no-codex-home"
mkdir -p "$no_codex_home/.claude" "$no_codex_home/.codex"
printf '%s\n' '{"sentinel": "claude-is-still-configured"}' \
  >"$no_codex_home/.claude/settings.json"
cat >"$no_codex_home/.codex/config.toml" <<'TOML'
# codex-must-remain-byte-identical
[tui]
notifications = ["approval-requested"]
TOML
cp "$no_codex_home/.codex/config.toml" "$test_root/no-codex-before.toml"
HOME="$no_codex_home" PATH="$no_codex_path" PYTHON3_BIN="$python_bin" \
  /bin/bash "$installer" >/dev/null
cmp "$test_root/no-codex-before.toml" \
  "$no_codex_home/.codex/config.toml" || \
  fail "missing Codex changed an existing Codex config"
[ ! -e "$no_codex_home/.codex/config.toml.pre-agent-config" ] || \
  fail "missing Codex created a Codex config backup"
jq -e '.statusLine.command == "bash \"$HOME/.claude/statusline-command.sh\""' \
  "$no_codex_home/.claude/settings.json" >/dev/null || \
  fail "missing Codex prevented Claude configuration"

fresh_no_codex_home="$test_root/fresh-no-codex-home"
mkdir -p "$fresh_no_codex_home/.claude"
printf '%s\n' '{}' >"$fresh_no_codex_home/.claude/settings.json"
HOME="$fresh_no_codex_home" PATH="$no_codex_path" PYTHON3_BIN="$python_bin" \
  /bin/bash "$installer" >/dev/null
[ ! -e "$fresh_no_codex_home/.codex/config.toml" ] || \
  fail "missing Codex created a new Codex config"
jq -e '.hooks.SessionStart == [{"matcher": "*", "hooks": [{
  "type": "command",
  "command": "bash \"$HOME/.claude/hooks/herdr-agent-state.sh\" session",
  "timeout": 10
}]}]' "$fresh_no_codex_home/.claude/settings.json" >/dev/null || \
  fail "fresh install did not register the Herdr session hook"

# Hook validation must happen before settings or assets are written.
for invalid_hook_case in destination settings; do
  hook_home="$test_root/invalid-hook-$invalid_hook_case"
  mkdir -p "$hook_home/.claude"
  if [ "$invalid_hook_case" = destination ]; then
    mkdir -p "$hook_home/.claude/hooks/herdr-agent-state.sh"
    printf '%s\n' '{"sentinel": "untouched"}' >"$hook_home/.claude/settings.json"
  else
    printf '%s\n' '{"hooks": {"SessionStart": "invalid"}}' >"$hook_home/.claude/settings.json"
  fi
  cp "$hook_home/.claude/settings.json" "$test_root/hook-before.json"
  if HOME="$hook_home" "$installer" >/dev/null 2>&1; then
    fail "installer accepted invalid Herdr $invalid_hook_case"
  fi
  cmp "$test_root/hook-before.json" "$hook_home/.claude/settings.json" || \
    fail "invalid Herdr $invalid_hook_case caused settings writes"
  [ ! -e "$hook_home/.codex/config.toml" ] || fail "invalid Herdr hook caused Codex writes"
  [ ! -f "$hook_home/.claude/hooks/herdr-agent-state.sh" ] || \
    fail "invalid hook settings still installed the Herdr script"
done

# Invalid inputs abort before either agent config is touched.
invalid_home="$test_root/invalid-home"
mkdir -p "$invalid_home/.claude" "$invalid_home/.codex"
printf '%s\n' '{ definitely not json' >"$invalid_home/.claude/settings.json"
printf '%s\n' 'model = "untouched"' >"$invalid_home/.codex/config.toml"
cp "$invalid_home/.claude/settings.json" "$test_root/invalid-before.json"
cp "$invalid_home/.codex/config.toml" "$test_root/invalid-before.toml"
if HOME="$invalid_home" "$installer" >/dev/null 2>&1; then
  fail "installer accepted invalid Claude JSON"
fi
cmp "$test_root/invalid-before.json" "$invalid_home/.claude/settings.json" || \
  fail "invalid Claude config was modified"
cmp "$test_root/invalid-before.toml" "$invalid_home/.codex/config.toml" || \
  fail "Codex config changed after Claude validation failed"

invalid_toml_home="$test_root/invalid-toml-home"
mkdir -p "$invalid_toml_home/.claude" "$invalid_toml_home/.codex"
printf '%s\n' '{"sentinel": "untouched"}' \
  >"$invalid_toml_home/.claude/settings.json"
printf '%s\n' '[tui' >"$invalid_toml_home/.codex/config.toml"
cp "$invalid_toml_home/.claude/settings.json" "$test_root/toml-claude-before.json"
cp "$invalid_toml_home/.codex/config.toml" "$test_root/toml-before.toml"
if HOME="$invalid_toml_home" "$installer" >/dev/null 2>&1; then
  fail "installer accepted invalid Codex TOML"
fi
cmp "$test_root/toml-claude-before.json" \
  "$invalid_toml_home/.claude/settings.json" || \
  fail "Claude config changed after Codex validation failed"
cmp "$test_root/toml-before.toml" "$invalid_toml_home/.codex/config.toml" || \
  fail "invalid Codex config was modified"

# Config symlinks are refused rather than replaced. This protects users who
# already manage an agent's whole config through another dotfiles mechanism.
symlink_home="$test_root/symlink-home"
mkdir -p "$symlink_home/.claude" "$symlink_home/.codex"
printf '%s\n' '{"sentinel": "external-config"}' >"$test_root/external.json"
ln -s "$test_root/external.json" "$symlink_home/.claude/settings.json"
printf '%s\n' 'model = "untouched"' >"$symlink_home/.codex/config.toml"
if HOME="$symlink_home" "$installer" >/dev/null 2>&1; then
  fail "installer replaced a symlinked config"
fi
grep -F 'external-config' "$test_root/external.json" >/dev/null
[ -L "$symlink_home/.claude/settings.json" ] || \
  fail "Claude config symlink was removed"

# A renderer backup conflict is discovered before either config is written.
renderer_conflict_home="$test_root/renderer-conflict-home"
mkdir -p "$renderer_conflict_home/.claude" "$renderer_conflict_home/.codex"
printf '%s\n' '{"sentinel": "claude-before-conflict"}' \
  >"$renderer_conflict_home/.claude/settings.json"
printf '%s\n' 'model = "codex-before-conflict"' \
  >"$renderer_conflict_home/.codex/config.toml"
printf '%s\n' 'renderer-owned-by-user' \
  >"$renderer_conflict_home/.claude/statusline-command.sh"
printf '%s\n' 'different-existing-backup' \
  >"$renderer_conflict_home/.claude/statusline-command.sh.pre-agent-config"
cp "$renderer_conflict_home/.claude/settings.json" \
  "$test_root/renderer-conflict-claude-before.json"
cp "$renderer_conflict_home/.codex/config.toml" \
  "$test_root/renderer-conflict-codex-before.toml"
if HOME="$renderer_conflict_home" "$installer" >/dev/null 2>&1; then
  fail "installer accepted a conflicting renderer backup"
fi
cmp "$test_root/renderer-conflict-claude-before.json" \
  "$renderer_conflict_home/.claude/settings.json" || \
  fail "renderer conflict changed Claude settings before failure"
cmp "$test_root/renderer-conflict-codex-before.toml" \
  "$renderer_conflict_home/.codex/config.toml" || \
  fail "renderer conflict changed Codex config before failure"
grep -F 'renderer-owned-by-user' \
  "$renderer_conflict_home/.claude/statusline-command.sh" >/dev/null || \
  fail "renderer conflict changed the existing renderer"
grep -F 'different-existing-backup' \
  "$renderer_conflict_home/.claude/statusline-command.sh.pre-agent-config" >/dev/null || \
  fail "renderer conflict changed the existing backup"
[ ! -e "$renderer_conflict_home/.claude/settings.json.pre-agent-config" ] || \
  fail "renderer conflict created a Claude backup before failing"
[ ! -e "$renderer_conflict_home/.codex/config.toml.pre-agent-config" ] || \
  fail "renderer conflict created a Codex backup before failing"

# Render a representative Claude payload. The prrq fixture implements the
# public summary contracts (schema 1 from prrq#45, and contract 2 when
# PRRQ_PHASES_FIXTURE is set); a poison queue file proves
# the renderer never reaches into prrq's storage directly.
mkdir -p "$test_root/prrq" "$test_root/status-bin" "$test_root/base-bin"
ln -s "$(command -v jq)" "$test_root/status-bin/jq"
ln -s "$(command -v jq)" "$test_root/base-bin/jq"
cat >"$test_root/status-bin/prrq" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${PRRQ_CALL_LOG:?}"
if [ "$*" = "summary --json --contract 2" ] && [ -n "${PRRQ_PHASES_FIXTURE:-}" ]; then
  cat "$PRRQ_PHASES_FIXTURE"
  exit 0
fi
[ "$#" -eq 2 ] && [ "$1" = summary ] && [ "$2" = --json ] || exit 64
[ -z "${PRRQ_SUMMARY_FAIL:-}" ] || exit 2
cat "${PRRQ_SUMMARY_FIXTURE:?}"
SH
chmod +x "$test_root/status-bin/prrq"

cat >"$test_root/prrq/queue.json" <<'JSON'
{"items":[{"status":"needs_review"},{"status":"needs_review"}]}
JSON
cat >"$test_root/prrq-summary.json" <<'JSON'
{"schema_version":1,"open":7,"counts":{"approved":1,"changed":1,"changes_requested":1,"needs_review":1,"error":1,"gated":1,"claimed":1,"blocked":1}}
JSON
printf '%s\n' 'not-json' >"$test_root/invalid-prrq-summary"

jq -n '{
  model: {display_name: "Opus 4", id: "claude-opus-4"},
  context_window: {
    used_percentage: 23,
    total_input_tokens: 100000,
    total_output_tokens: 10000
  },
  rate_limits: {
    five_hour: {used_percentage: 1},
    seven_day: {used_percentage: 95}
  },
  effort: {level: "high"},
  exceeds_200k_tokens: true,
  pr: {number: 23, review_state: "pending"},
  workspace: {
    repo: {owner: "example-org", name: "example-repo"},
    current_dir: "/tmp/example-repo"
  },
  cost: {
    total_cost_usd: 3.5,
    total_lines_added: 12,
    total_lines_removed: 3
  }
}' >"$test_root/claude-status-payload.json"

status_base="Opus 4 | e:high | ctx:23%⚠ | 5h:1% | 7d:95% | PR#23 … | \$2.250 | Σ\$3.50 | Δ+12/-3 | example-org/example-repo"
status_home="$test_root/status-home"
# The account segment reads CLAUDE_CONFIG_DIR; never let the caller's real
# profile leak into these renders.
unset CLAUDE_CONFIG_DIR
breadcrumb_dir="$status_home/.local/state/claude-statusline"
breadcrumb_key=$(printf '%s' '/tmp/example-repo' | \
  { md5 -q 2>/dev/null || md5sum | cut -d' ' -f1; } | cut -c1-12)
breadcrumb="$breadcrumb_dir/claude-ctx-$breadcrumb_key.breadcrumb"
breadcrumb_victim="$test_root/breadcrumb-victim"
mkdir -p "$breadcrumb_dir"
chmod 755 "$breadcrumb_dir"
printf '%s\n' 'must-not-be-overwritten' >"$breadcrumb_victim"
cp "$breadcrumb_victim" "$test_root/breadcrumb-victim.before"
ln -s "$breadcrumb_victim" "$breadcrumb"

rm -f "$test_root/prrq-call.log"
rendered=$(HOME="$status_home" \
  PATH="$test_root/status-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
  PRRQ_HOME="$test_root/prrq" \
  PRRQ_CALL_LOG="$test_root/prrq-call.log" \
  PRRQ_SUMMARY_FIXTURE="$test_root/prrq-summary.json" \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
  <"$test_root/claude-status-payload.json")
expected="$status_base | 🟢 1  🟡 1  🔴 1  ⚪ 1  🟠 1  ⚠️ 1  🔒 1  🚫 1"
[ "$rendered" = "$expected" ] || \
  fail "unexpected Claude status line: $rendered"
[ "$(cat "$test_root/prrq-call.log")" = \
  $'summary --json --contract 2\nsummary --json' ] || \
  fail "renderer invoked the wrong prrq commands against an older prrq"
cmp -s "$test_root/breadcrumb-victim.before" "$breadcrumb_victim" || \
  fail "breadcrumb write followed a planted symlink"
[ -f "$breadcrumb" ] && [ ! -L "$breadcrumb" ] || \
  fail "breadcrumb was not replaced with a regular file"
[ "$(mode_of "$breadcrumb_dir")" = 700 ] || \
  fail "breadcrumb directory is not private"
[ "$(mode_of "$breadcrumb")" = 600 ] || \
  fail "breadcrumb file is not private"
grep -Eq '^23 unknown [0-9]+$' "$breadcrumb" || \
  fail "breadcrumb content contract changed"

jq '.context_window.used_percentage = 42 | .session_id = "fixture-session"' \
  "$test_root/claude-status-payload.json" >"$test_root/claude-status-updated.json"
HOME="$status_home" PATH="$test_root/base-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
  <"$test_root/claude-status-updated.json" >/dev/null
grep -Eq '^42 fixture-session [0-9]+$' "$breadcrumb" || \
  fail "ordinary render did not update the private breadcrumb"

# Missing, older, failing, or malformed prrq installations are optional and
# must not break the rest of the status line.
without_prrq=$(HOME="$status_home" \
  PATH="$test_root/base-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
  <"$test_root/claude-status-payload.json")
[ "$without_prrq" = "$status_base" ] || \
  fail "missing prrq changed the Claude status line"

failing_prrq=$(HOME="$status_home" \
  PATH="$test_root/status-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
  PRRQ_CALL_LOG="$test_root/prrq-call.log" \
  PRRQ_SUMMARY_FIXTURE="$test_root/prrq-summary.json" \
  PRRQ_SUMMARY_FAIL=1 \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
  <"$test_root/claude-status-payload.json")
[ "$failing_prrq" = "$status_base" ] || \
  fail "failing prrq changed the Claude status line"

invalid_prrq=$(HOME="$status_home" \
  PATH="$test_root/status-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
  PRRQ_CALL_LOG="$test_root/prrq-call.log" \
  PRRQ_SUMMARY_FIXTURE="$test_root/invalid-prrq-summary" \
  "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
  <"$test_root/claude-status-payload.json")
[ "$invalid_prrq" = "$status_base" ] || \
  fail "invalid prrq JSON changed the Claude status line"

legacy_suffix="🟢 1  🟡 1  🔴 1  ⚪ 1  🟠 1  ⚠️ 1  🔒 1  🚫 1"

# A prrq with contract 2 supplies the phase counts in one call. Anything that
# is not a well-formed contract 2 answer falls back to the schema 1 rollup.
render_phases() {
  rm -f "$test_root/prrq-call.log"
  HOME="$status_home" PATH="$test_root/status-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    PRRQ_CALL_LOG="$test_root/prrq-call.log" \
    PRRQ_SUMMARY_FIXTURE="$test_root/prrq-summary.json" \
    PRRQ_PHASES_FIXTURE="$test_root/prrq-phases-case.json" \
    "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
    <"$test_root/claude-status-payload.json"
}
jq -n '{contract: 2, open: 21,
  phases: {review: 1, repair: 2, merge_gate: 3, needs_human: 4,
           human_merge: 5, unknown: 6},
  categories: {claimable_review: 1, claimable_repair: 2}}' \
  >"$test_root/prrq-phases.json"
phases_case() { # jq filter applied to the mixed fixture
  jq "$1" "$test_root/prrq-phases.json" >"$test_root/prrq-phases-case.json"
}
expect_phases() { # expected segment (empty for none), description
  local got
  got=$(render_phases)
  [ "$got" = "$status_base${1:+ | $1}" ] || fail "$2: $got"
  [ "$(cat "$test_root/prrq-call.log")" = "summary --json --contract 2" ] || \
    fail "$2: contract 2 answer cost more than one prrq call"
}

phases_case .
expect_phases "⚪ review 1  🟡 repair 2  🟢 gate 3  🔴 human 4  🟣 merge 5  claimable 3  unknown 6" \
  "mixed phase counts"
phases_case '.phases |= map_values(0) | .phases.human_merge = 2
  | .categories |= map_values(0)'
expect_phases "🟣 merge 2" "zero phases were not omitted"
phases_case '.phases |= map_values(0) | .categories |= map_values(0)'
expect_phases "" "all-zero phases still rendered a segment"

for filter in '.contract = 1' '.contract = "2"' 'del(.phases.repair)' \
  '.phases.review = -1' '.phases.unknown = "3"' \
  '.categories.claimable_repair = 1.5' 'del(.categories)'; do
  phases_case "$filter"
  [ "$(render_phases)" = "$status_base | $legacy_suffix" ] || \
    fail "bad contract 2 answer did not fall back: $filter"
done
printf '%s\n' '{"contract":2,' >"$test_root/prrq-phases-case.json"
[ "$(render_phases)" = "$status_base | $legacy_suffix" ] || \
  fail "truncated contract 2 answer did not fall back"

# The signed-in account email sits immediately before the prrq rollup, comes
# from CLAUDE_CONFIG_DIR when set, and is omitted when the file or field is
# missing.
account_home="$test_root/account-home"
account_profile="$test_root/account-profile"
mkdir -p "$account_home" "$account_profile"
jq -n '{oauthAccount: {emailAddress: "someone@example.com"}}' \
  >"$account_home/.claude.json"
jq -n '{oauthAccount: {emailAddress: "profile@example.com"}}' \
  >"$account_profile/.claude.json"
render_account() {
  env "$@" PATH="$test_root/status-bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    PRRQ_CALL_LOG="$test_root/prrq-call.log" \
    PRRQ_SUMMARY_FIXTURE="$test_root/prrq-summary.json" \
    "$repo_root/dotfiles/agent-config.d/claude/statusline-command.sh" \
    <"$test_root/claude-status-payload.json"
}
queue_suffix=$legacy_suffix
[ "$(render_account HOME="$account_home")" = \
  "$status_base | someone@example.com | $queue_suffix" ] || \
  fail "account email missing or not before the prrq rollup"
[ "$(render_account HOME="$account_home" CLAUDE_CONFIG_DIR="$account_profile")" = \
  "$status_base | profile@example.com | $queue_suffix" ] || \
  fail "CLAUDE_CONFIG_DIR was not honoured for the account email"
[ "$(render_account HOME="$account_home" CLAUDE_CONFIG_DIR=)" = \
  "$status_base | someone@example.com | $queue_suffix" ] || \
  fail "empty CLAUDE_CONFIG_DIR did not fall back to HOME"
[ "$(render_account HOME="$test_root/no-such-home")" = \
  "$status_base | $queue_suffix" ] || \
  fail "missing account config did not omit the email"
printf '{}\n' >"$account_profile/.claude.json"
[ "$(render_account HOME="$account_home" CLAUDE_CONFIG_DIR="$account_profile")" = \
  "$status_base | $queue_suffix" ] || \
  fail "missing account field did not omit the email"
printf 'not json' >"$account_profile/.claude.json"
[ "$(render_account HOME="$account_home" CLAUDE_CONFIG_DIR="$account_profile")" = \
  "$status_base | $queue_suffix" ] || \
  fail "malformed account config did not omit the email"

python3 "$repo_root/tests/test-agent-instructions.py"

echo "PASS: agent config and personal instructions merge safely and idempotently"
