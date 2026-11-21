#!/usr/bin/env bash
# Build one Mojo tester for all selected modules, following Bajo's runner pattern.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"
if [ "$#" -eq 0 ]; then
  set -- test
fi

declare -A selected_tests=()
for test_path in "$@"; do
  if [ ! -e "$test_path" ]; then
    echo "Test path does not exist: $test_path" >&2
    exit 1
  fi
  test_path="$(realpath -- "$test_path")"
  while IFS= read -r -d '' test_file; do
    selected_tests["$test_file"]=1
  done < <(find "$test_path" -type f -name 'test_*.mojo' -not -path '*/.pixi/*' -print0)
done
if [ "${#selected_tests[@]}" -eq 0 ]; then
  echo "No Mojo test modules found in: $*" >&2
  exit 1
fi
mapfile -d '' -t test_files < <(printf '%s\0' "${!selected_tests[@]}" | sort -z)
runner="$repo_root/test/run_tests.mojo"
runner_source="$(tr -d '[:space:]' < "$runner")"
flags=(-D RAYLIB_TEST_FILTERED=1)
for test_file in "${test_files[@]}"; do
  relative="${test_file#"$repo_root/"}"
  module="${relative%.mojo}"
  module="${module//\//.}"
  alias="$(basename "${test_file%.mojo}")"
  if [[ "$runner_source" != *"import${module}as${alias}"* ||
        "$runner_source" != *"module_selected[\"$alias\"]()"* ||
        "$runner_source" != *"tests.run(\"$relative\",$alias.run_tests[True]"* ]]; then
    echo "Test missing from test/run_tests.mojo: $relative" >&2
    exit 1
  fi
  flags+=(-D "RAYLIB_TEST_$alias=1")
done

test_dir="$(mktemp -d "${TMPDIR:-/tmp}/raylib-tests.XXXXXX")"
trap 'rm -rf -- "$test_dir"' EXIT
mojo build -I "$repo_root" "${flags[@]}" "$runner" -o "$test_dir/run"
"$test_dir/run"
