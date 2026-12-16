#!/usr/bin/env bash
# Telepíti a hiányzó build-eszközöket (Godot, export template, Android SDK), majd debug APK-t épít.
# Használat: scripts/build_apk.sh   ->  build/retro-games.apk
set -euo pipefail

GODOT_VERSION="4.8-stable"
GODOT=/opt/godot/godot
SDK=/opt/android-sdk
KEYSTORE=/opt/keys/debug.keystore
TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION/-/.}"
GH="https://github.com/godotengine/godot/releases/download/$GODOT_VERSION"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DL="$(mktemp -d)"

if [ ! -x "$GODOT" ]; then
  curl -sSL -o "$DL/godot.zip" "$GH/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  mkdir -p /opt/godot && unzip -q -o "$DL/godot.zip" -d /opt/godot
  mv "/opt/godot/Godot_v${GODOT_VERSION}_linux.x86_64" "$GODOT"
fi

if [ ! -f "$TPL_DIR/android_debug.apk" ]; then
  curl -sSL -o "$DL/tpl.tpz" "$GH/Godot_v${GODOT_VERSION}_export_templates.tpz"
  mkdir -p "$TPL_DIR" && unzip -q -j -o "$DL/tpl.tpz" 'templates/android*' 'templates/version.txt' -d "$TPL_DIR"
fi

# Javított motor (lásd engine/README.md): a hivatalos sablonban kicseréljük az arm64 motorkönyvtárat.
SO_XZ="$ROOT/engine/libgodot_android.template_debug.arm64.so.xz"
if [ -f "$SO_XZ" ]; then
  SUM="$(sha256sum "$SO_XZ" | cut -c1-16)"
  if [ "$(cat "$TPL_DIR/.engine_patch" 2>/dev/null)" != "$SUM" ]; then
    [ -f "$TPL_DIR/android_debug.orig.apk" ] || cp "$TPL_DIR/android_debug.apk" "$TPL_DIR/android_debug.orig.apk"
    python3 - "$TPL_DIR/android_debug.orig.apk" "$TPL_DIR/android_debug.apk" "$SO_XZ" <<'PY'
import lzma, sys, zipfile
src, dst, so = sys.argv[1:]
data = lzma.open(so).read()
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst, "w") as zo:
    for it in zi.infolist():
        buf = data if it.filename == "lib/arm64-v8a/libgodot_android.so" else zi.read(it)
        zo.writestr(it, buf, compress_type=it.compress_type)
PY
    echo "$SUM" > "$TPL_DIR/.engine_patch"
  fi
fi

if [ ! -d "$SDK/build-tools/36.1.0" ]; then
  curl -sSL -o "$DL/clt.zip" https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
  mkdir -p "$SDK/cmdline-tools" && unzip -q -o "$DL/clt.zip" -d "$DL/clt"
  rm -rf "$SDK/cmdline-tools/latest" && mv "$DL/clt/cmdline-tools" "$SDK/cmdline-tools/latest"
  yes | "$SDK/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true
  "$SDK/cmdline-tools/latest/bin/sdkmanager" "platform-tools" "build-tools;36.1.0" "platforms;android-36" >/dev/null
fi

if [ ! -f "$KEYSTORE" ]; then
  mkdir -p "$(dirname "$KEYSTORE")"
  keytool -genkeypair -keystore "$KEYSTORE" -storepass android -alias androiddebugkey -keypass android \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
rm -rf "$DL"

# Az editor beállításait csak akkor írja, ha még nincsenek meg.
"$GODOT" --headless --editor --quit --path "$ROOT" >/dev/null 2>&1 || true
ES="$(ls "$HOME"/.config/godot/editor_settings-4*.tres | head -1)"
JAVA_HOME_DIR="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
sed -i \
  -e "s#^export/android/android_sdk_path = .*#export/android/android_sdk_path = \"$SDK\"#" \
  -e "s#^export/android/java_sdk_path = .*#export/android/java_sdk_path = \"$JAVA_HOME_DIR\"#" \
  -e "s#^export/android/debug_keystore = .*#export/android/debug_keystore = \"$KEYSTORE\"#" "$ES"
grep -q '^export/android/debug_keystore_user' "$ES" || \
  sed -i 's#^export/android/debug_keystore_pass = .*#&\nexport/android/debug_keystore_user = "androiddebugkey"#' "$ES"

mkdir -p "$ROOT/build"
"$GODOT" --headless --path "$ROOT" --export-debug "Android" "$ROOT/build/retro-games.apk"
test -s "$ROOT/build/retro-games.apk" && echo "OK: $ROOT/build/retro-games.apk"
