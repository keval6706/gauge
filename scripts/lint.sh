#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift format lint --strict -r App Packages/GaugeKit/Sources Packages/GaugeKit/Tests
swiftlint --strict
