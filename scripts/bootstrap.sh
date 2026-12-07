#!/usr/bin/env bash
# Installs the tooling needed to lint Gauge. Formatting uses the toolchain's `swift format`.
set -euo pipefail
brew list swiftlint >/dev/null 2>&1 || brew install swiftlint
