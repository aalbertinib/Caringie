# Vidéos de présentation

Copies légères (≤ 20 Mo, 1080p H.264, à partager sur Discord ou Facebook). Chaque fichier
porte la date de sa création ; une nouvelle version est un nouveau fichier daté, l'ancien reste.

| Fichier | Contenu | Durée | Taille | Créée | Modifiée | Version du jeu |
|---|---|---|---|---|---|---|
| `2026-11-29_caringie-bande-annonce.mp4` | Bande-annonce : plans de carte sans interface, batailles et conquêtes, quelques écrans de l'interface, titre de fin | 0:44 | 18,6 Mo | 2026-11-29 | 2026-11-29 | 0.3.0 + modifications du 2026-11-29 |
| `2026-11-29_caringie-presentation.mp4` | Présentation légendée : mise en place, dés, carte, ordres, bataille, héros, Influence, règles, tour des autres maisons, statistiques, victoire | 1:36 | 18,9 Mo | 2026-11-29 | 2026-11-29 | 0.3.0 + modifications du 2026-11-29 |

Les deux finissent sur une victoire mise en scène (Ceste, vers le tour 10) : le jeu ne
s'arrête pas si tôt dans une vraie partie.

## Musique

CC0 (OpenGameArt), aucune attribution requise : *The Ancient Legend* (vitalezzz) pour la
bande-annonce, *Medieval: Exploration* (RandomMind) pour la présentation. Détails :
`tools/trailer/music/CREDITS.md`.

## Refaire les vidéos

Enregistrées par le Movie Maker de Godot (`scripts/trailer.gd`, mode `--trailer=bande|demo`),
montées par ffmpeg :

```sh
GODOT=/chemin/godot_console.exe FFMPEG=/chemin/ffmpeg.exe PUBLISH=1 tools/trailer/make_videos.sh
```

Les versions pleine qualité restent dans `build/video/` (non suivi). `PUBLISH=1` copie les
copies légères ici, datées du jour : ajoutez leur ligne au tableau (et la date « Modifiée »
si une vidéo du même jour est refaite).
