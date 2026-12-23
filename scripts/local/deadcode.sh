#!/usr/bin/env bash
set -euo pipefail

root_dir="$(git rev-parse --show-toplevel)"
cd "${root_dir}"

member_dir="packages/diene_dart_lib"

dart pub get

production_root="$(mktemp -d)"
trap 'rm -rf "${production_root}"' EXIT

echo "🔎 Repository dead-code pass (library + tests + example)"
(
  cd "${member_dir}"
  dart run dart_code_linter:metrics check-unused-code --analyze-private-members lib test example
  dart run dart_code_linter:metrics check-unused-files lib test example
)

echo "🔎 Production dead-code pass (published entrypoints, tests excluded)"
cp "${member_dir}/analysis_options.yaml" "${production_root}/analysis_options.yaml"
yq 'del(.resolution)' "${member_dir}/pubspec.yaml" >"${production_root}/pubspec.yaml"
cp -R "${member_dir}/lib" "${production_root}/lib"
mkdir -p "${production_root}/bin"
cp "${member_dir}/tool/deadcode_entrypoints.dart" "${production_root}/bin/main.dart"
dart pub get --directory "${production_root}"

# Inside the fresh copy Dart compiles the linter again. The one compiled above does
# the same only if the copy resolved every package to the version used here.
packages() { jq -er '.packages[] | select(.rootUri != "../") | "\(.name) \(.rootUri)"' "$1/.dart_tool/package_config.json" | LC_ALL=C sort; }
linter_dir="${production_root}"
if copied="$(packages "${production_root}")" && here="$(packages .)" &&
  missing="$(LC_ALL=C comm -23 <(echo "${copied}") <(echo "${here}"))" && [ -z "${missing}" ]; then
  linter_dir="${member_dir}"
else
  echo "ℹ️ The copy resolved other package versions than the workspace, so its own linter is compiled and used"
fi
(
  cd "${linter_dir}"
  dart run dart_code_linter:metrics check-unused-code --monorepo --analyze-private-members --root-folder="${production_root}" .
  dart run dart_code_linter:metrics check-unused-files --root-folder="${production_root}" .
)

echo "✅ Both dead-code passes are clean without exclusions"
