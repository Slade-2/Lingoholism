#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
root="$PWD"
configuration="${1:-Debug}"
case "$configuration" in Debug|Release) ;; *) print -u2 '仅支持 Debug 或 Release'; exit 1;; esac
identity='0EEE41C8B2328176C2A3AE2A1E805F97BD274857'
if ! security find-identity -v -p codesigning | rg -q "$identity \"R2-Tools Dev\""; then
    print -u2 '固定签名身份 R2-Tools Dev 不可用；停止，不回退 ad-hoc。'
    exit 1
fi
if pgrep -f "^${root}/build/Lingoholism.app/Contents/MacOS/Lingoholism$" >/dev/null; then
    print -u2 '请先退出 build/Lingoholism.app，再替换交付构建。'
    exit 1
fi
python3 Tools/generate_project.py
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismMac \
    -configuration "$configuration" -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath build/DerivedData ARCHS=arm64 \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" CODE_SIGNING_ALLOWED=YES clean build
# Xcode signs during the build; delivery copies the signed bundle without re-signing.
stage="$root/build/.signed-delivery-stage"
check_directory="$(mktemp -d "$root/build/.signing-check.XXXXXX")"
trap 'rm -rf "$stage" "$check_directory"' EXIT
rm -rf "$stage"
ditto "build/DerivedData/Build/Products/$configuration/Lingoholism.app" "$stage"
codesign --verify --deep --strict "$stage"
codesign --display --extract-certificates="$check_directory/chain-" "$stage"
actual_identity="$(openssl x509 -inform DER -in "$check_directory/chain-0" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d ':')"
if [[ "$actual_identity" != "$identity" ]]; then
    print -u2 '签名证书指纹不匹配；保留原交付App并停止。'
    exit 1
fi
rm -rf "$root/build/Lingoholism.app"
mv "$stage" "$root/build/Lingoholism.app"
codesign --verify --deep --strict "$root/build/Lingoholism.app"
{
    print 'Identity: R2-Tools Dev'
    print "Certificate SHA-1: $identity"
    print "Configuration: $configuration (arm64)"
    openssl x509 -inform DER -in "$check_directory/chain-0" -noout -dates -fingerprint -sha256
    codesign --display --verbose=4 "$root/build/Lingoholism.app" 2>&1
    codesign --display --requirements - "$root/build/Lingoholism.app" 2>&1
} > build/signing-info.txt
# Keep one delivery bundle; retain compilation caches and any QA bundles under build/QA/.
rm -rf "$root/build/DerivedData/Build/Products/Debug/Lingoholism.app" \
       "$root/build/DerivedData/Build/Products/Release/Lingoholism.app"
print "Signed delivery: $root/build/Lingoholism.app"
