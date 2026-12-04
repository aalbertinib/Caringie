# Composants Caringie

## Architecture des composants UI

Cette documentation définit le contrat pour tous les composants de l'interface utilisateur de Caringie.

### Hiérarchie

```
scripts/ui/
├── base/
│   └── window_component.gd      # Classe de base pour tous les windows
├── components/                   # Composants réutilisables (widgets, panels)
├── utilities/                    # Utilitaires d'interface (notifications, etc.)
└── windows/                      # Fenêtres spécifiques à la partie
```

### Contrat des composants UI

Tous les composants doivent implémenter ces méthodes :

| Méthode | Description |
|---------|-------------|
| `build(...)` | Construit la structure UI et retourne le conteneur racine |
| `_create_structure()` | Implémentation interne (surclassée) |
| `open()` | Rend le window visible et actif |
| `close()` | Cache le window et nettoie les ressources |
| `fill(...)` | Met à jour le contenu avec un nouvel état du jeu |
| `save_state()` | Retourne l'état du composant pour la persistance |
| `load_state(d)` | Restaure l'état depuis un dictionnaire |
| `changed` (signal) | Émis quand le contenu change |
| `closed` (signal) | Émis quand le window se ferme |

### Exemples de composants

- **widgets.gd** : Labels, boutons, cartes statiques communs
- **hud_panel.gd** : Panneau HUD principal avec stats temps/turn
- **hero_bar.gd** : Barre d'information sur l'héro sélectionné
- **top_bar.gd** : Barre supérieure (connexion, mode solo/en ligne)
- **players_table.gd** : Tableau des joueurs en lobby/partie
- **influence_bar.gd** : Indicateur d'influence disponible
- **prestige_chart.gd** : Graphique de prestige des maisons
- **turn_bar.gd** : Barre d'information sur le tour actuel
- **saves_menu.gd** : Menu de chargement/sauvegarde (standalone)
- **tutorial.gd** : Tutoriel intégré au jeu
- **stats_view.gd** : Vue des statistiques finales
- **dice_table.gd** : Tableau du dé pour le journal
- **popup_manager.gd** : Gestionnaire de dialogues/modales

### Composants network (scripts/net/)

- **net.gd** : Gestion ENet, lobby, reconnexion
- **protocol.gd** : Signatures d'action, versioning, limites de taux
- **relay.gd** / **relay_server.gd** : Serveur de relais pour connexion穿越 NAT

### Game utilities (scripts/game/)

- **game.gd** : Moteur de règles central (`GameData`, gestion des tours)
- **ai.gd** : IA de prise de décision
- **turn_operations.gd** : Opérations liées aux tours (extraction depuis main.gd)
- **undo_stack.gd** : Gestion du stack d'historique pour l'annulation

### Data layer (scripts/data/)

- **data.gd** (`GameData`) : Houses, units, regions définis dans l'aide de jeu
- **map_data.gd** (généré) : Données de carte
- **rules_data.gd** (généré) : Règles du jeu

### Application layer (scripts/app/)

- **main.gd** : Composition root (state + séquencement des tours + sync)
- **save_store.gd** : Sauvegardes (chargement/écriture fichiers .save)
- **keybinds.gd** : InputMap pour les raccourcis clavier
- **updater.gd** : Mise à jour automatique depuis GitHub Releases
- **licenses.gd** : Gestion des licences et notifications légales
- **trailer.gd** : Trailer au démarrage

### Architecture générale

```
┌─────────────────────────────────────────────────┐
│                   UI Layer                       │
│          (widgets, windows, hud)                 │
└─────────────────────────────────────────────────┘
                      ↓↑
┌─────────────────────────────────────────────────┐
│                  App Layer                       │
│    (main.gd, save_store, keybinds, updater)      │
└─────────────────────────────────────────────────┘
                      ↓↑
┌─────────────────────────────────────────────────┐
│                   Game Layer                     │
│    (game.gd, ai.gd, turn_operations, undo)       │
└─────────────────────────────────────────────────┘
                      ↓↑
┌─────────────────────────────────────────────────┐
│                   Data Layer                     │
│   (data.gd, map_data.gd, rules_data.gd)         │
└─────────────────────────────────────────────────┘
```

### Principes

1. **Composition** : `main.gd` compose des composants plutôt qu'il n'hérite
2. **Isolation** : Chaque fenêtre/componente gère sa propre états
3. **Réversibilité** : Tous les changements sont testables
4. **Type-safe** : Annotations de type ajoutées au fur et à mesure
5. **Fragments** : Extraction méthodique sans changer la logique

### Convention de nommage

- Fichiers : snake_case (`turn_operations.gd`, `undo_stack.gd`)
- Classes : PascalCase (`TurnOperations`, `UndoStack`)
- Signals : kebab-case avec suffixe `_changed` (`signal state_changed`)
- Variables : camelCase (`_visible`, `my_version()`)

### Notes de version

- Godot 4.7 compatible
- Interface française pour le contenu du jeu
- Pas de changement de logique métier dans les extraits
- Tous les composants doivent être compatibles avec le prototype existant
