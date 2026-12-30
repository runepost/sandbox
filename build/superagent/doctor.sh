#!/usr/bin/env bash
# superagent-doctor: says whether runepost can really run everything it is
# configured to run, and what to fix if not.
#
#   superagent-doctor           full check, incl. a live run of every agent
#   superagent-doctor --quick   static checks only (no tokens); used at container start
#
# Nothing here is specific to one project. It reads .runepost/config.yaml
# (+ config.local.yaml, deep-merged as runepost does) and every flow in
# .runepost/flows/, collects every harness definition string
# (`harness/agent/model`, from step `agent:` chains and `orchestrator.flow`)
# and checks, for each:
#   - the harness is one runepost supports, and its binary is installed
#     (honouring `harness.<name>.command`)
#   - the harness is logged in
#   - the agent and the skills it lists exist
#   - (full mode) a tiny prompt run exactly the way runepost starts it (same
#     binary, --agent, --model and `harness.<name>.args`) really answers
# plus the project MCP configs (and that none shadows runepost's own injected
# server), the commands of `builtin: run` steps, usage-limit state, and
# `runepost validate`.
#
# Exit status: 0 = nothing failed, 1 = at least one FAIL.
set -uo pipefail

LIVE=1
[ "${1:-}" = "--quick" ] && LIVE=0

WORKDIR="${WORKDIR:-/workspace}"
RP="$WORKDIR/.runepost"
H="${HOME:-/home/agent}"
LIVE_TIMEOUT="${DOCTOR_TIMEOUT:-180}"
SUPPORTED="claude opencode copilot"   # what runepost's adapters can start

fails=0; warns=0
ok()   { printf '  ok    %s\n' "$*"; }
warn() { printf '  WARN  %s\n' "$*"; warns=$((warns + 1)); }
fail() { printf '  FAIL  %s\n' "$*"; fails=$((fails + 1)); }
hdr()  { printf '\n%s\n' "$*"; }
oneline() { tr '\n' ' ' | sed 's/  */ /g' | cut -c1-"${1:-220}"; }

# ---------------------------------------------------------------- runepost
hdr "runepost"
if ! command -v runepost >/dev/null; then
  fail "runepost binary not found (rebuild the image)"
elif [ ! -d "$RP" ]; then
  fail "$RP does not exist (run: runepost init)"
else
  out="$(cd "$WORKDIR" && runepost validate 2>&1)"; rc=$?
  if [ $rc -eq 0 ]; then
    ok "runepost validate"
  else
    fail "runepost validate"
    printf '%s\n' "$out" | grep -E '^(FAIL|WARN)' | sed 's/^/          /'
  fi
fi
[ -d "$RP" ] || { printf '\n%d failure(s). Nothing else can be checked.\n' "$fails"; exit 1; }

if ! command -v yq >/dev/null; then
  fail "yq is not installed (rebuild the image)"; echo; echo "NOT READY"; exit 1
fi

# ------------------------------------------------------- read the setup
cfg_files=("$RP/config.yaml"); [ -f "$RP/config.local.yaml" ] && cfg_files+=("$RP/config.local.yaml")
CFG="$(yq eval-all '. as $i ireduce ({}; . * $i)' "${cfg_files[@]}" 2>/dev/null)"
cfgq() { printf '%s\n' "$CFG" | yq -r "$1" 2>/dev/null; }

declare -A used_by=()      # definition string -> "flow(step) flow(step) ..."
defs_order=()
add_def() { # def where
  local d="$1" w="$2"
  [ -n "$d" ] && [ "$d" != "null" ] || return
  if [ -z "${used_by[$d]+x}" ]; then defs_order+=("$d"); used_by[$d]="$w"
  else used_by[$d]+=" $w"; fi
}
orch="$(cfgq '.orchestrator.flow // ""')"
[ -n "$orch" ] && add_def "$orch" "orchestrator"
run_cmds=()
shopt -s nullglob
for f in "$RP"/flows/*.y*ml; do
  fname="$(yq -r '.name // ""' "$f" 2>/dev/null)"; fname="${fname:-$(basename "$f")}"
  while IFS=$'\t' read -r sid agent; do
    [ -n "$agent" ] && add_def "$agent" "$fname($sid)"
  done < <(yq -r '.steps[]? | .id as $id | (.agent[]? | [$id, .] | @tsv)' "$f" 2>/dev/null)
  while IFS= read -r c; do
    [ -n "$c" ] && run_cmds+=("$c")
  done < <(yq -r '.steps[]? | select(.builtin == "run") | .command // ""' "$f" 2>/dev/null)
done
shopt -u nullglob

# Split a definition string: harness/agent/model (agent and model may be empty).
d_harness() { printf '%s' "${1%%/*}"; }
d_agent()   { local r="${1#*/}"; [ "$r" = "$1" ] && return; printf '%s' "${r%%/*}"; }
d_model()   { local r="${1#*/}"; [ "$r" = "$1" ] && return; case "$r" in */*) printf '%s' "${r#*/}";; esac; }
h_bin()     { local b; b="$(cfgq ".harness.\"$1\".command // \"\"")"; printf '%s' "${b:-$1}"; }

harnesses=()
for d in "${defs_order[@]}"; do
  hh="$(d_harness "$d")"
  [[ " ${harnesses[*]-} " == *" $hh "* ]] || harnesses+=("$hh")
done

# ------------------------------------------------------------- harnesses
hdr "harnesses used (${harnesses[*]:-none})"

# Whether a harness can run is not the same as being logged in: claude and
# copilot need a login, opencode does not (it can use a local model).
login_status() { # prints a reason; returns 0 when OK to use
  case "$1" in
    claude)
      [ -n "${ANTHROPIC_API_KEY:-}" ] && { echo "ANTHROPIC_API_KEY set"; return 0; }
      local s; s="$("$2" auth status 2>/dev/null)"
      if [ "$(printf '%s' "$s" | jq -r '.loggedIn // false' 2>/dev/null)" = "true" ]; then
        echo "logged in ($(printf '%s' "$s" | jq -r '.authMethod // "?"'))"; return 0
      fi
      echo "not logged in (run '$2' and /login, or set ANTHROPIC_API_KEY)"; return 1 ;;
    opencode)
      # A login is optional: opencode also runs local models, which need none.
      # Report what is there; the live run decides whether it works.
      local v n
      for v in ANTHROPIC_API_KEY OPENAI_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY; do
        [ -n "${!v:-}" ] && { echo "$v set"; return 0; }
      done
      n="$("$2" auth list 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | grep -vc -e '^$' -e '^No authenticated integrations')"
      [ "${n:-0}" -gt 0 ] && { echo "$n integration(s)"; return 0; }
      echo "no login (not required: local models need none; the live run checks it works)"; return 0 ;;
    copilot)
      local t
      for t in COPILOT_GITHUB_TOKEN GH_TOKEN; do
        [ -n "${!t:-}" ] && { echo "$t set"; return 0; }
      done
      grep -qs 'login\|"user"' "$H/.copilot/config.json" 2>/dev/null \
        && { echo "login found in ~/.copilot"; return 0; }
      echo "not logged in (run '$2 login', or set GH_TOKEN with Copilot access)"; return 1 ;;
  esac
  return 2
}

declare -A h_ok=() h_inst=()
for hh in "${harnesses[@]}"; do
  if [[ " $SUPPORTED " != *" $hh "* ]]; then
    fail "$hh: runepost does not support this harness (supported: $SUPPORTED)"; continue
  fi
  bin="$(h_bin "$hh")"
  if ! command -v "$bin" >/dev/null; then
    fail "$hh: '$bin' not found in PATH"; continue
  fi
  h_inst[$hh]=1
  if reason="$(login_status "$hh" "$bin")"; then
    ok "$hh: installed, $reason"; h_ok[$hh]=1
  else
    fail "$hh: $reason"
  fi
done

# Usage-limit window recorded by runepost.
if [ -f "$RP/run/state/harness.json" ]; then
  now="$(date -u +%s)"
  while IFS=$'\t' read -r name until; do
    [ -n "$until" ] && [ "$(date -u -d "$until" +%s 2>/dev/null || echo 0)" -gt "$now" ] \
      && warn "$name is in a usage-limit window until $until"
  done < <(jq -r 'to_entries[]? | [.key, (.value["blocked-until"] // .value.blocked_until // "")] | @tsv' "$RP/run/state/harness.json" 2>/dev/null)
fi

# ---------------------------------------------------------------- agents
hdr "agents and skills"

# First existing definition file of an agent, for the harness's known locations.
agent_file() {
  local n="$2" f
  case "$1" in
    claude)   set -- "$WORKDIR/.claude/agents/$n.md" "$H/.claude/agents/$n.md" ;;
    opencode) set -- "$WORKDIR/.opencode/agent/$n.md" "$WORKDIR/.opencode/agents/$n.md" \
                     "$H/.config/opencode/agent/$n.md" "$H/.config/opencode/agents/$n.md" ;;
    copilot)  set -- "$WORKDIR/.github/agents/$n.agent.md" "$WORKDIR/.github/agents/$n.md" \
                     "$H/.copilot/agents/$n.agent.md" "$H/.copilot/agents/$n.md" ;;
    *) return 1 ;;
  esac
  for f in "$@"; do [ -f "$f" ] && { echo "$f"; return 0; }; done
  return 1
}
agent_hint() {
  case "$1" in
    claude)   echo "$WORKDIR/.claude/agents/$2.md or ~/.claude/agents/$2.md" ;;
    opencode) echo "$WORKDIR/.opencode/agent/$2.md or ~/.config/opencode/agent/$2.md" ;;
    copilot)  echo "$WORKDIR/.github/agents/$2.agent.md or ~/.copilot/agents/$2.agent.md" ;;
  esac
}
# `skills:` entries in an agent file's frontmatter (inline list or YAML list).
agent_skills() {
  awk '/^---[[:space:]]*$/ {n++; next} n==1' "$1" | yq -r '.skills // [] | (if tag == "!!seq" then .[] else . end)' 2>/dev/null | grep .
}
skill_present() {
  local s="$2" d
  for d in "$WORKDIR/.claude/skills" "$H/.claude/skills" \
           "$WORKDIR/.opencode/skill" "$WORKDIR/.opencode/skills" \
           "$H/.config/opencode/skill" "$H/.config/opencode/skills" \
           "$WORKDIR/.github/skills" "$H/.copilot/skills"; do
    [ -e "$d/$s" ] && return 0
  done
  return 1
}

declare -A static_ok=()
if [ "${#defs_order[@]}" -eq 0 ]; then
  warn "no flow step or orchestrator names an agent"
fi
for d in "${defs_order[@]}"; do
  hh="$(d_harness "$d")"; ag="$(d_agent "$d")"
  [[ -n "${h_inst[$hh]:-}" ]] || continue          # unsupported/missing binary: reported above
  if [ -z "$ag" ]; then ok "$d: default agent (used by ${used_by[$d]})"; static_ok[$d]=1; continue; fi
  if f="$(agent_file "$hh" "$ag")"; then
    ok "$d: ${f/#$H/\~}"
    static_ok[$d]=1
    while IFS= read -r s; do
      [ -n "$s" ] || continue
      if skill_present "$hh" "$s"; then ok "$d: skill '$s'"
      else fail "$d: skill '$s' listed by the agent is not installed"; static_ok[$d]=0; fi
    done < <(agent_skills "$f")
  else
    static_ok[$d]=missing
    [ "$LIVE" -eq 1 ] || fail "$d: agent '$ag' not found (expected $(agent_hint "$hh" "$ag")); used by ${used_by[$d]}"
  fi
done

# ------------------------------------------- live run, as runepost does it
if [ "$LIVE" -eq 1 ]; then
  hdr "live runs (each definition started the way runepost starts it; step agents must reach runepost's MCP server)"
  PROMPT="Reply with the single word: ok"
  for d in "${defs_order[@]}"; do
    hh="$(d_harness "$d")"; ag="$(d_agent "$d")"; md="$(d_model "$d")"
    [[ -n "${h_ok[$hh]:-}" ]] || continue
    [ "${static_ok[$d]:-}" = "0" ] && continue       # a skill is missing: say so, don't spend tokens
    if [ "${used_by[$d]}" != "orchestrator" ]; then
      # a step agent steers the flow through runepost's MCP server: prove the
      # call arrives (runepost probe runs it exactly as a step, posts nothing)
      ans="$(cd "$WORKDIR" && runepost probe --timeout "${LIVE_TIMEOUT}s" "$d" 2>&1)"; rc=$?
      if [ $rc -eq 0 ]; then
        ok "$d: answered and called runepost's MCP server"
      else
        msg="$d: $(printf '%s' "${ans#runepost: $d: }" | oneline 400)"
        [ "${static_ok[$d]:-}" = "missing" ] && msg="$msg; agent '$ag' not found, expected $(agent_hint "$hh" "$ag")"
        fail "$msg (used by ${used_by[$d]})"
      fi
      continue
    fi
    bin="$(h_bin "$hh")"
    extra=(); while IFS= read -r a; do [ -n "$a" ] && extra+=("$a"); done < <(cfgq ".harness.\"$hh\".args[]?")
    case "$hh" in
      claude)   args=(-p "$PROMPT"); [ -n "$md" ] && args+=(--model "$md"); [ -n "$ag" ] && args+=(--agent "$ag") ;;
      opencode) args=(run); [ -n "$md" ] && args+=(--model "$md"); [ -n "$ag" ] && args+=(--agent "$ag"); args+=("$PROMPT") ;;
      copilot)  args=(-p "$PROMPT"); [ -n "$md" ] && args+=(--model "$md"); [ -n "$ag" ] && args+=(--agent "$ag") ;;
    esac
    args+=("${extra[@]}")
    ans="$(cd "$WORKDIR" && timeout "$LIVE_TIMEOUT" "$bin" "${args[@]}" </dev/null 2>&1)"; rc=$?
    if [ $rc -eq 0 ] && [ -n "$ans" ]; then
      ok "$d: answered"
    else
      why="exit $rc"; [ $rc -eq 124 ] && why="timed out after ${LIVE_TIMEOUT}s"
      msg="$d: run failed ($why): $(printf '%s' "$ans" | oneline)"
      [ "${static_ok[$d]:-}" = "missing" ] && msg="$msg; agent '$ag' not found, expected $(agent_hint "$hh" "$ag")"
      fail "$msg (used by ${used_by[$d]})"
    fi
  done
fi

# ------------------------------------------------------------ MCP servers
# runepost adds its own MCP server (post_comment, reject, goto_step,
# request_user) to every run: claude gets a per-run --mcp-config, opencode gets
# OPENCODE_CONFIG_CONTENT. Its URL and token change on every run, so it must not
# be written into a project config. What a project config is for is the OTHER
# MCP servers the agents need (databases, issue trackers, docs...).
hdr "MCP servers"
ok "runepost's own MCP server is injected into every run; do not list it in a project config"
[ "$LIVE" -eq 1 ] || printf '          (run superagent-doctor without --quick to prove every step agent can call it)\n'
mcp_check() { # harness file jq-path hint
  local h="$1" f="$2" key="$3" hint="$4" names n
  [ -n "$f" ] || return   # no project servers: fine, runepost's own is injected
  if ! names="$(yq -p json -o y -r "$key // {} | keys | .[]" "$WORKDIR/$f" 2>&1)"; then
    warn "$h: $f is not valid JSON ($(printf '%s' "$names" | oneline 100)); runepost still injects its own server"; return
  fi
  if printf '%s\n' "$names" | grep -qx runepost; then
    warn "$h: $f defines a server named 'runepost'. runepost injects its own per run (new URL and token every time), so this entry is stale or shadowed: remove it"
  fi
  n="$(printf '%s\n' "$names" | grep -c . || true)"
  ok "$h: $f lists $n project server(s)${names:+: $(printf '%s' "$names" | tr '\n' ' ')}"
  [ "$h" = claude ] && claude_mcp_approved "$names"
}
# claude starts a server from .mcp.json only once it is approved: in a settings
# file (enableAllProjectMcpServers / enabledMcpjsonServers) or interactively
# (stored in ~/.claude.json for this project). An unapproved one is skipped
# silently on every unattended run.
claude_mcp_approved() {
  local names="$1" sf approved="" all="" x
  for sf in "$WORKDIR/.claude/settings.json" "$WORKDIR/.claude/settings.local.json" "$H/.claude/settings.json"; do
    [ -f "$sf" ] || continue
    [ "$(yq -p json -o y -r '.enableAllProjectMcpServers // false' "$sf" 2>/dev/null)" = true ] && all=1
    approved+="$(yq -p json -o y -r '.enabledMcpjsonServers // [] | .[]' "$sf" 2>/dev/null)"$'\n'
  done
  if [ -f "$H/.claude.json" ]; then
    approved+="$(yq -p json -o y -r ".projects[\"$WORKDIR\"].enabledMcpjsonServers // [] | .[]" "$H/.claude.json" 2>/dev/null)"$'\n'
  fi
  [ -n "$all" ] && return
  for x in $names; do
    printf '%s\n' "$approved" | grep -qx "$x" && continue
    warn "claude: MCP server '$x' in .mcp.json is not approved, so unattended runs skip it. Approve it once by running 'claude' in $WORKDIR, or add \"enabledMcpjsonServers\": [\"$x\"] to .claude/settings.json"
  done
}
first_file() { local x; for x in "$@"; do [ -f "$WORKDIR/$x" ] && { printf '%s' "$x"; return; }; done; }
for h in "${harnesses[@]}"; do
  case "$h" in
  claude)
    mcp_check claude "$(first_file .mcp.json)" '.mcpServers' \
      "Add your own servers (not runepost's) with: claude mcp add --scope project <name> -- <command>, or write .mcp.json: {\"mcpServers\": {\"<name>\": {\"command\": \"...\", \"args\": []}}}" ;;
  opencode)
    mcp_check opencode "$(first_file opencode.json .opencode/opencode.json)" '.mcp' \
      "Add your own servers (not runepost's) under \"mcp\" in opencode.json: {\"mcp\": {\"<name>\": {\"type\": \"local\", \"command\": [\"...\"]}}}" ;;
  esac
done

# ----------------------------------------------- commands of builtin steps
hdr "commands run by builtin steps"
declare -A seen=()
for c in "${run_cmds[@]}"; do
  first="${c%% *}"
  [ -n "${seen[$first]+x}" ] && continue; seen[$first]=1
  if command -v "$first" >/dev/null; then ok "$first"
  else fail "$first is not installed (flow step runs: $c)"; fi
done
command -v git >/dev/null && ok "git" || fail "git is not installed"

# --------------------------------------------------------------- summary
echo
if [ "$fails" -eq 0 ]; then
  if [ "$LIVE" -eq 1 ]; then
    echo "READY: every check passed, and every harness/agent in the flows answered a live run ($warns warning(s))."
  else
    echo "READY (quick): static checks passed ($warns warning(s)). Run 'superagent-doctor' to also run every agent for real."
  fi
  exit 0
fi
echo "NOT READY: $fails failure(s), $warns warning(s)."
exit 1
