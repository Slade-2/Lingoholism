#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Tools/generate_tokens.py
python3 Tools/generate_ios_tokens.py
python3 Tools/generate_project.py
python3 Tools/build_dictionary.py
swift test
Tools/build_app.sh
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismiOS -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' -derivedDataPath build/iOSSimulator -parallel-testing-enabled NO -only-testing:LingoholismiOSTests test
if test -n "$(git ls-files R2-Tools)"; then
    echo 'ERROR: R2-Tools must never be tracked'
    exit 1
fi
