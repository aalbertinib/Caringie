# Caringie — UI/UX critique against CK3, Civilization VI/VII, Humankind

_2026-12-06, v0.4.0 (`21f083e`). Evidence: a fresh `--shot` run (`user://shot_*.png`, 12:05) for title,
setup, saves, dice, game, hero, battle, Influence, Résumé, settings, map zoom, end screen. The lobby
shot is **stale (v0.3.1, 2026-12-05 00:21)**; the tutorial and event pop-ups were not looked at.
Constraint kept: the two pinned columns stay the default (no map-first proposals).
Items already done in `ui-audit.md` / `ui-design-proposal.md` are not repeated unless still visible._

## Overall impression

The game reads as a **clear, honest board game in a dark-parchment frame**: every number is
explained, refusals say why, the battle preview gives odds. The biggest gap against CK3 / Civ /
Humankind is not missing features but **ceremony and density**: the title and victory screens have
no art or moment, and the in-game screen is text-first (journal prose, rule sentences in the
inspector, sentence-form odds) where those games are icon- and bar-first with text in tooltips.

## Usability

| Finding (screen) | Sev. | Recommendation |
|---|---|---|
| **Duel odds are a sentence**: « Gagner 3 % (dont adversaire −2 PV et recul 0 %) · les deux −1 PV 81 % · perdre 17 % … » (hero panel). Unparseable at a glance. | 🔴 | Civ combat preview: the 3-colour bar already there + three labelled numbers under it (Gagner 3 % · Égalité 81 % · Perdre 17 %); the sub-cases move to the « survol : le calcul » tooltip. |
| **Rule prose repeated in the inspector** every time a hero is selected (« 1 activation de héros par tour, +1 contre une Action… »). Pushes the actions below the fold (shot_hero: Duel / Terminer at the bottom). | 🟡 | CK3 pattern: put it behind a `?` / underlined term tooltip (nested tooltips already exist in top bar, journal, rules). Show the prose only in the tutorial game or the first 2 turns. |
| **Two unexplained counters by Fin du tour**: bell « 14 » and badge « 10 » / « 17 » on the button. | 🟡 | Civ: the end-turn button says what's pending in words (« 3 compagnies prêtes »). Replace the numeric badge with that label; give the bell a tooltip or fold it into the alert strip. |
| **Dock: 10 icon-only buttons** (home, map, target, person, document, star, trophy, chart, book, eye-off); meaning not guessable (target vs map vs eye-off). | 🟡 | Humankind/Civ group these as labelled top-right tabs. Keep icons but add the keybind + name in the tooltip, and split into 2 groups with a gap (views: carte/centrer/masquer · windows: héros/journal/influence/partie/stats/règles). |
| **Setup: the first portrait of each hero card has a gold border** while the summary says « Héros : à choisir (2) » — it still looks selected (U16 only partly fixed). | 🟡 | Unselected = no border; selected = gold border + check; the whole card is the hit area. |
| **Setup: right column ⅔ empty** under « Votre partie ». | 🟢 | Civ/Humankind show where you start: a mini map of the chosen house's region (a map preview already exists, `shot_map_preview`). |
| **Saves: 3 actions + checkbox per row**; the checked-row border and the primary button are both gold. | 🟡 | Civ/Humankind load screens: list left, details right, one « Reprendre » button. Multi-select delete behind a « Gérer » toggle; selection colour distinct from primary gold. |
| **End of game has two « Nouvelle partie »** (window and the Fin-du-tour slot), and no « Rejouer avec les mêmes réglages ». | 🟢 | Keep one in the window; the slot reads « Voir le bilan ». Add « Même partie, nouvelle graine ». |
| **Lobby (stale shot)**: the slot label before each AI dropdown is truncated to « Li »; the invite URL is cut. | 🟡 | Re-shoot on v0.4.0 to confirm. Drop the truncated label or widen; show the link as « Lien copié ✓ » state rather than a cut URL. |
| **No map modes** (`grep map_mode/lens` finds nothing). Influence, quests, Ether and threats are only in windows or icons. | 🟡 | CK3 map modes / Civ lenses: a 3-button toggle (Royaumes · Influence · Menaces) recolouring provinces. Biggest strategic-readability win per line of code: `map_view.gd` already tints provinces for the Résumé. |

## Visual hierarchy

- **What draws the eye first**: in-game, the **neon territory fills** (lime Vertcastel, cyan,
  pink) — louder than units, labels and the gold Fin du tour. Wrong: in CK3 and Humankind the
  fill is desaturated and the **border** carries the colour, so units and labels win.
  Lower fill saturation/alpha in `map_view.gd`; keep the 2–3 px border at full colour (unit
  sprites keep their baked colours).
- **Reading flow**: top bar → left column → map → right column → dock is sound, but the left
  journal is a **wall of house-coloured prose** that pulls the eye as much as the map. CK3's event
  log is icon + short phrase; collapse routine lines per house per turn (« Pertuisane : 3
  déplacements, 1 recrue ») — the Résumé already computes exactly this.
- **Map units**: stack badges (white number on a small square, ~10 px at default zoom) overlap
  (Vertcastel « 3 2 »). Civ's unit flags: bigger badge, emblem + number, offset fan when stacked.
- **Title screen**: centred button column on flat black, no art. Every comparison game opens on a
  backdrop (CK3 animated character, Civ leader art, Humankind globe). Even the game map blurred
  and slowly panned behind the column would carry the identity. Also check « Rivalries »: English
  in a French title (« Rivalités ») — intentional?
- **Victory**: the end window is a good **summary** (ranking, Prestige chart, Moments clés — on
  par with Humankind's end report) but there is **no moment**: the title wraps over two lines and
  shares the window with tables. Add a 2–3 s full-screen banner (house shield, « Ceste monte sur
  le trône d'Almyr », fanfare via `sfx.gd`) before the summary.

## Consistency

| Element | Issue | Recommendation |
|---|---|---|
| Gold border | Means *selected* (house card, journal tab, settings nav), *checked* (save rows), *focused* (Détails), *primary* (Reprendre, Attaquer) and *default-looking* (hero portraits). | Gold fill = primary; gold border = selected only; focus = the existing ring; checked rows = subtle background. |
| Panel titles | With a hero selected, left and right columns are both titled « Héros ». | Right panel title = the hero's name, or keep « Sélection ». |
| Close affordances | X (settings, end), « Fermer » text (Détail), « Fermer le résumé » full button, « F10 · Échap » footers. | X top-right everywhere + Échap; drop the full-width « Fermer le résumé ». |
| Card borders | Influence cards bordered in faction colour; La Curie's red reads as error. | Neutral border + a coloured top band with the emblem (proposal §7 « faction band »). |
| Chart ticks | End-screen Prestige axis 0, 2, 5, 7, 9. | Even steps (0, 2, 4, 6, 8, 10). |

## Accessibility

- **Colour contrast**: body text passes by eye on the dark panels (not measured). Likely fails:
  the disabled setup CTA « Choisissez encore 2 héros » (dark gold on brown) — exempt as disabled,
  but it is the only instruction for what to do next, so make the hint itself readable; muted grey
  captions (« profils différents… ») unverified.
- **Colour-blind**: still open — no colour-blind palette (`grep daltoni/color_blind`: nothing).
  The emblems help on the map, but the journal and top-bar tally rely on colour + 10 px shapes.
  CK3/Civ ship a colour-blind mode; at least offer one for territory fills (fills are not baked
  into sprites).
- **Target sizes**: dock and rows ≥ 40 px, fine. Panel X / pin / collapse glyphs look ~16 px —
  below 24 px.
- **Text readability**: map labels at default zoom (Bandiat, Pombarat) ~11 px italic; stack
  numbers ~10 px. Scale labels with zoom floor 13 px.

## What works well

- **Refusal reasons inline** (« ✕ Quête : Aucune quête pour ce héros ici. ») — better than Civ's
  greyed buttons with tooltip-only reasons.
- **Battle preview**: company checkboxes, hero choice, odds bar, foldable « Détail du calcul » —
  CK3-grade transparency.
- **Alert strip** (Recruter · 10 prêtes · Bataille · Influence) and move-mode banner (« clic droit /
  Échap : annuler ») match EU4/Civ patterns.
- **Influence window** with rival markers on each track and « Tombées » list.
- **« Qui commence ? » dice table**: a board-game ritual none of the three games has; keep it.
- **Setup on one screen** with a live summary and a CTA that names its blocker.
- **Settings**: CK3/Civ-style left nav, applies live, says so.

## Priority recommendations

1. **Map readability**: desaturate fills / strong borders, bigger stack badges, then a 3-mode map
   toggle (Royaumes · Influence · Menaces). The map is the game; today the fills shout over it.
2. **Move text to tooltips in the inspector**: duel odds as bar + 3 numbers; rule prose behind
   `?`. Puts the hero's actions above the fold without touching the pinned layout.
3. **Ceremony at both ends**: map backdrop on the title screen; full-screen victory banner before
   the summary. Cheap, and it is the first and last impression.
4. **One meaning per gold**: primary vs selected vs checked (setup portraits, saves, focus).
5. **Re-shoot the lobby on v0.4.0** and fix truncation; then a colour-blind territory palette.
