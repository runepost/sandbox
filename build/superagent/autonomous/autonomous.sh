# shellcheck shell=bash
# Routing: which harness and model handles which step. To change it, copy this file to
# /config/autonomous.sh (mounted from the host) and edit route(); it overrides this one.
#
# Available variables: STEP (spec|plan|code|test|review, also task), TASK_ID, PROMPT,
#   WORKTREE, WORKTREE_PATH, TASK_JSON (the full open-tasks.sh record).
# run_harness <claude|opencode|copilot|pi> [model]
#   starts the harness on $PROMPT unless it is at its AUTO_<HARNESS>_PARALLEL limit;
#   then nothing runs this tick and the task is picked up again on a later one.
route() {
  case "$STEP" in
    # spec|plan) run_harness claude haiku ;;
    # code)      run_harness opencode anthropic/claude-sonnet-4-5 ;;
    *)           run_harness claude ;;
  esac
}
