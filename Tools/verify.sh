#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Tools/generate_tokens.py
python3 Tools/generate_project.py
python3 Tools/build_dictionary.py
swift test
Tools/build_app.sh
xcodebuild -project Lingoholism.xcodeproj -target LingoholismiOS -sdk iphonesimulator -configuration Debug SYMROOT=build/iOSManual CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build
rm -rf build/iOSManual/Debug-iphonesimulator/LingoholismiOS.app
if test -n "$(git ls-files R2-Tools)"; then
    echo 'ERROR: R2-Tools must never be tracked'
    exit 1
fi
