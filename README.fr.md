<p align="center"><img src="docs/icon.png" width="128" alt="Icône de Lookaway"></p>

# Lookaway

**L'écran de votre Mac se floute quand vous détournez le regard, grâce aux capteurs de mouvement de vos AirPods.**

Lookaway est une petite app macOS open source qui vit dans la barre de menus. Elle lit le suivi de la tête des AirPods compatibles et, dès que vous tournez la tête, fait glisser un voile flou sur tous vos écrans. Regardez à nouveau l'écran et tout redevient net.

*[English version](README.md)*

## Fonctionnalités

- 🎧 Suivi de la tête via les AirPods (`CMHeadphoneMotionManager`).
- 🌫️ Deux modes : un voile directionnel qui avance dans le sens de la tête, ou un flou complet de l'écran en fondu.
- 🎯 Zone de confort réglable (2–30°, 15° par défaut) pour ignorer les petits mouvements.
- 📏 Couverture progressive jusqu'à un angle réglable (+18° par défaut).
- ⏱️ Timing : délai avant le flou, durées d'apparition et de disparition.
- ⌨️ Raccourci global de recentrage (⌃⌥⌘L, modifiable) ; **Échap** efface toujours le voile.
- 🖥️ Multi-écrans.
- 🔒 Aucune connexion réseau, aucune statistique, pas de permission d'enregistrement d'écran. Seul l'accès *Mouvements* est demandé.

## Prérequis

- macOS 14 Sonoma ou plus récent
- AirPods 3e génération ou plus, AirPods Pro, AirPods Max (connectés au Mac)
- Xcode 15+ ou les outils en ligne de commande Swift 5.9+

## Téléchargement

Téléchargez le dernier **`Lookaway-x.y.z.zip`** sur la [page des releases](https://github.com/maeldd/lookaway/releases/latest), dézippez-le et placez **Lookaway.app** dans `/Applications`.

L'app n'est pas notarisée par Apple : la première fois, faites clic droit → **Ouvrir** → **Ouvrir**, ou lancez :

```bash
xattr -dr com.apple.quarantine /Applications/Lookaway.app
```

## Installation depuis les sources

```bash
git clone https://github.com/maeldd/lookaway.git
cd lookaway
./build.sh
open build/Lookaway.app
```

Au premier lancement, acceptez l'accès à **Mouvements et forme**. Pour garder l'app, glissez `build/Lookaway.app` dans `/Applications`.

## Utilisation

1. Mettez vos AirPods et regardez l'écran.
2. Menu 👁 → **Recentrer** (ou ⌃⌥⌘L).
3. Tournez la tête : au-delà de la zone de confort, le voile arrive.
4. **Échap** efface le voile jusqu'à ce que vous regardiez de nouveau l'écran.

L'interface s'affiche en français si votre Mac est en français, en anglais sinon.

Aperçu sans AirPods : bouton *Aperçu* dans les Réglages, ou `open --env LOOKAWAY_DEMO=1 build/Lookaway.app`.

Tous les réglages, le fonctionnement interne et le dépannage sont détaillés dans le [README anglais](README.md).

## Licence

[MIT](LICENSE)
