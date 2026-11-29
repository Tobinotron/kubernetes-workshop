# Shared helpers for the workshop tests. Source it: . "$(dirname "$0")/lib.sh"
# Tests run against the current kubectl context (the local kind cluster) and stop
# at the first failed expectation.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASSED=0

section() { printf '\n== %s\n' "$*"; }

# Run a command and decide yes/no: for "kubectl auth can-i" the printed answer counts,
# for anything else exit status 0 means yes.
_result() {
  local want="$1" desc="$2"; shift 2
  local got rc
  LAST_OUTPUT="$("$@" 2>&1)"; rc=$?
  if [[ "$*" == *"auth can-i"* ]]; then
    if printf '%s\n' "$LAST_OUTPUT" | grep -q "doesn't have a resource type"; then got="error (unknown resource)"
    elif printf '%s\n' "$LAST_OUTPUT" | grep -qx yes; then got=yes
    elif printf '%s\n' "$LAST_OUTPUT" | grep -qE '^no( |$)'; then got=no
    else got="error"
    fi
  elif [ $rc -eq 0 ]; then got=yes
  else got=no
  fi
  if [ "$got" = "$want" ]; then
    printf '  ok    %-28s (%s)\n' "$desc" "$want"
    PASSED=$((PASSED + 1))
  else
    printf '  FAIL  %-28s expected %s, got %s\n        command: %s\n        output:  %s\n' \
      "$desc" "$want" "$got" "$*" "$(printf '%s' "$LAST_OUTPUT" | head -3)"
    exit 1
  fi
}

expect_yes() { _result yes "$@"; }
expect_no()  { _result no "$@"; }

# expect_output <description> <expected substring> <command…>
expect_output() {
  local desc="$1" want="$2"; shift 2
  local out; out="$("$@" 2>&1)"
  if [[ "$out" == *"$want"* ]]; then
    printf '  ok    %-28s (contains "%s")\n' "$desc" "$want"
    PASSED=$((PASSED + 1))
  else
    printf '  FAIL  %-28s expected output to contain "%s"\n        command: %s\n        output:  %s\n' \
      "$desc" "$want" "$*" "$(printf '%s' "$out" | head -3)"
    exit 1
  fi
}

done_ok() { printf '\nALL OK (%d checks)\n' "$PASSED"; }
