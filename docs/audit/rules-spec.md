# Caringie — rules as specification

_Written 2026-11-28 from the game aid (`docs/Caringie, aide de jeu.html`, text as extracted into
`scripts/rules_data.gd` SECTIONS/TIPS). Each requirement has an ID the audit
(`rules-audit.md`) refers to. **MUST** = stated by the aid. **OPEN** = the aid's own « À trancher »
list or a gap the aid leaves; the prototype's current reading is recorded beside it, not endorsed._

Terms: *R* = Richesses. *cie* = compagnie. *palier* = one step of a player's Influence track
(0–10) with one neutral house or the Curie. *Faction* = a player house, a neutral house, the Curie
or the Routiers. A neutral house's troops are *controlled* by its allied player, if any.

## 1. Setup (SET)

| ID | Requirement |
|---|---|
| SET-1 | MUST: each player rolls 1D6; highest is first player. Play order is clockwise and fixed for the game. |
| SET-2 | MUST: each player picks a house and **2 different** hero profiles (Diplomate, Stratège, Champion). |
| SET-3 | MUST: each player house starts with 1 Gardes Saigdhuirs + 2 Clans Dhuir (module reading; base rules said 3 Hommes d'armes — OPEN, module retained). |
| SET-4 | MUST: neutral starting forces, all in their capital: Danebois (Bruc) 1 Garde 2 Dhuirs · Hautecime (Kaldwyn) 1 Garde 1 Dhuir + Freohild (Champion) · Lanceau (Calande) 2 Dhuirs · Carmes (Vertcastel) 2 Gardes + Reynalt (Stratège) · Lucerne (Tugurio) 1 Garde + Veinhild (Diplomate) · Seurin (Rochecastel) 3 Dhuirs. |
| SET-5 | MUST: Rambures (Lanceau) and Bricogne (Lucerne) yield 2 R. |
| SET-6 | OPEN: Curie starting troops are not given by the aid. |
| SET-7 | OPEN: the 5 playable houses have no individual bonus; only colour and region differ. |
| SET-8 | MUST: the game lasts 20 rounds. |

## 2. Round and turn structure (TURN)

| ID | Requirement |
|---|---|
| TURN-1 | MUST, start of round (once, before the first player): event check (rounds 5, 10, 15); new quest check (every 3 rounds); a neutral house with no company recruits 1 in its capital if no enemy is there. |
| TURN-2 | MUST, start of a player's turn — income: +1 R per controlled province, +2 R per controlled capital; a province holding an enemy company yields nothing. Unspent R carry over. |
| TURN-3 | MUST, start of turn: R promised by other players are received now. |
| TURN-4 | MUST, start of turn: companies recruited last turn deploy in one of the player's capitals with no enemy. |
| TURN-5 | MUST, start of turn: reorganise for free up to 3 Disorganised companies of allied neutral houses. |
| TURN-6 | MUST: 3 Authority Actions per turn, any order, repeats allowed. |
| TURN-7 | MUST: 1 free hero activation per turn; at any time 1 Authority Action may be traded for 1 extra activation (OPEN: aid lists "gratuite 1×/tour" as its retained reading). |
| TURN-8 | MUST, end of turn: record Prestige; check military victory. |

## 3. Authority Actions (ACT)

### Recruit
| ID | Requirement |
|---|---|
| ACT-R1 | MUST: 1 action + unit cost. Costs: Levée 2, Dhuir 3, Archers 3, Gardes 5, Varhliges 6. |
| ACT-R2 | MUST: at most 1 recruitment per controlled capital per turn, and none in a capital holding an enemy. |
| ACT-R3 | MUST: the company arrives at the start of the next turn in one of the player's capitals (TURN-4). |
| ACT-R4 | MUST: type caps — Dhuir 3, Gardes 2, Archers 4 **per capital**; Levée **1 per province**; Varhliges 1, from round 15. OPEN: cap counts all companies in play, starting troops included (aid tip "lecture retenue"). |

### Move
| ID | Requirement |
|---|---|
| ACT-M1 | MUST: 1 action moves up to 3 companies, each on its own path. |
| ACT-M2 | MUST: a company's 1st move of the turn covers up to 2 adjacent provinces, its 2nd move 1. At most 2 moves per company per turn. |
| ACT-M3 | MUST: entering an enemy province stops movement. |
| ACT-M4 | MUST: movement only between adjacent provinces; mountains are impassable. |
| ACT-M5 | MUST: Curie palier ≥ 3 lets the player's troops pass through Curie troops without stopping. |

### Battle
| ID | Requirement |
|---|---|
| ACT-B1 | MUST: 1 action; only where the player's companies and another faction's share a province. |
| ACT-B2 | MUST: attacker chooses which companies engage; defender engages all of its own. |
| ACT-B3 | MUST: roll D10 + (total Attack − total Defence), read on the table: 2 attacker loses 1 cie (defender's choice) and retreats where the defender wants · 3–4 attacker retreats · 5–6 nobody moves · 7–8 defender retreats · 9 defender retreats where the attacker wants · 10 defender loses 1 cie (attacker's choice) and retreats where the attacker wants. OPEN: ≤1 and ≥11 read as 2 and 10. |
| ACT-B4 | MUST: a hero in the province, declared when the battle starts, adds +2 to its side (Stratège +3). It loses 1 PV only if its side loses. Listed among hero actions ("Bataille : se déclare au lancement"). |
| ACT-B5 | MUST: every engaged company becomes Disorganised, whatever the result. A Disorganised company on the losing side is destroyed. |
| ACT-B6 | MUST: retreat goes to an adjacent province with no enemy; if none, the company is destroyed. |
| ACT-B7 | MUST: Prestige +2 for winning a battle. |

### Influence
| ID | Requirement |
|---|---|
| ACT-I1 | MUST: 1 action + palier cost: paliers 1–5 cost 2 R, 6–10 cost 3 R. Progress is kept between turns; each player has an independent track per house. |
| ACT-I2 | MUST: a Diplomate in that house's capital: −1 R per palier while it stays. |
| ACT-I3 | MUST, neutral house: palier 3 → 1 free company, the player's forever · palier 5 → alliance: the player commands its troops, no income, +3 Prestige · palier 10 → integration: provinces and income become the player's. |
| ACT-I4 | MUST: one allied player per house; others keep their paliers, without effect while the alliance lasts. |
| ACT-I5 | MUST: ally "pays 1 palier" → the house recruits 1 company in its capital if no enemy is there; it stays the house's. |
| ACT-I6 | MUST: alliance breaks if the player's Influence falls to 2 or less; its companies become neutral again. OPEN: aid also says kept "si ≥ 2". |
| ACT-I7 | MUST, Curie: palier 3 → pass through its troops (ACT-M5) · 5–9 → "pay 3 paliers" = 1 Dhuir de la Curie in the player's capital with no enemy, the player's forever, repeatable while at palier ≥ 5 · 10 → sacred alliance, its troops obey the player, one player only, its provinces stay independent and yield nothing. Never integrated. |
| ACT-I8 | MUST: if the sacred ally is eliminated, other players regain their palier benefits. |

### Resupply
| ID | Requirement |
|---|---|
| ACT-S1 | MUST: 1 action + 2 R per company reorganised. |
| ACT-S2 | MUST: in the field, up to 3 companies in the player's provinces; in a city, all companies in one of the player's capitals; outside the player's provinces, once only while the company stays there. |
| ACT-S3 | MUST: impossible if an enemy is in the province. |

## 4. Heroes (HERO)

| ID | Requirement |
|---|---|
| HERO-1 | MUST: profiles — Diplomate Comb 1 PV 3 (Influence −1 R in a neutral capital) · Stratège Comb 2 PV 3 (+3 in battle) · Champion Comb 3 PV 3 (1 free duel per turn). |
| HERO-2 | MUST: an activated hero performs 2 hero actions in a row. |
| HERO-3 | MUST, hero actions: Move up to 3 provinces, then 2 if it moves again · Quest (2 actions in the step's province) · Influence (in a house's capital, +1 palier, R cost paid, once per turn) · Duel (an opposing hero in the same province) · Battle (ACT-B4). |
| HERO-4 | MUST: Champion's challenge — one duel per turn without spending a hero action. |
| HERO-5 | MUST, duel: each side 1D6 + Combativité. Gap 0–3: both −1 PV · 4–6: loser −1 PV, may retreat · 7+: loser −2 PV, must retreat. |
| HERO-6 | MUST: successful quest step → +1 Combativité or +1 PV; at most 3 bonuses per hero for the game; max PV 6. |
| HERO-7 | MUST: at 0 PV the hero returns to its faction's capital. OPEN: PV after return not stated. |

## 5. Quests (QST)

| ID | Requirement |
|---|---|
| QST-1 | MUST: a quest is announced every 3 rounds; all players may attempt it with the right hero. OPEN: first quest round 1 or 3 (track assumes 3, 6, 9…). |
| QST-2 | MUST: province quest names the hero type required. 1st to complete +3 Prestige, 2nd +2, then it is removed. |
| QST-3 | MUST: duel quest — 1st to succeed +2 Prestige, then removed. |
| QST-4 | MUST: a quest is removed on the round after the next quest is announced. |
| QST-5 | OPEN: hero bonus (HERO-6) for module quests; secret 5-step faction quest victory (base rules). |

## 6. Provinces and conquest (MAP)

| ID | Requirement |
|---|---|
| MAP-1 | MUST: statuses — Contrôlée (yours, income) · Disputée (yours, enemy company present, no income) · Alliée (allied house's; friendly for moves and retreats; no income) · Neutre (traversable, can fight there, no income) · Adverse. |
| MAP-2 | MUST: a region has 3–5 provinces including 1 capital; who holds the capital holds the region. |
| MAP-3 | MUST: conquest = take the capital and keep ≥ 1 company there after the battle; the whole region passes to the conqueror; provinces still holding an enemy are Disputée until it leaves or dies. |
| MAP-4 | MUST: an enemy in a capital blocks recruitment and deployment there. |

## 7. Neutral houses (NEU)

| ID | Requirement |
|---|---|
| NEU-1 | MUST: neutrals never move nor attack; all their companies are in their capital. |
| NEU-2 | MUST: beaten neutrals retreat first toward their own provinces and do not reorganise without an ally. |

## 8. Prestige and victory (WIN)

| ID | Requirement |
|---|---|
| WIN-1 | MUST: Prestige table — battle won +2 · capital taken (1st time) +3 · Demetras taken (1st time) +5 · province quest 1st/2nd +3/+2 · duel quest +2 · alliance with a neutral +3 · your ally conquered by another −3. |
| WIN-2 | MUST: each gain counts once; retaking a capital or Demetras already conquered gives nothing. |
| WIN-3 | MUST: Prestige victory — highest Prestige at the end of round 20; tie → more allies, then more capitals. |
| WIN-4 | MUST: military victory — control a majority of capitals (yours plus your allied houses'), immediate. Two players never count as allies. OPEN: the number is not given. |

## 9. Events (EVT)

| ID | Requirement |
|---|---|
| EVT-1 | MUST, round 5 Routiers: each player places 1 Routier (Att 2, Déf 1) in a free province of its left neighbour; that province yields nothing while they stay. Tip: hostile to all, never leave their province. |
| EVT-2 | MUST, round 10 Émanation d'Éther: a province drawn from the quest deck; a hero there, 1 action: 3 R or +2 paliers with a neutral house. Does not block movement or combat. |
| EVT-3 | MUST, round 15 Varhliges: each player may recruit 1 Varhliges (6 R) under the normal recruitment rules. |

## 10. Diplomacy (DIP)

| ID | Requirement |
|---|---|
| DIP-1 | MUST: free negotiation (R, right of passage, anything); no R or Influence cost. |
| DIP-2 | MUST: promised R are paid at the start of the recipient's next turn. |
| DIP-3 | MUST: agreements are on word only; anyone may change or break them. |
