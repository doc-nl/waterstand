#!/usr/bin/env bash
# Tests voor de logica van de iOS-app op een Mac, zonder simulator of Xcode-project:
# de bestanden zonder SwiftUI/UIKit worden samen met Tests/main.swift gecompileerd.
#   cd ios && ./test.sh
# Nodig: Xcode of de Command Line Tools (swiftc). Zie ook `swift test` (Package.swift) voor de
# XCTest-tests in WaterstandTests/.
set -euo pipefail
cd "$(dirname "$0")"
# Alle bestanden zonder SwiftUI/UIKit (de logica) gaan mee; nieuwe komen er vanzelf bij.
FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(grep -L -E "import (SwiftUI|UIKit|MapKit|WidgetKit)" Waterstand/*.swift)
mkdir -p build
swiftc -swift-version 5 -O -module-name WaterstandTests -o build/tests "${FILES[@]}" Tests/main.swift
# Tijden en weekdagen zoals in Nederland, net als op de telefoon.
TZ=Europe/Amsterdam build/tests ../android/test/fixtures
