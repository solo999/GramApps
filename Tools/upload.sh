#!/bin/bash
# Выгружает архив в App Store Connect (подпись для магазина делает Apple через API-ключ GrammON).
#   bash Tools/upload.sh GramCalc /path/to/GramCalc.xcarchive
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; source ~/.config/grammon/appstore-connect.env; set +a
KEY="${ASC_KEY_PATH/#\~/$HOME}"
OUT="$(mktemp -d)"
xcodebuild -exportArchive -archivePath "$2" -exportOptionsPlist AppStore/ExportOptions.plist -exportPath "$OUT" \
  -allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" 2>&1 \
  | grep -E "error|Upload|EXPORT|uploaded|succeeded|failed" | sort -u
