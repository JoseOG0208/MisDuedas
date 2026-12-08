#!/bin/zsh
# Genera un .ipa sin firmar para instalar con SideStore (SideStore lo firma con tu Apple ID).
# Uso: ./scripts/build-ipa.sh   → crea build/MisDeudas.ipa
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/ipa
xcodebuild -project MisDeudas.xcodeproj -scheme MisDeudas -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build | grep -E "error:|BUILD" || true
APP=build/dd/Build/Products/Release-iphoneos/MisDeudas.app
[[ -d "$APP" ]] || { echo "No se generó $APP"; exit 1; }
mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
(cd build/ipa && zip -qr ../MisDeudas.ipa Payload)
echo "Listo: $(pwd)/build/MisDeudas.ipa"
