#!/usr/bin/env bash
# Decides the outputs of the "Changed files" job in .github/workflows/ci.yml.
#
# code:   false only on a pull request (or a dispatched run) whose changed
#         files are all under docs/. Always true on a push to main.
# webkit: true when a changed file, or the old name of a renamed file, can
#         affect the creation page (/new/tin_valley). Also true when the
#         changed files are not known for sure: the compare call fails, the
#         compare lists 300 files (the API limit), a push has no usable
#         "before" commit, and on every workflow_dispatch run.
#
# Both outputs read the same compare result. Writes code= and webkit= to
# stdout, or to the file in GITHUB_OUTPUT when it is set, and the summary to
# the file in GITHUB_STEP_SUMMARY when it is set.
#
# Run: EVENT_NAME=pull_request BASE=<sha> HEAD=<sha> .github/scripts/ci_changes.sh
set -uo pipefail

event=${EVENT_NAME:-}
repo=${GITHUB_REPOSITORY:-}

# A changed file runs WebKit when it matches one of these patterns.
webkit_patterns=(
  # The creation page.
  'lib/ex_tales_forge_web/live/creation_live.ex'
  'lib/ex_tales_forge_web/live/creation_live/*'
  'lib/ex_tales_forge_web/components/creation_*'
  # The creation logic and the adventure content it reads.
  'lib/ex_tales_forge/characters/creation.ex'
  'lib/ex_tales_forge/characters/creation/*'
  'lib/ex_tales_forge/characters/drafts.ex'
  'lib/ex_tales_forge/characters/drafts/*'
  'lib/ex_tales_forge/characters/premade.ex'
  'lib/ex_tales_forge/world/adventures.ex'
  'lib/ex_tales_forge/world/adventures/*'
  'priv/adventures/*'
  # The shared layout and the page shell.
  'lib/ex_tales_forge_web/components/layouts.ex'
  'lib/ex_tales_forge_web/components/layouts/*'
  'lib/ex_tales_forge_web/router.ex'
  'lib/ex_tales_forge_web/endpoint.ex'
  'lib/ex_tales_forge_web/live_auth.ex'
  'lib/ex_tales_forge_web/player_gate.ex'
  'lib/ex_tales_forge_web/page_meta.ex'
  'lib/ex_tales_forge_web/assign_page_title.ex'
  'lib/ex_tales_forge_web/plugs/*'
  'lib/ex_tales_forge/accounts.ex'
  'lib/ex_tales_forge/accounts/*'
  # Assets.
  'assets/*'
  'priv/static/*'
  # The check and its server.
  'test/webkit/*'
  'test/support/webkit/*'
  'test/support/rival_writer.ex'
  # The workflow, configuration, dependencies and database.
  '.github/workflows/ci.yml'
  'config/*'
  'mix.exs'
  'mix.lock'
  'priv/repo/*'
)

# Prints the files of the arguments that match a WebKit pattern, one per line.
matching_files() {
  local file pattern
  for file in "$@"; do
    for pattern in "${webkit_patterns[@]}"; do
      # shellcheck disable=SC2254 # The pattern is a glob on purpose.
      case "$file" in $pattern) echo "$file"; break ;; esac
    done
  done
}

known=true
reason=""
if [ "$event" = push ]; then
  code=true
  base=${BEFORE:-}
  head=${HEAD:-}
  if [ -z "$base" ] || [[ "$base" =~ ^0+$ ]]; then
    known=false
    reason="the push has no usable before commit"
  fi
else
  base=${BASE:-main}
  head=${HEAD:-}
fi

count=0
files=()
if [ "$known" = true ]; then
  if compare=$(gh api "repos/$repo/compare/$base...$head" 2>/dev/null) &&
    count=$(jq -e '.files | arrays | length' <<< "$compare" 2>/dev/null); then
    mapfile -t files < <(jq -r '.files[] | .filename, (.previous_filename // empty)' <<< "$compare")
  else
    known=false
    reason="the compare call failed"
  fi
fi

outside=""
if [ "$event" != push ]; then
  # A change that lists 300 files, the API limit, counts as code.
  if [ "$known" = true ]; then
    outside=$(printf '%s\n' ${files[@]+"${files[@]}"} | grep -v '^docs/' | grep -v '^$' || true)
    if [ -n "$outside" ] || [ "$count" -ge 300 ]; then code=true; else code=false; fi
  else
    # As before: a failed compare leaves code empty, and every check runs.
    code=""
  fi
fi

causes=""
if [ "$event" = workflow_dispatch ]; then
  webkit=true
  why="a dispatched run always runs WebKit"
elif [ "$known" = false ]; then
  webkit=true
  why="$reason"
elif [ "$count" -ge 300 ]; then
  webkit=true
  why="the compare lists $count files, the API limit"
else
  causes=$(matching_files ${files[@]+"${files[@]}"})
  if [ -n "$causes" ]; then
    webkit=true
    why="these changed files can affect the creation page"
  else
    webkit=false
    why="no changed file can affect the creation page"
  fi
fi

{
  echo "code=$code"
  echo "webkit=$webkit"
} >> "${GITHUB_OUTPUT:-/dev/stdout}"

{
  if [ "$known" = true ]; then
    echo "Changed files: $count. Outside docs/: ${outside:-none}. Code checks run: ${code:-true}."
  else
    echo "Changed files: not known ($reason). Code checks run: ${code:-true}."
  fi
  if [ "$webkit" = true ]; then
    echo "WebKit runs: $why."
  else
    echo "WebKit is skipped: $why."
  fi
  if [ -n "$causes" ]; then
    while IFS= read -r f; do echo "- $f"; done <<< "$causes"
  fi
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
