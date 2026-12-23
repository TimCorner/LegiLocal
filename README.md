# LégiLocal — Application native SwiftUI pour macOS

Application **100 % native macOS** (SwiftUI + SQLite3 système), sans Electron, sans Node.js et sans aucune dépendance externe.

## Compilation en 1 commande (sans même ouvrir Xcode)

Ouvrez un Terminal dans ce dossier et lancez :
```bash
chmod +x construire_app.command
./construire_app.command
```
*(Nécessite uniquement les Xcode Command Line Tools — `xcode-select --install` si Swift n'est pas encore installé sur votre Mac).*

Le script compile un binaire natif Apple Silicon ultra-léger (~3 Mo), fabrique **build/LégiLocal.app** avec son icône macOS et l'ouvre immédiatement. Glissez ensuite **LégiLocal.app** dans votre dossier **Applications** : fini le Terminal !

## Raccourcis clavier macOS
- **`⌘K`** : Ouvrir la recherche dépliable
- **`⌘\`** : Replier / Afficher le sommaire
- **`⌘⇧\`** : Replier / Afficher le volet des versions de l'article
