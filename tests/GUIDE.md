# Réparer un jeu

Un jeu = `styles/<dossier>/<dossier>.gd` (le nom de famille et le chemin sont dans `core/style_registry.gd`)
+ un robot `tests/bots/<famille>.gd`. Modèles : `styles/snake/snake.gd` et `tests/bots/snake.gd`.

## Cadre
- Zone de jeu 960x540. La barre commune (y 540 à 580) affiche étage, score, vies, touches.
- `core/level.gd` gèle le jeu 1 s (« PRÊT ? »), puis affiche GAGNÉ/PERDU 1,4 s pendant que le jeu continue de se dessiner.
- Fin de niveau : `level_won` ou `level_lost`, une seule fois, avec `finished = true`.
- `StickMan.pos` est la hanche. Les pieds sont 44 px plus bas : `man.pos = pieds - Vector2(0, 44)`.
- Plateformes : `StyleBase.landing_y(pieds_avant, pieds_après, demi_largeur, rects)`, jamais un test de chevauchement.
- Touches : `ui_left/right/up/down`, `ui_accept` (Entrée/Espace), `jump` (Haut/X), `btn_b` (X), `btn_c` (Maj/C).
  Échap est la pause : ne jamais l'utiliser. Ne pas mélanger `jump` et `ui_up`, ni `jump` et `btn_b`, dans un même jeu.
- Tactile (`autoload/touch_controls.gd`) : le joystick envoie les flèches, les boutons Espace, X et Maj apparaissent
  si le texte `INFO["fr"]` les nomme (« Espace », « X », « Maj »). Un doigt sur le jeu = bouton gauche de la souris.
  Jeu sur grille où une diagonale gêne : ajouter `"stick4": true` dans `INFO`. Jamais de clic droit ni de survol seul.
- Pas de `Camera2D` : elle se centre sur l'écran entier, pas sur la zone de jeu. Décaler le dessin avec une variable `cam`.
- Une mécanique de jeu ne dépend jamais de `Time.get_ticks_msec()`, seulement de `delta`.

## Définition de « réparé »
1. `INFO` rempli : titre, touches réelles (FR/EN), but (FR/EN), une ligne courte chacun (90 caractères au plus pour les touches).
   Les textes du jeu ne répètent plus les touches et ne sortent pas de l'écran.
2. Les règles essentielles du jeu d'origine fonctionnent : relire tout le script, corriger les bugs, pas seulement ce que le test voit.
3. On voit ce qui se passe : personnage posé sur le sol, objectif visible, dangers visibles, rien de caché.
4. Difficulté humaine : un joueur moyen gagne en quelques essais, en 20 s à 2 min.
5. Tous les niveaux sont gagnables : la génération ne crée ni trou infranchissable ni objectif inaccessible.
6. `tests/run.py <famille>` est OK, et le robot gagne aussi sur une dizaine d'autres graines (cinq graines ne prouvent rien). Le robot joue pour de vrai : il lit l'état mais n'écrit jamais dans le jeu,
   et utilise toutes les touches utiles annoncées.
7. Les images de `tests/run.py --shots <famille>` ont été regardées.

Interdit : adoucir `tests/run.py` ou `tests/play.gd`, donner au robot une aide que le joueur n'a pas,
vider un jeu de son défi pour que le robot gagne.
Dans `procgen/level_generator.gd`, on peut changer les bornes d'un paramètre de son jeu, mais pas ajouter,
retirer ou déplacer un appel à `rng` : cela changerait tous les autres jeux.

## Graphismes
Le jeu doit être beau, pas seulement lisible : c'est une demande explicite. Aucun jeu fini ne montre de simples
rectangles, cercles ou traits pour ses personnages, ennemis, décors et objets.
- Images : les packs CC0 de Kenney sont dans `/home/julien/Dev/TowerOfArcadeGod-wt/_art/<pack>` (hors du repo).
  Regarder d'abord les `Preview.png` / `Sample.png` des packs. Copier seulement les fichiers utilisés dans
  `assets/sprites/<famille>/`, avec un `SOURCE.md` (pack, auteur, licence, adresse opengameart.org/content/<pack>).
  Rester sous 1 Mo par jeu. Un seul style par jeu : ne pas mêler pixel art et dessin lisse.
- Dessin : `Sprites.draw_centered`, `Sprites.draw_rotated`, etc. Pixel art : `texture_filter = TEXTURE_FILTER_NEAREST`
  et une échelle entière.
- Le héros reste le bonhomme `StickMan` (identité du projet) quand le joueur est un humain, sauf si un autre personnage
  s'impose. Il est maintenant dessiné avec contour, volume et bandeau. Ses ennemis peuvent être des sprites.
- Décor : un fond complet (ciel, relief, sol texturé), jamais un aplat vide.
- Vie : `Fx` (`core/fx.gd`) pour explosions, éclats, poussière, points qui montent, secousse. Animer ce qui vit.
- Texte et jauges : `UiTheme.text` et `UiTheme.bar`, jamais la police par défaut.
- Un sprite ne change pas la zone de collision : elle doit correspondre à ce qu'on voit.

## Bruitages

- `Sfx.play("laser")` ; second paramètre : hauteur, troisième : volume en dB. Noms dans `assets/sounds/SOURCE.md`.
- `Fx` ajoute seul le bruit des explosions (`boom`), des gains (`popup("+…")`), des secousses et des gros éclats. Il se tait si le jeu vient de jouer un son qui suffit.
- Ne jamais jouer un son dans une fonction que le robot simule (`step_cube`, `step_body`, `step_ball`) : le jouer dans l'appelant.
- `tests/run.py --sounds jeu` liste les bruits d'une partie du robot. Un jeu presque muet ou trop bruyant est KO.

## Tactile

- `"sides": true` dans `INFO` : un gros bouton à gauche et un à droite au lieu du joystick (flipper, jonglage).
- `TouchControls.vibrate(ms)` : retour haptique. Les boutons, le joystick et les sons de `Sfx.BUZZ` vibrent déjà.
