#!/usr/bin/env bash
# Claude Code status line script.
# Layout: model [fast] | e:effort | ctx% [200k warning] | 5h reset | 7d reset |
#         PR state | estimated cost | reported cost | line delta | owner/repo |
#         account email | prrq queue rollup

input=$(cat)

# One jq pass -> fields joined by the unit separator. A non-whitespace
# delimiter is essential: whitespace IFS collapses empty fields and shifts all
# fields after an absent value (for example, an absent pull request).
IFS=$'\037' read -r \
  model model_id used_pct five_pct five_reset seven_pct seven_reset \
  fast_mode effort exceeds pr_number pr_state repo_owner repo_name cwd \
  cost_real lines_add lines_del total_in total_out \
  <<<"$(printf '%s' "$input" | jq -r '[
    .model.display_name // "unknown",
    .model.id // "",
    (.context_window.used_percentage // ""),
    (.rate_limits.five_hour.used_percentage // ""),
    (.rate_limits.five_hour.resets_at // ""),
    (.rate_limits.seven_day.used_percentage // ""),
    (.rate_limits.seven_day.resets_at // ""),
    (.fast_mode // false),
    (.effort.level // ""),
    (.exceeds_200k_tokens // false),
    (.pr.number // ""),
    (.pr.review_state // ""),
    (.workspace.repo.owner // ""),
    (.workspace.repo.name // ""),
    (.workspace.current_dir // .cwd // ""),
    (.cost.total_cost_usd // ""),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.context_window.total_input_tokens // 0),
    (.context_window.total_output_tokens // 0)
  ] | map(tostring) | join("\u001f")')"

# Leave a per-project context-pressure breadcrumb for prrq and other local
# helpers. Readers treat a missing or stale file as unknown. The state directory
# is private to the current user, and the replace path never writes through a
# pre-existing symlink.
sid=$(printf '%s' "$input" | jq -r '.session_id // ""')
pdir=$(printf '%s' "$input" | jq -r '.workspace.project_dir // .workspace.current_dir // .cwd // ""')
if [ -n "$used_pct" ] && [ -n "$pdir" ] && [ -n "${HOME:-}" ]; then
  proot=$(git -C "$pdir" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$pdir")
  pkey=$(printf '%s' "$proot" | { md5 -q 2>/dev/null || md5sum | cut -d' ' -f1; } | cut -c1-12)
  (
    umask 077
    breadcrumb_dir="$HOME/.local/state/claude-statusline"
    mkdir -p "$breadcrumb_dir" || exit 0
    [ -d "$breadcrumb_dir" ] && [ ! -L "$breadcrumb_dir" ] || exit 0

    if stat -f '%u' "$breadcrumb_dir" >/dev/null 2>&1; then
      breadcrumb_uid=$(stat -f '%u' "$breadcrumb_dir" 2>/dev/null)
    else
      breadcrumb_uid=$(stat -c '%u' "$breadcrumb_dir" 2>/dev/null) || exit 0
    fi
    [ "$breadcrumb_uid" = "$(id -u)" ] || exit 0
    chmod 700 "$breadcrumb_dir" || exit 0

    breadcrumb="$breadcrumb_dir/claude-ctx-$pkey.breadcrumb"
    breadcrumb_tmp=$(mktemp "$breadcrumb_dir/.claude-ctx-$pkey.XXXXXX") || exit 0
    trap 'rm -f "$breadcrumb_tmp"' EXIT
    printf '%.0f %s %s\n' "$used_pct" "${sid:-unknown}" "$(date +%s)" \
      >"$breadcrumb_tmp" || exit 0
    chmod 600 "$breadcrumb_tmp" || exit 0

    # The private directory prevents a post-check race by another user. Remove
    # a pre-existing link itself; never open its destination.
    if [ -L "$breadcrumb" ]; then
      rm -f "$breadcrumb" || exit 0
    elif [ -e "$breadcrumb" ] && [ ! -f "$breadcrumb" ]; then
      exit 0
    fi
    mv -f "$breadcrumb_tmp" "$breadcrumb" || exit 0
    trap - EXIT
  ) 2>/dev/null
fi

# Compact reset suffix: middle-dot plus days, hours, or minutes.
fmt_reset() {
  [ -n "$1" ] || return
  local now delta
  now=$(date +%s)
  delta=$(( $1 - now ))
  [ "$delta" -le 0 ] && return
  if [ "$delta" -ge 86400 ]; then
    printf '\302\267%dd' $(( delta / 86400 ))
  elif [ "$delta" -ge 3600 ]; then
    printf '\302\267%dh' $(( delta / 3600 ))
  else
    printf '\302\267%dm' $(( delta / 60 ))
  fi
}

parts=()

if [ "$fast_mode" = "true" ]; then
  parts+=("$model ⚡")
else
  parts+=("$model")
fi

[ -n "$effort" ] && parts+=("e:$effort")

if [ -n "$used_pct" ]; then
  ctxseg="ctx:$(printf '%.0f' "$used_pct")%"
  [ "$exceeds" = "true" ] && ctxseg="${ctxseg}⚠"
  parts+=("$ctxseg")
fi

[ -n "$five_pct" ] && parts+=("5h:$(printf '%.0f' "$five_pct")%$(fmt_reset "$five_reset")")
[ -n "$seven_pct" ] && parts+=("7d:$(printf '%.0f' "$seven_pct")%$(fmt_reset "$seven_reset")")

if [ -n "$pr_number" ]; then
  case "$pr_state" in
    approved)          pr_glyph=" ✓" ;;
    changes_requested) pr_glyph=" ✗" ;;
    pending)           pr_glyph=" …" ;;
    draft)             pr_glyph=" ◌" ;;
    *)                 pr_glyph="" ;;
  esac
  parts+=("PR#${pr_number}${pr_glyph}")
fi

# The first figure is a directional token-price estimate. The second, when
# provided by Claude Code, is its cumulative session cost.
case "$model_id" in
  *opus-4*|*opus-3*)                               rate_in=15; rate_out=75 ;;
  *sonnet-4*|*sonnet-3-7*|*sonnet-3-5*|*sonnet-3*) rate_in=3; rate_out=15 ;;
  *haiku-4*|*haiku-3-5*)                           rate_in=0.8; rate_out=4 ;;
  *haiku-3*)                                       rate_in=0.25; rate_out=1.25 ;;
  *)                                               rate_in=3; rate_out=15 ;;
esac
estimated_cost=$(awk -v ti="$total_in" -v to="$total_out" -v ri="$rate_in" -v ro="$rate_out" \
  'BEGIN { printf "%.3f", (ti * ri / 1000000) + (to * ro / 1000000) }')
parts+=("\$$estimated_cost")
[ -n "$cost_real" ] && parts+=("$(awk -v c="$cost_real" 'BEGIN { printf "\316\243$%.2f", c }')")

if [ "${lines_add:-0}" -gt 0 ] || [ "${lines_del:-0}" -gt 0 ]; then
  parts+=("$(printf '\316\224+%s/-%s' "$lines_add" "$lines_del")")
fi

if [ -n "$repo_owner" ] && [ -n "$repo_name" ]; then
  parts+=("$repo_owner/$repo_name")
else
  parts+=("$(basename "$cwd")")
fi

# Name the signed-in account, because several profiles can share one machine
# (and sometimes one account). Read only the profile's own config file; a
# missing file or field omits this optional segment.
account_config="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"
if [ -r "$account_config" ]; then
  account_email=$(jq -r '.oauthAccount.emailAddress // empty' \
    "$account_config" 2>/dev/null) || account_email=""
  [ -n "$account_email" ] && parts+=("$account_email")
fi

# Ask prrq to interpret its own state through its JSON summary contracts.
# Contract 2 counts pull requests by phase; an older prrq rejects the flag and
# gets the schema 1 rollup added in prrq#45. A missing prrq simply omits this
# optional segment; reaching into queue.json would couple this renderer to
# prrq's private storage schema all over again.
if command -v prrq >/dev/null 2>&1; then
  summary=$(prrq summary --json --contract 2 2>/dev/null) || summary=""
  phases=""
  if [ -n "$summary" ]; then
    phases=$(printf '%s' "$summary" | jq -er '
      select(.contract == 2)
      | [ .phases.review, .phases.repair, .phases.merge_gate,
          .phases.needs_human, .phases.human_merge,
          .categories.claimable_review, .categories.claimable_repair,
          .phases.unknown ]
      | select(all(.[]; type == "number" and . >= 0 and floor == .))
      | map(floor)
      | @tsv' 2>/dev/null) || phases=""
  fi
  if [ -n "$phases" ]; then
    IFS=$'\t' read -r \
      phase_review phase_repair phase_gate phase_human phase_merge \
      claimable_review claimable_repair phase_unknown <<<"$phases"
    queue_segment=""
    add_count() { # label, count
      [ "$2" -gt 0 ] || return 0
      queue_segment="${queue_segment:+$queue_segment  }$1 $2"
    }
    add_count "⚪ review" "$phase_review"
    add_count "🟡 repair" "$phase_repair"
    add_count "🟢 gate" "$phase_gate"
    add_count "🔴 human" "$phase_human"
    add_count "🟣 merge" "$phase_merge"
    add_count "claimable" $(( claimable_review + claimable_repair ))
    add_count "unknown" "$phase_unknown"
    [ -n "$queue_segment" ] && parts+=("$queue_segment")
  else
    summary=$(prrq summary --json 2>/dev/null) || summary=""
    rollup=""
    if [ -n "$summary" ]; then
      rollup=$(printf '%s' "$summary" | jq -er '
        select(.schema_version == 1)
        | [ .counts.approved, .counts.changed, .counts.changes_requested,
            .counts.needs_review, .counts.error, .counts.gated,
            .counts.claimed, .counts.blocked ]
        | select(all(.[]; type == "number" and . >= 0 and floor == .))
        | @tsv' 2>/dev/null) || rollup=""
    fi
    if [ -n "$rollup" ]; then
      IFS=$'\t' read -r \
        queue_green queue_yellow queue_red queue_white queue_error queue_gated \
        queue_claimed queue_blocked <<<"$rollup"
      if [ $(( queue_green + queue_yellow + queue_red + queue_white + queue_error + queue_gated + queue_claimed + queue_blocked )) -gt 0 ]; then
        queue_segment="🟢 $queue_green  🟡 $queue_yellow  🔴 $queue_red  ⚪ $queue_white"
        [ "$queue_error" -gt 0 ] && queue_segment="$queue_segment  🟠 $queue_error"
        [ "$queue_gated" -gt 0 ] && queue_segment="$queue_segment  ⚠️ $queue_gated"
        [ "$queue_claimed" -gt 0 ] && queue_segment="$queue_segment  🔒 $queue_claimed"
        [ "$queue_blocked" -gt 0 ] && queue_segment="$queue_segment  🚫 $queue_blocked"
        parts+=("$queue_segment")
      fi
    fi
  fi
fi

printf '%s' "${parts[0]}"
for index in "${!parts[@]}"; do
  [ "$index" -eq 0 ] && continue
  printf ' | %s' "${parts[$index]}"
done
printf '\n'
