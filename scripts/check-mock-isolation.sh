#!/bin/bash
#
# Fails when the in-process mock backend could reach, or has reached, a non-Mock build.
#
#   scripts/check-mock-isolation.sh                    # source check (runs in ci-build.sh)
#   scripts/check-mock-isolation.sh --binary <path>    # scan a built .xcarchive / .app / binary
#
set -eo pipefail

cd "$(dirname "$0")/.."

# Mock-only identifiers. None of these may appear in a Release binary.
MOCK_MARKERS=(MockBackend MockURLProtocol MockSeedData mock.bofa.local
              mock.customer1 mock.customer2 mock.teller mock.ops mock-only-)
# Sign-ins of the real services' seed data. These may not appear in this repository at all.
REAL_SEED_USERS=(dana.whitfield marcus.oyelaran teller01 ops.batch svc.payments)

failures=0
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }

check_binary() {
  local target="$1" marker file
  [ -e "$target" ] || { echo "No such file or directory: $target" >&2; exit 2; }
  # Short Swift string literals can be stored inline in code rather than as contiguous
  # bytes, so the type names (kept in symbol and reflection metadata) are the reliable signal.
  for marker in "${MOCK_MARKERS[@]}" "${REAL_SEED_USERS[@]}"; do
    while IFS= read -r file; do
      fail "'$marker' found in $file"
    done < <(grep -rlaF -e "$marker" "$target" || true)
  done
}

# Prints "file:line: text" for lines matching $1 that are outside an `#if MOCK_API` block.
unguarded() {
  awk -v pattern="$1" '
    FNR == 1 { depth = 0 }
    /^[[:space:]]*#if[[:space:]]/ {
      depth++
      mock[depth] = ($0 ~ /^[[:space:]]*#if[[:space:]]+MOCK_API[[:space:]]*$/)
      next
    }
    /^[[:space:]]*#(else|elseif)/ { mock[depth] = 0; next }
    /^[[:space:]]*#endif/ { depth--; next }
    {
      guarded = 0
      for (i = 1; i <= depth; i++) if (mock[i]) guarded = 1
      if (!guarded && $0 !~ /^[[:space:]]*\/\// && $0 ~ pattern) print FILENAME ":" FNR ": " $0
    }
  ' "${@:2}"
}

check_sources() {
  local file line user pattern

  for file in BofAMobile/Mock/*.swift; do
    if [ -n "$(unguarded '[^[:space:]]' "$file")" ]; then
      fail "$file has code outside #if MOCK_API"
    fi
  done

  pattern='(^|[^A-Za-z])Mock(Backend|URLProtocol|SeedData|Account)|mock[.]bofa[.]local|mock[.](customer|teller|ops)|mock-only-|[.]mock([^A-Za-z]|$)'
  while IFS= read -r line; do
    fail "mock reference outside #if MOCK_API: $line"
  done < <(find BofAMobile -name '*.swift' ! -path 'BofAMobile/Mock/*' -print0 \
             | while IFS= read -r -d '' file; do unguarded "$pattern" "$file"; done)

  for user in "${REAL_SEED_USERS[@]}"; do
    while IFS= read -r line; do
      fail "real-environment sign-in '$user' in $line"
    done < <(grep -rnF -e "$user" BofAMobile BofAMobileTests README.md AGENTS.md || true)
  done

  for file in project.yml BofAMobile.xcodeproj/project.pbxproj; do
    # Debug and Release must both exclude BofAMobile/Mock.
    if [ "$(grep -c 'EXCLUDED_SOURCE_FILE_NAMES.*BofAMobile/Mock/\*' "$file" || true)" -lt 2 ]; then
      fail "$file does not exclude BofAMobile/Mock from the Debug and Release configurations"
    fi
  done
}

if [ "$1" = "--binary" ]; then
  [ -n "$2" ] || { echo "usage: $0 --binary <path>" >&2; exit 2; }
  check_binary "$2"
else
  check_sources
fi

if [ "$failures" -gt 0 ]; then
  echo "==> Mock isolation check failed ($failures)" >&2
  exit 1
fi
echo "==> Mock isolation OK"
