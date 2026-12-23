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
# Started from the member, so that the linter compiled above is used; inside the
# fresh copy Dart would compile it again at every run.
(
  cd "${member_dir}"
  dart run dart_code_linter:metrics check-unused-code --monorepo --analyze-private-members --root-folder="${production_root}" .
  dart run dart_code_linter:metrics check-unused-files --root-folder="${production_root}" .
)

echo "✅ Both dead-code passes are clean without exclusions"
