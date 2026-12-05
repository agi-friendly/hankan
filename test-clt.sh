#!/bin/zsh
set -euo pipefail
cd -- "${0:A:h}"
mkdir -p build/clt-tests build/swift-module-cache
sources=(Sources/*.swift)
sources=(${sources:#Sources/main.swift})
xcrun swiftc -swift-version 5 -target arm64-apple-macosx15.0 -D HANKAN_CLT_TESTS \
  -module-cache-path "$PWD/build/swift-module-cache" \
  "${sources[@]}" Tests/HankanTests.swift Tests/RegressionFixtureTests.swift Tools/CLTTestSupport.swift \
  -o build/clt-tests/HankanChecks
HANKAN_FIXTURE_ROOT="$PWD/Tests/Fixtures/TranslationRegression/v1" build/clt-tests/HankanChecks
