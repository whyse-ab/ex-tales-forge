#!/usr/bin/env bash
# Tests .github/scripts/ci_changes.sh with a fake gh on PATH. No network.
# Covers scenarios 1 to 11 of issue 1336, for a pull request and a push to
# main, and scenario 12 (a push to main that changes only docs).
# CI runs it (ci.yml, Test job). Run: .github/scripts/ci_changes_test.sh
set -uo pipefail

script=$(cd "$(dirname "$0")" && pwd)/ci_changes.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# The fake gh prints the compare JSON in $tmp/compare.json, or fails when
# $tmp/fail exists.
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
dir=${FAKE_DIR:?}
if [ -e "$dir/fail" ]; then echo "gh: compare failed" >&2; exit 1; fi
cat "$dir/compare.json"
EOF
chmod +x "$tmp/bin/gh"

fails=0
cases=0

# compare_json <file>... : a compare result with these files.
# A file "old=>new" is a rename.
compare_json() {
  local f
  {
    echo '{"files":['
    local first=1
    for f in "$@"; do
      [ $first = 1 ] || echo ','
      first=0
      if [[ "$f" == *"=>"* ]]; then
        printf '{"filename":"%s","previous_filename":"%s","status":"renamed"}' "${f#*=>}" "${f%=>*}"
      else
        printf '{"filename":"%s","status":"modified"}' "$f"
      fi
    done
    echo ']}'
  } > "$tmp/compare.json"
  rm -f "$tmp/fail"
}

# check <name> <event> <expected code> <expected webkit> [BEFORE]
check() {
  local name=$1 event=$2 want_code=$3 want_webkit=$4 before=${5-abc123}
  local out code webkit
  cases=$((cases + 1))
  out=$(PATH="$tmp/bin:$PATH" FAKE_DIR="$tmp" GITHUB_REPOSITORY=whyse-ab/ex-tales-forge \
    EVENT_NAME="$event" BASE=base HEAD=head BEFORE="$before" \
    GITHUB_OUTPUT="" GITHUB_STEP_SUMMARY="" "$script")
  code=$(sed -n 's/^code=//p' <<< "$out")
  webkit=$(sed -n 's/^webkit=//p' <<< "$out")
  if [ "$code" = "$want_code" ] && [ "$webkit" = "$want_webkit" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: code=$code webkit=$webkit, want code=$want_code webkit=$want_webkit"
    fails=$((fails + 1))
  fi
}

# 1. Only docs/vision.md changed.
compare_json docs/vision.md
check "1 PR docs only" pull_request false false
check "1 push docs only (12)" push true false

# 2. Only an admin conversation page changed.
compare_json lib/ex_tales_forge_web/live/admin/conversation_live.ex
check "2 PR admin page" pull_request true false
check "2 push admin page" push true false

# 3. A creation component changed.
compare_json lib/ex_tales_forge_web/components/creation_foot.ex
check "3 PR creation_foot" pull_request true true
check "3 push creation_foot" push true true

# 4. A file under creation_live/ changed.
compare_json lib/ex_tales_forge_web/live/creation_live/talk.ex
check "4 PR creation_live/talk" pull_request true true
check "4 push creation_live/talk" push true true

# 5. Creation logic or adventure content changed.
compare_json lib/ex_tales_forge/characters/creation/parts.ex
check "5 PR creation/parts" pull_request true true
check "5 push creation/parts" push true true
compare_json priv/adventures/tin_valley/prologue.md
check "5 PR priv/adventures" pull_request true true
check "5 push priv/adventures" push true true

# 6. The shared layout or an asset changed.
compare_json lib/ex_tales_forge_web/components/layouts.ex
check "6 PR layouts" pull_request true true
check "6 push layouts" push true true
compare_json assets/css/app.css
check "6 PR assets" pull_request true true
check "6 push assets" push true true

# 7. The check or the workflow changed.
compare_json test/webkit/creation_check.py
check "7 PR creation_check" pull_request true true
check "7 push creation_check" push true true
compare_json .github/workflows/ci.yml
check "7 PR ci.yml" pull_request true true
check "7 push ci.yml" push true true

# 8. mix.lock changed.
compare_json mix.lock
check "8 PR mix.lock" pull_request true true
check "8 push mix.lock" push true true

# 9. A file is renamed from assets/js/prologue_ink.js to a name outside the list.
compare_json "assets/js/prologue_ink.js=>docs/prologue_ink.js"
check "9 PR rename out of assets" pull_request true true
check "9 push rename out of assets" push true true

# 10. The compare call fails, lists 300 files, or a push has no usable before.
compare_json docs/vision.md
touch "$tmp/fail"
check "10 PR compare fails" pull_request "" true
check "10 push compare fails" push true true
rm -f "$tmp/fail"
many=()
for i in $(seq 1 300); do many+=("docs/page$i.md"); done
compare_json "${many[@]}"
check "10 PR 300 files" pull_request true true
check "10 push 300 files" push true true
compare_json docs/vision.md
check "10 push before all zeros" push true true 0000000000000000000000000000000000000000
check "10 push before missing" push true true ""

# 11. A workflow_dispatch run.
compare_json docs/vision.md
check "11 dispatch docs only" workflow_dispatch false true

echo "$cases cases, $fails failed"
[ "$fails" -eq 0 ]
