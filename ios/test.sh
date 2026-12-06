#!/usr/bin/env bash
# Tests voor de logica van de iOS-app op een Mac, zonder simulator of Xcode-project:
# de bestanden zonder SwiftUI/UIKit worden samen met Tests/main.swift gecompileerd.
#   cd ios && ./test.sh
# Nodig: Xcode of de Command Line Tools (swiftc). Een nieuw logica-bestand zonder
# SwiftUI/UIKit hoort in de lijst hieronder.
set -euo pipefail
cd "$(dirname "$0")"
W=Waterstand
FILES=(
  $W/WaterData.swift $W/Astro.swift $W/Format.swift
  $W/Stations.swift $W/Stations+Model.swift $W/Grenzen.swift $W/Grenzen+Model.swift
  $W/Rws.swift $W/Vaarplanner.swift
)
mkdir -p build
swiftc -swift-version 5 -O -module-name WaterstandTests -o build/tests "${FILES[@]}" Tests/main.swift
# Tijden en weekdagen zoals in Nederland, net als op de telefoon.
TZ=Europe/Amsterdam build/tests ../android/test/fixtures
