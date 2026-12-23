#!/bin/bash
set -e
cd "$(dirname "$0")"

COMMIT_MSG="${1:-}"
GITHUB_REPO="TimCorner/LegiLocal"

if [ -f "VERSION" ]; then
  APP_VERSION="$(tr -d '[:space:]' < VERSION)"
else
  APP_VERSION="2.1"
fi

# Convertit par exemple 2.1 -> 201, 2.1.3 -> 20103
BUILD_NUMBER="$(python3 -c '
import sys
parts = [int(p) for p in sys.argv[1].split(".") if p.isdigit()]
if not parts:
    print("201")
elif len(parts) == 1:
    print(parts[0] * 100)
elif len(parts) == 2:
    print(parts[0] * 100 + parts[1])
else:
    print(parts[0] * 10000 + parts[1] * 100 + parts[2])
' "$APP_VERSION")"

echo "=== LégiLocal v$APP_VERSION (build $BUILD_NUMBER) — Compilation ==="

if [ ! -f "Resources/codes.sqlite" ]; then
  echo "Base de démonstration absente — génération via scripts/seed_demo.py..."
  mkdir -p Resources
  python3 scripts/seed_demo.py
fi

swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/LegiLocal"

if [ ! -f "$BIN_PATH" ]; then
  echo "Erreur : binaire introuvable à $BIN_PATH"
  exit 1
fi

APP_DIR="build/LegiLocal.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp -fL "$BIN_PATH" "$APP_DIR/Contents/MacOS/LegiLocal"
chmod +x "$APP_DIR/Contents/MacOS/LegiLocal"
cp -f "Resources/codes.sqlite" "$APP_DIR/Contents/Resources/codes.sqlite"
cp -f "scripts/importer_legi.py" "$APP_DIR/Contents/Resources/importer_legi.py"
chmod -x "$APP_DIR/Contents/Resources/importer_legi.py"

if [ -f "assets/AppIcon.png" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
  ICONSET="/tmp/LegiLocal.iconset"
  rm -rf "$ICONSET"
  mkdir -p "$ICONSET"
  sips -z 16 16     assets/AppIcon.png --out "$ICONSET/icon_16x16.png" >/dev/null
  sips -z 32 32     assets/AppIcon.png --out "$ICONSET/icon_16x16@2x.png" >/dev/null
  sips -z 32 32     assets/AppIcon.png --out "$ICONSET/icon_32x32.png" >/dev/null
  sips -z 64 64     assets/AppIcon.png --out "$ICONSET/icon_32x32@2x.png" >/dev/null
  sips -z 128 128   assets/AppIcon.png --out "$ICONSET/icon_128x128.png" >/dev/null
  sips -z 256 256   assets/AppIcon.png --out "$ICONSET/icon_128x128@2x.png" >/dev/null
  sips -z 256 256   assets/AppIcon.png --out "$ICONSET/icon_256x256.png" >/dev/null
  sips -z 512 512   assets/AppIcon.png --out "$ICONSET/icon_256x256@2x.png" >/dev/null
  sips -z 512 512   assets/AppIcon.png --out "$ICONSET/icon_512x512.png" >/dev/null
  cp assets/AppIcon.png "$ICONSET/icon_512x512@2x.png"
  iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET"
fi

cat > "$APP_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>fr</string>
  <key>CFBundleDisplayName</key>
  <string>LégiLocal</string>
  <key>CFBundleExecutable</key>
  <string>LegiLocal</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>fr.legilocal.swiftui</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>LégiLocal</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LegiLocalGitHubRepo</key>
  <string>$GITHUB_REPO</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

xattr -cr "$APP_DIR"
codesign --force --sign - "$APP_DIR/Contents/MacOS/LegiLocal"
codesign --force --sign - "$APP_DIR"

echo "✅ Bundle prêt : $(pwd)/$APP_DIR"

if [ "${SKIP_DEPLOY:-0}" != "1" ]; then
  if [ -w "/Applications" ]; then
    echo "Déploiement vers /Applications/LegiLocal.app..."
    rm -rf "/Applications/LegiLocal.app"
    cp -R "$APP_DIR" "/Applications/LegiLocal.app"
    xattr -cr "/Applications/LegiLocal.app"
    echo "✅ Installé : /Applications/LegiLocal.app"
  else
    echo "ℹ️  /Applications non accessible en écriture depuis ce contexte (déploiement ignoré)."
  fi
fi

if [ -n "$COMMIT_MSG" ] && [ -d ".git" ] && git remote get-url origin >/dev/null 2>&1; then
  git add -A
  if ! git diff --cached --quiet; then
    git commit -m "$COMMIT_MSG"
    git push origin main
    echo "✅ Changements poussés sur GitHub."
  else
    echo "ℹ️  Aucun changement à commiter."
  fi
fi

if [ "${NO_OPEN:-0}" != "1" ]; then
  if [ -d "/Applications/LegiLocal.app" ]; then
    open -n "/Applications/LegiLocal.app"
  else
    open -n "$APP_DIR"
  fi
fi
