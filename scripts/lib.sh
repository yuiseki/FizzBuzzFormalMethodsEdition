# Shared helpers for verification scripts. Source this file.
#
# run_check records one verification result in reports/latest/results.tsv:
#   id  tool  version  property  scope  assumptions  status  seconds  log
# Status is derived from the exit code of the command, never assumed:
#   0 -> PASS, 3 -> UNSUPPORTED (tool missing), 124 -> TIMEOUT, else FAIL.
# With EXPECT=fail (negative controls), a failing command whose log matches
# EXPECT_PATTERN is recorded as PASS ("failed as expected"), a passing one as FAIL.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="$ROOT/.tools"
# shellcheck source=toolchain.env
source "$ROOT/scripts/toolchain.env"
REPORT_DIR="$ROOT/reports/latest"
RESULTS="$REPORT_DIR/results.tsv"
LOGS="$REPORT_DIR/logs"
mkdir -p "$LOGS"
[ -f "$RESULTS" ] || printf 'id\ttool\tversion\tproperty\tscope\tassumptions\tstatus\tseconds\tlog\n' > "$RESULTS"
export RUSTUP_HOME="${RUSTUP_HOME:-$(rustup show home 2>/dev/null || echo "$HOME/.rustup")}"
TIMEOUT_SECS="${TIMEOUT_SECS:-1800}"

# Limit memory and CPU when systemd user scopes are available (developer machines).
limited() {
  if [ -z "${CI:-}" ] && command -v systemd-run >/dev/null && systemctl --user is-system-running >/dev/null 2>&1; then
    systemd-run --user --scope -q -p MemoryMax="${MEMORY_MAX:-8G}" -p MemorySwapMax=0 -p CPUQuota="${CPU_QUOTA:-400%}" -- "$@"
  else
    "$@"
  fi
}

run_check() {
  local id="$1" tool="$2" version="$3" property="$4" scope="$5" assumptions="$6"; shift 6
  [ "$1" = "--" ] && shift
  local log="$LOGS/$id.log" start end secs code status
  start=$(date +%s.%N)
  ( cd "$ROOT" && limited timeout "$TIMEOUT_SECS" "$@" ) > "$log" 2>&1
  code=$?
  end=$(date +%s.%N); secs=$(awk -v a="$start" -v b="$end" 'BEGIN { printf "%.1f", b - a }')
  if [ "${EXPECT:-pass}" = "fail" ]; then
    if [ $code -ne 0 ] && [ $code -ne 3 ] && [ $code -ne 124 ] && grep -qE "${EXPECT_PATTERN:-.}" "$log"; then status=PASS
    elif [ $code -eq 3 ]; then status=UNSUPPORTED
    elif [ $code -eq 124 ]; then status=TIMEOUT
    else status=FAIL; fi
  else
    case $code in 0) status=PASS;; 3) status=UNSUPPORTED;; 124) status=TIMEOUT;; *) status=FAIL;; esac
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$tool" "$version" "$property" "$scope" \
    "$assumptions" "$status" "$secs" "logs/$id.log" >> "$RESULTS"
  printf '%-12s %-40s %6ss  (%s)\n' "$status" "$id" "$secs" "$tool"
  [ "$status" = PASS ]
}

# Record a check that was deliberately not run.
skip_check() {
  local id="$1" tool="$2" reason="$3"
  printf '%s\t%s\t-\t-\t-\t-\tSKIPPED\t0\t%s\n' "$id" "$tool" "$reason" >> "$RESULTS"
  printf '%-12s %-40s  (%s: %s)\n' SKIPPED "$id" "$tool" "$reason"
}

require_tool() { [ -x "$1" ] || { echo "UNSUPPORTED: $1 not found; run 'make setup'"; exit 3; }; }
