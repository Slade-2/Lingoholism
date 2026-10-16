#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Tools/generate_tokens.py
python3 Tools/generate_project.py
python3 Tools/build_dictionary.py
swift test
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismMac -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- build
xcodebuild -project Lingoholism.xcodeproj -target LingoholismiOS -sdk iphonesimulator -configuration Debug SYMROOT=build/iOSManual CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build
if test -n "$(git ls-files R2-Tools)"; then
    echo 'ERROR: R2-Tools must never be tracked'
    exit 1
fi
