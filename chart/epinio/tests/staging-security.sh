#!/usr/bin/env bash
# Render checks for the staging ServiceAccount and builder-image role defaults.
#
# Usage:
#   chart/epinio/tests/staging-security.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
CHART="$(cd "$HERE/.." && pwd)"
FAILS=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

render() {
  helm template epinio "$CHART" --namespace epinio --set global.domain=example.local --show-only "$1"
}

expect_contains() {
  local haystack="$1"
  local needle="$2"
  local label="$3"
  if printf '%s\n' "$haystack" | grep -F -q -- "$needle"; then
    pass "$label"
  else
    fail "$label"
  fi
}

expect_absent() {
  local haystack="$1"
  local needle="$2"
  local label="$3"
  if printf '%s\n' "$haystack" | grep -F -q -- "$needle"; then
    fail "$label"
  else
    pass "$label"
  fi
}

sa="$(render templates/staging-serviceaccount.yaml)"
expect_contains "$sa" "name: epinio-staging" "staging ServiceAccount is epinio-staging"
expect_contains "$sa" "automountServiceAccountToken: false" "staging ServiceAccount disables token automount"

scripts="$(render templates/stage-scripts/stage-scripts.yaml)"
expect_contains "$scripts" '"serviceAccountName":"epinio-staging"' "default staging serviceAccountName is epinio-staging"
expect_absent "$scripts" 'builder: "*"' "base stage scripts do not use a wildcard builder matcher"

roles="$(
  render templates/default-user.yaml
  render templates/rbac-roles.yaml
)"
expect_absent "$roles" "builderimage_write" "default and built-in roles do not grant builderimage_write"
expect_contains "$roles" "builderimage_read" "default and built-in roles keep builderimage_read"

user_role="$(render templates/default-user.yaml)"
if printf '%s\n' "$user_role" | grep -E -q '^[[:space:]]+$'; then
  fail "default-user.yaml rendered a whitespace-only line"
else
  pass "default-user.yaml has no whitespace-only line"
fi

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS check(s) failed"
  exit 1
fi

echo "all staging security render checks passed"
