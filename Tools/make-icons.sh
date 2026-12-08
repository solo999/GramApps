#!/bin/bash
# Пересобирает иконки обоих приложений из логотипа GramSense.
#  - AppIcon.icon (Icon Composer, macOS 26+): светлая основная, тёмная для тёмного стиля иконок;
#  - AppIcon.appiconset: светлая, для macOS 14–15.
# Запуск из папки проекта: bash Tools/make-icons.sh
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"

make_set() { # $1 = папка приложения, $2 = SF Symbol значка
  local app="$1" badge="$2"
  local cat="$app/Assets.xcassets" set="$app/Assets.xcassets/AppIcon.appiconset" icon="$app/AppIcon.icon"

  # --- .appiconset (светлая)
  mkdir -p "$set"
  find "$set" -name '*.png' -delete
  swift Tools/make-icons.swift "$badge" "$TMP/$app.png" light
  local images=""
  for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/$app.png" --out "$set/icon_${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/$app.png" --out "$set/icon_${s}@2x.png" >/dev/null
    images+="{\"idiom\":\"mac\",\"scale\":\"1x\",\"size\":\"${s}x${s}\",\"filename\":\"icon_${s}.png\"},"
    images+="{\"idiom\":\"mac\",\"scale\":\"2x\",\"size\":\"${s}x${s}\",\"filename\":\"icon_${s}@2x.png\"},"
  done
  printf '{"images":[%s],"info":{"author":"xcode","version":1}}\n' "${images%,}" > "$set/Contents.json"
  printf '{"info":{"author":"xcode","version":1}}\n' > "$cat/Contents.json"

  # --- .icon (светлая + тёмная): фон — заливка, G и значок — слой
  mkdir -p "$icon/Assets"
  swift Tools/make-icons.swift "$badge" "$icon/Assets/mark-light.png" light layer
  swift Tools/make-icons.swift "$badge" "$icon/Assets/mark-dark.png" dark layer
  cat > "$icon/icon.json" <<'JSON'
{
  "fill-specializations" : [
    { "value" : { "solid" : "srgb:1.00000,1.00000,1.00000,1.00000" } },
    { "appearance" : "dark", "value" : { "solid" : "srgb:0.00000,0.00000,0.00000,1.00000" } }
  ],
  "groups" : [
    {
      "layers" : [
        {
          "name" : "mark",
          "image-name-specializations" : [
            { "value" : "mark-light.png" },
            { "appearance" : "dark", "value" : "mark-dark.png" }
          ]
        }
      ],
      "shadow" : { "kind" : "none", "opacity" : 0 },
      "translucency" : { "enabled" : false, "value" : 0 }
    }
  ],
  "supported-platforms" : {
    "squares" : [ "macOS" ]
  }
}
JSON
}

make_set CalcApp plus.forwardslash.minus
make_set CurrencyApp arrow.left.arrow.right
rm -r "$TMP"
echo "Готово"
