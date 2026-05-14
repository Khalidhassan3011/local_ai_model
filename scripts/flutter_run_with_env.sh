#!/usr/bin/env bash
# Runs the Flutter app. Hugging Face auth is read from the project root `.env`
# at build time (see `pubspec.yaml` assets and `lib/main.dart`).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
exec flutter run "$@"
