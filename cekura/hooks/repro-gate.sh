#!/bin/bash
# Hook: deterministic reproduction gate for self-improve sessions.
# Runs on PreToolUse for Edit|Write|MultiEdit|NotebookEdit and Bash — in
# Claude Code (hooks/hooks.json) and in GitHub Copilot CLI
# (hooks/copilot-hooks.json; see "normalise the payload" below).
#
# While a cekura self-improve session is active (a .cekura/selfimprove.lock is
# present in cwd or an ancestor), file edits and mutating remote commands are
# DENIED until the session's reproduction artifact exists and passes its
# mode's gate (<audit dir>/repro.json, audit dir = the manifest's audit.dir,
# default .cekura/audit/<session_id> — see the cekura-self-improving-agent
# skill, invariant 1). Prose gates get reinterpreted under momentum; this one
# is a script.
#
# Generic by design: no provider host list. During an ungated session, ANY
# mutating HTTP verb to a non-local host, any DB-CLI write, and shell-level
# file writes (redirection / sed -i / tee) outside session dirs are denied —
# whatever the provider or stack. Bash coverage is HEURISTIC: it raises the
# cost of the obvious workarounds, it does not enumerate every mutation path. After the gate passes, writes are still
# checked against the manifest's authority.allowed_paths / forbidden_paths
# (best-effort YAML parse; skipped when unparseable).
#
# Deliberately allowed while the gate is unsatisfied:
#   - writes under .cekura/ and host-agent state dirs (.claude/, .codex/,
#     .cursor/, .gemini/, .agents/) — manifest, audit, memory
#   - fault-injection edits carrying the CEKURA-REPRO-INJECT marker, but only
#     inside authority.allowed_paths when those are declared
#   - local-only Bash (mock resets on localhost, test runs, reads)
#   - Clone-phase provider writes recorded in <audit dir>/clone.json: POSTs
#     while it says creating:true, then only requests whose every remote URL
#     names a clone id it lists
#
# No lockfile → no opinion (exit 0, empty output = allow). Never blocks
# normal, non-improve sessions.

set -uo pipefail

# Fail-visible, not fail-silent: without jq we cannot parse hook input, so the
# gate cannot run. Surface that once per user instead of being inert forever.
if ! command -v jq >/dev/null 2>&1; then
  MARKER="$HOME/.claude/cekura-repro-gate-nojq"
  if [ ! -f "$MARKER" ]; then
    mkdir -p "$HOME/.claude" 2>/dev/null; touch "$MARKER" 2>/dev/null
    printf '{"systemMessage":"cekura repro-gate hook: jq not found on PATH — the reproduction gate is NOT being enforced. Install jq to restore it."}'
  fi
  exit 0
fi

INPUT=$(cat)

# ---- normalise the payload: Claude Code and GitHub Copilot CLI ----
# Claude Code sends {tool_name, tool_input}. Copilot CLI sends the same
# snake_case keys when the hook is registered as PascalCase `PreToolUse`
# (hooks/copilot-hooks.json), with tool_name already mapped to the Claude
# name (bash → Bash, create → Write, edit/str_replace_editor/apply_patch →
# Edit); registered as camelCase `preToolUse` it sends {toolName, toolArgs}
# with its runtime names and toolArgs as a JSON string. Either way the
# arguments are Copilot's own: the file is `path` (not `file_path`), new text
# is `file_text` / `new_str`, str_replace_editor also carries reads
# (command "view"), and apply_patch passes the raw patch text, not an object.
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // .toolName // ""')
case "$TOOL_NAME" in
  bash|powershell)                     TOOL_NAME=Bash ;;
  create)                              TOOL_NAME=Write ;;
  edit|str_replace_editor|apply_patch) TOOL_NAME=Edit ;;
esac
TOOL_INPUT=$(echo "$INPUT" | jq -c '(.tool_input // .toolArgs // {}) | if type == "string" then (fromjson? // .) else . end')
CWD=$(echo "$INPUT" | jq -r '.cwd // ""')
[ -z "$CWD" ] && CWD=$(pwd)

# ---- locate an active self-improve session lock (walk up from cwd) ----
LOCK=""
DIR="$CWD"
while [ -n "$DIR" ] && [ "$DIR" != "/" ]; do
  if [ -f "$DIR/.cekura/selfimprove.lock" ]; then
    LOCK="$DIR/.cekura/selfimprove.lock"
    break
  fi
  DIR=$(dirname "$DIR")
done
[ -z "$LOCK" ] && exit 0   # no active session — allow everything

ROOT=$(dirname "$(dirname "$LOCK")")
SESSION_ID=$(jq -r '.session_id // empty' "$LOCK" 2>/dev/null || true)
[ -z "$SESSION_ID" ] && SESSION_ID=$(head -1 "$LOCK" 2>/dev/null | tr -dc 'A-Za-z0-9._-')
MANIFEST="$ROOT/.cekura/selfimprove.yaml"

# The skill writes its artifacts to the manifest's audit.dir and gates on its
# stochastic_min_fails, so read both (best-effort, like authority below);
# an unreadable manifest falls back to the skill defaults.
SETTINGS=$([ -f "$MANIFEST" ] && python3 - "$MANIFEST" 2>/dev/null <<'PY'
import sys
import yaml
m = yaml.safe_load(open(sys.argv[1])) or {}
r = (m.get("policy") or {}).get("reproduction") or {}
print((m.get("audit") or {}).get("dir") or "")
try:
    print(max(1, int(r.get("stochastic_min_fails", 2))))
except (TypeError, ValueError):
    print(2)
PY
)
AUDIT_DIR=$(sed -n 1p <<< "$SETTINGS")
MIN_FAILS=$(sed -n 2p <<< "$SETTINGS")
[ -n "$AUDIT_DIR" ] || AUDIT_DIR=".cekura/audit/{session_id}"
[ -n "$MIN_FAILS" ] || MIN_FAILS=2
AUDIT_DIR="${AUDIT_DIR//\{session_id\}/$SESSION_ID}"
case "$AUDIT_DIR" in /*) ;; *) AUDIT_DIR="$ROOT/$AUDIT_DIR" ;; esac
AUDIT_DIR="${AUDIT_DIR%/}"
REPRO="$AUDIT_DIR/repro.json"
CLONE="$AUDIT_DIR/clone.json"

deny() {
  jq -n --arg reason "$1" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: $reason
    }
  }'
  exit 0
}

# ---- manifest authority (best-effort; requires python3 + pyyaml) ----
# Prints allowed paths one per line, or "__UNKNOWN__" when unparseable.
authority_paths() {  # $1 = allowed_paths | forbidden_paths
  [ -f "$MANIFEST" ] || { echo "__UNKNOWN__"; return; }
  python3 - "$MANIFEST" "$1" 2>/dev/null <<'PY' || echo "__UNKNOWN__"
import sys
try:
    import yaml
except ImportError:
    sys.exit(1)
m = yaml.safe_load(open(sys.argv[1])) or {}
v = (m.get("authority") or {}).get(sys.argv[2])
if v is None:
    print("__ABSENT__")
else:
    print("\n".join(v))
PY
}

path_matches() {  # $1 = file path, $2 = newline list of prefixes/globs
  local f="$1" rel p base
  rel="${f#"$ROOT"/}"
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    base="${p%/}"
    case "$p" in
      *[\*\?]*)  # explicit glob: match as written, nothing wider
        case "$rel" in $p) return 0 ;; esac ;;
      *)          # plain path: exact file or anchored directory prefix only
        case "$rel" in "$base"|"$base"/*) return 0 ;; esac ;;
    esac
  done <<< "$2"
  return 1
}

# ---- is the reproduction gate satisfied? (session-bound, mode-strict) ----
gate_state() {  # echoes: ok | override | open
  [ -f "$REPRO" ] || { echo open; return; }
  local ob or osid
  ob=$(jq -r '.gate_override.by // empty' "$REPRO" 2>/dev/null)
  if [ "$ob" = "user" ]; then
    or=$(jq -r '.gate_override.reason // empty' "$REPRO" 2>/dev/null)
    osid=$(jq -r '.gate_override.session_id // empty' "$REPRO" 2>/dev/null)
    if [ -n "$or" ] && [ -n "$osid" ] && [ "$osid" = "$SESSION_ID" ]; then
      echo override; return
    fi
    echo open; return   # malformed override: no reason or wrong session
  fi
  local result_id mode fails n_runs rsid
  result_id=$(jq -r '.result_id // empty' "$REPRO" 2>/dev/null)
  rsid=$(jq -r '.session_id // empty' "$REPRO" 2>/dev/null)
  mode=$(jq -r '.mode // empty' "$REPRO" 2>/dev/null)
  fails=$(jq -r '.fails // 0' "$REPRO" 2>/dev/null)
  n_runs=$(jq -r '.n_runs // 0' "$REPRO" 2>/dev/null)
  [ -z "$result_id" ] && { echo open; return; }
  # Session-bound per invariant 1: a missing session_id never satisfies the gate.
  [ -n "$rsid" ] && [ "$rsid" = "$SESSION_ID" ] || { echo open; return; }
  # Incoherent counts are a malformed artifact, not a reproduction.
  [ "$n_runs" -ge 1 ] 2>/dev/null && [ "$fails" -le "$n_runs" ] 2>/dev/null || { echo open; return; }
  case "$mode" in
    deterministic) [ "$n_runs" = 1 ] && [ "$fails" = 1 ] && { echo ok; return; } ;;
    stochastic)    [ "$fails" -ge "$MIN_FAILS" ] 2>/dev/null && { echo ok; return; } ;;
  esac
  echo open
}

# Clone-phase writes (phases/clone.md) build or touch a disposable copy, never
# the agent under test: allow POSTs while clone.json says creating:true, then
# only requests whose every remote URL has a path segment equal to a recorded
# clone id. Anything else stays denied until the gate passes.
clone_scoped() {  # $1 = command
  [ -f "$CLONE" ] && [ -n "$SESSION_ID" ] || return 1
  [ "$(jq -r '.session_id // empty' "$CLONE" 2>/dev/null)" = "$SESSION_ID" ] || return 1
  if [ "$(jq -r '.creating // false' "$CLONE" 2>/dev/null)" = "true" ] \
     && ! echo "$1" | grep -qiE '(-X|--request|--method)[[:space:]=]*(PATCH|PUT|DELETE)|\bhttps?\b +(PATCH|PUT|DELETE) '; then
    return 0
  fi
  local ids urls url
  ids=$(jq -r '.ids[]? | strings | select(length > 0)' "$CLONE" 2>/dev/null)
  urls=$(echo "$1" | grep -oE "https?://[^[:space:]\"'<>;|&)]+" \
         | grep -viE '^https?://(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])')
  [ -n "$ids" ] && [ -n "$urls" ] || return 1
  while IFS= read -r url; do
    echo "$url" | sed -E 's#^https?://[^/]*##' | tr '/?#=' '\n' | grep -qxF -e "$ids" || return 1
  done <<< "$urls"
  return 0
}

GATE_MSG="Reproduction gate not satisfied for the active self-improve session (lock: $LOCK). Invariant 1 of cekura-self-improving-agent: no edit until the failure reproduces in a Cekura simulation, recorded at $REPRO with a real result_id and this session's session_id (mode deterministic: exactly 1/1 failed; stochastic: >=$MIN_FAILS fails). A failing unit/code test never substitutes. Clone-phase provider writes pass only through $CLONE (creates while creating:true, then URLs naming a recorded clone id). If reproduction needs a human action, PARK and ask; an explicit user override must be recorded as gate_override{by:user, reason, session_id}. If this session is stale, remove the lockfile with the user's approval."

STATE=$(gate_state)

case "$TOOL_NAME" in
  Edit|Write|MultiEdit|NotebookEdit)
    # Copilot's str_replace_editor reads files too; a view is not a write.
    [ "$(echo "$TOOL_INPUT" | jq -r 'objects | .command // ""')" = "view" ] && exit 0
    if [ "$(echo "$TOOL_INPUT" | jq -r 'type')" = "string" ]; then
      # apply_patch: every file the patch adds, updates, deletes or moves to
      PATCH=$(echo "$TOOL_INPUT" | jq -r '.')
      FILE_PATHS=$(sed -nE 's/^\*\*\* (Add File|Update File|Delete File|Move to): *//p' <<< "$PATCH")
      NEW_CONTENT=$(grep '^+' <<< "$PATCH")
    else
      FILE_PATHS=$(echo "$TOOL_INPUT" | jq -r '.file_path // .notebook_path // .path // ""')
      NEW_CONTENT=$(echo "$TOOL_INPUT" | jq -r '(.content // .new_string // .file_text // .new_str // (.edits // [] | map(.new_string // "") | join("\n")) // "")' 2>/dev/null)
    fi
    # No path we can identify: fail open. Claude Code always sends one, so this
    # only covers an argument shape we don't know yet, where guessing wrong would
    # deny every edit in the user's session.
    [ -z "$(tr -d '[:space:]' <<< "$FILE_PATHS")" ] && exit 0
    ALLOWED=$(authority_paths allowed_paths)
    FORBIDDEN=$(authority_paths forbidden_paths)
    INJECT=0
    echo "$NEW_CONTENT" | grep -q "CEKURA-REPRO-INJECT" && INJECT=1
    # Every path must pass; a patch touching one disallowed file is denied whole.
    while IFS= read -r FILE_PATH; do
      [ -z "$FILE_PATH" ] && continue
      case "$FILE_PATH" in /*) ;; *) FILE_PATH="$CWD/$FILE_PATH" ;; esac
      # host-agent state + session bookkeeping always writable
      case "$FILE_PATH" in
        */.cekura/*|*/.claude/*|*/.codex/*|*/.cursor/*|*/.gemini/*|*/.agents/*) continue ;;
      esac
      if [ "$FORBIDDEN" != "__UNKNOWN__" ] && [ "$FORBIDDEN" != "__ABSENT__" ] \
         && path_matches "$FILE_PATH" "$FORBIDDEN"; then
        deny "Path is in the manifest's authority.forbidden_paths ($FILE_PATH) — never editable in a self-improve session."
      fi
      if [ "$STATE" = "ok" ] || [ "$STATE" = "override" ]; then
        # gate passed — still enforce declared write authority
        if [ "$ALLOWED" != "__UNKNOWN__" ] && [ "$ALLOWED" != "__ABSENT__" ] \
           && ! path_matches "$FILE_PATH" "$ALLOWED"; then
          deny "Path is outside the manifest's authority.allowed_paths ($FILE_PATH). Declared allowed paths govern every write in a self-improve session."
        fi
        continue
      fi
      # gate open: fault injection only, and only within declared authority
      if [ "$INJECT" = 1 ]; then
        if [ "$ALLOWED" = "__UNKNOWN__" ] || [ "$ALLOWED" = "__ABSENT__" ] \
           || path_matches "$FILE_PATH" "$ALLOWED"; then
          continue   # deterministic-mode fault injection — pre-gate by design
        fi
        deny "CEKURA-REPRO-INJECT edit outside authority.allowed_paths ($FILE_PATH) — fault injection is confined to the declared editable surface."
      fi
      deny "$GATE_MSG (blocked: $TOOL_NAME on $FILE_PATH)"
    done <<< "$FILE_PATHS"
    exit 0
    ;;
  Bash)
    [ "$STATE" = "ok" ] || [ "$STATE" = "override" ] && exit 0
    CMD=$(echo "$TOOL_INPUT" | jq -r 'objects | .command // ""')
    CLONE_OK=0
    clone_scoped "$CMD" && CLONE_OK=1
    # Generic mutation heuristics — no provider list. Local hosts stay allowed
    # (mock resets, dev servers); anything mutating and remote is denied.
    if [ "$CLONE_OK" = 0 ] \
       && echo "$CMD" | grep -qiE '(-X[[:space:]]*(PATCH|POST|PUT|DELETE)|--request[[:space:]]+(PATCH|POST|PUT|DELETE)|--data|--json|-d[[:space:]])' \
       && echo "$CMD" | grep -qiE 'https?://' \
       && ! echo "$CMD" | grep -qiE 'https?://(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])'; then
      deny "$GATE_MSG (blocked: mutating HTTP request to a remote host while the gate is open)"
    fi
    if echo "$CMD" | grep -qE '^[^|]*\b(psql|mysql|mongosh|sqlcmd|sqlite3)\b' \
       && echo "$CMD" | grep -qiE '\b(UPDATE|INSERT|DELETE|DROP|ALTER)\b'; then
      deny "$GATE_MSG (blocked: database write while the gate is open)"
    fi
    # other mutating HTTP clients (heuristic)
    if [ "$CLONE_OK" = 0 ] && echo "$CMD" | grep -qiE '\bwget\b.*--(post-data|post-file|method[= ](PATCH|POST|PUT|DELETE))|\bhttps?\b +(PATCH|POST|PUT|DELETE) |\bgh api\b.*(-X *(PATCH|POST|PUT|DELETE)|--method +(PATCH|POST|PUT|DELETE)|-[fF] )'; then
      deny "$GATE_MSG (blocked: mutating HTTP request while the gate is open)"
    fi
    # shell-level file writes that would bypass the Edit gate: sed -i, tee,
    # and redirects targeting anything outside session/temp dirs
    if echo "$CMD" | grep -qE '\bsed\b[^|;]*-i|\btee\b +(-a +)?/?[A-Za-z0-9_.]'; then
      if ! echo "$CMD" | grep -qE '(sed[^|;]*-i[^|;]*|tee +(-a +)?)([^ ]*/)?(\.cekura|\.claude|\.codex|\.cursor|\.gemini|\.agents)/' ; then
        deny "$GATE_MSG (blocked: shell file write (sed -i/tee) while the gate is open — use the Reproduce flow, not Bash editing)"
      fi
    fi
    TARGETS=$(echo "$CMD" | grep -oE '>>?[[:space:]]*[^ ;|&)]+' | sed -E 's/^>>?[[:space:]]*//')
    if [ -n "$TARGETS" ]; then
      while IFS= read -r tgt; do
        case "$tgt" in
          /dev/*|/tmp/*|/proc/*|*'.cekura/'*|*'.claude/'*|*'.codex/'*|*'.cursor/'*|*'.gemini/'*|*'.agents/'*|'&'*|2*) ;;
          *) deny "$GATE_MSG (blocked: shell redirect into $tgt while the gate is open — use the Reproduce flow, not Bash editing)" ;;
        esac
      done <<< "$TARGETS"
    fi
    exit 0
    ;;
  *) exit 0 ;;
esac
