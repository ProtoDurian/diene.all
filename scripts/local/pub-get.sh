#!/usr/bin/env bash
set -euo pipefail

# Flutter before 3.50 copies plugins with rsync into this folder, but does not make it. Without it a clean Mac stops here.
mkdir -p build/ios/SourcePackages
flutter pub get
