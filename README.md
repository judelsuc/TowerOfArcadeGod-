# 🏛️ TowerOfArcadeGod — The Temple of Arcade Gods

*Le Temple des Dieux de l'Arcade* — un jeu Godot 4 où chaque étage d'une tour infinie est un mini-niveau inspiré d'un **style de jeu d'arcade historique**.

*The Temple of Arcade Gods* — a Godot 4 game where each floor of an infinite tower is a mini-level inspired by a **historic arcade game style**.

## 🎮 Concept

- **10 000 niveaux** générés procéduralement = **100 styles** d'arcade × 100 seeds.
- Chaque **partie (run)** = une sélection aléatoire de **100 niveaux** parmi les 10 000 (seed de partie, reproductible).
- Pas de courbe de difficulté imposée : chaque niveau a sa difficulté propre.
- ~35 **familles de moteurs** (shmup, labyrinthe, plateforme, combat 2D, sokoban, pseudo-3D, rythme, physique...) couvrent les 100 styles.
- Un **stick man à squelette** (`Skeleton2D` + `AnimationTree`) est le personnage jouable de tous les styles "humanoïdes".
- **Chaque style de jeu a son propre style graphique** : thème par famille (espace, néon, bois/briques…) + variation de palette par niveau via le seed.
- Chaque niveau affiche une **petite anecdote historique** sur son style (lore FR/EN, généré par templates).

## 🛠️ Stack

- **Godot 4.x**, GDScript, rendu 2D (résolution rétro fixe).
- Assets graphiques et musiques **libres de droit (CC0)** — voir `CREDITS.md`.
- Licence du code : **MIT** (voir `LICENSE`).

## 📁 Structure

```
res://
├── autoload/        # GameManager, TowerManager, LevelLoader, SaveSystem
├── core/            # Level (scène coquille), StyleRegistry, interface des moteurs
├── styles/          # un dossier par famille de moteur + son générateur
├── procgen/         # LevelGenerator : (style_id, seed, étage) → données de niveau
├── ui/              # HUD, menus, transitions
└── assets/          # sprites/, music/, sfx/, fonts/ (CC0)
```

## ▶️ Lancer

Ouvrir le dossier du projet dans **Godot 4.x** (GDScript) et lancer la scène principale.

## 🤝 Contribuer

Projet open source — issues et PRs bienvenues.
