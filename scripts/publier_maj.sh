#!/bin/bash
set -e
cd "$(dirname "$0")/.."

if [ "$#" -lt 2 ]; then
  echo "Usage : ./scripts/publier_maj.sh <version> \"<notes en français courant>\""
  echo "Exemple : ./scripts/publier_maj.sh 2.2 \"- Recherche plus rapide\n- Correction du surlignage en mode sombre\""
  exit 1
fi

VERSION="${1#v}"
NOTES="$2"
TAG="v$VERSION"
ZIP_PATH="build/LegiLocal.app.zip"

echo "$VERSION" > VERSION

echo "=== Publication de LégiLocal $TAG ==="
NO_OPEN=1 ./construire_app.command "Release $TAG"

echo "Création de l'archive $ZIP_PATH..."
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "build/LegiLocal.app" "$ZIP_PATH"

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "La release $TAG existe déjà — mise à jour des notes et du fichier..."
  gh release edit "$TAG" --title "LégiLocal $VERSION" --notes "$NOTES"
  gh release upload "$TAG" "$ZIP_PATH" --clobber
else
  echo "Création de la release GitHub $TAG..."
  gh release create "$TAG" "$ZIP_PATH" --title "LégiLocal $VERSION" --notes "$NOTES"
fi

echo "✅ Mise à jour $TAG publiée sur GitHub !"
