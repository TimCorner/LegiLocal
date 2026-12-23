# Projet LégiLocal — Contexte complet & Règles

## 1. Objectif du projet
Application native macOS 14+ (SwiftUI pur + SQLite3 système, zéro dépendance SwiftPM externe) pour consulter hors ligne le **Code civil** (`LEGITEXT000006070721`) et le **Code pénal** (`LEGITEXT000006070719`) avec toutes leurs versions historiques, comparateur mot à mot (Diff), favoris, notes/jurisprudences et surlignage.

## 2. Règle de compilation CRITIQUE (macOS Command Line Tools)
- **NE JAMAIS utiliser `@State`** dans les vues SwiftUI : le SDK Command Line Tools installé sur ce Mac ne contient pas le plugin `SwiftUIMacros.StateMacro` et fait échouer `swift build`.
- Toujours utiliser un `private final class ...ViewModel: ObservableObject` avec `@Published` + `@StateObject` dans la vue.

## 3. Choix d'UI déjà validés (à préserver)
- **Style** : Flat Modern inspiré de Légifrance (Bleu France `#000091`, modes clair/sombre/système).
- **Barre supérieure** : logo `LégiLocal` + onglets (*Code civil*, *Code pénal*, *Favoris*, *Mes notes*) collés à gauche (marge 14 pt).
- **Pleine largeur & volets repliables** : Sommaire (`⌘\`) et Versions (`⌘⇧\`) repliables ; pas de `maxWidth: 980` sur les vues principales.
- **Gestion des onglets (façon Safari)** :
  - Clic normal dans le sommaire, les articles, favoris ou notes → reste dans l'onglet actif.
  - Clic droit → *Ouvrir dans un nouvel onglet* ou `⌘`-clic disponible partout (`⌘T` / `⌘W`).
  - **Exception** : cliquer sur *Code civil* ou *Code pénal* dans la barre du haut ouvre toujours un nouvel onglet.
- **Texte législatif & Fluoteur** : carte blanche élevée avec ombre douce + filet Bleu France 4 pt à gauche, rendue via `HighlightableTextView.swift` (AppKit `NSTextView` avec `NSLayoutManager` isolé pour la hauteur). Fluoteur 4 couleurs + gomme + clic droit.
- **Cartes repliables** : *Mes notes & jurisprudences* et *Liens relatifs à cet article* sont repliées par défaut avec une mise en forme strictement identique.
- **Sélecteur de date** : saisie libre (`JJ/MM/AAAA` ou année) + calendrier graphique dépliable + dates clés.

## 4. Stockage local & Workflow de compilation / Mises à jour
- Données utilisateur persistantes (indépendantes de la base DILA) : `~/Library/Application Support/LegiLocal/` (`notes.json`, `bookmarks.json`, `highlights.json`, `codes.sqlite`).
- Dépôt GitHub public des mises à jour : `TimCorner/LegiLocal` (GitHub Releases).
- **Règle obligatoire** : chaque push de mise à jour sur `main` **DOIT** être accompagné d'une **GitHub Release** (`v<version>` + `LegiLocal.app.zip` + résumé en français courant) afin qu'elle soit détectée automatiquement par la pop-up intégrée à l'app.
- **Publication avec numéro de version choisi** (recommandé) :
  `./scripts/publier_maj.sh <version> "<résumé en français courant>"`
  *(met à jour `VERSION`, compile, déploie dans `/Applications/LegiLocal.app`, crée le tag, pousse atomiquement `main` + tag, et publie la GitHub Release).*
- **Compilation + push + Release auto-versionnée** :
  `./construire_app.command "<résumé en français courant>"`
  *(incrémente automatiquement `VERSION` via `scripts/next_version.py`, compile, déploie, pousse `main` + tag `v<version>` et publie la GitHub Release).*
- **Filet de sécurité automatique (GitHub Actions)** : `.github/workflows/release-on-push.yml` surveille tout push sur `main`. Si une Release avec son archive existe déjà pour le tag poussé, il ne crée aucun doublon ; sinon (ex. simple `git push origin main`), il compile et publie la Release `v<version>` automatiquement sur `macos-15`.
- Ne jamais commiter `Resources/codes.sqlite` (ignoré par `.gitignore`).

## 5. Prochaine étape prioritaire : Import complet DILA (LEGI)
- Fiabiliser `scripts/importer_legi.py` pour télécharger, extraire et convertir l'archive officielle Open Data DILA (base LEGI) en `codes.sqlite` (Code civil + Code pénal, toutes versions historiques, progression ligne par ligne avec `flush=True`).
- Intégrer un bouton « Télécharger et importer la base officielle DILA » dans `DatabaseSheetView` (`Sources/LegiLocal/Views/SecondaryViews.swift`) qui exécute le script Python en arrière-plan via `Process`, affiche la progression en direct sans bloquer l'UI, puis recharge automatiquement la base dans `AppState`.
