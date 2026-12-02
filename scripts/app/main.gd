class_name Main
extends Control
## Écran de mise en place, interface de jeu et enchaînement des tours.
## Disposition « carte pleine » : la carte occupe tout l'écran ; par-dessus,
## barre du haut (ressources), portraits des héros à gauche, sélection en bas à
## gauche, journal en haut à droite, fin du tour en bas à droite, barre du bas
## au centre (vues, panneaux) ; Influence, Partie, Règles et Paramètres s'ouvrent
## au centre. Les panneaux se déplacent (barre de titre), se replient, se ferment
## et se redimensionnent (scripts/ui/components/hud_panel.gd). Réglages : SETTINGS_FILE.
## Couleurs, tailles et styles : scripts/ui/theme/ui_theme.gd (posé sur la fenêtre racine).
var g: Game
# calque permanent (gardé d'un écran à l'autre) : sons, effets, bandeau, menu Échap, tutoriel
var overlay: CanvasLayer
var ov_root: Control       # racine du calque, porte le thème
var sfx
var fx
var snack
var menu
var saves_menu   # Control (scripts/ui/windows/saves_menu.gd)
var _pending_load := {}   # {d, how} : partie à reprendre après avoir quitté celle en cours
var tuto
var dice_table                 # table des dés du début de partie (scripts/ui/windows/dice_table.gd)
var dice_test := false         # --tutotest : la table des dés joue aussi pendant l'essai
var quit_dlg: ConfirmationDialog
var _quit_action := ""     # "main", "quit" ou "load" (voir _pending_load) : ce que quit_dlg confirme
var _seen := {}            # dernier état vu par _feedback : positions, propriétaires, ressources
var turn_banner: PanelContainer
var ord_box: VBoxContainer
var me := ""
var map
var sel_prov := -1
var sel_units := {}
var mode := ""          # "", "move", "hero_move"
var mode_hero := -1

# barre du haut
var house_lbl: Label
var whose_lbl: Label
var stat_vals := {}     # clé -> [valeur, précision]
var acts_lbl: RichTextLabel
var turn_bar                     # TurnBar · barre du haut : avancée de la partie (tour / 20), crans aux événements
var top_sb: StyleBoxFlat       # cadre de la barre du haut : liseré d'or quand c'est votre tour
# panneaux flottants (scripts/ui/components/hud_panel.gd)
var layer: Control             # tout ce que H masque d'un coup
var heroes_hud                 # HudPanel : portraits des héros du joueur
var hero_bar: HFlowContainer   # … leur grille (passe à la ligne, défile au-delà)
var _hero_n := -1              # héros montrés au dernier remplissage
var ctx                        # HudPanel : province ou héros choisi
var ctx_box: VBoxContainer
var ctx_foot: VBoxContainer    # pied de la carte de la sélection, hors défilement
var _ctx_by_pop := false       # carte de la sélection masquée le temps d'une fenêtre centrale
var _steps_fold := -1         # « Premiers pas » : -1 selon le tour (déplié au 1er seulement), 0 déplié, 1 replié
var _hid_by_pop: Array = []    # panneaux de côté que la fenêtre centrale couvrait : masqués, puis rendus
var recap: Array = []          # entrées du journal des autres maisons depuis mon dernier tour
var _recap_top = null          # entrée du journal la plus récente à la fin de mon tour
var _recap_flash_on := false   # la carte teinte les provinces du résumé
## Résumé : sortes d'entrées montrées une à une (les autres sont seulement comptées).
const RECAP_SHOW := ["battle", "conquest", "duel", "influence", "quest", "event", "end", "mj"]
const RECAP_SKIP := ["turn", "income", ""]
const RECAP_NOUN := {"battle": "bataille", "conquest": "conquête", "duel": "duel", "move": "déplacement",
	"recruit": "recrue", "influence": "Influence", "hero": "héros en route", "quest": "quête",
	"supply": "ravitaillement", "ether": "Éther", "event": "événement", "mj": "MJ", "end": "fin"}
var ctx_kind := "prov"         # "prov" ou "hero"
var ctx_hero := -1
var journal_hud                # HudPanel
var journal: RichTextLabel
var journal_detail: PanelContainer
var journal_detail_lbl: Label
var journal_filter := "all"    # "all", "me", "war"
var log_view: Array = []       # entrées affichées, dans l'ordre des liens [url=i]
var sel_log = null             # entrée choisie (Dictionary) ou null
var pops := {}                 # "inf" / "info" -> HudPanel au centre
var open_pop := ""
var inf_box: VBoxContainer
var end_box: VBoxContainer      # écran de fin de partie (fenêtre centrale « end »)
var end_text := ""              # raison de la victoire, gardée pour l'écran de fin
var info_box: VBoxContainer
var stats_box: VBoxContainer    # fenêtre centrale « stats » (scripts/ui/windows/stats_view.gd)
var notif_log: Array = []       # notifications montrées, la plus récente d'abord : {t, title, text, kind, prov}
var notif_seen := 0             # combien en avaient été vues à la dernière ouverture
var dock_btns := {}            # clé -> bouton à bascule de la barre du bas
var layout_io := true          # lire et écrire LAYOUT_FILE (pas pendant --shot)
# règles (mise en place et jeu)
var rules_panel                # HudPanel
var rules_btns: Array = []     # [Toutes les règles] + une par section
var rules_search: LineEdit
var rules_view: RichTextLabel
var rules_nav: HBoxContainer   # ‹ section précédente · section suivante ›
var rules_sel := -1            # -1 : toutes les sections
var rules_focus := ""          # terme visé par le dernier clic sur une règle ("" : aucun)
var rules_focus_hot := false   # son passage pulse encore
var _focus_gen := 0
var settings_panel             # HudPanel « Paramètres » (mise en place et jeu)
var keys_panel                 # HudPanel « Raccourcis » (mise en place et jeu)
var lic_panel                  # HudPanel « Licences » (mise en place et jeu)
## Réglages du joueur (SETTINGS_FILE) ; valeurs par défaut ici.
var cfg := {"fullscreen": false, "scale": 1.0, "opacity": 0.96, "portrait": 64,
	"ai_pause": 0.7, "toast": 9.0, "confirm_end": true, "emblems": true, "first_steps": true,
	"scale_mode": "native", "text": "net", "tip_delay": 0.5, "sound_volume": 0.7, "mute": false, "music_volume": 0.7, "mute_music": false,
	"anim": true, "palette": "parchemin", "follow_sel": true, "tutorial_ask": true, "tutorial_done": false, "dice": "manual", "voices": true}
const MUSIC := "res://assets/musics/kiravale-medieval-music-593694-free-of-rights-pixabay.mp3"
var settings_io := true        # lire et écrire SETTINGS_FILE (pas pendant les essais)
var scale_note: Label          # Paramètres : taille de l'interface réellement appliquée
var setup_cols: BoxContainer   # mise en place : ses deux cadres
# fin du tour, fenêtres
var turn_btn: Button
var turn_badge: Label          # pastille « reste N Actions » sur le bouton de fin du tour
var turn_hint: Label
var dlg: AcceptDialog
var end_dlg: ConfirmationDialog
var end_msg: Label
var end_ask := true       # demander confirmation si des actions restent
var _enter_at := -10000   # ms du dernier appui sur Entrée resté sans effet (voir _enter_end_turn)
var undo_stack: Array = []   # seul : [{s: Game.to_state(), what}] avant chaque action annulable
var _undo_open_move := false # le dernier état gardé est celui d'avant l'ordre de marche en cours
var undo_btn: Button
var end_v: VBoxContainer       # coin bas droit : annuler, encart « Reste / possibles », fin du tour
var todo_pc: PanelContainer
var todo_box: VBoxContainer
var todo_list: VBoxContainer   # actions possibles (clic : la province ou la fenêtre)
var todo_btn: Button           # à gauche de la fin du tour : ouvre « Actions possibles », avec leur nombre
## Actions sans dé qu'on peut annuler (seul) -> ce qu'affiche le bouton.
const UNDO_WHAT := {"start_move": "déplacement", "move_units": "déplacement", "recruit": "recrutement",
	"resupply": "ravitaillement", "influence": "Influence", "levy": "levée", "curie_dhuir": "Dhuir de la Curie",
	"hero_move": "déplacement du héros", "do_quest": "quête", "ether": "Éther"}
const UNDO_MAX := 30
var toasts: VBoxContainer

var pick_house := ""
var pick_heroes := {}
var pick_set := ""        # jeu de couleurs choisi ("" = celui de la maison)
var pick_gender := {"dip": "m", "str": "m", "cha": "m"}
var set_btns := {}
var gender_btns := {}
var hero_cbs := {}        # mise en place : case de chaque profil de héros
var house_btns := {}
var setup_hint: Label

var ai_running := false
var ai_fast := false      # Échap pendant le tour de l'ordinateur : plus de pause
var net                   # Node (scripts/net/net.gd) : partie en réseau, garde ses liens d'un écran à l'autre
var net_wait := false     # client : ordre envoyé, en attente de l'état de l'hôte
var net_msg := ""         # dernière raison de déconnexion, montrée à la mise en place
var updater               # Node (scripts/app/updater.gd) : versions publiées sur GitHub
var net_ui := {}          # éléments du cadre « Jouer en ligne »
var _net_sent := {}       # dernier choix envoyé au salon
var _net_last := PackedByteArray()   # hôte : dernier état envoyé (sans les messages)
var _net_n := 0           # client : ordres envoyés ; l'état renvoie combien l'hôte en a traité
var _net_acks := {}       # hôte : pair -> ordres traités
var _net_force := false  # hôte : le prochain _net_push envoie même sans changement
var _net_logs := {}       # hôte : pair -> g.log_seq du journal qu'il a déjà reçu
var _net_log_seq := -1    # client : log_seq de l'hôte pour le journal tenu ici (-1 : inconnu)
var _net_resync := false  # client : journal complet demandé, pas encore reçu
var player_name := ""     # nom montré au salon
var pick_mj := false      # en ligne : maître du jeu, sans maison
var pick_ready := false   # client : prêt (l'hôte lance quand tous le sont)
var is_mj := false
var home := ""            # maison du joueur ("" : maître du jeu sans maison)
var lead_peer := 1        # meneur : joue les maisons à "mj" (le MJ, sinon l'hôte)
var _last_cur := ""       # maison dont c'était le tour au dernier rafraîchissement
var ctrl := {}            # maison -> "ai", "player" ou "mj" : qui la joue
var seat_names := {}      # maison -> nom de son joueur (au lancement) ; "" : sans nom donné
var mj_name := ""         # nom du maître du jeu ("" : aucun)
var paused := false       # MJ : partie en pause
var waiting := {}         # maison -> nom de son joueur déconnecté : partie suspendue tant que le meneur attend
var away_panel: PanelContainer   # bandeau « partie suspendue » (choix du meneur)
var away_box: VBoxContainer
var game_id := ""         # nom du fichier de sauvegarde
var _saved_turn := -1
var resume_data := {}     # sauvegarde à reprendre ({} : nouvelle partie)
var away := {}            # hôte : maisons reprises par l'ordinateur au départ de leur joueur
## client : de quoi revenir dans la partie en cours (un fichier par rôle sous --nettest-* :
## plusieurs clients d'essai sur une machine partagent user:// et se prendraient leurs clés)
var reconnect_file := "user://reconnect.cfg"
## Retour automatique : après une coupure en pleine partie, AUTO_TRIES essais espacés
## de AUTO_DELAY s ; au lancement du jeu, un essai si la partie date de moins de AUTO_MAX_AGE s.
const AUTO_TRIES := 12
const AUTO_DELAY := 5.0
const AUTO_MAX_AGE := 6 * 3600
var auto_tries := 0       # essais de reconnexion automatique restants (0 : aucun en cours)
var _auto_gen := 0        # numéro de la série d'essais (un minuteur d'une série annulée ne fait rien)
var mj_box: VBoxContainer
var mj_place := {}        # MJ : {"kind": "unit"/"hero", "id"} en attente d'une province
var mj_fac := ""          # MJ : faction des compagnies ajoutées ("" : celle de la province)
## Ordres qu'un client peut demander à l'hôte : signatures d'arguments admises (sans la maison).
const NET_ACTS := {
	"recruit": [[TYPE_INT, TYPE_STRING]], "resupply": [[TYPE_INT]],
	"influence": [[TYPE_STRING], [TYPE_STRING, TYPE_INT]], "levy": [[TYPE_STRING]], "curie_dhuir": [[]],
	"hero_move": [[TYPE_INT, TYPE_INT]], "do_quest": [[TYPE_INT, TYPE_STRING]],
	"duel": [[TYPE_INT, TYPE_INT, TYPE_BOOL]], "ether": [[TYPE_INT, TYPE_STRING]],
	"battle": [[TYPE_INT, TYPE_ARRAY, TYPE_STRING]], "move_units": [[TYPE_ARRAY, TYPE_INT]],
	"start_move": [[]], "close_orders": [[]], "end_turn": [[]],
}
const MODAL_KINDS := ["event", "end"]   # les autres messages vont en notification
const WAR_KINDS := ["battle", "conquest", "duel"]
var KIND_COL := {"battle": UITheme.DANGER, "conquest": UITheme.GOLD, "duel": UITheme.GOLD,
	"quest": UITheme.GOLD, "influence": UITheme.ETHER, "event": UITheme.ETHER}
const TOP_H := 84.0       # hauteur réservée à la barre du haut (marge comprise)
const DOCK_H := 66.0      # hauteur réservée à la barre du bas (marge comprise) : la sélection s'ouvre au-dessus
const END_W := 284.0      # largeur du bouton de fin du tour (marges comprises) : la barre du bas s'en écarte
## Plus petit canevas pour lequel l'interface est dessinée : « Taille de l'interface » ne
## l'agrandit pas au point de passer dessous (à 100 %, le canevas fait au moins 1600×900).
const MIN_CANVAS := Vector2(1280, 720)
## Plus petite fenêtre (pixels) : en dessous, le texte devient trop petit pour être lu.
const MIN_WINDOW := Vector2i(1280, 720)
const SETUP_W := 1340.0   # largeur de canevas sous laquelle les cadres de la mise en place s'empilent
const SMALL_H := 800.0     # hauteur de canevas sous laquelle le journal démarre replié (sans disposition gardée)
const CTX_W := 480.0
const CTX_H := 410.0
const JOURNAL_W := 410.0
const JOURNAL_H := 300.0
const ORD_W := 330.0      # colonne de droite (sélection et ordres) : place laissée aux notifications
const ORD_H := 270.0
const RAIL_W := 320.0     # largeur voulue de la colonne de sélection…
const RAIL_FRAC := 0.2    # … au plus 20 % de la vue (mesuré : carte couverte sous 25 % à 100 % et 150 %)
const LAYOUT_VERSION := 2 # 2 : Province et Ordres réunis à droite ; une disposition plus ancienne ne reprend pas ctx ni journal
const END_RESERVE := 82.0  # bouton de fin du tour (58) + marge du bas (12) + écart : le panneau Ordres s'arrête au-dessus
const LAYOUT_FILE := "user://interface.cfg"   # panneaux ouverts, repliés, tailles, places
const SETTINGS_FILE := "user://settings.cfg"
## Choix proposés par les Paramètres : [valeur, libellé].
const OPT := {
	# « Suit la fenêtre » : 125 % donne le canevas 1280×720 (MIN_CANVAS), au-delà la fenêtre doit
	# être plus grande ; « Pixels de l'écran » : jusqu'à 300 % sur un grand écran
	"scale": [[0.5, "50 %"], [0.6, "60 %"], [0.7, "70 %"], [0.8, "80 %"], [0.9, "90 %"], [1.0, "100 %"], [1.1, "110 %"], [1.25, "125 %"],
		[1.5, "150 %"], [1.75, "175 %"], [2.0, "200 %"], [2.5, "250 %"], [3.0, "300 %"]],
	"scale_mode": [["fit", "Suit la fenêtre"], ["native", "Pixels de l'écran (le plus net)"]],
	"text": [["net", "Net (recommandé)"], ["lisse", "Lisse"], ["lcd", "Écran LCD (sous-pixels)"], ["msdf", "Vectoriel (MSDF)"]],
	"tip_delay": [[0.05, "Immédiat"], [0.25, "Rapide"], [0.5, "Normal"], [0.9, "Lent"], [1.5, "Très lent"]],
	"palette": [["parchemin", "Parchemin (chaud)"], ["sombre", "Sombre neutre"]],
	"sound_volume": [[0.0, "Muet"], [0.25, "25 %"], [0.5, "50 %"], [0.7, "70 %"], [1.0, "100 %"]],
	"music_volume": [[0.0, "Muet"], [0.25, "25 %"], [0.5, "50 %"], [0.7, "70 %"], [1.0, "100 %"]],
	"opacity": [[0.75, "75 %"], [0.85, "85 %"], [0.96, "96 %"], [1.0, "Opaque"]],
	"portrait": [[44, "Petits"], [64, "Moyens"], [84, "Grands"]],
	"ai_pause": [[0.0, "Instantané"], [0.3, "Rapide"], [0.7, "Normal"], [1.4, "Lent"]],
	"dice": [["manual", "Je lance mon dé"], ["auto", "Automatique"]],
	"toast": [[5.0, "5 s"], [9.0, "9 s"], [15.0, "15 s"], [30.0, "30 s"]],
}

## Termes expliqués au survol : clé -> [entrée de l'index, section des règles].
## Les textes viennent de l'aide de jeu (rules_data.gd) : infobulles de l'aide,
## puis lignes « [b]Terme[/b] : … » de ses tableaux.
const HINTS := {
	"turn": ["Début de tour", "Déroulé du tour"],
	"r": ["Richesses (R)", "Déroulé du tour"],
	"pr": ["Victoire au Prestige", "Prestige"],
	"cap": ["Victoire militaire", "Provinces et conquête"],
	"acts": ["Actions d'Autorité", "Actions d'Autorité"],
	"activ": ["Activation de héros", "Héros"],
	"dis": ["Désorganisée", "Bataille"],
	"att": ["Attaque", "Troupes"],
	"def": ["Défense", "Troupes"],
	"comb": ["Combativité", "Héros"],
	"pv": ["Points de Vie", "Héros"],
	"bonus": ["Bonus de quête", "Quêtes"],
	"palier": ["Palier d'Influence", "Influence"],
	"move": ["Déplacer", "Actions d'Autorité"],
	"battle": ["Bataille", "Bataille"],
	"supply": ["Ravitailler", "Actions d'Autorité"],
	"recruit": ["Recruter", "Actions d'Autorité"],
	"routiers": ["Routiers", "Événements"],
}
const UNIT_TIP := {"arch": "Compagnie-libre d'Archers", "curie": "Dhuirs de la Curie", "rout": "Routiers"}
## Lectures du prototype, là où l'aide ne tranche pas (à garder conformes au code).
const PROTO := {"t": "Dans ce prototype", "sub": "lectures retenues", "body": "• [b]Victoire militaire[/b] : 7 capitales sur 12 (data.gd, CAPITAL_MAJORITY) ; l'aide ne chiffre pas ce seuil.\n• [b]Jet de bataille hors table[/b] : un résultat inférieur à 2 compte comme 2 ; supérieur à 10, comme 10.\n• [b]Héros à 0 PV[/b] : il rentre à sa capitale avec ses PV remis au maximum.\n• [b]Activation de héros[/b] : 1 gratuite par tour, +1 contre une Action d'Autorité. Pas d'étape « Activer » : la première action d'un héros l'active automatiquement.\n• [b]Actions de héros[/b] : chaque héros fait chaque action (Influence, duel, quête, Éther) au plus 1 fois par tour, jamais 2 fois dans la même activation ; seuls les déplacements se répètent. L'Influence « 1 fois par tour » se compte par héros : deux héros peuvent chacun gagner un palier. Le Défi du Champion compte comme son duel du tour.\n• Les maisons sans joueur humain sont jouées par l'ordinateur (en solo, les quatre autres ; en ligne, celles que personne n'a prises)."}
var _terms := {}   # terme -> [description, section] (index construit à la demande)


func _ready() -> void:
	var targs := OS.get_cmdline_user_args()
	UITheme.use_palette(_peek_palette(targs))
	get_window().theme = UITheme.build()
	settings_io = not ("--shot" in targs or "--shot-sizes" in targs or "--shot-panels" in targs or "--shot-catalog" in targs or "--autotest" in targs or "--tutotest" in targs or "--updatetest" in targs or Array(targs).any(func(a): return a.begins_with("--nettest") or a.begins_with("--trailer")))
	var w := get_window()
	if DisplayServer.get_name() != "headless":
		var scr := DisplayServer.screen_get_usable_rect(w.current_screen).size
		w.min_size = Vector2i(mini(MIN_WINDOW.x, scr.x), mini(MIN_WINDOW.y, scr.y))
	w.size_changed.connect(_fit_scale)
	get_viewport().size_changed.connect(_stack_setup)
	_build_overlay()
	_load_settings()
	net = Net.new()
	net.name = "Net"
	add_child(net)
	net.lobby_changed.connect(func(): if g == null and not net_ui.is_empty(): _setup_check())
	net.status_changed.connect(func(): if g == null and not net_ui.is_empty(): _setup_check())
	net.started.connect(_on_net_started)
	net.state_received.connect(_on_net_state)
	net.act_received.connect(_on_net_act)
	net.peer_lost.connect(_on_peer_lost)
	net.closed.connect(_on_net_closed)
	net.save_received.connect(_on_save_received)
	net.peer_back.connect(_on_peer_back)
	net.key_received.connect(_on_key_received)
	net.chat_changed.connect(_fill_chat)
	net.version_refused.connect(_on_version_refused)
	updater = Updater.new()
	updater.name = "Updater"
	add_child(updater)
	updater.changed.connect(func(): if g == null: _fill_net_card())
	if settings_io:
		updater.check_latest()   # pas pendant les essais (--autotest, --nettest-*, --shot)
	var args := OS.get_cmdline_user_args()
	## Lancé par un lien caringie:// : son texte arrive dans les arguments ; un lien piégé
	## ne doit pas pouvoir y glisser d'autres options (ouvrir une partie, tests…).
	var link: Array = Array(args).filter(func(a: String): return a.begins_with("--join="))
	if not link.is_empty():
		_build_setup()
		_join_link(link[0].substr(7))
		_register_link()
		return
	if "--autotest" in args:
		_autotest()
		return
	_build_setup()
	if "--shot" in args:
		_shot()
	if "--shot-sizes" in args:
		_shot_sizes()
	if "--shot-panels" in args:
		_shot_panels()
	if "--shot-catalog" in args:
		_shot_catalog()
	if "--tutotest" in args:
		_tutotest()
	if "--updatetest" in args:
		_updatetest()
	for arg in args:
		if arg.begins_with("--trailer"):   # vidéos de présentation (scripts/app/trailer.gd)
			# sous la racine : l'écran de jeu, bâti plus tard, vide les enfants de main
			var tr := Trailer.new(self)
			get_tree().root.add_child.call_deferred(tr)
			tr.run.call_deferred(arg.get_slice("=", 1) if arg.contains("=") else "bande")
			return
	var test := false
	for arg in args:
		if arg == "--nettest-resume" or arg.begins_with("--nettest-host"):
			test = true
			_nettest("resume" if arg == "--nettest-resume" else "host", arg.get_slice("=", 1) if arg.contains("=") else "2")
		elif arg.begins_with("--nettest-join=") or arg.begins_with("--nettest-mj=") or arg.begins_with("--nettest-rejoin="):
			test = true
			_nettest(arg.get_slice("=", 0).trim_prefix("--nettest-"), arg.get_slice("=", 1))
	# aucun mode de capture (--shot, --shot-sizes, --shot-panels…) : ni lien enregistré ni
	# retour automatique dans une partie en ligne laissée par un autre essai
	if not test and not "--tutotest" in args and not Array(args).any(func(a): return a.begins_with("--shot")):
		_register_link()
		_auto_reconnect_at_start()


## Capture d'écran de contrôle (godot -- --shot) : une partie jouée quelques tours.
func _shot() -> void:
	layout_io = false
	var dir := OS.get_user_data_dir()
	await get_tree().process_frame
	await get_tree().process_frame
	# contrôle : une couleur choisie puis un changement de maison ne laisse qu'un jeu enfoncé
	set_btns["red"].button_pressed = true
	house_btns["contus"].button_pressed = true
	print("setup: jeux enfoncés ", set_btns.keys().filter(func(k): return set_btns[k].button_pressed))
	house_btns["ceste"].button_pressed = true
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(dir + "/shot_setup.png")
	_open_rules("Bataille")
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_setup.png")
	rules_panel.visible = false
	# fenêtre des sauvegardes, avec des lignes d'essai (aucun fichier touché) : deux cochées
	var demo := []
	for i in 7:
		var pid: String = GameData.PLAYERS[i % GameData.PLAYERS.size()]
		var dd := {"id": "demo%d" % i, "file": "demo%d.save" % i, "turn": 3 + i * 2, "at": "2026-11-%02dT1%d:3%d:00" % [29 - i, i, i], "ctrl": {pid: "player"},
			"state": {"order": GameData.PLAYERS}, "online": i % 2 == 1, "version": Version.current(), "names": {pid: ["Aubin", "Bérénice", ""][i % 3]},
			"sum": {pid: {"pr": 12 + i, "r": 5, "caps": 2, "units": 6}}}
		demo.append({"file": "demo%d.save" % i, "title": _save_title(dd), "sub": _save_when(dd.at) + (" · terminée" if i == 4 else " · en cours"),
			"over": i == 4, "bad": i == 6, "current": false, "solo_reason": "", "host_reason": "", "d": dd, "details": _save_details(dd)})
	demo[6].title = "Fichier illisible · demo6.save"
	demo[6].erase("details")
	saves_menu.open(demo)
	saves_menu._expanded["demo1.save"] = true   # détails dépliés sur une ligne
	saves_menu._fill(false)
	saves_menu._click("demo1.save", false)
	saves_menu._click("demo3.save", true)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/shot_saves.png")
	print("sauvegardes : %d lignes, cochées %s" % [demo.size(), saves_menu._visible_sel()])
	saves_menu.close()
	await _frames(12)
	for k in ["r", "cap", "acts", "dis", "garde", "arch", "Disputée", "palier"]:
		print("infobulle %s : %s" % [k, _tip(k).replace("\n", " | ")])
	pick_heroes = {"str": true, "cha": true}
	ai_fast = true
	await _start_game()
	# table des dés (lancers d'essai, avec une égalité) : en cours, égalité, résultat
	# les faces n'arrivent qu'au clic de votre dé, comme Game.order_roll les tirerait
	var rival: String = GameData.PLAYERS.filter(func(p): return p != me)[0]
	var first_rolls := {}
	for p in GameData.PLAYERS:
		if p != me:
			first_rolls[p] = 6 if p == rival else [3, 1, 4][first_rolls.size() % 3]
	var dsrc := {"rounds": [{"group": GameData.PLAYERS, "rolls": first_rolls}], "wait": true, "order": []}
	dice_table.open(GameData.PLAYERS, func(): return dsrc, me, true, g.fname)
	await _wait_s(1.3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_roll.png")
	var wait_mine: bool = dice_table._waiting
	var others_rolled: bool = dice_table._thrown.size() == GameData.PLAYERS.size() - 1
	dice_table._throw_mine()
	dsrc.rounds[0].rolls[me] = 6
	dsrc.rounds.append({"group": [me, rival], "rolls": {rival: 5}})
	await _wait_s(2.2)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_tie.png")
	var rival_waited: bool = dice_table._waiting   # le rival a relancé, votre dé attend encore votre clic
	var rest: Array = GameData.PLAYERS.filter(func(p): return p != me and p != rival)
	for k in 600:
		if dice_table._done:
			break
		if dice_table._waiting:   # égalité : votre dé relance aussi
			dice_table._throw_mine()
			dsrc.rounds[1].rolls[me] = 2
			dsrc.wait = false
			dsrc.order = [rival, me] + rest
		await get_tree().process_frame
	print("dés : autres lancés sans vous %s, relance attend votre clic %s" % [others_rolled, rival_waited])
	await _wait_s(1.0)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_result.png")
	print("dés : votre dé attendait %s, résultat %s, ordre « %s »" % [wait_mine, dice_table._done, dice_table._status.text.replace("
", " | ")])
	dice_table.close(true)
	for i in 6:
		AI.play_turn(g, me)
		ai_fast = true
		await _end_turn(true)
	dlg.hide()
	g.popups.clear()
	_clear(toasts)
	_refresh()
	await _frames(3)
	print("résumé : %d entrée(s), carte « %s » ouverte %s, provinces teintées %d" % [recap.size(), ctx_kind, ctx.visible, map.flash.size()])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_recap.png")
	_go_capital()
	map._zoom_at(map.size / 2.0, 1.8)
	map.center = g.provinces[sel_prov].pos
	map._layout()
	# aperçu d'un déplacement : portée, teintes et chemin vers une province
	for u in g.units_in(sel_prov):
		if g.ctrl(u.fac) == me and sel_units.size() < 3:
			sel_units[u.id] = true
	if not sel_units.is_empty():
		_begin_move()
		map._compute_paths()
		var far := -1
		for p in map._dist:
			if far < 0 or map._dist[p] > map._dist[far]:
				far = p
		map.hover = far
		map.queue_redraw()
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_game.png")
	# annuler : le déplacement montré, puis Ctrl+Z rend les positions et l'Action
	_cancel_mode()
	var ids0: Array = []
	for u in g.units:
		if ids0.is_empty() and g.ctrl(u.fac) == me and g.move_reason(me, [u.id], -1) == "":
			ids0.append(u.id)
			_select_prov(u.prov, false)
			sel_units[u.id] = true
	var acts0: int = g.players[me].acts
	var pos0 := ids0.map(func(id): return g.unit(id).prov)
	var moved := false
	if not ids0.is_empty():
		_begin_move()
		var dests: Array = map.reach.keys().filter(func(p): return p != sel_prov)
		if not dests.is_empty():
			_on_province(dests[0])
			moved = ids0.map(func(id): return g.unit(id).prov) != pos0
	var mid := "Actions %d, bouton %s « %s »" % [g.players[me].acts, undo_btn.visible, undo_btn.text]
	_undo()
	print("annuler : déplacé %s (%s) ; après Ctrl+Z Actions %d (avant %d), positions %s (avant %s), pile %d" % [moved, mid, g.players[me].acts, acts0, ids0.map(func(id): return g.unit(id).prov), pos0, undo_stack.size()])
	_cancel_mode()
	# journal : la première bataille, choisie comme d'un clic ; fiche d'un héros non activé
	for i in log_view.size():
		if log_view[i].k == "battle":
			_on_journal_meta(str(i))
			break
	var hid := -1
	for h in g.heroes:
		if h.fac == me:
			hid = h.id
			break
	_show_hero(hid)
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_hero.png")
	# objectifs sur la carte : une quête de province ouverte là où est le héros, l'Éther à côté
	var qp: int = g.hero(hid).prov
	if g.provinces[qp].capital:
		qp = g._quest_pool()[0]
	var ep: int = g.provinces[qp].adj[0]
	var quests0: Array = g.quests.duplicate(true)
	var ether0: int = g.ether_prov
	g.quests.append({"ann": g.turn, "closed": false, "done": [], "kind": "prov", "prov": qp, "req": "dip"})
	g.ether_prov = ep
	map._zoom_at(map.size / 2.0, 1.8)
	map.center = g.provinces[qp].pos
	map._layout()
	_on_map_hover(qp)
	print("objectif : survol de %s :\n%s" % [g.provinces[qp].name, map.tooltip_text])
	_on_map_hover(ep)
	print("objectif : survol de %s :\n%s" % [g.provinces[ep].name, map.tooltip_text])
	await get_tree().create_timer(0.6).timeout   # le cercle a tourné, le médaillon flotte
	get_viewport().get_texture().get_image().save_png(dir + "/shot_quest.png")
	g.quests = quests0
	g.ether_prov = ether0
	map.tooltip_text = ""
	map.queue_redraw()
	# auto-activation : un déplacement du héros doit l'activer et lui laisser 1 action
	var before: int = g.players[me].activ
	var dest: int = g.hero_reach(g.hero(hid)).keys()[0]
	print("héros : avant activ=%d actif=%d ; déplacement %s ; après activ=%d actif=%d hap=%d" % [before, g.active_hero, g.hero_move(me, hid, dest), g.players[me].activ, g.active_hero, g.hap])
	# panneaux : journal replié, sélection agrandie, barre des héros fermée
	journal_hud.set_collapsed(true)
	ctx.psize = Vector2(560, 520)
	ctx.place()
	_set_panel("heroes", false)
	sel_log = null
	_refresh()
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_panels.png")
	journal_hud.set_collapsed(false)
	_set_panel("heroes", true)
	# déplacement : le journal glissé par sa barre de titre vers le bas, au centre
	var from: Vector2 = journal_hud.title_lbl.get_global_rect().get_center()
	var to := Vector2(800, 600)
	for e in [[true, from], [null, from.lerp(to, 0.5)], [null, to], [false, to]]:
		var ev: InputEvent
		if e[0] == null:
			ev = InputEventMouseMotion.new()
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			ev = InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = e[0]
		ev.position = e[1]
		ev.global_position = e[1]
		Input.warp_mouse(e[1])   # le vrai pointeur, s'il est sur la fenêtre, ne doit pas tirer ailleurs
		get_viewport().push_input(ev, true)
		await get_tree().process_frame
	print("journal déplacé : %s (attendu près de %s) ; état %s" % [journal_hud.get_global_rect().get_center().round(), to, journal_hud.save_state()])
	# beaucoup de héros : la grille passe à la ligne et défile
	for i in 7:
		g._spawn_hero("Héros d'essai %d" % (i + 1), ["dip", "str", "cha"][i % 3], me, _my_capital())
	_refresh()
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_moved.png")
	_open_pop("settings")
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_settings.png")
	_open_pop("keys")
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_keys.png")
	_open_pop("settings")
	await _frames(3)
	# rendu du texte vectoriel et mise à l'échelle « pixels de l'écran », puis retour
	_set_cfg("text", "msdf")
	_set_cfg("scale_mode", "native")
	await _frames(4)
	print("réglages : texte %s, échelle %s → canevas %s, facteur %.2f" % [UITheme.text_mode, cfg.scale_mode, get_viewport_rect().size.round(), get_window().content_scale_factor])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_settings_msdf_native.png")
	_set_cfg("text", "net")
	_set_cfg("scale_mode", "fit")
	await _frames(4)
	journal_hud.reset()
	for k in ["inf", "info"]:
		_open_pop(k)
		await _wait_s(0.5)   # après l'apparition en fondu
		get_viewport().get_texture().get_image().save_png(dir + "/shot_%s.png" % k)
	_open_rules()
	rules_search.text = "ravitaill"
	_fill_rules()
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_search.png")
	rules_btns[2].pressed.emit()   # une section choisie pendant la recherche : le texte et le surlignage restent
	print("règles : section %d choisie, recherche « %s », surlignage %s" % [rules_sel, rules_search.text, rules_view.text.contains("[bgcolor=")])
	_close_pop()
	# clic sur un terme (comme _hintify) : la section, son passage marqué ▶ et pulsant
	_open_rules(_tip_sec("palier"), _tip_name("palier"))
	await _frames(4)
	print("règles : terme « %s » marqué %s" % [rules_focus, rules_view.text.contains("[pulse")])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_focus.png")
	_close_pop()
	# bataille : choix des compagnies engagées (une province à moi, 2 compagnies au moins, un ennemi)
	var bp := -1
	for pr in g.provinces:
		if g.units_in(pr.id).filter(func(u): return g.ctrl(u.fac) == me).size() >= 2:
			bp = pr.id
			break
	var tmp_own := {}
	if bp < 0:   # pas de province à 2 compagnies : une d'essai de plus à côté d'une des miennes
		for u in g.units:
			if g.ctrl(u.fac) == me:
				bp = u.prov
				tmp_own = g._spawn("dhuir", me, bp)
				break
	if bp >= 0:
		var foe := ""
		for f in g.order:
			if f != me:
				foe = f
				break
		var tmp: Dictionary = g._spawn("garde", foe, bp)   # compagnie d'essai, retirée après la capture
		_select_prov(bp, false)
		_attack(foe)
		await _frames(4)
		get_viewport().get_texture().get_image().save_png(dir + "/shot_battle_pick.png")
		for c in ov_root.get_children():
			if c is ConfirmationDialog and c.title.begins_with("Bataille"):
				c.queue_free()
		g.units.erase(tmp)
		if not tmp_own.is_empty():
			g.units.erase(tmp_own)
		_refresh()
	else:
		print("bataille : aucune province avec 2 compagnies, capture sautée")
	# tutoriel : chaque étape s'affiche, son élément est trouvé ; menu Échap ; bandeau bref
	_start_tutorial()
	var found := []
	for i in tuto.steps.size():
		tuto.go(i)
		await _frames(2)
		found.append("%d:%s" % [i + 1, "cadre" if tuto._hole.has_area() else ("—" if not tuto.steps[i].has("target") else "MANQUE")])
		var misfit := UITheme.fit_issue(tuto._card, get_viewport_rect())
		if misfit != "":
			found[-1] += "(fiche %s)" % misfit
		if i in [4, 6, 10]:
			get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_%d.png" % (i + 1))
	print("tutoriel : %d étapes · %s" % [tuto.steps.size(), " ".join(found)])
	tuto.stop(false)
	_open_menu()
	await get_tree().create_timer(0.5).timeout   # animations d'ouverture finies
	get_viewport().get_texture().get_image().save_png(dir + "/shot_menu.png")
	menu.close()
	_snack("Lien d'invitation copié : envoyez-le aux autres joueurs.", "copy")
	await _frames(12)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_snack.png")
	g.popup("Bataille à Exemple", "Notification d'essai : un clic centre la carte.", "battle", sel_prov)
	_show_popups()
	end_ask = true
	_on_turn_btn()
	await _frames(3)
	get_viewport().get_texture().get_image().save_png(dir + "/shot_toast.png")
	# fin de partie forcée : l'écran de résultats remplace la fenêtre
	end_dlg.hide()
	g._win(me, "Victoire d'essai (--shot).")
	_refresh()
	await _frames(3)
	print("fin : fenêtre « %s » ouverte, bouton « %s »" % [open_pop, turn_btn.text])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_end.png")
	print("shots: ", dir)
	get_tree().quit()


## Contrôle des tailles de fenêtre (godot -- --shot-sizes) : canevas obtenu, place
## de la barre du bas et des panneaux, captures shot_size_*.png.
func _shot_sizes() -> void:
	layout_io = false
	var dir := OS.get_user_data_dir()
	var w := get_window()
	print("écran utilisable : %s · taille mini de la fenêtre %s" % [DisplayServer.screen_get_usable_rect(), w.min_size])
	var sizes := [Vector2i(1000, 600), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 1000), Vector2i(1900, 640)]
	for sz in sizes:
		w.size = sz
		await _frames(5)
		print("mise en place, fenêtre %s → %s : canevas %s" % [sz, w.size, get_viewport_rect().size.round()])
		get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_%dx%d.png" % [sz.x, sz.y])
	pick_house = "ceste"
	pick_heroes = {"str": true, "cha": true}
	ai_fast = true
	await _start_game()
	_go_capital()
	for f in [0.5, 1.0, 1.5]:
		cfg.scale = f
		_apply_settings()
		for sz in sizes:
			w.size = sz
			await _frames(5)
			var dock: Rect2 = dock_btns["ctx"].get_parent().get_parent().get_global_rect()
			var bad := []
			for p in _panels():
				if p.visible and not get_viewport_rect().encloses(p.get_global_rect().grow(-1)):
					bad.append(p.key)
			for p in [ctx, journal_hud, heroes_hud]:
				if p.visible and p.get_global_rect().intersects(dock):
					bad.append("%s sous la barre du bas" % p.key)
			if dock.end.x > turn_btn.get_global_rect().position.x and dock.end.y > turn_btn.get_global_rect().position.y:
				bad.append("barre du bas sur Fin du tour")
			if ctx.visible and ctx.get_global_rect().intersects(turn_btn.get_global_rect()):
				bad.append("Fin du tour sur la Sélection (%s · %s)" % [ctx.get_global_rect(), turn_btn.get_global_rect()])
			print("partie ×%.2f (effectif ×%.2f), fenêtre %s : canevas %s · barre du bas %s · %s" % [f, w.content_scale_factor, w.size, get_viewport_rect().size.round(), dock.size.round(), ", ".join(bad) if not bad.is_empty() else "rien ne déborde"])
			get_viewport().get_texture().get_image().save_png(dir + "/shot_size_game_%d_%dx%d.png" % [int(f * 100), sz.x, sz.y])
	_build_setup()   # mise en place au plus petit canevas : elle défile
	w.size = Vector2i(1280, 720)
	await _frames(5)
	print("mise en place ×%.2f : canevas %s" % [w.content_scale_factor, get_viewport_rect().size.round()])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_125.png")
	get_tree().quit()


## Molette simulée en `at` (5 crans de chaque sens) : la carte ne doit pas zoomer et
## `still_open` doit rester vrai. Renvoie "ok" ou ce qui a cloché.
func _wheel_check(at: Vector2, still_open: Callable) -> String:
	var z0: float = map.zoom
	var c0: Vector2 = map.center
	for dir in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		for i in 5:
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = dir
				ev.pressed = pressed
				ev.position = at
				ev.global_position = at
				get_viewport().push_input(ev)
			await _frames(1)
	await _frames(3)
	var bad := []
	if not is_equal_approx(map.zoom, z0) or map.center != c0:
		bad.append("la carte a bougé (zoom %.2f → %.2f)" % [z0, map.zoom])
	if not still_open.call():
		bad.append("fenêtre fermée")
	return ", ".join(bad) if not bad.is_empty() else "ok"


## Contrôle des fenêtres (godot -- --shot-panels) : chaque panneau et chaque fenêtre
## centrale ouverts tour à tour, à deux tailles d'interface ; signale ceux qui sortent
## de l'écran ou dépassent la taille voulue (contenu plus grand que le panneau).
func _shot_panels() -> void:
	layout_io = false
	var dir := OS.get_user_data_dir()
	var w := get_window()
	w.size = Vector2i(1280, 720)
	pick_house = "ceste"
	pick_heroes = {"str": true, "cha": true}
	ai_fast = true
	await _start_game()
	for f in [0.5, 1.0, 1.5]:
		cfg.scale = f
		_apply_settings()
		await _frames(5)
		var views := [["province", func(): _go_capital()],
			["héros", func(): _show_hero(g.heroes.filter(func(h): return h.fac == me)[0].id)],
			["résumé", func(): ctx_kind = "recap"; _refresh()]]
		for k in pops:
			views.append([k, func(): _set_panel(k, true)])
		for vw in views:
			vw[1].call()
			await _frames(6)
			var bad := []
			for p in _panels():
				if not p.visible:
					continue
				var r: Rect2 = p.get_global_rect()
				var e: Vector2 = p._eff()
				if not get_viewport_rect().encloses(r.grow(-1)):
					bad.append("%s hors de l'écran %s" % [p.key, r])
				if not p.collapsed and (r.size.x > e.x + 1 or r.size.y > e.y + 1):
					bad.append("%s %s au lieu de %s (min %s : %s)" % [p.key, r.size.round(), e.round(), p.get_combined_minimum_size(), p.body.get_children().map(func(c): return "%s %s" % [c.get_class(), c.get_combined_minimum_size()])])
			print("×%.2f %s : %s" % [f, vw[0], ", ".join(bad) if not bad.is_empty() else "ok"])
			get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_%d_%s.png" % [int(f * 100), vw[0]])
			if open_pop != "":
				_close_pop()
	# Statistiques en milieu de partie : l'ordinateur joue jusqu'au tour 9, courbes remplies
	while not g.over and g.turn < 9:
		AI.play_turn(g, g.cur_pid())
		g.end_turn()
	g.popups.clear()   # messages des tours joués d'office : rien par-dessus la fenêtre
	_clear(toasts)
	dlg.hide()
	# par un appui simulé : vérifie la chaîne des raccourcis (scripts/app/keybinds.gd)
	var kev := InputEventKey.new()
	kev.keycode = KEY_G
	kev.pressed = true
	Input.parse_input_event(kev)
	await _frames(6)
	if open_pop != "stats":
		print("raccourci G : la fenêtre Statistiques ne s'est pas ouverte")
		_set_panel("stats", true)
		await _frames(6)
	print("statistiques au tour %d : %s" % [g.turn, "ouvertes" if open_pop == "stats" else "fermées"])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9.png")
	var sc := stats_box.get_parent() as ScrollContainer
	if sc:
		sc.scroll_vertical = 100000
		await _frames(4)
		get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9_bas.png")
	_close_pop()
	# molette sur une fenêtre : ni zoom de la carte, ni fenêtre fermée
	for k in pops:
		if k == "end" and not g.over:
			continue   # fenêtre de fin : seulement une partie finie
		_open_pop(k)
		await _frames(4)
		var r: Rect2 = pops[k].get_global_rect()
		var res := []
		for at in [r.get_center(), r.position + Vector2(r.size.x / 2.0, 20), r.end - Vector2(20, 20)]:   # corps, titre, coin
			res.append(await _wheel_check(at, func(): return open_pop == k))
		print("molette sur %s : %s" % [k, ", ".join(res)])
		_close_pop()
	for p in [ctx, heroes_hud, journal_hud]:
		p.visible = true
		await _frames(2)
		print("molette sur %s : %s" % [p.key, await _wheel_check(p.get_global_rect().get_center(), func(): return p.visible)])
	# menu « Actions possibles » par sa touche (A)
	var aev := InputEventKey.new()
	aev.keycode = KEY_A
	aev.pressed = true
	Input.parse_input_event(aev)
	await get_tree().create_timer(0.5).timeout   # apparition finie
	if _todo_menu and is_instance_valid(_todo_menu):
		var tc: Control = _todo_menu.get_child(0)
		var issue := UITheme.fit_issue(tc, get_viewport_rect())
		print("molette sur le menu des actions : %s" % await _wheel_check(tc.get_global_rect().get_center(), func(): return _todo_menu != null and is_instance_valid(_todo_menu)))
		if not (_todo_menu and is_instance_valid(_todo_menu)):
			_todo_open()
			await _frames(4)
			tc = _todo_menu.get_child(0)
		print("actions possibles : %d ligne(s), %s" % [_todo_items().size(), issue if issue != "" else "carte ajustée"])
		get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_todo.png")
		_todo_close()
	else:
		print("actions possibles : le menu ne s'est pas ouvert (tour %d, à moi : %s)" % [g.turn, _my_turn()])
	# Notifications : liste au-dessus de la cloche, sans voile (quelques messages d'essai)
	for i in 6:
		notif_log.push_front({"t": 1 + i / 3, "title": ["Bataille", "Influence", "Quête accomplie"][i % 3], "text": ["Ceste attaque Contus à Bassane : victoire mineure (+2 Prestige).", "Ceste gagne un palier d'Influence auprès de Lanceau (3/10, 2 R).", "Héros d'essai accomplit la quête (+3 Prestige), +1 PV."][i % 3], "kind": ["battle", "influence", "quest"][i % 3], "prov": 0})
	_notif_badge()
	_set_panel("notifs", true)
	await _frames(4)
	if _notif_open():
		print("notifications : %s, bouton enfoncé %s" % [UITheme.fit_issue(_notif_menu.get_child(0), get_viewport_rect()) if UITheme.fit_issue(_notif_menu.get_child(0), get_viewport_rect()) != "" else "carte ajustée", dock_btns["notifs"].button_pressed])
		get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_notifs.png")
	_notif_close()
	notif_log.clear()
	notif_seen = 0
	_notif_badge()
	# Paramètres, liste des raccourcis
	_set_panel("settings", true)
	await _frames(4)
	var ks := kb_box.get_parent().get_parent() as ScrollContainer if kb_box else null
	if ks:
		ks.scroll_vertical = int(kb_box.position.y) - 40
		await _frames(4)
		get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_keybinds.png")
	_close_pop()
	# changement de thème en pleine partie : tout se reconstruit, Paramètres rouverts
	_set_cfg("palette", "sombre")
	await _frames(8)
	print("thème sombre en jeu : %s, Paramètres %s" % [UITheme.palette, "ouverts" if open_pop == "settings" else "fermés"])
	get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_sombre.png")
	_open_menu()
	_snack("Message après changement de thème", "ok")
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/shot_menu_sombre.png")
	get_tree().quit()


## Catalogue du système de design (godot -- --shot-catalog) : jetons de couleur, tailles
## de texte, composants, dans les deux palettes ; shot_catalog_<palette>.png.
func _shot_catalog() -> void:
	var dir := OS.get_user_data_dir()
	get_window().size = Vector2i(1600, 900)
	for pal in UITheme.PALETTES:
		UITheme.use_palette(pal)
		var th := UITheme.build()
		get_window().theme = th
		ov_root.theme = th   # le thème de la fenêtre ne traverse pas le CanvasLayer
		var root := PanelContainer.new()
		root.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG, 0, Vector4(24, 20, 24, 20)))
		ov_root.add_child(root)
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", UITheme.SP_3)
		root.add_child(v)
		v.add_child(_label("Catalogue · %s" % UITheme.PALETTE_NAMES[pal], "TitleLabel"))
		var sw := HFlowContainer.new()
		v.add_child(sw)
		for k in ["BG", "SURFACE", "CARD", "RAISED", "RAISED_HI", "SUNKEN", "BORDER", "TEXT", "MUTED", "FAINT", "DISABLED", "DANGER", "SUCCESS", "ETHER"]:
			var c := Color(UITheme.PALETTES[pal][k])
			var pc := PanelContainer.new()
			pc.add_theme_stylebox_override("panel", UITheme.box(c, UITheme.R_CTRL, Vector4(8, 26, 8, 4), UITheme.BORDER, 1))
			pc.custom_minimum_size = Vector2(98, 0)
			var l := _nowrap(_label(k.to_lower(), "MutedLabel", UITheme.ink_on(c)))
			pc.add_child(l)
			sw.add_child(pc)
		var ty := HBoxContainer.new()
		ty.add_theme_constant_override("separation", UITheme.SP_5)
		v.add_child(ty)
		for vr in ["TitleLabel", "HeadingLabel", "StatValue", "BodyLabel", "MutedLabel", "SectionLabel"]:
			ty.add_child(_nowrap(_label(vr, vr)))
		var bt := HBoxContainer.new()
		v.add_child(bt)
		for vr in ["", "PrimaryButton", "DangerButton", "FlatButton", "ChipButton"]:
			bt.add_child(_btn(vr if vr != "" else "Button", func(): pass, "", "", vr))
		bt.add_child(_btn("Inactif", func(): pass, "Raison du refus"))
		var ib := _icon_btn("sound", "IconButton", "")
		bt.add_child(ib)
		var al := Button.new()
		al.theme_type_variation = "AlertButton"
		al.icon = Icons.tex("attack", 18, Color.WHITE)
		al.text = "AlertButton"
		bt.add_child(al)
		var bd := _nowrap(_label("Badge 3", "Badge"))
		bd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bt.add_child(bd)
		var cards := HBoxContainer.new()
		cards.add_theme_constant_override("separation", UITheme.SP_4)
		cards.alignment = BoxContainer.ALIGNMENT_BEGIN
		v.add_child(cards)
		var c1 := _card(cards)
		c1.add_child(_nowrap(_label("Card", "HeadingLabel")))
		c1.add_child(_nowrap(_label("Texte courant sur une carte.", "BodyLabel")))
		var c2 := _card(cards, UITheme.GOLD)
		c2.add_child(_nowrap(_label("Card + liseré", "HeadingLabel")))
		c2.add_child(_nowrap(_label("Accent de maison ou d'or.", "MutedLabel")))
		var pp := PanelContainer.new()
		pp.theme_type_variation = "ParchmentCard"
		cards.add_child(pp)
		var pv := VBoxContainer.new()
		pp.add_child(pv)
		pv.add_child(_nowrap(_label("ParchmentCard", "ParchmentHeading")))
		pv.add_child(_nowrap(_label("Lecture longue, encre brune.", "ParchmentLabel")))
		pv.add_child(_btn("ParchmentButton", func(): pass, "", "", "ParchmentButton"))
		var sk := PanelContainer.new()
		sk.theme_type_variation = "Sunken"
		sk.add_child(_nowrap(_label("Sunken", "MutedLabel")))
		cards.add_child(sk)
		var le := LineEdit.new()
		le.placeholder_text = "LineEdit"
		le.custom_minimum_size = Vector2(220, 0)
		cards.add_child(le)
		var sp := HBoxContainer.new()
		v.add_child(sp)
		for n in [UITheme.SP_1, UITheme.SP_2, UITheme.SP_3, UITheme.SP_4, UITheme.SP_5, UITheme.SP_6]:
			var r := ColorRect.new()
			r.color = UITheme.GOLD
			r.custom_minimum_size = Vector2(n, 16)
			sp.add_child(r)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(UITheme.SP_3, 0)
			sp.add_child(gap)
		await _frames(6)
		get_viewport().get_texture().get_image().save_png(dir + "/shot_catalog_%s.png" % pal)
		print("catalogue %s : shot_catalog_%s.png" % [pal, pal])
		root.queue_free()
		await _frames(2)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Essai de la mise à jour (jeu exporté : godot -- --updatetest) : cherche la dernière version
## publiée, l'installe si elle est plus récente (comme le bouton « Mettre à jour »), le jeu
## redémarre. Sans version plus récente, ou hors d'un jeu exporté, dit pourquoi et s'arrête.
func _updatetest() -> void:
	print("updatetest : version %s, dépôt « %s », actif %s" % [Version.current(), updater.repo(), updater.enabled()])
	await updater.check_latest()
	if updater.offer.is_empty():
		print("updatetest : aucune version plus récente")
		get_tree().quit(2)
		return
	print("updatetest : proposée %s, archive %s, empreinte %s" % [updater.offer.v, updater.offer.zip, updater.offer.digest])
	updater.changed.connect(func(): print("updatetest : %s · %s" % [updater.state, updater.message]))
	await updater.install()
	if updater.state == "error":
		get_tree().quit(1)


func _wait_s(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Essai du tutoriel (godot --headless -- --tutotest) : une partie d'apprentissage, chaque
## étape soumise à ce qui pourrait la casser (menu Échap, fenêtres centrales, règles,
## tout masquer, changement de thème, Précédent / Suivant), les gestes faits, Entrée sur
## un bouton qui a le focus, puis un tour fini en plein tutoriel. Imprime les échecs.
func _tutotest() -> void:
	layout_io = false
	var bad := []
	await _frames(2)
	pick_house = GameData.PLAYERS[0]
	pick_heroes = {"str": true, "cha": true}
	ai_fast = true
	dice_test = true
	cfg.dice = "manual"
	var dice_seen := {"open": false, "waited": false, "done": false}
	_learning_game()
	for i in 6000:
		if tuto.running():
			break
		if is_instance_valid(dlg) and dlg.visible:
			dlg.hide()
		if dice_table.is_open():
			dice_seen.open = true
			if dice_table._waiting:
				dice_seen.waited = true
				dice_table._throw_mine()
			elif dice_table._done:
				dice_seen.done = true
				dice_table.close(true)
		await get_tree().process_frame
	if not (dice_seen.open and dice_seen.waited and dice_seen.done):
		bad.append("table des dés : ouverte %s, dé du joueur en attente %s, résultat %s" % [dice_seen.open, dice_seen.waited, dice_seen.done])
	if not tuto.running():
		print("tutotest : ÉCHEC, le tutoriel ne démarre pas")
		get_tree().quit(1)
		return
	if not _my_turn():
		bad.append("début : ce n'est pas le tour du joueur (tour %d, %s)" % [g.turn, g.cur_pid()])
	var cap := _my_capital()
	var n: int = tuto.steps.size()
	var i := 0
	while i < n and tuto.running():
		var s: Dictionary = tuto.steps[i]
		var tag := "étape %d « %s »" % [i + 1, s.t]
		if tuto.idx != i:
			tuto.go(i)
		await _frames(3)
		if s.has("target") and not tuto._hole.has_area():
			bad.append("%s : élément montré introuvable" % tag)
		if s.has("target") and tuto._hole.has_area() and not tuto._hole.intersects(get_viewport_rect()):
			bad.append("%s : élément hors de l'écran" % tag)
		var misfit := UITheme.fit_issue(tuto._card, get_viewport_rect())
		if misfit != "":
			bad.append("%s : fiche %s" % [tag, misfit])
		# ce qui pourrait casser l'étape : menu, fenêtres centrales, tout masquer
		_open_menu()
		await _frames(2)
		if menu.get_index() < tuto.get_index():
			bad.append("%s : le menu Échap passe sous le tutoriel" % tag)
		menu.close()
		for k in ["inf", "info", "stats", "rules", "settings", "keys"]:
			_set_panel(k, true)
			await _frames(2)
			_set_panel(k, false)
		_run_action("hide")
		await _frames(2)
		_run_action("hide")
		await _frames(3)
		if not tuto.running() or tuto.idx != i:
			bad.append("%s : fenêtres ouvertes / fermées → tutoriel %s, étape %d" % [tag, "actif" if tuto.running() else "fermé", tuto.idx + 1])
			break
		if s.has("target") and not tuto._hole.has_area():
			bad.append("%s : élément perdu après menus / fenêtres" % tag)
		if i == 2:   # thème changé en pleine étape
			_set_cfg("palette", "sombre")
			await _frames(6)
			if not tuto.running() or tuto.idx != i:
				bad.append("%s : changement de thème → tutoriel %s, étape %d" % [tag, "actif" if tuto.running() else "fermé", tuto.idx + 1])
				break
			_set_cfg("palette", "parchemin")
			await _frames(6)
		# le geste attendu
		if s.has("wait"):
			var hs: Array = g.heroes.filter(func(hh): return hh.fac == me)
			if s.t == "Choisir une province":
				_select_prov(cap, true)
			elif s.t == "Recruter":
				var done := false
				for t in GameData.RECRUITABLE:
					if not done and g.recruit_reason(me, cap, t) == "":
						_act("recruit", [cap, t])
						_refresh()
						done = true
				if not done:
					bad.append("%s : aucun recrutement possible (%s)" % [tag, g.recruit_reason(me, cap, "levee")])
			elif s.t == "Vos héros" and not hs.is_empty():
				_show_hero(hs[0].id)
			await _wait_s(1.6)
			if tuto.idx != i + 1:
				bad.append("%s : le geste fait ne fait pas avancer (étape %d)" % [tag, tuto.idx + 1])
				tuto.go(i + 1)
			# revenir sur une étape déjà faite : elle doit attendre « Suivant », pas repartir seule
			tuto.go(i)
			await _wait_s(1.6)
			if tuto.idx != i:
				bad.append("%s : Précédent puis repart seule à l'étape %d" % [tag, tuto.idx + 1])
		i += 1
	# Entrée quand un bouton d'ordre a le focus (après un clic) : pas de deuxième ordre
	if tuto.running():
		_select_prov(cap, true)
		await _frames(3)
		var btn: Button = null
		for b in ctx_box.find_children("*", "Button", true, false):
			if btn == null and b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
				btn = b
		if btn != null:
			var acts0: int = g.players[me].acts
			var pend0: int = g.players[me].pending.size()
			var hits := [0]
			btn.pressed.connect(func(): hits[0] += 1)
			btn.grab_focus()
			var ev := InputEventKey.new()
			ev.keycode = KEY_ENTER
			ev.pressed = true
			Input.parse_input_event(ev)
			await _frames(2)
			ev = ev.duplicate()
			ev.pressed = false
			Input.parse_input_event(ev)
			await _frames(4)
			if hits[0] > 0 or g.players[me].acts != acts0 or g.players[me].pending.size() != pend0:
				bad.append("Entrée avec le focus sur « %s » : l'ordre est rejoué au lieu de finir le tour" % btn.text)
			else:
				print("tutotest : Entrée avec le focus sur « %s » : bouton non rejoué ; Entrée reçue par le jeu : %s" % [btn.text, turn_hint.visible or end_dlg.visible or g.cur_pid() != me])
		else:
			bad.append("essai Entrée : aucun bouton d'ordre prenant le focus dans la Sélection")
	# fin du tour en plein tutoriel, puis Terminer
	if tuto.running():
		var turn0: int = g.turn
		await _end_turn(true)
		for k in 3000:
			if _my_turn() and g.turn != turn0:
				break
			if is_instance_valid(dlg) and dlg.visible:
				dlg.hide()
			await get_tree().process_frame
		if not tuto.running():
			bad.append("fin du tour : le tutoriel s'est fermé")
		tuto.go(tuto.steps.size())
		if tuto.running():
			bad.append("Terminer ne ferme pas le tutoriel")
	# voix entre les tours : 100 tours de maison, règles tenues, les trois entendues
	var seq := []
	for t in 100:
		seq.append(_voice_at(t))
	var played := []
	var last_at := -99
	for t in seq.size():
		if seq[t] >= 0:
			if t - last_at < VOICE_GAP:
				bad.append("voix : deux voix à moins de %d tours de maison (%d et %d)" % [VOICE_GAP, last_at, t])
			if not played.is_empty() and played[-1] == seq[t]:
				bad.append("voix : la même voix deux fois de suite (tour de maison %d)" % t)
			played.append(seq[t])
			last_at = t
	for k in VOICE_FILES.size():
		if not played.has(k):
			bad.append("voix %d jamais tirée sur 100 tours de maison" % (k + 1))
		if load(VOICE_FILES[k]) == null:
			bad.append("voix %d : fichier illisible" % (k + 1))
	print("tutotest : voix sur 100 tours de maison : %d jouées, %d silences" % [played.size(), seq.size() - played.size()])
	print("tutotest : %d étapes, %s" % [n, "ok" if bad.is_empty() else "%d échec(s)" % bad.size()])
	for b in bad:
		print("  - " + b)
	get_tree().quit(0 if bad.is_empty() else 1)


# --- Test automatique (godot --headless -- --autotest) -----------------------

func _autotest() -> void:
	for s in [11, 22, 33, 44, 55]:
		var t = Game.new()
		t.setup({}, s)
		var guard := 0
		while not t.over and guard < 200:
			guard += 1
			AI.play_turn(t, t.cur_pid())
			t.end_turn()
		var bat: int = t.logs.filter(func(l): return l.m.contains("attaque")).size()
		var duel: int = t.logs.filter(func(l): return l.m.begins_with("Duel")).size()
		var conq: int = t.logs.filter(func(l): return l.m.contains(" prend ")).size()
		var inf: int = t.logs.filter(func(l): return l.m.contains("palier")).size()
		var qu: int = t.logs.filter(func(l): return l.m.contains("accomplit")).size()
		print("seed %d | tour %d | %s | batailles %d, duels %d, conquêtes %d, paliers %d, quêtes %d, compagnies %d" % [s, t.turn, t.win_reason.split("\n")[0], bat, duel, conq, inf, qu, t.units.size()])
		for pid in t.order:
			print("   %s: %d Prestige, %d R, %d capitales, %d compagnies" % [t.fname(pid), t.players[pid].pr, t.players[pid].r, t.owned_capitals(pid).size(), t.own_units(pid).size()])
			print("      relevés %d · compteurs %s" % [t.hist.pr[pid].size(), t.tally.get(pid, {})])
	get_tree().quit()


# --- Calque permanent : sons, effets, bandeau, menu Échap, tutoriel -----------

func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.name = "Overlay"
	overlay.layer = 10
	add_child(overlay)
	# le thème de la fenêtre ne traverse pas un CanvasLayer : une racine qui le porte
	ov_root = Control.new()
	ov_root.name = "Racine"
	ov_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_root.theme = get_window().theme
	overlay.add_child(ov_root)
	# icônes rendues assez fines pour l'écran (2× au moins, 3× sur un écran 4K)
	if DisplayServer.get_name() != "headless":
		var sh := DisplayServer.screen_get_size(get_window().current_screen).y
		Icons.oversample = clampf(ceilf(sh / 900.0 * 1.25 * 2.0) / 2.0, 2.0, 4.0)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	overlay.add_child(sfx)
	fx = Fx.new()
	fx.name = "Fx"
	fx.sfx = sfx
	fx.layer = ov_root
	overlay.add_child(fx)
	fx.denied.connect(func(_b, r): _snack(r, "warn"))
	tuto = Tutorial.new()
	tuto.fx = fx
	tuto.sfx = sfx
	ov_root.add_child(tuto)
	tuto.finished.connect(_on_tutorial_end)
	tuto.step_changed.connect(_on_tuto_step)
	dice_table = DiceTable.new()
	dice_table.fx = fx
	dice_table.sfx = sfx
	dice_table.roll_requested.connect(_on_dice_roll)
	dice_table.skip_requested.connect(_dice_finish)
	ov_root.add_child(dice_table)
	snack = Snackbar.new()
	ov_root.add_child(snack)
	menu = PauseMenu.new()
	menu.fx = fx
	ov_root.add_child(menu)
	menu.chosen.connect(_on_menu)
	saves_menu = SavesMenu.new()
	saves_menu.fx = fx
	ov_root.add_child(saves_menu)
	saves_menu.load_solo.connect(func(d): _load_from_menu(d, "solo"))
	saves_menu.load_host.connect(func(d): _load_from_menu(d, "host"))
	saves_menu.delete_files.connect(_delete_saves)
	quit_dlg = ConfirmationDialog.new()
	quit_dlg.min_size = Vector2i(460, 0)
	quit_dlg.confirmed.connect(_do_quit)
	ov_root.add_child(quit_dlg)


## Bandeau bref en bas au centre (voir scripts/ui/components/snackbar.gd).
func _snack(text: String, kind := "info") -> void:
	if snack == null:
		return
	snack.bottom = DOCK_H + 26.0 if g != null else 36.0
	snack.show_msg(text, kind)
	if kind == "ok" or kind == "copy":
		sfx.play("copy" if kind == "copy" else "confirm")


## Copie dans le presse-papiers, avec un retour visible et sonore.
func _copy(text: String, what: String) -> void:
	if text == "":
		_snack("Rien à copier pour l'instant.", "warn")
		return
	DisplayServer.clipboard_set(text)
	_snack(what, "copy")


## Infobulles épinglées : un clic milieu sur ce qui a une infobulle la garde ouverte
## dans une petite carte (3 au plus), fermée par sa croix ou Échap.
const PIN_MAX := 3
var pinned: Array = []
func _input(ev: InputEvent) -> void:
	if _kb_capture != "":
		_kb_capture_input(ev)
		return
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	# raccourci lié à un bouton de souris autre que gauche / droit (molette, milieu, 4, 5)
	if mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and _run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()
		return
	if mb.button_index != MOUSE_BUTTON_MIDDLE:
		return
	var c := get_viewport().gui_get_hovered_control()
	while c != null and c.tooltip_text == "":
		c = c.get_parent() as Control
	if c != null:
		_pin_tip(c.tooltip_text, mb.position)
		get_viewport().set_input_as_handled()


func _pin_tip(text: String, at: Vector2) -> void:
	pinned = pinned.filter(func(p): return is_instance_valid(p))
	if pinned.size() >= PIN_MAX:
		pinned.pop_front().queue_free()
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	ov_root.add_child(pc)
	var h := HBoxContainer.new()
	pc.add_child(h)
	var l := _label(text, "BodyLabel")
	l.custom_minimum_size = Vector2(320, 0)
	h.add_child(l)
	var x := _icon_btn("close", "Fermer", "Désépingle cette infobulle.")
	x.custom_minimum_size = Vector2(30, 30)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.pressed.connect(func(): pinned.erase(pc); pc.queue_free())
	h.add_child(x)
	pinned.append(pc)
	pc.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(pc):
		return
	pc.reset_size()
	var vp := get_viewport_rect().size
	pc.position = Vector2(clampf(at.x + 12.0, 8.0, vp.x - pc.size.x - 8.0), clampf(at.y + 12.0, TOP_H, vp.y - pc.size.y - 8.0))
	sfx.play("open")


## Échap : ferme ce qui est ouvert (menu, fenêtre, mode), accélère l'ordinateur,
## sinon ouvre le menu.
func _escape() -> void:
	if _notif_open():
		_notif_close()
		return
	if _todo_menu and is_instance_valid(_todo_menu):
		_todo_close()
		return
	pinned = pinned.filter(func(p): return is_instance_valid(p))
	if not pinned.is_empty():   # infobulles épinglées d'abord, la plus récente
		pinned.pop_back().queue_free()
		return
	if saves_menu.is_open():
		saves_menu.close()
		return
	if menu.is_open():
		menu.close()
		return
	if quit_dlg.visible:
		return
	if g == null:
		if rules_panel and rules_panel.visible:
			rules_panel.visible = false
		elif settings_panel and settings_panel.visible:
			settings_panel.visible = false
		elif keys_panel and keys_panel.visible:
			keys_panel.visible = false
		elif lic_panel and lic_panel.visible:
			lic_panel.visible = false
		else:
			_open_menu()
		return
	if dlg.visible or end_dlg.visible:
		return
	if ai_running and not ai_fast:
		ai_fast = true
		_snack("L'ordinateur joue sans pause. Échap à nouveau : menu.", "info")
		return
	if mode != "" or open_pop != "":
		_cancel()
		return
	_open_menu()


func _open_menu() -> void:
	var items := []
	if g == null:
		items = [["resume", "Retour", "play", "Fermer ce menu", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + _kb_paren("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, texte, sons, animations, partie" + _kb_paren("p_settings"), ""],
			["keys", "Raccourcis", "keys", "Touches et boutons de la souris de chaque commande, à changer" + _kb_paren("p_keys"), ""],
			["tutorial", "Partie d'apprentissage", "tutorial", "Lance une partie en solo, guidée pas à pas par le tutoriel", ""],
			["saves", "Parties sauvegardées", "folder", "Reprendre une partie, ou en supprimer une ou plusieurs", ""],
			["licences", "Licences", "info", "Licences de la police Alegreya et du moteur Godot", ""],
			"-",
			["quit", "Quitter le jeu", "quit", "Fermer Caringie", "DangerButton"]]
		menu.open("Mise en place", items)
	else:
		items = [["resume", "Reprendre la partie", "play", "Fermer ce menu (Échap)", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + _kb_paren("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, texte, sons, animations, partie" + _kb_paren("p_settings"), ""],
			["keys", "Raccourcis", "keys", "Touches et boutons de la souris de chaque commande, à changer" + _kb_paren("p_keys"), ""],
			["tutorial", "Tutoriel", "tutorial", "Visite guidée de l'interface et des gestes du jeu, sur cette partie", ""]]
		if net.role != "client" and not g.over:
			items.append(["save", "Sauvegarder maintenant", "save", "La partie s'enregistre aussi d'elle-même à chaque tour", ""])
		items.append(["saves", "Parties sauvegardées", "folder", "Reprendre une autre partie (celle-ci est enregistrée d'abord), ou en supprimer", ""])
		items.append(["licences", "Licences", "info", "Licences de la police Alegreya et du moteur Godot", ""])
		items += ["-", ["main", "Menu principal", "exit", "Quitter cette partie (en ligne : quitter le salon)", ""],
			["quit", "Quitter le jeu", "quit", "Fermer Caringie", "DangerButton"]]
		var sub := "Tour %d / %d · Maison %s" % [g.turn, GameData.MAX_TURN, g.fname(me)]
		if net.is_online():
			sub += " · en ligne (la partie continue)"
		menu.open(sub, items)
	sfx.play("open")


func _on_menu(id: String) -> void:
	menu.close()
	match id:
		"resume":
			sfx.play("close")
		"rules":
			if g == null:
				_open_rules()
			else:
				_set_panel("rules", true)
		"settings":
			if g == null:
				settings_panel.set_open(true)
			else:
				_set_panel("settings", true)
		"keys":
			_open_keys()
		"licences":
			if g == null:
				lic_panel.set_open(true)
			else:
				_set_panel("licences", true)
		"tutorial":
			if g == null:
				_learning_game()
			else:
				_start_tutorial()
		"saves":
			_open_saves()
		"save":
			var err := _save_game()
			_snack(err if err != "" else "Partie enregistrée (tour %d)." % g.turn, "error" if err != "" else "ok")
		"main", "quit":
			_ask_quit(id)


## Menu principal ou quitter : demande confirmation (sauf à la mise en place).
func _ask_quit(what: String) -> void:
	_quit_action = what
	if what != "load":
		_pending_load = {}
	if g == null:
		_do_quit()
		return
	quit_dlg.title = {"quit": "Quitter le jeu", "load": "Reprendre une autre partie"}.get(what, "Menu principal")
	quit_dlg.ok_button_text = {"quit": "Quitter", "load": "Quitter et reprendre"}.get(what, "Retour au menu")
	quit_dlg.cancel_button_text = "Continuer la partie"
	var msg := "La partie est enregistrée à chaque tour : vous la reprendrez depuis la mise en place (Parties sauvegardées)."
	if net.role == "client":
		msg = "Vous quittez la partie en ligne. L'hôte peut vous laisser revenir (Reconnecter) ou confier votre maison à l'ordinateur."
	elif net.role == "host":
		msg = "Vous hébergez : quitter arrête la partie pour tous les joueurs. Elle est enregistrée ; vous pourrez la reprendre."
	elif g.over:
		msg = "La partie est terminée."
	quit_dlg.dialog_text = msg
	quit_dlg.dialog_autowrap = true
	quit_dlg.popup_centered(Vector2i(480, 0))


func _do_quit() -> void:
	if g != null and net.role != "client" and not g.over and game_id != "" and settings_io:
		_save_game()
	if _quit_action == "quit":
		get_tree().quit()
		return
	tuto.stop(false)
	dice_table.close(false)
	_stop_auto()
	net.leave()
	_build_setup()
	if _quit_action == "load" and not _pending_load.is_empty():
		var pl := _pending_load
		_pending_load = {}
		_resume_save(pl.d, pl.how)


# --- Tutoriel -----------------------------------------------------------------

## Début de partie : proposer le tutoriel (sauf si le joueur a dit « ne plus demander »).
func _offer_tutorial() -> void:
	if not cfg.tutorial_ask or not settings_io or tuto.running():
		return
	var d := ConfirmationDialog.new()
	d.title = "Tutoriel"
	d.ok_button_text = "Suivre le tutoriel"
	d.cancel_button_text = "Pas maintenant"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var l := _label("Une visite guidée de l'interface sur cette partie : la carte, les ressources, recruter, déplacer, attaquer, les héros, la fin du tour. Environ 5 minutes ; vous jouez pendant les explications.%s" % ("" if not cfg.tutorial_done else "\n\nVous l'avez déjà suivi une fois."))
	l.custom_minimum_size = Vector2(440, 0)
	v.add_child(l)
	var never := CheckBox.new()
	never.text = "Ne plus demander (le tutoriel reste dans le menu Échap et les Paramètres)"
	v.add_child(never)
	d.add_child(v)
	ov_root.add_child(d)
	var done := func(start: bool):
		if never.button_pressed:
			_set_cfg("tutorial_ask", false)
		d.queue_free()
		if start:
			_start_tutorial()
	d.confirmed.connect(done.bind(true))
	d.canceled.connect(done.bind(false))
	d.popup_centered(Vector2i(500, 0))


## Mise en place → partie seul guidée : une maison et deux héros d'office si rien n'est choisi.
func _learning_game() -> void:
	if net.is_online():
		_snack("Quittez d'abord le salon en ligne pour lancer une partie d'apprentissage.", "warn")
		return
	if pick_house == "":
		pick_house = GameData.PLAYERS[0]
	if pick_heroes.size() != 2:
		pick_heroes = {"str": true, "cha": true}
	set_meta("tuto_pending", true)
	_start_game()


## Nouvelle partie : la table des dés rejoue le tirage de l'ordre du tour (Game.start_rolls).
## Faux si la partie a été quittée entre-temps : l'appelant s'arrête là.
func _show_dice() -> bool:
	if g == null or g.start_rolls.is_empty() or (not settings_io and not dice_test):
		_dice_finish()
		return true
	var seats: Array = GameData.PLAYERS.filter(func(p): return g.order.has(p))
	var mine := home if ctrl.get(home, "") == "player" else ""
	var online: bool = net.is_online()
	# la même table partout : chaque joueur lance son dé sur son écran, les autres le voient rouler
	dice_table.open(seats, _dice_src, mine, online or cfg.dice == "manual", g.fname, online)
	if net.role != "client":
		_dice_drive()   # l'ordinateur lance ses dés ; pas attendu : la table vit sa vie
	var done: bool = await dice_table.closed
	return done and g != null


## Ce que la table des dés lit à chaque image (l'état de g, remplacé en ligne à chaque envoi).
func _dice_src() -> Dictionary:
	if g == null:
		return {"rounds": [], "wait": false, "order": []}
	return {"rounds": g.start_rolls, "wait": g.dice_wait, "order": g.order}


## Ordre encore à tirer sans table (pas d'affichage, partie reprise) : tous les dés d'ici.
func _dice_finish() -> void:
	if g != null and g.dice_wait and net.role != "client":
		g.order_roll_all()
		_net_push(true)


## Un dé que lance son joueur, sur son écran (personne d'autre, sans limite de temps) :
## une maison jouée par un joueur, en ligne, ou la sienne en mode « Je lance mon dé ».
func _dice_clicker(pid: String) -> bool:
	if ctrl.get(pid, "") != "player":
		return false
	return net.is_online() or (pid == home and cfg.dice == "manual")


## Hôte (ou seul), table ouverte : les dés des maisons sans joueur roulent dès leur lancer.
func _dice_drive() -> void:
	while g != null and g.dice_wait and dice_table.is_open():
		var rolled := false
		for pid in g.order_dice_group():
			if g.order_roll_reason(pid) == "" and not _dice_clicker(pid):
				g.order_roll(pid)
				rolled = true
		if rolled:
			_net_push()
		await get_tree().process_frame


## Le joueur de cet écran lance son dé : tiré ici (hôte, seul), sinon demandé à l'hôte.
func _on_dice_roll(pid: String) -> void:
	if net.role == "client":
		net.send_act("dice", [pid])
		return
	if g != null and g.order_roll_reason(pid) == "":
		g.order_roll(pid)
		_net_push()


## Hôte, après la table des dés : la partie (l'ordinateur) ne commence que quand chaque
## joueur a fermé sa table, ou après DICE_WAIT secondes. Le tutoriel attend aussi.
const DICE_WAIT := 45.0
var _dice_done := {}   # hôte : pair -> table des dés fermée
func _wait_dice_all() -> void:
	var t0 := Time.get_ticks_msec()
	var told := false
	while g != null and is_inside_tree() and (Time.get_ticks_msec() - t0) < DICE_WAIT * 1000.0:
		var left: Array = net.lobby.keys().filter(func(id): return id != 1 and not _dice_done.has(id))
		if left.is_empty():
			return
		if not told:
			told = true
			_snack("En attente des autres joueurs : ils regardent encore la table des dés (%s)." % ", ".join(left.map(net.name_of)), "info")
		await get_tree().process_frame


func _start_tutorial() -> void:
	if g == null:
		return
	menu.close()
	_close_pop()
	layer.visible = true
	for p in [ctx, heroes_hud, journal_hud]:
		p.set_open(true)
	_sync_dock()
	tuto.set_steps(_tutorial_steps())
	tuto.start()


func _on_tutorial_end(completed: bool) -> void:
	if completed:
		cfg.tutorial_done = true
		_save_settings()
		_snack("Tutoriel terminé. Il reste dans le menu Échap. Bonne partie !", "ok")
	elif g != null:
		_snack("Tutoriel quitté. Il se relance depuis le menu Échap ou les Paramètres.", "info")


func _rect(c) -> Rect2:
	return c.get_global_rect() if c is Control and is_instance_valid(c) and c.is_visible_in_tree() else Rect2()


func _dock_rect(k: String) -> Rect2:
	return _rect(dock_btns.get(k))


## Deux boutons de la barre du bas ensemble ; un seul s'il manque l'autre (Rect2 vide : pas de fusion avec l'origine).
func _dock_pair(a: String, b: String) -> Rect2:
	var ra := _dock_rect(a)
	var rb := _dock_rect(b)
	if not ra.has_area():
		return rb
	return ra.merge(rb) if rb.has_area() else ra


## Étapes sur la carte de province : si un héros est affiché, revenir à la province (la capitale à défaut).
func _tuto_prov_card() -> void:
	if ctx_kind != "prov" or sel_prov < 0:
		_select_prov(sel_prov if sel_prov >= 0 else _my_capital(), true)


## Chaque étape du tutoriel : l'interface visible (H l'a peut-être masquée), la fenêtre
## centrale fermée si l'étape montre quelque chose, et le panneau montré ouvert.
func _on_tuto_step(i: int) -> void:
	if g == null or i < 0 or i >= tuto.steps.size():
		return
	var s: Dictionary = tuto.steps[i]
	if not layer.visible:
		layer.visible = true
	if s.has("target") and open_pop != "":
		_close_pop()
	if s.has("panel"):
		_set_panel(s.panel, true)
	_sync_dock()


## Les étapes du tutoriel : texte, élément montré, geste attendu (facultatif).
func _tutorial_steps() -> Array:
	var cap := _my_capital()
	var pend0: int = g.players[me].pending.size()
	var turn0: int = g.turn
	var st := []
	st.append({"t": "Bienvenue en Caringie", "b": "Vous dirigez la maison %s. Objectif : le plus de Prestige au tour %d, ou %d capitales sur 12 pour une victoire immédiate. Ce tutoriel présente l'interface pas à pas ; vous jouez réellement pendant les explications.\n\nSuivant pour continuer, Précédent pour revenir en arrière. La croix ferme le tutoriel." % [g.fname(me), GameData.MAX_TURN, GameData.CAPITAL_MAJORITY]})
	st.append({"t": "La carte", "b": "Glisser (clic gauche ou droit maintenu) : déplacer la carte. Molette ou + / − : zoomer. Flèches ou ZQSD : faire défiler. F ou double clic dans le vide : toute la carte.\n\nLes couleurs sont celles des maisons ; une province hachurée est disputée (des ennemis y campent).", "target": func(): return Rect2(get_viewport_rect().size * Vector2(0.3, 0.3), get_viewport_rect().size * Vector2(0.4, 0.4))})
	st.append({"t": "Votre maison et vos ressources", "b": "En haut : le tour, vos Richesses (R) et votre revenu par tour, votre Prestige et votre rang, les capitales tenues. Survolez un terme souligné pour l'expliquer ; un clic ouvre la règle correspondante.", "target": func(): return _rect(house_lbl.get_parent().get_parent().get_parent())})
	st.append({"t": "Actions d'Autorité", "b": "Vous disposez de 3 Actions d'Autorité par tour : recruter, déplacer, ravitailler, influencer… coûtent chacun une Action. Les héros ont en plus une activation gratuite par tour.", "target": func(): return _rect(acts_lbl)})
	st.append({"t": "Choisir une province", "b": "Un clic sur une province la choisit : la carte s'en rapproche et se centre dessus. ⌂ dans la barre du bas (ou Origine) ramène à votre capitale.", "todo": "Cliquez sur votre capitale, %s." % g.provinces[cap].name if cap >= 0 else "Cliquez sur une province.",
		"target": func(): return map.screen_rect(cap), "wait": func(): return sel_prov == cap and ctx_kind == "prov",
		"enter": func(): map.focus(cap)})
	st.append({"t": "Ce qu'il y a ici", "b": "La colonne « Sélection », à droite, indique ce qui s'y trouve : propriétaire, revenu, compagnies (à cocher pour leur donner un ordre), héros, quête, chances de bataille.", "target": func(): return _rect(ctx), "panel": "ctx", "enter": _tuto_prov_card})
	st.append({"t": "Ce que vous pouvez ordonner", "b": "Sous la province, dans la même colonne : les ordres possibles. Sous un bouton grisé, la raison est indiquée (elle s'affiche aussi au clic).", "target": _ord_rect, "panel": "ctx", "enter": _tuto_prov_card})
	st.append({"t": "Recruter", "b": "Dans votre capitale, recrutez une compagnie : elle coûte des Richesses et une Action, et arrive au tour suivant.", "todo": "Recrutez une compagnie (Sélection → Recruter).",
		"target": _ord_rect, "panel": "ctx", "wait": func(): return g.players[me].pending.size() > pend0 or g.turn != turn0,
		"enter": func(): if cap >= 0 and (sel_prov != cap or ctx_kind != "prov"): _select_prov(cap, true)})
	st.append({"t": "Déplacer", "b": "Cochez des compagnies dans la Sélection, puis cliquez sur « Déplacer » juste en dessous : les provinces atteignables passent en vert et le chemin suit la souris. Cliquez sur la destination. Échap ou clic droit : annuler.\n\nN : la prochaine province où une compagnie peut encore marcher (pastille verte sur la carte).", "target": func(): return _rect(ctx), "panel": "ctx"})
	st.append({"t": "Batailles", "b": "Quand vos compagnies partagent une province avec l'ennemi, « Attaquer » apparaît sous les compagnies, avec vos chances de victoire. Survoler la province sur la carte les affiche aussi. Les compagnies cochées sont engagées (toutes si aucune n'est cochée).", "target": func(): return _rect(ctx), "panel": "ctx"})
	st.append({"t": "Vos héros", "b": "Leurs portraits sont ici. Un clic sur un portrait ouvre la fiche du héros et ses actions dans la Sélection, à droite : se déplacer, quête, Influence, duel, Éther. Sa première action l'active.", "todo": "Cliquez sur un portrait de héros.",
		"target": func(): return _rect(heroes_hud), "panel": "heroes", "wait": func(): return ctx_kind == "hero"})
	st.append({"t": "Influence et Partie", "b": "Ces boutons ouvrent l'Influence (paliers auprès des autres maisons : alliance, intégration) et la Partie (classement, quêtes, événements). Survolez un bouton de la barre du bas pour voir son nom et son raccourci.", "target": func(): return _dock_pair("inf", "info")})
	st.append({"t": "Le journal", "b": "Tout ce qui s'est passé, filtrable (Moi, Combats). Un clic sur une ligne la détaille et montre la province sur la carte.", "target": func(): return _rect(journal_hud), "panel": "journal"})
	st.append({"t": "La barre du bas", "b": "Elle ouvre et ferme chaque panneau (chacun a son raccourci, affiché au survol et modifiable dans les Paramètres). Les panneaux se déplacent par leur titre, se replient (double clic) et se redimensionnent par leur coin. %s masque tout, %s coupe les sons et %s la musique, un clic milieu épingle une infobulle. Les Règles%s ont leur bouton ici (un terme souligné les ouvre aussi, sur son passage) ; Paramètres%s est dans le menu (Échap)." % [_kb_any("hide"), _kb_any("mute"), _kb_any("mute_music"), _kb_paren("p_rules"), _kb_paren("p_settings")], "target": func(): return _rect(dock_btns["ctx"].get_parent().get_parent()) if dock_btns.has("ctx") else Rect2()})
	st.append({"t": "Finir le tour", "b": "Le bouton indique ce qu'il vous reste (« 2 Actions · Fin du tour »)%s. Les actions encore possibles : clic sur « Actions », en haut%s. %s annule une action sans dé. Le bouton pulse quand tout est joué." % [_kb_paren("end_turn"), _kb_paren("todo"), _kb_any("undo")], "target": func(): return _rect(end_v)})
	st.append({"t": "Le menu", "b": "Échap, ou ce bouton à droite de la barre du bas, ouvre le menu : reprendre, règles, paramètres (taille de l'interface, rendu du texte, sons, animations, vitesse des infobulles…), ce tutoriel, sauvegarder, menu principal, quitter. La version du jeu (%s) y est écrite, comme sur l'écran d'accueil.\n\nÀ vous de jouer !" % Version.current(), "target": func(): return _rect(menu_btn)})
	return st


# --- Retours visuels ------------------------------------------------------------

## Compare la partie à ce qui était affiché au dernier rafraîchissement : figurines
## qui marchent, éclats des conquêtes et des pertes, chiffres flottants des ressources.
## Marche pour tout ce qui change la partie (ses ordres, l'ordinateur, l'hôte en ligne).
func _feedback() -> void:
	var P: Dictionary = g.players[me]
	var now := {"u": {}, "h": {}, "own": [], "r": P.r, "pr": P.pr, "me": me}
	for u in g.units:
		now.u[u.id] = [u.prov, u.fac, u.type]
	for h in g.heroes:
		now.h[h.id] = h.prov
	for p in g.provinces:
		now.own.append(p.owner)
	var old := _seen
	_seen = now
	if old.is_empty() or old.me != me or ai_fast or map == null or old.own.size() != now.own.size():
		return
	var moves := 0
	for id in now.u:
		if old.u.has(id) and old.u[id][0] != now.u[id][0] and moves < 16:
			map.travel(old.u[id][0], now.u[id][0], Look.unit_tex(now.u[id][1], now.u[id][2]), Look.col(now.u[id][1]))
			moves += 1
	for id in now.h:
		if old.h.has(id) and old.h[id] != now.h[id]:
			var h: Dictionary = g.hero(id)
			map.travel(old.h[id], now.h[id], Look.hero_tex(h), Look.col(h.fac), true)
			moves += 1
	if moves > 0:
		sfx.play("march")
	var lost: Array = old.u.keys().filter(func(id): return not now.u.has(id))
	for id in lost.slice(0, 8):
		map.burst(old.u[id][0], UITheme.DANGER)
	var taken := false
	for i in now.own.size():
		if old.own[i] != now.own[i]:
			map.burst(i, Look.col(now.own[i]) if now.own[i] != "" else UITheme.GOLD, true)
			taken = true
	if taken:
		sfx.play("conquest")
	_stat_delta("r", now.r - old.r, " R")
	_stat_delta("pr", now.pr - old.pr, " Prestige")


## Combats nouveaux du journal (le même sur chaque écran : l'hôte l'envoie à tous) : son
## et éclat sur la carte pour tout le monde, pas seulement pour les maisons engagées.
var _cue_top = null   # entrée du journal la plus récente déjà traitée
func _log_cues() -> void:
	var top = g.logs[0] if not g.logs.is_empty() else null
	var old = _cue_top
	_cue_top = top
	if old == null or top == null or old == top or ai_fast or map == null:
		return
	var fresh := []
	for l in g.logs:
		if l == old:
			break
		fresh.append(l)
		if fresh.size() > 40:
			return   # journal renvoyé en entier (reprise) : rien à rejouer
	var loud := false
	for l in fresh:
		if l.k in ["battle", "duel"] and l.p >= 0:
			map.burst(l.p, UITheme.DANGER, l.k == "battle")
			loud = true
	if loud:
		sfx.play("battle")


func _stat_delta(key: String, d: int, suffix: String) -> void:
	if d == 0 or not stat_vals.has(key):
		return
	var l: Label = stat_vals[key][0]
	if l.size.x < 2.0:
		return   # barre du haut pas encore mise en page (premières images)
	var col := UITheme.SUCCESS if d > 0 else UITheme.DANGER
	var at := l.get_global_position() + l.size / 2.0 + Vector2(0, 34)   # avant la pulsation (échelle)
	fx.pulse(l, 1.3, col)
	var rk := "R" if key == "r" else "Prestige"
	fx.float_text(at, "%+d%s" % [d, suffix], col, UITheme.FS_H3, Icons.tex(Icons.RES[rk][0], 20, Icons.res_col(rk)))
	if key == "r":
		sfx.play("coin", 1.0 if d < 0 else 1.12)


## « À toi de jouer » : dans la barre du haut seulement (son + pulsation du nom de
## la maison et de la ligne d'état), sans bandeau qui couvre la carte.
## Voix (assets/sounds) au début du tour d'une maison : une au hasard, ou aucune ; jamais
## la même deux fois de suite, au plus une tous les VOICE_GAP tours de maison (toutes
## maisons confondues). Tirage déduit de l'identifiant de la partie et du rang du tour :
## en ligne, chaque écran entend la même voix au même moment, sans message réseau.
const VOICE_FILES := ["res://assets/sounds/voix_1.wav", "res://assets/sounds/voix_2.wav", "res://assets/sounds/voix_3.wav"]
const VOICE_GAP := 2
var _voices: Array = []
var _voice_n := -1             # dernier tour de maison déjà traité


func _voice_at(n: int) -> int:
	var last := -1
	var last_n := -VOICE_GAP
	var v := -1
	for i in n + 1:
		v = -1
		if i - last_n >= VOICE_GAP:
			var r := RandomNumberGenerator.new()
			r.seed = hash("%s/%d" % [game_id, i])
			var opts := [-1]
			for k in VOICE_FILES.size():
				if k != last:
					opts.append(k)
			v = opts[r.randi_range(0, opts.size() - 1)]
			if v >= 0:
				last = v
				last_n = i
	return v


func _maybe_voice() -> void:
	if g == null or g.over or not cfg.voices:
		return
	var n: int = (g.turn - 1) * g.order.size() + g.cur
	if n <= _voice_n:
		return
	_voice_n = n
	var v := _voice_at(n)
	if v < 0:
		return
	if _voices.is_empty():
		for f in VOICE_FILES:
			_voices.append(load(f))
	sfx.play_voice(_voices[v])


## Joueurs (hors cet écran) qui n'ont pas encore fini leur tour dans ce tour de table :
## la maison qui joue et celles d'après, quand un humain les tient. Hors ligne : aucun.
func _still_to_play() -> Array:
	var out := []
	if g == null or g.over or not net.is_online():
		return out
	for i in range(g.cur, g.order.size()):
		var pid: String = g.order[i]
		if pid != me and pid != home and ctrl.get(pid, "ai") in ["player", "mj"]:
			out.append(pid)
	return out


## « Bérénice (Contus) » : le joueur d'une maison, sinon la maison seule.
func _player_label(pid: String) -> String:
	var nm := ""
	if ctrl.get(pid, "") == "mj":
		nm = "MJ"
	else:
		for id in net.lobby:
			if net.lobby[id].get("house", "") == pid:
				nm = net.name_of(id)
		if nm == "":
			nm = seat_names.get(pid, "")
	return "%s (%s)" % [nm, g.fname(pid)] if nm != "" else g.fname(pid)


func _turn_cue() -> void:
	sfx.play("turn")
	fx.pulse(house_lbl, 1.25, _fc(me))
	fx.pulse(whose_lbl, 1.4, UITheme.SUCCESS)


## Grand bandeau au centre, en haut : victoire, défaite…
func _banner(text: String, sub: String, col: Color, sound := "turn") -> void:
	if is_instance_valid(turn_banner):
		turn_banner.queue_free()
	var pc := PanelContainer.new()
	var sb := UITheme.box(Color(UITheme.BG, 0.94), 10, Vector4(36, 12, 36, 14), col, 2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 18
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	var t := _nowrap(_label(text, "TitleLabel", col))
	t.add_theme_font_size_override("font_size", UITheme.FS_H1 + 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var s := _nowrap(_label(sub, "MutedLabel", UITheme.TEXT))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	ov_root.add_child(pc)
	ov_root.move_child(pc, 0)   # sous le menu, le tutoriel et le bandeau bref
	pc.reset_size()
	var vp := get_viewport_rect().size
	pc.position = Vector2(roundf((vp.x - pc.size.x) / 2.0), TOP_H + 40.0)
	turn_banner = pc
	sfx.play(sound)
	if not cfg.anim:
		get_tree().create_timer(1.6).timeout.connect(func(): if is_instance_valid(pc): pc.queue_free())
		return
	var y := pc.position.y
	pc.modulate.a = 0.0
	pc.position.y = y - 24.0
	var tw := pc.create_tween()
	tw.set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "modulate:a", 1.0, 0.25)
	tw.tween_property(pc, "position:y", y, 0.35)
	tw.chain().tween_interval(1.3)
	tw.chain().tween_property(pc, "modulate:a", 0.0, 0.4)
	tw.chain().tween_callback(pc.queue_free)


## Le bouton de fin du tour respire quand il ne reste rien à jouer.
var _glow: Tween
func _turn_glow(on: bool) -> void:
	if on and cfg.anim:
		if _glow and _glow.is_valid():
			return
		_glow = turn_btn.create_tween().set_loops()
		_glow.tween_property(turn_btn, "self_modulate", Color(1.25, 1.18, 1.0), 0.7).set_trans(Tween.TRANS_SINE)
		_glow.tween_property(turn_btn, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)
	else:
		if _glow and _glow.is_valid():
			_glow.kill()
		_glow = null
		if is_instance_valid(turn_btn):
			turn_btn.self_modulate = Color.WHITE


## Zone de la carte que les panneaux ne couvrent pas : la province choisie y est
## centrée (map.view_offset) et un clic la ramène dedans si elle en sort.
func _map_safe() -> Rect2:
	var vp := get_viewport_rect().size
	var l := 0.0
	var r := vp.x
	if layer.visible:
		for p in [ctx, heroes_hud, journal_hud]:
			if p.visible and p.position.x < vp.x * 0.3:
				l = maxf(l, p.position.x + p.size.x)
		for p in [ctx, heroes_hud, journal_hud]:
			if p.visible and p.position.x + p.size.x > vp.x * 0.7:
				r = minf(r, p.position.x)
	if r - l < vp.x * 0.35:   # panneaux trop larges : toute la vue
		l = 0.0
		r = vp.x
	return Rect2(l, TOP_H, r - l, vp.y - TOP_H - DOCK_H)


func _sync_view_offset() -> void:
	if map == null:
		return
	var s := _map_safe()
	map.view_offset = s.get_center() - get_viewport_rect().size / 2.0


# --- Briques d'interface --------------------------------------------------------

func _clear(n: Node) -> void:
	for c in n.get_children():
		if c == net or c == overlay or c == updater:
			continue
		n.remove_child(c)
		c.queue_free()


## Libellé à variation de thème (BodyLabel, MutedLabel, HeadingLabel…), couleur facultative.
func _label(t: String, variation := "BodyLabel", col = null) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if col != null:
		l.add_theme_color_override("font_color", col)
	return l


## Sans retour à la ligne : un Label à retour automatique s'écrase à 0 px de
## large dans une HBox ou une grille.
func _nowrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## Titre de section en petites capitales.
func _section(parent: Node, t: String) -> void:
	parent.add_child(_label(t.to_upper(), "SectionLabel"))


## Une carte (cadre arrondi) et son contenu vertical.
func _card(parent: Node, accent = null) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	if accent != null:
		# même boîte que la variation « Card », liseré gauche à la couleur donnée
		var sb := UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = accent
		pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v


## En-tête de maison : l'emblème de la maison (forme, couleur) devant le titre ;
## sans maison (province neutre), le titre seul.
func _faction_title(parent: Node, fid: String, text: String) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	if fid != "" and g != null and g.players.has(fid):
		var em := Control.new()
		em.custom_minimum_size = Vector2(26, 26)
		em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		em.tooltip_text = "Maison %s" % g.fname(fid)
		em.draw.connect(func(): Look.draw_emblem(em, fid, em.size / 2.0, 11.0, Look.col(fid), UITheme.BG))
		h.add_child(em)
	var t := _label(text, "TitleLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)


## Panneau flottant au-dessus de la carte : fond sombre presque opaque, bord fin.
func _float_panel(parent: Node) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.96), 10, Vector4(14, 12, 14, 12), UITheme.BORDER, 1))
	parent.add_child(pc)
	return pc


## Texte riche d'une ligne ou plus (couleurs en BBCode, [hint] au survol), hauteur ajustée.
func _rich(t: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_PASS  # la molette fait défiler le panneau
	r.text = t
	r.theme_type_variation = "NoteRich"
	r.meta_underlined = false
	r.meta_clicked.connect(_on_rule_meta)
	return r


func _btn(t: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = reason != ""
	b.tooltip_text = _wrap(reason if reason != "" else tip)
	if reason != "":
		b.set_meta("reason", reason)   # montré aussi sous la rangée par _why
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b


## Sous une rangée de boutons : pourquoi les boutons grisés le sont (une ligne par
## raison ; le nom du bouton en tête quand les raisons diffèrent).
func _why(box: Node, buttons: Array) -> void:
	var by := {}   # raison -> libellés courts
	for b in buttons:
		if b is Button and b.disabled and b.has_meta("reason"):
			var r: String = b.get_meta("reason")
			if not by.has(r):
				by[r] = []
			by[r].append(b.text.split("  ·  ")[0].split(" · ")[0])
	for r in by:
		var who := "" if by.size() == 1 else ", ".join(by[r]) + " : "
		box.add_child(_label("✕ " + who + r, "MutedLabel"))


## Coupe un texte d'infobulle en lignes d'environ n caractères (Godot ne le fait pas).
func _wrap(s: String, n := 60) -> String:
	var out := []
	for para in s.split("\n"):
		var line := ""
		for w in para.split(" "):
			if line != "" and line.length() + w.length() + 1 > n:
				out.append(line)
				line = w
			else:
				line = w if line == "" else line + " " + w
		out.append(line)
	return "\n".join(out)


func _rule_sections() -> Array:
	return RulesData.SECTIONS + [PROTO]


func _term_index() -> Dictionary:
	if not _terms.is_empty():
		return _terms
	var bb := RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	var line_re := RegEx.create_from_string("^(?:• )?\\[b\\]([^\\[]+)\\[/b\\] : (.+)$")
	for s in _rule_sections():
		for line in s.body.split("\n"):
			var m := line_re.search(line)
			if m and not _terms.has(m.get_string(1)):
				_terms[m.get_string(1)] = [bb.sub(m.get_string(2), "", true), s.t]
	for k in RulesData.TIPS:
		_terms[k] = [RulesData.TIPS[k], _terms.get(k, ["", ""])[1]]
	return _terms


## Infobulle d'un terme : clé de HINTS, nom d'unité ou terme de l'aide.
func _tip(key: String) -> String:
	var idx := _term_index()
	var name := key
	var sec := ""
	if HINTS.has(key):
		name = HINTS[key][0]
		sec = HINTS[key][1]
	elif GameData.UNITS.has(key):
		name = UNIT_TIP.get(key, GameData.UNITS[key].n)
		sec = "Troupes"
	var e: Array = idx.get(name, ["", ""])
	if e[0] == "":
		return ""
	if sec == "":
		sec = e[1]
	var title: String = name.replace("R = ", "")
	var txt: String = e[0]
	if key == "cap":
		txt += " Ce prototype : %d capitales sur 12." % GameData.CAPITAL_MAJORITY
	if GameData.UNITS.has(key):
		var ut: Dictionary = GameData.UNITS[key]
		title = "%s · Att %d · Déf %d%s" % [ut.n, ut.a, ut.d, (" · %d R" % ut.c) if ut.c > 0 else ""]
	return _wrap("%s\n%s%s" % [title, txt, ("\n\nClic : règle « %s »" % sec) if sec != "" else ""])


## Le terme tel que l'écrit la règle (pour retrouver son passage) : « Richesses (R) »…
func _tip_name(key: String) -> String:
	if HINTS.has(key):
		return HINTS[key][0]
	if GameData.UNITS.has(key):
		return UNIT_TIP.get(key, GameData.UNITS[key].n)
	return key


func _tip_sec(key: String) -> String:
	if HINTS.has(key):
		return HINTS[key][1]
	if GameData.UNITS.has(key):
		return "Troupes"
	return _term_index().get(key, ["", ""])[1]


## Rend un contrôle explicatif : infobulle du terme, curseur d'aide, clic = sa règle.
func _hintify(c: Control, key: String) -> Control:
	var t := _tip(key)
	if t == "":
		return c
	c.tooltip_text = t
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.mouse_default_cursor_shape = Control.CURSOR_HELP
	var sec := _tip_sec(key)
	c.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and sec != "":
			_open_rules(sec, _tip_name(key)))
	return c


## Terme souligné en pointillé dans un texte riche, avec son infobulle.
func _bbh(text: String, key: String) -> String:
	var t := _tip(key).replace("\"", "'").replace("]", ")").replace("[", "(")
	if t == "":
		return text
	if _tip_sec(key) != "":
		t += " — Clic : la règle"
		return "[url=regle:%s][hint=\"%s\"][u]%s[/u][/hint][/url]" % [key, t, text]
	return "[hint=\"%s\"][u]%s[/u][/hint]" % [t, text]


## Clic sur un terme souligné d'un texte riche (_bbh) : la section de la règle.
func _on_rule_meta(meta) -> void:
	var m := str(meta)
	if m.begins_with("regle:"):
		var sec := _tip_sec(m.substr(6))
		if sec != "":
			_open_rules(sec, _tip_name(m.substr(6)))


# --- Règles -------------------------------------------------------------------

## Fenêtre des règles (aide de jeu) : sections à gauche avec recherche, texte à
## droite ; une section ou toutes. Ouverte depuis la mise en place et en jeu.
func _build_rules(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("rules", "Règles", Vector2i(0, 0), Vector2(0, y), Vector2(940, 660), Vector2(560, 300), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_4)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(230, 0)
	h.add_child(left)
	rules_search = LineEdit.new()
	rules_search.placeholder_text = "Chercher : ravitailler, palier…"
	rules_search.clear_button_enabled = true
	rules_search.text_changed.connect(func(_t): rules_sel = -1; rules_focus = ""; _fill_rules())   # nouvelle recherche : toutes les sections trouvées
	left.add_child(rules_search)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	sc.add_child(list)
	rules_btns = []
	var secs := _rule_sections()
	for i in range(-1, secs.size()):
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true   # la section affichée garde le fond « enfoncé »
		b.add_theme_constant_override("h_separation", UITheme.SP_2)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.text = "Toutes les règles" if i < 0 else secs[i].t
		b.tooltip_text = "Toutes les sections à la suite" if i < 0 else secs[i].t + " — " + secs[i].sub
		b.pressed.connect(func(): rules_sel = i; rules_focus = ""; _fill_rules())   # la recherche reste, surlignée dans la section
		list.add_child(b)
		rules_btns.append(b)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", UITheme.SP_2)
	h.add_child(right)
	rules_view = RichTextLabel.new()
	rules_view.bbcode_enabled = true
	rules_view.selection_enabled = true
	rules_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_view.add_theme_font_size_override("normal_font_size", UITheme.FS_BODY)
	rules_view.add_theme_color_override("default_color", UITheme.TEXT)
	rules_view.add_theme_constant_override("line_separation", 5)
	rules_view.meta_clicked.connect(func(m):   # « sec:N » : liens de la vue d'ensemble
		var s := str(m)
		if s.begins_with("sec:"):
			rules_sel = int(s.substr(4)); rules_focus = ""; _fill_rules())
	right.add_child(rules_view)
	# section précédente / suivante, quand une seule section est affichée
	rules_nav = HBoxContainer.new()
	rules_nav.add_theme_constant_override("separation", UITheme.SP_2)
	right.add_child(rules_nav)
	for d in [-1, 1]:
		var nb := Button.new()
		nb.theme_type_variation = "FlatButton"
		nb.focus_mode = Control.FOCUS_NONE
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT if d < 0 else HORIZONTAL_ALIGNMENT_RIGHT
		nb.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if d < 0 else HORIZONTAL_ALIGNMENT_RIGHT
		nb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nb.pressed.connect(func():
			var n := _rule_sections().size()
			rules_sel = clampi(rules_sel + d, 0, n - 1); rules_focus = ""; _fill_rules())
		rules_nav.add_child(nb)
	rules_panel = p
	_fill_rules()
	return p


## Surligne q dans le texte d'une règle, hors des balises BBCode.
func _mark(body: String, q: String) -> String:
	if q.length() < 2:
		return body
	var out := ""
	var tag := RegEx.create_from_string("(\\[[^\\]]*\\])")
	var last := 0
	for m in tag.search_all(body):
		out += _mark_text(body.substr(last, m.get_start() - last), q) + m.get_string()
		last = m.get_end()
	return out + _mark_text(body.substr(last), q)


func _mark_text(t: String, q: String) -> String:
	var low := t.to_lower()
	var out := ""
	var i := 0
	while true:
		var j := low.find(q, i)
		if j < 0:
			break
		out += t.substr(i, j - i) + "[bgcolor=%s][color=%s]%s[/color][/bgcolor]" % [_hex(UITheme.GOLD), _hex(UITheme.GOLD_INK), t.substr(j, q.length())]
		i = j + q.length()
	return out + t.substr(i)


## Icône de chaque section des règles (titre exact), et des sous-titres qui nomment une action.
const RULE_ICONS := {
	"Déroulé du tour": "hourglass", "Actions d'Autorité": "orders", "Bataille": "attack",
	"Provinces et conquête": "map", "Troupes": "recruit", "Héros": "heroes", "Quêtes": "quest",
	"Influence": "influence", "Maisons neutres": "crown", "Prestige": "prestige",
	"Événements": "ether", "Diplomatie": "chat", "Mise en place": "play", "Lexique": "journal",
	"Choix de cette version": "info", "Dans ce prototype": "game",
	"Début de tour": "hourglass", "Revenus": "coin", "Fin de tour": "end_turn",
	"Recruter": "recruit", "Déplacer": "move", "Ravitailler": "supply", "Duel": "duel",
}


## Nombre de fois où q paraît dans le texte d'une section (balises BBCode ôtées).
func _rule_hits(s: Dictionary, q: String) -> int:
	if q == "":
		return 0
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	return tag.sub(s.t + " " + s.sub + " " + s.body, "", true).to_lower().count(q)


## Met en forme une ligne du texte d'une règle (déjà passée par _mark) : sous-titres
## « [b]Nom[/b] · détail », puces « • », sous-puces « – », lignes « [b]terme[/b] : … ».
## Le « [b]terme » reste collé, _focus_rule le cherche ensuite.
func _rule_line(line: String) -> String:
	var gold := _hex(UITheme.GOLD)
	var head := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\](?: · (.*))?$")
	var m := head.search(line)
	if m:   # sous-titre : icône, nom en serif doré, détail estompé
		var nm := m.get_string(1)
		var ic: String = Icons.img(RULE_ICONS[nm], 20, UITheme.GOLD) + " " if RULE_ICONS.has(nm) else ""
		var det := "   [color=%s]%s[/color]" % [_hex(UITheme.MUTED), m.get_string(2)] if m.get_string(2) != "" else ""
		return "%s[font_size=%d][color=%s][b]%s[/b][/color][/font_size]%s" % [ic, UITheme.FS_H3 + 1, _hex(UITheme.GOLD_HI), nm, det]
	if line.begins_with("• "):
		return "[color=%s]•[/color]  %s" % [gold, line.substr(2)]
	if line.begins_with("    – "):
		return "        [color=%s]–[/color]  %s" % [gold, line.substr(6)]
	var term := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\] : ")
	m = term.search(line)
	if m:   # ligne de tableau : le terme en doré
		return "[color=%s]▸[/color] [color=%s][b]%s[/b][/color] : %s" % [gold, _hex(UITheme.GOLD_HI), m.get_string(1), line.substr(m.get_end())]
	return line


func _fill_rules() -> void:
	if rules_view == null:
		return
	var q := rules_search.text.strip_edges().to_lower()
	var secs := _rule_sections()
	var parts := []
	var focus_par := -1
	rules_search.right_icon = Icons.tex("search", 18, UITheme.MUTED)
	for i in secs.size():
		var s: Dictionary = secs[i]
		var n := _rule_hits(s, q)
		var hit: bool = n > 0
		var col := UITheme.MUTED
		if i == rules_sel:
			col = UITheme.GOLD_HI
		elif q != "":
			col = UITheme.GOLD if hit else UITheme.FAINT
		var b: Button = rules_btns[i + 1]
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", UITheme.GOLD_HI if hit or q == "" else UITheme.MUTED)
		for st in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, UITheme.GOLD_HI)
		b.icon = Icons.tex(RULE_ICONS.get(s.t, "rules"), 18, col)
		b.text = s.t + ("  (%d)" % n if hit else "")
		b.set_pressed_no_signal(i == rules_sel)
		# une section choisie : elle seule (recherche surlignée) ; sinon toutes, ou celles trouvées
		if rules_sel >= 0 and i != rules_sel:
			continue
		if rules_sel < 0 and q != "" and not hit:
			continue
		var lines := Array(_mark(Icons.rich(s.body), q).split("\n")).map(_rule_line)
		var body := "\n".join(lines)
		if i == rules_sel and rules_focus != "":
			var fl := _focus_rule(body)
			body = fl[0]
			focus_par = fl[1] + 2 if fl[1] >= 0 else -1   # + la ligne du titre et le filet
		var title: String = s.t
		if rules_sel < 0:   # vue d'ensemble : le titre mène à sa section
			title = "[url=sec:%d]%s[/url]" % [i, s.t]
		parts.append("%s [font_size=%d][color=%s][b]%s[/b][/color][/font_size]   [color=%s]%s[/color]\n[hr color=#%s height=1 width=100%%]\n%s" % [
			Icons.img(RULE_ICONS.get(s.t, "rules"), 26, UITheme.GOLD_HI), UITheme.FS_H1 - 2, _hex(UITheme.GOLD_HI), title,
			_hex(UITheme.MUTED), s.sub, Color(UITheme.GOLD, 0.45).to_html(true), body])
	rules_btns[0].add_theme_color_override("font_color", UITheme.GOLD_HI if rules_sel < 0 else UITheme.MUTED)
	rules_btns[0].icon = Icons.tex("rules", 18, UITheme.GOLD_HI if rules_sel < 0 else UITheme.MUTED)
	rules_btns[0].set_pressed_no_signal(rules_sel < 0)
	rules_view.text = "\n\n\n".join(parts) if not parts.is_empty() else "%s  [color=%s]Aucune règle ne contient « %s ».[/color]" % [Icons.img("search", 18, UITheme.MUTED), _hex(UITheme.MUTED), q]
	# section précédente / suivante
	rules_nav.visible = rules_sel >= 0
	if rules_sel >= 0:
		for k in 2:
			var nb: Button = rules_nav.get_child(k)
			var j: int = rules_sel + (-1 if k == 0 else 1)
			nb.disabled = j < 0 or j >= secs.size()
			nb.text = "" if nb.disabled else secs[j].t
			nb.icon = Icons.tex("prev" if k == 0 else "next", 18, UITheme.MUTED)
			nb.modulate.a = 0.0 if nb.disabled else 1.0
			nb.tooltip_text = "" if nb.disabled else ("Section précédente" if k == 0 else "Section suivante")
	rules_view.scroll_to_line(0)
	if focus_par > 0:   # le passage visé, un peu sous le haut de la vue
		(func(): if is_instance_valid(rules_view): rules_view.scroll_to_paragraph(maxi(0, focus_par - 1))).call_deferred()


## Règles ouvertes depuis un terme : sa ligne (« • [b]terme[/b] : … », sinon la première
## qui le cite) sur fond doré, marquée ▶ ; elle pulse d'abord (rules_focus_hot), puis reste
## teintée. Rend [texte, indice de la ligne dans la section (-1 : pas trouvée)].
func _focus_rule(body: String) -> Array:
	var lines := body.split("\n")
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	var want := rules_focus.to_lower()
	var at := -1
	for i in lines.size():
		if lines[i].to_lower().contains("[b]" + want):
			at = i
			break
	# sinon : la première ligne qui cite le terme, puis son mot le plus long (« palier »)
	var tries := [want]
	var desc: String = _term_index().get(rules_focus, [""])[0]   # sa définition (infobulle), si la section la reprend
	if desc.length() >= 12:
		tries.append(desc.left(28).to_lower())
	var words: Array = Array(want.replace("'", " ").replace("(", " ").replace(")", " ").split(" ", false)).filter(func(w): return w.length() >= 5)
	tries.append_array(words)   # dans l'ordre du terme : « palier » avant « influence »
	for w in tries:
		if at >= 0:
			break
		for i in lines.size():
			if tag.sub(lines[i], "", true).to_lower().contains(w):
				at = i
				break
	if at < 0:
		return [body, -1]
	var bg := Color(UITheme.GOLD, 0.28 if rules_focus_hot else 0.14)
	var line: String = lines[at]
	if rules_focus_hot:
		line = "[pulse freq=1.4 color=#%s ease=-2.0]%s[/pulse]" % [UITheme.GOLD_HI.to_html(true).left(6) + "66", line]
	lines[at] = "[bgcolor=#%s][color=%s]▶[/color] %s[/bgcolor]" % [bg.to_html(true), _hex(UITheme.GOLD_HI), line]
	return ["\n".join(lines), at]


## Ouvre les règles, sur une section (son titre) ou sur toutes.
func _open_rules(title := "", focus := "") -> void:
	if rules_panel == null:
		return
	rules_focus = focus
	rules_focus_hot = focus != ""
	_focus_gen += 1
	if focus != "":   # l'éclat du passage visé s'apaise, le repère reste
		var gen := _focus_gen
		get_tree().create_timer(3.0).timeout.connect(func():
			if gen == _focus_gen and rules_focus != "":
				rules_focus_hot = false
				_fill_rules())
	rules_sel = -1
	var secs := _rule_sections()
	if focus != "":   # le terme a sa ligne « [b]terme[/b] : … » : aller à cette section-là
		var where: String = _term_index().get(focus, ["", ""])[1]
		if where != "":
			title = where
	for i in secs.size():
		if secs[i].t == title:
			rules_sel = i
	rules_search.text = ""
	if g != null and pops.has("rules"):
		_open_pop("rules")
	else:
		rules_panel.visible = true
	_fill_rules()


# --- Paramètres ---------------------------------------------------------------

## Palette à poser avant de construire le thème : celle des réglages, ou --palette=nom
## (captures), sinon le parchemin.
func _peek_palette(targs: PackedStringArray) -> String:
	for a in targs:
		if a.begins_with("--palette="):
			return a.get_slice("=", 1)
	var cf := ConfigFile.new()
	if not ("--shot" in targs or "--shot-sizes" in targs or "--shot-panels" in targs) and cf.load(SETTINGS_FILE) == OK:
		cfg.palette = str(cf.get_value("ui", "palette", "parchemin"))
	return cfg.palette


## Change de thème en jeu : nouveau thème, puis l'écran en cours reconstruit
## (Paramètres rouverts) pour que chaque contrôle reprenne les couleurs.
func _apply_palette() -> void:
	UITheme.use_palette(cfg.palette)
	var th := UITheme.build()
	get_window().theme = th
	if ov_root:
		ov_root.theme = th
	menu.restyle()   # menu Échap et bulle du tutoriel : fonds posés à leur création
	tuto.restyle()
	var tuto_at: int = tuto.idx if tuto.running() else -1
	tuto.stop(false, true)   # l'interface est reconstruite : le tutoriel reprend à la même étape
	if g == null:
		_build_setup()
		if settings_panel:
			settings_panel.set_open(true)
	else:
		_build_game_ui()
		_set_panel("settings", true)
		if tuto_at >= 0:
			tuto.set_steps(_tutorial_steps())
			tuto.start(tuto_at)
	sfx.play("confirm")


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if settings_io and cf.load(SETTINGS_FILE) == OK:
		for k in cfg:
			var v = cf.get_value("ui", k, cfg[k])
			if typeof(v) == typeof(cfg[k]) or (v is float and cfg[k] is int) or (v is int and cfg[k] is float):
				cfg[k] = type_convert(v, typeof(cfg[k]))
		if not cf.has_section_key("ui", "sound_volume") and cf.has_section_key("ui", "volume"):
			cfg.sound_volume = float(cf.get_value("ui", "volume", cfg.sound_volume))   # réglage d'avant la musique
	var keys := {}   # raccourcis changés par le joueur : action -> [liaisons]
	if settings_io and cf.has_section("keys"):
		for id in cf.get_section_keys("keys"):
			keys[id] = cf.get_value("keys", id, [])
	Keybinds.install(keys)
	_apply_settings()


func _save_settings() -> void:
	if not settings_io:
		return
	var cf := ConfigFile.new()
	for k in cfg:
		cf.set_value("ui", k, cfg[k])
	var keys := Keybinds.changed()
	for id in keys:
		cf.set_value("keys", id, keys[id])
	cf.save(SETTINGS_FILE)


## Applique les réglages d'affichage (fenêtre, panneaux, portraits).
func _apply_settings() -> void:
	var w := get_window()
	_fit_scale()
	if DisplayServer.get_name() != "headless":
		var fs: bool = w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		if cfg.fullscreen != fs:
			w.mode = Window.MODE_FULLSCREEN if cfg.fullscreen else Window.MODE_WINDOWED
	HudPanel.opacity = cfg.opacity
	HudPanel.animate = cfg.anim and settings_io   # essais (--shot…) : tailles posées d'un coup
	if UITheme.text_mode != cfg.text:
		UITheme.apply_text(cfg.text)
		var th := w.theme
		w.theme = null   # les contrôles reprennent leurs polices (re-mise en forme du texte)
		w.theme = th
		if ov_root:
			ov_root.theme = null
			ov_root.theme = th
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", cfg.tip_delay)   # fenêtres créées ensuite
	if sfx:
		sfx.sound_volume = 0.0 if cfg.mute else cfg.sound_volume
		sfx.music_volume = 0.0 if cfg.mute_music else cfg.music_volume
	_sync_mute_btns()
	if fx:
		fx.anim = cfg.anim
		snack.anim = cfg.anim
	if map:
		map.anim = cfg.anim
	if g != null and ctx != null:
		for p in _panels():
			p.restyle()
		_hero_n = -1   # la taille des portraits a pu changer
		_fill_hero_bar()
	elif settings_panel:
		settings_panel.restyle()
		if keys_panel:
			keys_panel.restyle()
		if lic_panel:
			lic_panel.restyle()
		if rules_panel:
			rules_panel.restyle()


## Applique « Taille de l'interface », réduite s'il le faut pour que le canevas reste
## au moins MIN_CANVAS dans cette fenêtre. Rappelé à chaque changement de taille.
## « Mise à l'échelle » : fit, le canevas de base 1600×900 suit la taille de la fenêtre ;
## native, un pixel du canevas est un pixel de l'écran (× DPI de l'écran / 96), le
## plus net, et la taille de l'interface peut monter jusqu'à 300 % sur un grand écran.
func _fit_scale() -> void:
	var w := get_window()
	var base := Vector2i(1600, 900)
	var k := 1.0
	if cfg.scale_mode == "native" and DisplayServer.get_name() != "headless" and w.size.x > 0 and w.size.y > 0:
		base = w.size
		k = maxf(1.0, DisplayServer.screen_get_dpi(w.current_screen) / 96.0)
	if w.content_scale_size != base:
		w.content_scale_size = base
	var c1 := get_viewport_rect().size * w.content_scale_factor   # canevas à 100 %
	var cap := minf(c1.x / MIN_CANVAS.x, c1.y / MIN_CANVAS.y)
	var f := minf(cfg.scale * k, maxf(cap, 0.5))
	if absf(w.content_scale_factor - f) > 0.005:
		w.content_scale_factor = f
	if scale_note and is_instance_valid(scale_note):
		scale_note.visible = f < cfg.scale * k - 0.005
		scale_note.text = "Fenêtre trop petite pour %d %% : %d %% appliqués. Agrandissez-la (ou choisissez « Pixels de l'écran ») pour aller plus loin." % [roundi(cfg.scale * k * 100), roundi(f * 100)]


## Mise en place : cadres côte à côte, ou l'un sous l'autre si le canevas est trop étroit.
func _stack_setup() -> void:
	if setup_cols != null and is_instance_valid(setup_cols):
		setup_cols.vertical = get_viewport_rect().size.x < SETUP_W


func _set_cfg(k: String, v) -> void:
	cfg[k] = v
	if k == "palette":
		_save_settings()
		_apply_palette.call_deferred()
		return
	if k == "sound_volume":
		cfg.mute = false   # choisir un volume rétablit les sons
	if k == "music_volume":
		cfg.mute_music = false   # de même pour la musique
	if k == "confirm_end":
		end_ask = v
	if k == "tip_delay":
		_write_engine_cfg()
	_apply_settings()
	_save_settings()
	if k == "sound_volume" and sfx:
		sfx.play("confirm")


## Sons et musique coupés chacun à part : boutons de la barre du bas (et de la mise
## en place), touches M et Maj+M. Rétablir rend le volume choisi (70 % s'il était à 0).
var mute_btns: Array = []   # [bouton, "sound" | "music"]
func _silent() -> bool:
	return cfg.mute or cfg.sound_volume <= 0.001


## Musique de fond d'une partie (neuve, reprise ou en ligne) ; continue si elle joue
## déjà. Pas dans les vidéos (--trailer) : leur musique est ajoutée au montage.
func _play_music() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--trailer")):
		sfx.play_music(MUSIC)


func _music_silent() -> bool:
	return cfg.mute_music or cfg.music_volume <= 0.001


func _toggle_mute() -> void:
	if _silent():
		cfg.mute = false
		if cfg.sound_volume <= 0.001:
			cfg.sound_volume = 0.7
	else:
		cfg.mute = true
	_apply_settings()
	_save_settings()
	sfx.play("confirm")
	if is_instance_valid(snack):
		snack.show_msg("Sons coupés (%s pour les rétablir)" % _kb_any("mute") if _silent() else "Sons rétablis")


func _toggle_music() -> void:
	if _music_silent():
		cfg.mute_music = false
		if cfg.music_volume <= 0.001:
			cfg.music_volume = 0.7
	else:
		cfg.mute_music = true
	_apply_settings()
	_save_settings()
	sfx.play("confirm")
	if is_instance_valid(snack):
		snack.show_msg("Musique coupée (%s pour la rétablir)" % _kb_any("mute_music") if _music_silent() else "Musique rétablie")


func _mute_icon(kind: String) -> String:
	if kind == "music":
		return "music_off" if _music_silent() else "music"
	return "mute" if _silent() else "sound"


func _sync_mute_btns() -> void:
	mute_btns = mute_btns.filter(func(e): return is_instance_valid(e[0]))   # écrans reconstruits
	for e in mute_btns:
		e[0].icon = Icons.tex(_mute_icon(e[1]), 22, Color.WHITE)
		e[0].set_pressed_no_signal(_music_silent() if e[1] == "music" else _silent())


func _mute_btn() -> Button:
	var b := _icon_btn(_mute_icon("sound"), "Couper ou rétablir les sons", "Coupe les bruitages et les voix, pas la musique ; le volume choisi dans les Paramètres revient au rétablissement.", "@mute")
	b.toggle_mode = true
	b.set_pressed_no_signal(_silent())
	b.toggled.connect(func(_on): _toggle_mute())
	mute_btns.append([b, "sound"])
	return b


func _music_btn() -> Button:
	var b := _icon_btn(_mute_icon("music"), "Couper ou rétablir la musique", "Coupe la musique de fond, pas les bruitages ; le volume choisi dans les Paramètres revient au rétablissement.", "@mute_music")
	b.toggle_mode = true
	b.set_pressed_no_signal(_music_silent())
	b.toggled.connect(func(_on): _toggle_music())
	mute_btns.append([b, "music"])
	return b


## Réglages que Godot ne lit qu'au lancement (délai des infobulles) : fichier lu par
## project.godot (application/config/project_settings_override).
const ENGINE_FILE := "user://engine.cfg"
func _write_engine_cfg() -> void:
	if not settings_io:
		return
	var cf := ConfigFile.new()
	cf.set_value("gui", "timers/tooltip_delay_sec", cfg.tip_delay)
	cf.save(ENGINE_FILE)


## Liste de choix d'un réglage (OPT[k]) ; la valeur la plus proche est cochée.
func _cfg_option(parent: Node, k: String, title: String, tip: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_3)
	parent.add_child(row)
	var l := _label(title)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(150, 0)
	ob.tooltip_text = tip
	var best := 0
	for i in OPT[k].size():
		ob.add_item(OPT[k][i][1], i)
		if cfg[k] is String:
			if OPT[k][i][0] == cfg[k]:
				best = i
		elif absf(float(OPT[k][i][0]) - float(cfg[k])) < absf(float(OPT[k][best][0]) - float(cfg[k])):
			best = i
	ob.select(best)
	ob.item_selected.connect(func(i): _set_cfg(k, type_convert(OPT[k][i][0], typeof(cfg[k]))))
	row.add_child(ob)


func _cfg_check(parent: Node, k: String, title: String, tip: String) -> void:
	var c := CheckBox.new()
	c.text = title
	c.tooltip_text = tip
	c.button_pressed = cfg[k]
	c.toggled.connect(func(on): _set_cfg(k, on))
	parent.add_child(c)


## Fenêtre « Paramètres » : affichage, rythme de la partie, disposition des panneaux.
## Les réglages s'appliquent tout de suite et sont gardés dans SETTINGS_FILE.
func _build_settings(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("settings", "Paramètres", Vector2i(0, 0), Vector2(0, y), Vector2(540, 620), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var root := _fit_scroll(p)
	root.add_theme_constant_override("separation", UITheme.SP_4)
	var v := _settings_card(root, "Affichage", "eye")
	_cfg_option(v, "palette", "Thème", "Parchemin : panneaux chauds, cadre de bronze autour de la carte.
Sombre neutre : l'ancien thème, gris-bleu.")
	_cfg_check(v, "fullscreen", "Plein écran", "Basculer entre fenêtre et plein écran")
	_cfg_option(v, "scale_mode", "Mise à l'échelle", "Suit la fenêtre : l'interface grandit avec la fenêtre.\nPixels de l'écran : un pixel de l'interface est un pixel de l'écran (selon sa mise à l'échelle) ; le texte est le plus net, la taille se règle ci-dessous jusqu'à 300 %.")
	_cfg_option(v, "scale", "Taille de l'interface", "Agrandit ou réduit tout l'affichage (texte, panneaux, carte)")
	scale_note = _label("", "MutedLabel", UITheme.GOLD_HI)
	v.add_child(scale_note)
	_fit_scale.call_deferred()
	_cfg_option(v, "text", "Rendu du texte", "Net : lettres calées sur les pixels (le plus lisible).\nLisse : rendu d'origine, plus doux.\nÉcran LCD : lissage sous-pixel (écrans classiques).\nVectoriel : net à toutes les tailles, un peu plus doux en petit.\nLes noms de la carte sont toujours vectoriels (nets au zoom).")
	_cfg_option(v, "opacity", "Opacité des panneaux", "Plus bas, la carte se devine sous les panneaux")
	_cfg_check(v, "emblems", "Repères de forme des maisons sur la carte", "Une forme par maison (rond, carré, triangle…) près de ses pions : les maisons se distinguent sans la couleur")
	_cfg_option(v, "portrait", "Portraits des héros", "Petits portraits : plus de héros tiennent dans le panneau Héros")
	v = _settings_card(root, "Sons et animations", "sound")
	_cfg_option(v, "sound_volume", "Volume des sons", "Bruitages de l'interface et de la carte, et voix entre les tours. %s ou le haut-parleur de la barre du bas les coupe d'un coup." % _kb_any("mute"))
	_cfg_option(v, "music_volume", "Volume de la musique", "Musique de fond, réglée à part des bruitages. %s ou la note de la barre du bas la coupe d'un coup." % _kb_any("mute_music"))
	_cfg_check(v, "voices", "Voix entre les tours", "Au début du tour d'une maison, parfois une courte voix : au hasard, jamais deux fois la même de suite, au plus un tour de maison sur deux. En ligne, tout le monde entend la même.")
	_cfg_check(v, "anim", "Animations", "Apparitions des panneaux, figurines qui marchent, éclats des batailles, chiffres flottants, glissement de la carte. Décoché : tout est instantané.")
	_cfg_check(v, "follow_sel", "Recentrer la carte sur la sélection", "Choisir une province ou un héros rapproche la carte et la centre dessus (si elle est trop loin ou sous un panneau)")
	v = _settings_card(root, "Aide", "help")
	_cfg_option(v, "tip_delay", "Délai des infobulles", "Temps de survol avant qu'une infobulle s'ouvre")
	v.add_child(_label("Godot ne lit ce délai qu'au lancement : il s'applique au prochain démarrage du jeu.", "MutedLabel"))
	if g == null and DisplayServer.get_name() != "headless":
		v.add_child(_btn("Redémarrer le jeu maintenant", _restart, "", "Relance Caringie pour appliquer le délai des infobulles", "FlatButton"))
	_cfg_check(v, "first_steps", "Montrer « Premiers pas » en début de partie", "Un rappel des gestes de base sur la carte de la province, pendant les 3 premiers tours")
	_cfg_check(v, "tutorial_ask", "Proposer le tutoriel au début d'une partie", "Une fenêtre propose la visite guidée ; « Ne plus demander » la décoche")
	var tb := _btn("Lancer le tutoriel" if g != null else "Partie d'apprentissage (tutoriel)", _tutorial_from_settings, "", "Visite guidée pas à pas de l'interface et des gestes du jeu")
	tb.icon = Icons.tex("tutorial", 18)
	v.add_child(tb)
	v = _settings_card(root, "Partie", "game")
	_cfg_option(v, "ai_pause", "Vitesse de l'ordinateur", "Pause après chaque maison jouée par l'ordinateur (Échap pendant son tour : accélère)")
	_cfg_option(v, "dice", "Dés de l'ordre du tour", "En début de partie, chaque maison lance un dé autour de la table pour savoir qui commence.\nJe lance mon dé : vous cliquez sur votre dé (ou Entrée) ; les autres maisons lancent le leur d'elles-mêmes.\nAutomatique : tous les dés roulent seuls.\nÉchap passe l'animation.")
	_cfg_option(v, "toast", "Durée des notifications", "Temps avant qu'une notification se ferme seule (clic droit : la fermer)")
	_cfg_check(v, "confirm_end", "Confirmer la fin du tour s'il reste des actions", "Demande avant de finir le tour quand il reste des Actions ou une activation")
	v = _settings_card(root, "Disposition", "map")
	v.add_child(_label("Glisser la barre de titre d'un panneau le déplace ; son coin le redimensionne ; double clic sur le titre : replier. H masque tous les panneaux ; Tab passe d'un bouton à l'autre (Entrée ou Espace l'active).", "MutedLabel"))
	v.add_child(_btn("Réinitialiser la disposition des panneaux", _reset_layout, "", "Remet chaque panneau à sa place et à sa taille d'origine"))
	v = _settings_card(root, "Raccourcis", "keys")
	var kb := _btn("Changer les raccourcis…", _open_keys, "", "Ouvre la fenêtre Raccourcis" + _kb_paren("p_keys"))
	kb.icon = Icons.tex("keys", 18)
	v.add_child(kb)
	settings_panel = p
	return p


## Une section des Paramètres : carte à liseré doré, titre à icône plus grand, réglages dedans.
func _settings_card(parent: Node, title: String, icon: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(16, 12, 16, 14), UITheme.BORDER, 1)
	sb.border_width_top = 3
	sb.border_color = UITheme.GOLD.darkened(0.15)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	pc.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(head)
	var ic := TextureRect.new()
	ic.texture = Icons.tex(icon, 22, UITheme.GOLD_HI)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(ic)
	var l := _label(title, "HeadingLabel", UITheme.GOLD_HI)
	l.add_theme_font_size_override("font_size", UITheme.FS_H2)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var line := ColorRect.new()
	line.color = Color(UITheme.BORDER, 0.8)
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	return v


## Fenêtre « Raccourcis » : chaque commande, ses touches et boutons de souris (même niveau que Paramètres).
func _build_keys(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("keys", "Raccourcis", Vector2i(0, 0), Vector2(0, y), Vector2(620, 640), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var root := _fit_scroll(p)
	root.add_theme_constant_override("separation", UITheme.SP_4)
	var v := _settings_card(root, "Touches et souris", "keys")
	v.add_child(_label("Cliquez sur une touche, puis appuyez sur la nouvelle touche ou sur un bouton de la souris (Échap : annuler). Clic droit : la retirer ; ↺ : rétablir celle d'origine. Échap ouvre toujours le menu.", "MutedLabel"))
	kb_box = VBoxContainer.new()
	kb_box.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(kb_box)
	_fill_keybinds()
	keys_panel = p
	return p


## Fenêtre « Licences » (menu Échap) : police Alegreya et moteur Godot (scripts/app/licenses.gd).
func _build_licences(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("licences", "Licences", Vector2i(0, 0), Vector2(0, y), Vector2(760, 640), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var t := TextEdit.new()   # lecture seule : sélection, copie, défilement d'un long texte
	t.editable = false
	t.add_theme_color_override("font_readonly_color", UITheme.TEXT)   # lisible : pas grisé comme un champ inactif
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.text = Licenses.text()
	p.body.add_child(t)
	lic_panel = p
	return p


func _open_keys() -> void:
	if g == null:
		if settings_panel:
			settings_panel.set_open(false)
		keys_panel.set_open(true)
	else:
		_set_panel("keys", true)


# --- Raccourcis réassignables (scripts/app/keybinds.gd) ---------------------------

var kb_box: VBoxContainer        # liste des raccourcis dans les Paramètres
var _kb_btns: Array = []         # boutons à icône dont l'infobulle cite un raccourci
var _kb_capture := ""            # action qui attend sa touche ("" : aucune)
var _kb_slot := -1               # liaison remplacée (-1 : ajoutée)
var _kb_mod := 0                 # modificateur tenu seul pendant la capture
var _kb_card: Control            # bulle « appuie sur une touche »


## Première liaison de l'action (« — » si aucune), pour les textes d'aide.
func _kb_any(id: String) -> String:
	var sp := Keybinds.specs(id)
	return Keybinds.label(sp[0]) if not sp.is_empty() else "—"


## « (G) » : rappel du raccourci dans un texte, "" s'il n'y en a pas.
func _kb_paren(id: String) -> String:
	var t := Keybinds.text(id, " ou ")
	return " (%s)" % t if t != "" else ""


func _fill_keybinds() -> void:
	if kb_box == null or not is_instance_valid(kb_box):
		return
	_clear(kb_box)
	# une seule grille : nom · touche principale · touche secondaire · rétablir, colonnes
	# alignées d'un groupe à l'autre
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", UITheme.SP_2)
	grid.add_theme_constant_override("v_separation", UITheme.SP_1)
	kb_box.add_child(grid)
	for grp in Keybinds.GROUPS:
		var gl := _nowrap(_label(grp.to_upper(), "SectionLabel"))
		gl.custom_minimum_size.y = 32
		gl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		grid.add_child(gl)
		for t in (["Principale", "Secondaire"] if grp == Keybinds.GROUPS[0] else ["", ""]):
			var hl := _nowrap(_label(t.to_upper(), "SectionLabel"))
			hl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			hl.custom_minimum_size.y = 32
			grid.add_child(hl)
		grid.add_child(Control.new())
		for a in Keybinds.ACTIONS:
			if a[2] != grp:
				continue
			var id: String = a[0]
			var l := _nowrap(_label(a[1], "BodyLabel", UITheme.GOLD_HI if _kb_capture == id else null))
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.tooltip_text = Keybinds.HINTS.get(id, a[1])
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(l)
			var sp := Keybinds.specs(id)
			for slot in Keybinds.MAX_BINDS:
				var busy := _kb_capture == id and (_kb_slot == slot or (slot >= sp.size() and _kb_slot >= sp.size()))
				var txt := "…" if busy else (Keybinds.label(sp[slot]) if slot < sp.size() else ("—" if slot == 0 else "+"))
				var tip := "Clic : changer · clic droit : retirer" if slot < sp.size() else "Libre · clic : ajouter une touche"
				var b := _btn(txt, _kb_start.bind(id, slot), "", tip, "ChipButton" if slot < sp.size() or slot == 0 else "FlatButton")
				b.focus_mode = Control.FOCUS_NONE
				b.custom_minimum_size = Vector2(150, 0)
				b.clip_text = true
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				b.gui_input.connect(func(ev):
					if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
						_kb_remove(id, slot))
				grid.add_child(b)
			var dflt := ", ".join(Keybinds.defaults(id).map(func(s): return Keybinds.label(s)))
			var rs := _btn("↺", _kb_reset.bind(id), "Déjà la touche d'origine." if Keybinds.is_default(id) else "", "Rétablir : " + dflt, "FlatButton")
			rs.focus_mode = Control.FOCUS_NONE
			rs.custom_minimum_size = Vector2(36, 0)
			grid.add_child(rs)
	var all := _btn("Rétablir tous les raccourcis", _kb_reset_all, "Tous les raccourcis sont déjà ceux d'origine." if Keybinds.changed().is_empty() else "")
	all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	kb_box.add_child(all)


## Attend la prochaine touche ou le prochain bouton de souris pour l'action id.
func _kb_start(id: String, slot: int) -> void:
	_kb_end()
	_kb_capture = id
	_kb_slot = slot
	_kb_mod = 0
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_root.add_child(pc)
	var l := _label("« %s » : appuyez sur une touche ou sur un bouton de la souris.\nÉchap : annuler." % Keybinds.title(id), "BodyLabel")
	l.custom_minimum_size = Vector2(380, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.add_child(l)
	_kb_card = pc
	UITheme.keep_fitted(pc, func(): pc.position = (ov_root.size - pc.size) / 2.0)
	_fill_keybinds()


func _kb_end() -> void:
	_kb_capture = ""
	if _kb_card and is_instance_valid(_kb_card):
		_kb_card.queue_free()
	_kb_card = null


## Pendant la capture, tout appui est pour elle (rien d'autre ne le reçoit).
func _kb_capture_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if ev is InputEventKey:
		if ev.echo:
			return
		var code: Key = ev.keycode
		if ev.pressed:
			if code == KEY_ESCAPE:
				_kb_end()
				_fill_keybinds()
			elif code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
				_kb_mod = code   # combiné à la touche suivante, ou seul s'il est relâché
			else:
				_kb_mod = 0
				_kb_set(Keybinds.spec_of(ev))
		elif _kb_mod != 0 and code == _kb_mod:
			_kb_set({"k": int(code)})
	elif ev is InputEventMouseButton and ev.pressed:
		var s := Keybinds.spec_of(ev)
		if s.get("b", 0) == MOUSE_BUTTON_LEFT and s.size() == 1:
			# clic gauche seul : le geste de base (choisir, cliquer un bouton), jamais un raccourci
			_snack("Le clic gauche seul ne peut pas être un raccourci : appuyez sur une touche (Échap : annuler).", "warn")
			return
		_kb_set(s)


## Lie s à l'action en capture. Déjà prise par une autre action : on demande
## (Remplacer : elle la perd ; Annuler : rien ne change).
func _kb_set(s: Dictionary) -> void:
	if s.is_empty() or _kb_capture == "":
		return
	var id := _kb_capture
	if Keybinds.specs(id).has(s):
		_kb_end()
		_fill_keybinds()
		_snack("« %s » : %s y est déjà." % [Keybinds.title(id), Keybinds.label(s)], "info")
		return
	var other := Keybinds.owner_of(s, id)
	if other != "":
		_kb_ask(id, _kb_slot, s, other)
		return
	_kb_apply(id, _kb_slot, s)


## La touche est à une autre action : bulle Remplacer / Annuler (la capture est
## terminée, la souris va aux boutons).
func _kb_ask(id: String, slot: int, s: Dictionary, other: String) -> void:
	_kb_end()
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	ov_root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	pc.add_child(v)
	var l := _label("%s sert déjà à « %s ».
La donner à « %s » ? « %s » la perdra." % [Keybinds.label(s), Keybinds.title(other), Keybinds.title(id), Keybinds.title(other)], "BodyLabel")
	l.custom_minimum_size = Vector2(380, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(h)
	h.add_child(_btn("Remplacer", func(): _kb_end(); _kb_apply(id, slot, s, other), "", "", "PrimaryButton"))
	h.add_child(_btn("Annuler", func(): _kb_end(); _fill_keybinds(), "", "", "FlatButton"))
	_kb_card = pc
	UITheme.keep_fitted(pc, func(): pc.position = (ov_root.size - pc.size) / 2.0)
	_fill_keybinds()


func _kb_apply(id: String, slot: int, s: Dictionary, other := "") -> void:
	if other != "":
		var os := Keybinds.specs(other)
		os.erase(s)
		Keybinds.set_specs(other, os)
	var sp := Keybinds.specs(id)
	if not sp.has(s):
		if slot >= 0 and slot < sp.size():
			sp[slot] = s
		else:
			sp.append(s)
	Keybinds.set_specs(id, sp)
	_kb_end()
	_kb_changed()
	_snack("« %s » : %s%s" % [Keybinds.title(id), Keybinds.label(s), (" (retiré de « %s »)" % Keybinds.title(other)) if other != "" else ""], "ok")


func _kb_remove(id: String, i: int) -> void:
	var sp := Keybinds.specs(id)
	if i < sp.size():
		sp.remove_at(i)
		Keybinds.set_specs(id, sp)
		_kb_changed()


## Touches d'origine de l'action ; une autre action qui en avait une la perd.
func _kb_reset(id: String) -> void:
	for s in Keybinds.defaults(id):
		var other := Keybinds.owner_of(s, id)
		if other != "":
			var os := Keybinds.specs(other)
			os.erase(s)
			Keybinds.set_specs(other, os)
	Keybinds.set_specs(id, Keybinds.defaults(id))
	_kb_changed()


func _kb_reset_all() -> void:
	Keybinds.install({})
	_kb_changed()


## Après un changement : enregistré, liste et infobulles à jour.
func _kb_changed() -> void:
	_save_settings()
	_fill_keybinds()
	_kb_btns = _kb_btns.filter(func(b): return is_instance_valid(b))
	for b in _kb_btns:
		var m: Array = b.get_meta("kb")
		var key := Keybinds.text(m[2], " ou ")
		b.tooltip_text = _wrap("%s\n%s%s" % [m[0], m[1], ("\nRaccourci : " + key) if key != "" else ""], 52)


func _restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _tutorial_from_settings() -> void:
	if g != null:
		_start_tutorial()
	else:
		settings_panel.set_open(false)
		_learning_game()


func _reset_layout() -> void:
	if g == null or ctx == null:
		for p in [rules_panel, settings_panel, keys_panel, lic_panel]:
			if p:
				p.reset()
		return
	for p in _panels():
		p.reset()
	for p in [ctx, heroes_hud]:
		p.visible = true
	journal_hud.visible = false
	layer.visible = true
	_sync_dock()
	_save_layout()


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	return f


func _scroll(parent: Node) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


## Couleur d'une maison, lisible sur les panneaux.
func _fc(f: String) -> Color:
	return UITheme.fac_text(Look.col(f))


# --- Mise en place -----------------------------------------------------------

func _build_setup() -> void:
	_clear(self)
	g = null
	map = null
	pick_house = ""
	pick_heroes = {}
	pick_set = ""
	set_btns = {}
	gender_btns = {}
	house_btns = {}
	net_ui = {}
	_net_sent = {}
	net_wait = false
	resume_data = {}
	pick_mj = false
	pick_ready = false
	is_mj = false
	mj_box = null
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG, 0))
	add_child(panel)
	var sc := ScrollContainer.new()   # fenêtre basse ou interface agrandie : le contenu défile
	panel.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var cols := BoxContainer.new()   # côte à côte ; l'une sous l'autre si le canevas est étroit
	cols.add_theme_constant_override("separation", UITheme.SP_4)
	center.add_child(cols)
	setup_cols = cols
	_stack_setup()
	var v := _card(cols)
	v.custom_minimum_size = Vector2(820, 0)
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var eyebrow := HBoxContainer.new()
	v.add_child(eyebrow)
	var eb := _label("TIR-MIEDROLLION · ROYAUME DE CARINGIE", "SectionLabel")
	eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eyebrow.add_child(eb)
	var ver := _nowrap(_label("Version %s" % Version.current(), "MutedLabel"))
	ver.tooltip_text = "Version du jeu ; en ligne, tous les joueurs doivent avoir la même."
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eyebrow.add_child(ver)
	for spec in [["tutorial", "Partie d'apprentissage", "Une partie en solo, guidée pas à pas par le tutoriel.", "", _learning_game],
			["rules", "Règles du jeu", "Toutes les règles, par section, avec recherche.", "F1", func(): _open_rules()],
			["settings", "Paramètres", "Affichage, texte, sons, animations, vitesse de l'ordinateur, notifications.", "@p_settings", func(): settings_panel.set_open(not settings_panel.visible)],
			["keys", "Raccourcis", "Touches et boutons de la souris de chaque commande, à changer.", "@p_keys", func(): keys_panel.set_open(not keys_panel.visible)],
			["menu", "Menu", "Règles, paramètres, tutoriel, quitter le jeu.", "Échap", _open_menu]]:
		var ib := _icon_btn(spec[0], spec[1], spec[2], spec[3])
		ib.pressed.connect(spec[4])
		eyebrow.add_child(ib)
		if spec[0] == "settings":
			eyebrow.add_child(_mute_btn())
			eyebrow.add_child(_music_btn())
	var title := _label("Le trône vacant d'Almyr", "TitleLabel")
	title.add_theme_font_size_override("font_size", UITheme.FS_HERO)
	v.add_child(title)
	v.add_child(_label("Vous dirigez une maison noble. Vous avez 20 tours pour prouver qu'elle mérite le trône : le plus de Prestige au tour 20, ou la majorité des capitales (7 sur 12) pour une victoire immédiate. Les autres maisons sont jouées par l'ordinateur, ou par d'autres joueurs en ligne (à droite).", "MutedLabel"))
	v.add_child(HSeparator.new())

	v.add_child(_label("1 · Votre maison", "HeadingLabel"))
	var hb := HBoxContainer.new()
	var grp := ButtonGroup.new()
	grp.allow_unpress = true
	for pid in GameData.PLAYERS:
		var b := Button.new()
		b.text = GameData.FACTIONS[pid].n
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 46)
		b.toggled.connect(func(on):
			if on:
				pick_house = pid
				pick_set = ""
			elif pick_house == pid:
				pick_house = ""
			_setup_check())
		hb.add_child(b)
		house_btns[pid] = b
	v.add_child(hb)
	v.add_child(_label("Seule la couleur et la région changent : les maisons n'ont pas de bonus propre dans les règles.", "MutedLabel"))

	v.add_child(_label("2 · Vos couleurs", "HeadingLabel"))
	v.add_child(_label("La maison qui les portait prend les vôtres.", "MutedLabel"))
	var sets := HFlowContainer.new()
	sets.add_theme_constant_override("h_separation", 6)
	var sgrp := ButtonGroup.new()
	for s in Look.SETS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = sgrp
		b.theme_type_variation = "ChipButton"
		b.icon = Look.set_tex(s, "levee")
		b.expand_icon = true
		b.custom_minimum_size = Vector2(56, 56)
		b.tooltip_text = Look.SET_NAMES[s]
		b.toggled.connect(func(on): if on: pick_set = s; _setup_check())
		sets.add_child(b)
		set_btns[s] = b
	v.add_child(sets)

	v.add_child(_label("3 · Vos 2 héros (profils différents)", "HeadingLabel"))
	for k in ["dip", "str", "cha"]:
		var row := HBoxContainer.new()
		var cb := CheckBox.new()
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ht: Dictionary = GameData.HERO_TYPES[k]
		cb.text = "%s · Combativité %d · %s" % [ht.n, ht.c, ht.tal]
		cb.tooltip_text = _wrap("%s\nCombativité %d, 3 PV. %s.\n\n%s" % [ht.n, ht.c, ht.tal, _term_index().get("Combativité", [""])[0]])
		cb.toggled.connect(func(on):
			if on: pick_heroes[k] = true
			else: pick_heroes.erase(k)
			_setup_check())
		row.add_child(cb)
		hero_cbs[k] = cb
		var ggrp := ButtonGroup.new()
		for gd in ["m", "f"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = ggrp
			b.theme_type_variation = "ChipButton"
			b.button_pressed = pick_gender[k] == gd
			b.expand_icon = true
			b.custom_minimum_size = Vector2(48, 48)
			b.tooltip_text = "Homme" if gd == "m" else "Femme"
			b.toggled.connect(func(on):
				if not on:
					return
				pick_gender[k] = gd
				# choisir une allure choisit aussi le héros, s'il reste une place
				if not pick_heroes.has(k) and pick_heroes.size() < 2 and hero_cbs.has(k):
					hero_cbs[k].button_pressed = true)
			row.add_child(b)
			gender_btns[k + "_" + gd] = b
		v.add_child(row)
	v.add_child(HSeparator.new())
	setup_hint = _label("", "MutedLabel")
	setup_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(setup_hint)
	var start := _btn("Commencer la partie", _start_game, "", "", "PrimaryButton")
	start.custom_minimum_size = Vector2(0, 52)
	v.add_child(start)
	set_meta("start_btn", start)
	_build_net_card(cols)
	_build_rules(self)
	_build_settings(self)
	_build_keys(self)
	_build_licences(self)
	_pop_on_show(lic_panel)
	_pop_on_show(rules_panel)
	_pop_on_show(settings_panel)
	_pop_on_show(keys_panel)
	if tuto:
		tuto.stop(false)
	if dice_table:
		dice_table.close(false)
	_setup_check()
	fx.pop_in(v.get_parent(), 0.98, 0.3)


## Mon nom est-il déjà celui d'un joueur arrivé avant moi dans le salon ? (comparaison
## exacte, majuscules comprises ; le premier arrivé garde son nom, l'hôte refuse de
## lancer tant que deux noms sont identiques : net.problems)
func _name_clash() -> bool:
	for id in net.lobby:
		if id == net.my_id():
			return false
		if str(net.lobby[id].get("name", "")) == player_name:
			return true
	return player_name in net.taken("name")   # pas encore dans le salon : tous comptent


func _setup_check() -> void:
	var b: Button = get_meta("start_btn")
	var online: bool = net.is_online()
	var rh := _resume_houses()
	var resuming := not rh.is_empty()
	var missing := []
	if not (online and pick_mj and pick_house == ""):
		if pick_house == "":
			missing.append("une maison" if not resuming else "votre maison parmi celles de la partie sauvegardée")
		elif resuming and not pick_house in rh:
			missing.append("une maison jouée dans la partie sauvegardée")
		if not resuming and pick_heroes.size() != 2:
			missing.append("2 héros (%d choisi%s)" % [pick_heroes.size(), "s" if pick_heroes.size() > 1 else ""])
	var hint := "Il reste à choisir : " + " et ".join(missing) + "." if not missing.is_empty() else "Prêt."
	b.text = "Reprendre la partie" if resuming else "Commencer la partie"
	if online:
		# un nom, et pas celui d'un autre joueur (comparaison exacte, majuscules comprises)
		if player_name == "":
			hint = "Indiquez votre nom (champ « Votre nom »)."
			missing.append(hint)
		elif _name_clash():
			hint = "« %s » est déjà le nom d'un autre joueur : choisissez-en un autre." % player_name
			missing.append(hint)
		elif pick_house != "" and pick_house in net.taken("house"):
			hint = "%s est déjà prise par un autre joueur." % GameData.FACTIONS[pick_house].n
			missing.append(hint)
		elif pick_house != "" and net.is_locked(pick_house):
			hint = "%s est réservée par le meneur du salon." % GameData.FACTIONS[pick_house].n
			missing.append(hint)
		elif not pick_mj and not resuming and pick_set != "" and pick_set in net.taken("set"):
			hint = "Ces couleurs sont déjà prises par un autre joueur."
			missing.append(hint)
		if not missing.is_empty():
			pick_ready = false
		_net_send_pick()
		if net.role == "client":
			b.text = "Je ne suis plus prêt" if pick_ready else "Je suis prêt"
			if missing.is_empty():
				hint = "Prêt : l'hôte lance la partie quand tout le monde l'est." if pick_ready else "Vos choix sont faits : cliquez sur « Je suis prêt »."
		else:
			var others: int = net.lobby.size() - 1
			var ready_n := 0
			for id in net.lobby:
				if id != 1 and net.lobby[id].get("ready", false):
					ready_n += 1
			b.text = "%s la partie (%s)" % ["Reprendre" if resuming else "Lancer",
				"seul dans le salon" if others <= 0 else "%d/%d prêt%s" % [ready_n, others, "s" if others > 1 else ""]]
			var pb: Array = net.problems()
			if missing.is_empty() and not pb.is_empty():
				hint = "En attente : " + " ; ".join(pb) + "."
				missing.append(hint)
	b.disabled = not missing.is_empty()
	setup_hint.text = hint
	# allure d'un héros non choisi : estompée, pour ne pas sembler sélectionnée
	for key in gender_btns:
		gender_btns[key].modulate.a = 1.0 if pick_heroes.has(key.get_slice("_", 0)) else 0.45
	var th: Array = net.taken("house") if online else []
	var ts: Array = net.taken("set") if online else []
	for pid in house_btns:
		var holder: int = net.peer_of(pid) if online else 0
		var other: bool = holder != 0 and holder != net.my_id()
		var lk: bool = online and net.is_locked(pid)
		house_btns[pid].disabled = other or lk or (resuming and not pid in rh)
		house_btns[pid].text = GameData.FACTIONS[pid].n + (" · " + net.name_of(holder) if other else (" · réservée" if lk else ""))
		house_btns[pid].tooltip_text = ("Prise par %s" % net.name_of(holder)) if other else ("Réservée par le meneur du salon" if lk else ("Pas jouée dans la partie sauvegardée" if resuming and not pid in rh else ""))
	for k in set_btns:
		set_btns[k].disabled = (k in ts and k != pick_set) or resuming
	_fill_net_card()
	# aperçu : couleurs choisies, sinon celles de la maison
	var s: String = pick_set if pick_set != "" else Look.DEFAULT.get(pick_house, "gray")
	# set_pressed_no_signal ne relâche pas les autres boutons du groupe : on le fait ici
	for k in set_btns:
		set_btns[k].set_pressed_no_signal(k == s)
	for key in gender_btns:
		gender_btns[key].icon = Look.set_tex(s, key)
	# boutons de maison : liseré à leur couleur, celle choisie en aplat
	for pid in house_btns:
		var hb: Button = house_btns[pid]
		var c := Look.col(pid) if pid != pick_house else Color(Look.SETS[s])
		var n := UITheme.box(UITheme.RAISED, UITheme.R_CTRL, Vector4(10, 8, 10, 8))
		n.border_width_bottom = 4
		n.border_color = c
		hb.add_theme_stylebox_override("normal", n)
		hb.add_theme_stylebox_override("hover", n)
		var p := UITheme.box(c, UITheme.R_CTRL, Vector4(10, 8, 10, 8), UITheme.GOLD_HI, 2)
		hb.add_theme_stylebox_override("pressed", p)
		hb.add_theme_stylebox_override("hover_pressed", p)
		hb.add_theme_color_override("font_pressed_color", UITheme.ink_on(c))
		hb.add_theme_color_override("font_hover_pressed_color", UITheme.ink_on(c))


## Seul ou hôte : met la partie en place (nouvelle ou reprise) avec les choix du salon.
## Client : le même bouton dit « je suis prêt ».
func _start_game() -> void:
	if net.role == "client":
		pick_ready = not pick_ready
		_setup_check()
		return
	var fresh := resume_data.is_empty()
	var picks: Dictionary = net.lobby if net.role == "host" else {1: _pick()}
	var claimed := {}
	var has_mj := false
	for id in picks:
		if picks[id].get("mj", false):
			has_mj = true
		if picks[id].get("house", "") != "":
			claimed[picks[id].house] = id
	is_mj = picks[1].get("mj", false)
	paused = false
	# noms des joueurs, pour les sauvegardes ; une reprise garde ceux des maisons non reprises
	seat_names = Dictionary(resume_data.get("names", {})).duplicate() if not resume_data.is_empty() else {}
	mj_name = ""
	for id in picks:
		var nm := str(picks[id].get("name", "")).strip_edges()
		if picks[id].get("mj", false):
			mj_name = nm if nm != "" else "sans nom"
		if picks[id].get("house", "") != "":
			seat_names[picks[id].house] = nm
	if resume_data.is_empty():
		var hh := {}
		var sets := {}
		for pid in claimed:
			var p: Dictionary = picks[claimed[pid]]
			hh[pid] = p.heroes
			if p.set != "":
				sets[pid] = p.set
		Look.reset()
		for pid in sets:
			Look.assign(pid, sets[pid])
		g = Game.new()
		g.setup(hh, 0, true)   # l'ordre du tour : dé par dé, à la table des dés (_show_dice)
		for h in g.heroes:
			if claimed.has(h.fac):
				Look.genders[h.id] = picks[claimed[h.fac]].genders.get(h.type, "m")
		game_id = "%s_%06x" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("T", "-"), randi() & 0xffffff]
		_saved_turn = -1
	else:
		var d: Dictionary = resume_data
		g = Game.new()
		g.load_state(d.state)
		g.popups = []
		g.rng.seed = d.seed
		g.rng.state = d.rng
		Look.reset()
		Look.sets = Dictionary(d.sets).duplicate()
		Look.genders = Dictionary(d.genders).duplicate()
		game_id = d.id
		_saved_turn = g.turn
		g.log_msg("Partie reprise au tour %d." % g.turn, "", -1, "turn")
	ctrl = {}
	for pid in g.order:
		var c := "ai"
		if claimed.has(pid):
			c = "player"
		elif net.role == "host":
			c = net.seat(pid)
		ctrl[pid] = c
		g.humans[pid] = c in ["player", "mj"]
	home = picks[1].get("house", "")
	me = home if home != "" else g.order[0]
	lead_peer = net.lead_peer() if net.role == "host" else 1
	_last_cur = ""
	resume_data = {}
	if net.role == "host":
		_net_last = PackedByteArray()
		_net_acks = {}
		_net_logs = {}
		away = {}
		waiting = {}
		net.start({"state": g.to_state(), "sets": Look.sets, "genders": Look.genders, "ctrl": ctrl, "id": game_id, "lead": lead_peer, "fresh": fresh})
	_build_game_ui()
	_play_music()
	sel_prov = _my_capital()
	_refresh()
	if map:
		map.focus.call_deferred(sel_prov, 1.4)
	var guided: bool = get_meta("tuto_pending", false)
	set_meta("tuto_pending", false)
	_dice_done = {}
	var shown: bool = fresh and not g.start_rolls.is_empty() and (settings_io or dice_test)   # comme _show_dice
	if not fresh:
		_dice_finish()   # partie reprise en plein tirage : les dés restants tirés d'ici
	if fresh and not await _show_dice():
		return
	if net.role == "host" and shown:
		await _wait_dice_all()
		if g == null:
			return
	await _run_ai()
	_refresh()
	while is_inside_tree() and is_instance_valid(dlg) and dlg.visible:  # tirage de l'ordre du tour lu d'abord
		await get_tree().process_frame
	if g != null and not g.over:
		if guided:
			_start_tutorial()
		elif g.turn <= 1:
			_offer_tutorial()


# --- Interface de jeu --------------------------------------------------------

func _build_game_ui() -> void:
	_clear(self)
	if tuto:
		tuto.stop(false)
	sel_log = null
	ctx_kind = "prov"
	open_pop = ""
	_ctx_by_pop = false
	_hid_by_pop.clear()
	recap = []
	_recap_top = null
	pops = {}
	dock_btns = {}
	_hero_n = -1
	map = MapView.new()
	map.g = g
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.banner_y = TOP_H + 4
	map.province_clicked.connect(_on_province)
	map.hovered.connect(_on_map_hover)
	map.cancel_requested.connect(_cancel)
	map.home_requested.connect(_go_capital)
	add_child(map)
	var hud := Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	layer = Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(layer)
	end_ask = cfg.confirm_end
	_build_topbar(hud)
	_build_players(layer)
	_build_alerts(hud)
	_build_hero_bar(layer)
	_build_ctx(layer)
	_build_journal(layer)
	_build_scrim(layer)
	_build_end(hud)
	toasts = VBoxContainer.new()
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.custom_minimum_size = Vector2(JOURNAL_W, 0)
	hud.add_child(toasts)
	hud.move_child(toasts, 0)   # dessinées d'abord : règles, fenêtres et panneaux passent dessus
	toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place_toasts()
	inf_box = _build_pop(layer, "inf", "Influence")
	info_box = _build_pop(layer, "info", "Partie")
	stats_box = _build_pop(layer, "stats", "Statistiques")
	if _notif_open():   # liste d'une partie précédente
		_notif_menu.queue_free()
	_notif_menu = null
	notif_log = []
	notif_seen = 0
	end_box = _build_pop(layer, "end", "Fin de partie")
	away_panel = _float_panel(hud)
	away_panel.custom_minimum_size = Vector2(560, 0)
	away_box = VBoxContainer.new()
	away_panel.add_child(away_box)
	away_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, TOP_H + 8)
	away_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	away_panel.visible = false
	mj_box = _build_pop(layer, "mj", "Maître du jeu") if is_mj else null
	pops["rules"] = _build_rules(layer, TOP_H / 2.0)
	pops["rules"].changed.connect(_on_panel_changed)
	pops["settings"] = _build_settings(layer, TOP_H / 2.0)
	pops["settings"].visible = false
	pops["settings"].changed.connect(_on_panel_changed)
	pops["keys"] = _build_keys(layer, TOP_H / 2.0)
	pops["keys"].changed.connect(_on_panel_changed)
	pops["licences"] = _build_licences(layer, TOP_H / 2.0)
	pops["licences"].changed.connect(_on_panel_changed)
	for p in _panels():
		p.top_min = TOP_H
		_pop_on_show(p)
	for p in [ctx, heroes_hud, journal_hud]:
		p.max_frac.x = 0.4   # panneaux de côté : la carte reste visible
		p.changed.connect(_sync_view_offset.call_deferred)
	ctx.max_frac.x = RAIL_FRAC
	ctx.bottom_min = END_RESERVE   # le bouton de fin du tour ne couvre pas les ordres
	for p in pops.values():
		p.bottom_min = DOCK_H   # fenêtres centrales : la barre du bas ne couvre pas leurs dernières lignes
	_build_dock(hud)
	_load_layout()
	_build_dialogs()
	_seen = {}
	_cue_top = null
	map.anim = cfg.anim
	_sync_view_offset.call_deferred()


## Un panneau qui s'ouvre apparaît en fondu (et le son d'ouverture).
func _pop_on_show(p: Control) -> void:
	p.visibility_changed.connect(func():
		if p.visible and fx:
			fx.pop_in(p, 0.97, 0.14))


## Barre du haut : maison, tour, ressources, Actions (les boutons sont dans la barre du bas).
func _build_topbar(hud: Control) -> void:
	var bar := _float_panel(hud)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 10)
	var sb: StyleBoxFlat = bar.get_theme_stylebox("panel").duplicate()
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.border_width_left = 5
	sb.border_color = Look.col(me)
	bar.add_theme_stylebox_override("panel", sb)
	top_sb = sb
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_5)
	bar.add_child(h)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	h.add_child(who)
	house_lbl = _nowrap(_label("", "TitleLabel"))
	house_lbl.add_theme_font_size_override("font_size", UITheme.FS_H2 + 2)
	who.add_child(house_lbl)
	whose_lbl = _nowrap(_label("", "MutedLabel"))
	whose_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # infobulle : qui doit encore jouer
	who.add_child(whose_lbl)
	h.add_child(VSeparator.new())
	for key in ["turn", "r", "pr", "cap"]:
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 0)
		h.add_child(sv)
		_hintify(sv, key)
		var hd := HBoxContainer.new()
		hd.add_theme_constant_override("separation", UITheme.SP_1)
		hd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_child(hd)
		if key in ["turn", "cap"]:   # Richesses et Prestige : l'icône en couleur est devant le chiffre
			var hi := TextureRect.new()
			hi.texture = Icons.tex({"turn": "hourglass", "cap": "crown"}[key], 14, UITheme.FAINT)
			hi.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			hi.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hd.add_child(hi)
		hd.add_child(_nowrap(_label({"turn": "Tour", "r": "Richesses", "pr": "Prestige", "cap": "Capitales"}[key].to_upper(), "SectionLabel")))
		var row := HBoxContainer.new()
		sv.add_child(row)
		if key in ["r", "pr"]:
			var rk := "R" if key == "r" else "Prestige"
			var ic := TextureRect.new()
			ic.texture = Icons.tex(Icons.RES[rk][0], 22, Icons.res_col(rk))
			ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			row.add_child(ic)
		var val := _nowrap(_label("", "StatValue", Icons.res_col("R") if key == "r" else (Icons.res_col("Prestige") if key == "pr" else null)))
		row.add_child(val)
		var sub := _nowrap(_label("", "MutedLabel"))
		sub.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(sub)
		stat_vals[key] = [val, sub]
		if key == "turn":   # avancée de la partie, et le prochain événement
			turn_bar = TurnBar.new()
			turn_bar.custom_minimum_size = Vector2(0, 4)
			turn_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sv.add_child(turn_bar)
	h.add_child(VSeparator.new())
	acts_lbl = RichTextLabel.new()
	acts_lbl.bbcode_enabled = true
	acts_lbl.meta_underlined = false
	acts_lbl.meta_clicked.connect(func(m): _acts_meta = true; _on_rule_meta(m))
	acts_lbl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	acts_lbl.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_acts_meta = false
			(func(): if not _acts_meta: _todo_toggle()).call_deferred())
	acts_lbl.fit_content = true
	acts_lbl.scroll_active = false
	acts_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	acts_lbl.custom_minimum_size = Vector2(250, 0)
	acts_lbl.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	h.add_child(acts_lbl)


## Portraits des héros du joueur, en haut à gauche sous la barre du haut : une
## grille qui passe à la ligne selon la largeur du panneau et défile au-delà de
## sa hauteur (beaucoup de héros : agrandir le panneau ou choisir de petits portraits).
func _build_hero_bar(parent: Control) -> void:
	heroes_hud = HudPanel.new()
	parent.add_child(heroes_hud)
	heroes_hud.build("heroes", "Vos héros", Vector2i(-1, -1), Vector2(10, TOP_H + 6), Vector2(216, 160), Vector2(150, 110))
	heroes_hud.changed.connect(_on_panel_changed)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	heroes_hud.body.add_child(sc)
	hero_bar = HFlowContainer.new()
	hero_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_bar.add_theme_constant_override("h_separation", 6)
	hero_bar.add_theme_constant_override("v_separation", 6)
	sc.add_child(hero_bar)


## Colonne de commande, à droite : la sélection (province ou héros) et, dessous, ses
## ordres (un gros bouton à icône par ordre, la raison d'un refus sous les boutons
## grisés) ; cocher et ordonner au même endroit. Largeur bornée (RAIL_FRAC) : la
## carte garde l'essentiel de la vue, même à 150 %. Repliable, refermable.
func _build_ctx(parent: Control) -> void:
	ctx = HudPanel.new()
	parent.add_child(ctx)
	ctx.build("ctx", "Sélection", Vector2i(1, -1), Vector2(10, TOP_H + 6), Vector2(RAIL_W, CTX_H + ORD_H), Vector2(220, 180), UITheme.GOLD.darkened(0.2))
	ctx.changed.connect(_on_panel_changed)
	# dans la barre de titre : recentrer la carte sur ce qui est choisi
	var fb := _icon_btn("target", "Centrer sur la carte", "Recentre la carte sur la province ou le héros choisi.", "@recenter")
	fb.custom_minimum_size = Vector2(32, 28)
	fb.pressed.connect(_focus_sel)
	ctx.extra.add_child(fb)
	var inner := _scroll(ctx.body)
	inner.get_parent().custom_minimum_size = Vector2(0, 60)
	inner.add_theme_constant_override("separation", UITheme.SP_2)
	ctx_box = VBoxContainer.new()
	inner.add_child(ctx_box)
	ord_box = VBoxContainer.new()
	inner.add_child(ord_box)
	# pied : fermer le résumé, hors du défilement
	ctx_foot = VBoxContainer.new()
	ctx.body.add_child(ctx_foot)
	ctx.grow_fit = true
	ctx.fit = func() -> float:
		return inner.get_combined_minimum_size().y + ctx_foot.get_combined_minimum_size().y + float(UITheme.SP_2)
	for c in [ctx_box, ord_box, ctx_foot]:
		c.minimum_size_changed.connect(_queue_fit)   # contenu changé : le panneau reprend sa hauteur


## Cadre du tutoriel sur les ordres : la colonne défile jusqu'à eux, puis leur partie
## visible ; la colonne entière s'ils sont hors de vue.
func _ord_rect() -> Rect2:
	var sc := ord_box.get_parent().get_parent() as ScrollContainer
	if sc:
		sc.ensure_control_visible(ord_box)
	var r := _rect(ord_box).intersection(_rect(ctx))
	return r if r.has_area() else _rect(ctx)


## Recentre la carte sur la sélection (province, ou celle du héros), zoom de sélection.
func _focus_sel() -> void:
	if g == null:
		return
	var p := sel_prov
	if ctx_kind == "hero":
		var h: Dictionary = g.hero(ctx_hero)
		if not h.is_empty():
			p = h.prov
	if p < 0:
		return
	_sync_view_offset()
	map.focus(p, MapView.SEL_ZOOM)
	map.ripple(g.provinces[p].pos, UITheme.GOLD_HI)


## Bouton ou case dont le texte passe à la ligne : il ne force pas la largeur de la
## colonne de sélection (bornée à RAIL_FRAC de la vue).
func _wrap_btn(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Bouton d'ordre : pleine largeur, icône à gauche ; grisé avec sa raison (_btn).
func _obtn(t: String, icon: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := _btn(t, cb, reason, tip, variation)
	var col := UITheme.GOLD_INK if variation == "PrimaryButton" else (Color("#ffd9d1") if variation == "DangerButton" else UITheme.GOLD_HI)
	b.icon = Icons.tex(icon, 20, col if reason == "" else UITheme.DISABLED)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("h_separation", 10)
	return b


## Journal en haut à droite : filtres dans la barre de titre, liste cliquable,
## détail de l'entrée choisie en bas ; redimensionnable par son coin bas gauche.
func _build_journal(parent: Control) -> void:
	journal_hud = HudPanel.new()
	parent.add_child(journal_hud)
	# en bas à gauche (la droite est à la sélection), fermé d'office : la barre du bas l'ouvre
	journal_hud.build("journal", "Journal", Vector2i(-1, 1), Vector2(10, DOCK_H), Vector2(JOURNAL_W, JOURNAL_H), Vector2(300, 160))
	journal_hud.visible = false
	journal_hud.changed.connect(_on_panel_changed)
	var grp := ButtonGroup.new()
	for f in [["all", "Tout"], ["me", "Moi"], ["war", "Combats"]]:
		var b := Button.new()
		b.text = f[1]
		b.toggle_mode = true
		b.button_group = grp
		b.theme_type_variation = "FlatButton"
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = journal_filter == f[0]
		b.add_theme_color_override("font_pressed_color", UITheme.GOLD_HI)
		b.toggled.connect(func(on): if on: journal_filter = f[0]; _fill_journal())
		journal_hud.extra.add_child(b)
	journal = RichTextLabel.new()
	journal.bbcode_enabled = true
	journal.custom_minimum_size = Vector2(0, 60)
	journal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal.meta_underlined = false
	journal.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	journal.meta_clicked.connect(_on_journal_meta)
	journal.meta_hover_started.connect(func(m): _peek_log(m, true))
	journal.meta_hover_ended.connect(func(m): _peek_log(m, false))
	journal.tooltip_text = "Clic : détail et province sur la carte · survol : province en surbrillance"
	journal_hud.body.add_child(journal)
	journal_detail = PanelContainer.new()
	journal_detail.theme_type_variation = "Card"
	journal_detail.visible = false
	journal_hud.body.add_child(journal_detail)
	journal_hud.fit = func() -> float:
		if not journal.is_inside_tree() or journal.size.x < 10.0:
			return -1.0
		return journal.get_content_height() + 8.0 + ((journal_detail.get_combined_minimum_size().y + 6.0) if journal_detail.visible else 0.0)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", UITheme.SP_1)
	journal_detail.add_child(dv)
	var dt := HBoxContainer.new()
	dv.add_child(dt)
	var dh := _nowrap(_label("Détail", "SectionLabel"))
	dh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dt.add_child(dh)
	dt.add_child(_btn("Fermer", func(): sel_log = null; _fill_journal(), "", "", "FlatButton"))
	var dsc := ScrollContainer.new()
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dsc.custom_minimum_size = Vector2(0, 100)
	dv.add_child(dsc)
	journal_detail_lbl = _label("", "MutedLabel", UITheme.TEXT)
	journal_detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dsc.add_child(journal_detail_lbl)


## Bouton de fin du tour, en bas à droite, avec ce qui reste à jouer.
func _build_end(hud: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_END   # la boîte garde sa plus grande hauteur : le bouton reste collé en bas
	hud.add_child(v)
	undo_btn = _btn("", _undo, "", "Revient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z")
	undo_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	undo_btn.focus_mode = Control.FOCUS_NONE
	undo_btn.visible = false
	v.add_child(undo_btn)
	# « Reste » et « Actions possibles » : un seul encart au-dessus du bouton
	todo_pc = PanelContainer.new()
	todo_pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.94), 6, Vector4(10, 4, 10, 4)))
	todo_pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	todo_pc.mouse_filter = Control.MOUSE_FILTER_STOP
	todo_pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	todo_pc.tooltip_text = "Clic : les actions encore possibles, pour les jouer ou y aller"
	todo_pc.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_todo_toggle())
	v.add_child(todo_pc)
	todo_box = VBoxContainer.new()
	todo_box.add_theme_constant_override("separation", 0)
	todo_pc.add_child(todo_box)
	turn_hint = _nowrap(_label("", "MutedLabel", UITheme.TEXT))
	turn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	todo_box.add_child(turn_hint)
	todo_list = VBoxContainer.new()
	todo_list.add_theme_constant_override("separation", 0)
	todo_box.add_child(todo_list)
	end_v = v
	# ce qui reste, en mots, puis la flèche : « 2 Actions · Fin du tour → » (_fill_end)
	turn_btn = _btn("Fin du tour", _on_turn_btn, "", "Fin du tour", "PrimaryIconButton")
	turn_btn.icon = Icons.tex("end_arrow", 26, Color.WHITE)
	turn_btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_btn.add_theme_constant_override("h_separation", UITheme.SP_2)
	turn_btn.custom_minimum_size = Vector2(96, 58)
	turn_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	turn_btn.add_theme_font_size_override("font_size", UITheme.FS_H3)
	# à gauche du bouton : la liste de ce qui reste possible (un clic le joue ou y mène)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_2)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	todo_btn = _icon_btn("orders", "Actions possibles", "Tout ce qui reste possible ce tour : un clic le joue ou vous y amène.", "@todo")
	todo_btn.custom_minimum_size = Vector2(64, 58)
	todo_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT   # l'icône puis le nombre
	todo_btn.add_theme_font_size_override("font_size", UITheme.FS_H3)
	todo_btn.add_theme_constant_override("h_separation", UITheme.SP_1)
	todo_btn.pressed.connect(_todo_toggle)
	todo_btn.visible = false
	row.add_child(todo_btn)
	row.add_child(turn_btn)
	turn_badge = _nowrap(_label("", "Badge"))
	turn_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_badge.visible = false
	turn_btn.add_child(turn_badge)
	# coin haut droit du bouton, à cheval sur son bord
	turn_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	turn_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	turn_badge.offset_right = -8.0
	turn_badge.offset_top = -10.0
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Fenêtre centrale (Influence, Partie) : une seule ouverte à la fois, Échap ferme,
## redimensionnable par son coin bas droit.
func _build_pop(parent: Control, key: String, title: String) -> VBoxContainer:
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build(key, title, Vector2i(0, 0), Vector2(0, TOP_H / 2.0), Vector2(720, 600), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	p.changed.connect(_on_panel_changed)
	pops[key] = p
	return _fit_scroll(p)


## Contenu défilant d'une fenêtre centrale, qui prend sa hauteur à la première ouverture
## (HudPanel.grow_fit) : rien de caché tant que l'écran le permet.
func _fit_scroll(p) -> VBoxContainer:
	var v := _scroll(p.body)
	p.grow_fit = true
	p.fit = func() -> float:
		if not v.is_inside_tree() or v.size.x < 10.0:
			return -1.0
		return v.get_combined_minimum_size().y + float(UITheme.SP_2)
	v.minimum_size_changed.connect(_queue_fit)
	return v


## Panneaux flottants de l'interface de jeu.
func _panels() -> Array:
	return [ctx, heroes_hud, journal_hud] + pops.values()


## Barre du bas, au centre : vues de la carte, panneaux à ouvrir ou fermer.
func _build_dock(hud: Control) -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.96), 10, Vector4(8, 6, 8, 6), UITheme.BORDER, 1))
	hud.add_child(pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_1)
	pc.add_child(h)
	for spec in [["home", "Votre capitale", "Recentre la carte sur votre capitale et la sélectionne.", "@home", _go_capital],
			["map", "Toute la carte", "Vue d'ensemble : toute la carte, sans zoom.", "@view_all", func(): map.reset_view()]]:
		var b := _icon_btn(spec[0], spec[1], spec[2], spec[3])
		b.pressed.connect(spec[4])
		h.add_child(b)
	h.add_child(VSeparator.new())
	for spec in DOCK + _mj_dock():
		if spec[0] in DOCK_MENU_ONLY:
			continue   # paramètres et raccourcis : touches et menu (Échap), la barre reste courte
		var b := _icon_btn(spec[1], spec[2], spec[3], spec[4])
		b.toggle_mode = true
		b.toggled.connect(func(on): _set_panel(spec[0], on))
		h.add_child(b)
		dock_btns[spec[0]] = b
	h.add_child(VSeparator.new())
	var hide := _icon_btn("hide", "Masquer les panneaux", "Masque ou réaffiche tous les panneaux : la carte seule.", "@hide")
	hide.toggle_mode = true
	hide.toggled.connect(func(on): layer.visible = not on; _sync_dock())
	h.add_child(hide)
	dock_btns["hide"] = hide
	h.add_child(_mute_btn())
	h.add_child(_music_btn())
	var mb := _icon_btn("menu", "Menu", "Reprendre, sauvegarder, tutoriel, menu principal, quitter.", "Échap")
	mb.pressed.connect(_open_menu)
	menu_btn = mb
	h.add_child(mb)
	# toujours au centre de l'écran : ancrée au milieu, elle grandit des deux côtés
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 10)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Panneaux sans bouton dans la barre du bas (F1, F10, menu Échap) : barre plus courte.
const DOCK_MENU_ONLY := ["settings", "keys"]
## Barre du bas : [clé, icône, nom, description, raccourci].
const DOCK := [
	["ctx", "target", "Sélection", "La province ou le héros choisi, et les ordres possibles : déplacer, attaquer, recruter, actions des héros.", "@p_ctx"],
	["heroes", "heroes", "Héros", "Portraits de vos héros ; un clic ouvre la fiche du héros.", "@p_heroes"],
	["journal", "journal", "Journal", "Tout ce qui s'est passé, filtrable ; un clic montre la province.", "@p_journal"],
	["notifs", "bell", "Notifications", "Liste de toutes les notifications de la partie (combats, quêtes, Influence…), au-dessus de ce bouton, regroupées par tour ; le nombre : celles pas encore vues. Un clic sur l'une montre sa province.", ""],
	["inf", "influence", "Influence", "Paliers d'Influence auprès des autres maisons et de la Curie.", "@p_inf"],
	["info", "game", "Partie", "Classement, quêtes, événements et commandes.", "@p_info"],
	["stats", "chart", "Statistiques", "Courbes tour par tour, comparaison des maisons, bilan des combats, territoire.", "@p_stats"],
	["rules", "rules", "Règles", "Règles du jeu, par section, avec recherche.", "@p_rules"],
	["settings", "settings", "Paramètres", "Affichage, texte, sons, animations, vitesse, notifications, disposition.", "@p_settings"],
	["keys", "keys", "Raccourcis", "Touches et boutons de la souris de chaque commande, à changer.", "@p_keys"],
]


## Bouton à icône (barre du bas, mise en place) : nom, description et raccourci au survol.
## key « @id » : les touches de l'action id (scripts/app/keybinds.gd), suivies à chaque changement.
func _icon_btn(icon: String, title: String, desc: String, key := "") -> Button:
	var b := Button.new()
	b.icon = Icons.tex(icon, 22, Color.WHITE)   # blanche : teintée par icon_*_color
	if key.begins_with("@"):
		b.set_meta("kb", [title, desc, key.substr(1)])
		_kb_btns.append(b)
		key = Keybinds.text(key.substr(1), " ou ")
	b.tooltip_text = _wrap("%s\n%s%s" % [title, desc, ("\nRaccourci : " + key) if key != "" else ""], 52)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 40)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = "IconButton"
	return b


## Ouvre ou ferme un panneau ; en ouvrir un réaffiche les panneaux masqués (H).
func _set_panel(k: String, on: bool) -> void:
	if on and not layer.visible:
		layer.visible = true
	match k:
		"ctx":
			if on and open_pop != "":
				_close_pop()   # la fenêtre centrale rend sa place
			ctx.set_open(on)
			if on:
				_refresh()
		"heroes":
			heroes_hud.set_open(on)
		"journal":
			journal_hud.set_open(on)
		"notifs":
			if on:
				_fill_notifs()
			else:
				_notif_close()
		"inf", "info", "stats", "rules", "mj", "settings", "keys", "licences":
			if on:
				_open_pop(k)
			else:
				_close_pop()
	_sync_dock()


func _panel_open(k: String) -> bool:
	match k:
		"ctx":
			return ctx.visible
		"heroes":
			return heroes_hud.visible
		"journal":
			return journal_hud.visible
		"hide":
			return not layer.visible
		"notifs":
			return _notif_open()
	return open_pop == k


func _sync_dock() -> void:
	for k in dock_btns:
		dock_btns[k].set_pressed_no_signal(_panel_open(k))


func _on_panel_changed() -> void:
	open_pop = ""
	for k in pops:
		if pops[k].visible:
			open_pop = k
	if open_pop == "":
		_restore_ctx()   # fenêtre centrale fermée par sa croix
	_sync_scrim()
	_sync_dock()
	_save_layout()
	if g != null and is_instance_valid(turn_btn):
		_fill_end()   # le panneau Ordres a pu bouger : l'encart de fin du tour se réajuste


## Disposition des panneaux (ouverts, repliés, tailles) dans user:// ; les
## fenêtres centrales gardent leur taille mais rouvrent fermées.
func _save_layout() -> void:
	if not layout_io or ctx == null:
		return
	var cf := ConfigFile.new()
	for p in _panels():
		var st: Dictionary = p.save_state()
		if (p == ctx and _ctx_by_pop) or p in _hid_by_pop:
			st.open = true   # seulement masqué par une fenêtre centrale
		cf.set_value("panels", p.key, st)
	cf.set_value("meta", "version", LAYOUT_VERSION)
	cf.save(LAYOUT_FILE)


func _load_layout() -> void:
	var cf := ConfigFile.new()
	if layout_io and cf.load(LAYOUT_FILE) == OK:
		# disposition d'avant la colonne de sélection (v1) : la sélection était en bas à
		# gauche et le journal en haut à droite ; ils reprennent leur place d'origine
		var old: bool = int(cf.get_value("meta", "version", 1)) < LAYOUT_VERSION
		for p in _panels():
			if old and p in [ctx, journal_hud]:
				continue
			var d = cf.get_value("panels", p.key, {})
			if d is Dictionary and not d.is_empty():
				p.load_state(d)
			elif d is bool:   # ancien format : la barre des héros ne gardait que « ouverte »
				p.visible = d
	elif get_viewport_rect().size.y < SMALL_H:
		journal_hud.set_collapsed(true)   # petit écran, première partie : la carte d'abord
	for p in pops.values():
		p.visible = false
	_sync_dock()


func _build_dialogs() -> void:
	dlg = AcceptDialog.new()
	dlg.min_size = Vector2i(540, 0)
	dlg.confirmed.connect(_next_popup)
	dlg.canceled.connect(_next_popup)
	add_child(dlg)
	end_dlg = ConfirmationDialog.new()
	end_dlg.title = "Fin du tour"
	end_dlg.ok_button_text = "Terminer le tour"
	end_dlg.cancel_button_text = "Continuer à jouer"
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", UITheme.SP_3)
	end_msg = _label("")
	end_msg.custom_minimum_size = Vector2(420, 0)
	ev.add_child(end_msg)
	var ask := CheckBox.new()
	ask.text = "Ne plus demander pendant cette partie"
	ev.add_child(ask)
	end_dlg.add_child(ev)
	end_dlg.confirmed.connect(func():
		if ask.button_pressed: end_ask = false
		_end_turn())
	add_child(end_dlg)
	# voile sur la carte tant qu'une fenêtre attend une réponse
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)
	move_child(dim, dlg.get_index())
	var sync := func(): dim.visible = is_instance_valid(dlg) and (dlg.visible or end_dlg.visible)
	dlg.visibility_changed.connect(sync)
	end_dlg.visibility_changed.connect(sync)


## Une fenêtre centrale prend la place de la carte de la sélection (masquée, pas
## fermée) : elles ne s'empilent plus ; la carte revient quand la fenêtre se ferme.
func _open_pop(key: String) -> void:
	open_pop = key
	if ctx.visible:
		_ctx_by_pop = true
		ctx.visible = false
	for k in pops:
		pops[k].visible = k == key
	_sync_scrim()
	_sync_dock()
	_refresh()
	_hide_covered.call_deferred(key)


## Une fenêtre centrale ne se pose pas sur les panneaux de côté : ceux qu'elle couvre
## se masquent le temps qu'elle reste ouverte (une seule grande chose à la fois).
func _hide_covered(key: String) -> void:
	if open_pop != key or not pops.has(key):
		return
	var r: Rect2 = pops[key].get_global_rect().grow(-4)
	for p in [journal_hud, heroes_hud]:
		if is_instance_valid(p) and p.visible and p.get_global_rect().intersects(r):
			p.visible = false
			_hid_by_pop.append(p)
	_sync_dock()


func _close_pop() -> void:
	open_pop = ""
	for k in pops:
		pops[k].visible = false
	_sync_scrim()
	_restore_ctx()
	_sync_dock()


## Voile sous la fenêtre centrale : la carte s'assombrit derrière (texte lisible, une
## seule chose à lire) ; un clic dessus ferme la fenêtre, sauf l'écran de fin.
var scrim: ColorRect
func _build_scrim(parent: Control) -> void:
	scrim = ColorRect.new()
	scrim.color = Color(UITheme.BG, 0.55)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.visible = false
	scrim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and open_pop != "end":
			_close_pop())
	parent.add_child(scrim)


func _sync_scrim() -> void:
	if not is_instance_valid(scrim):
		return
	scrim.visible = open_pop != "" and pops.has(open_pop)
	if scrim.visible:
		scrim.move_to_front()
		pops[open_pop].move_to_front()


func _restore_ctx() -> void:
	if _ctx_by_pop and ctx != null:
		_ctx_by_pop = false
		ctx.visible = true
	for p in _hid_by_pop:
		if is_instance_valid(p):
			p.visible = true
	_hid_by_pop.clear()


func _toggle_pop(key: String) -> void:
	_set_panel(key, open_pop != key)


## Capitale à recentrer : celle de départ si on la tient, sinon la première tenue.
func _my_capital() -> int:
	var home: int = g.capital_of(me)
	if home >= 0 and g.provinces[home].owner == me:
		return home
	var caps: Array = g.owned_capitals(me)
	return caps[0] if not caps.is_empty() else home


func _go_capital() -> void:
	if g == null:
		return
	var c := _my_capital()
	if c >= 0:
		_select_prov(c, true)


## Choisit une province : carte de la sélection sur elle, carte centrée si focus.
func _select_prov(p: int, focus: bool) -> void:
	_cancel_mode()
	if p != sel_prov:
		sel_units.clear()
	sel_prov = p
	ctx_kind = "prov"
	if open_pop != "":
		_close_pop()
	ctx.set_open(true)
	_sync_view_offset()
	if focus:
		map.focus(p, map.SEL_ZOOM if cfg.follow_sel else 0.0)
	elif cfg.follow_sel:
		map.ensure_visible(p, _map_safe())
	sfx.play("select")
	_refresh()


func _show_hero(hid: int) -> void:
	var h: Dictionary = g.hero(hid)
	if h.is_empty():
		return
	if mode == "move":
		_cancel_mode()
	ctx_kind = "hero"
	ctx_hero = hid
	if h.prov != sel_prov:
		sel_units.clear()
	sel_prov = h.prov
	if open_pop != "":
		_close_pop()
	ctx.set_open(true)
	_sync_view_offset()
	map.focus(h.prov, map.SEL_ZOOM if cfg.follow_sel else 0.0)
	sfx.play("select")
	_refresh()


func _refresh() -> void:
	if g == null:
		return
	if not g.over and g.cur_pid() != _last_cur:
		_last_cur = g.cur_pid()
		undo_stack.clear()   # on n'annule que dans son propre tour
		_undo_open_move = false
		if ctrl.get(_last_cur, "") == "mj" and _is_lead():
			me = _last_cur
		elif home != "":
			me = home
		if _last_cur == me and _recap_top != null and not ai_running:
			_build_recap()
		if _my_turn() and not ai_running:
			_turn_cue()
		_maybe_voice()
	_feedback()
	_log_cues()
	if ctx_kind == "recap" and ctx.visible and not ai_running:
		map.flash = _recap_flash()
		_recap_flash_on = true
	elif _recap_flash_on:
		map.flash = {}
		_recap_flash_on = false
	_autosave()
	_net_push()
	_fill_topbar()
	_fill_hero_bar()
	_fill_players()
	_fill_end()
	if _todo_menu and is_instance_valid(_todo_menu):
		_todo_open()   # menu « Actions possibles » ouvert : à jour (fermé si ce n'est plus ton tour)
	map.selected = sel_prov
	map.ready_pid = me if _my_turn() and not ai_running else ""
	map.emblems = cfg.emblems
	map.reach = {}
	map.reach_origin = -1
	if mode == "move":
		map.reach = g.unit_reach(me, sel_units.keys())
		map.reach_col = UITheme.SUCCESS
		map.reach_origin = sel_prov
		map.reach_fac = me
		var left: int = g.move_budget_left()
		map.set_banner("Déplacement de %d compagnie(s)%s · clic droit / Échap : annuler" % [sel_units.size(), (" · cet ordre peut encore en bouger %d" % left) if left > 0 and left < 3 else ""])
	elif mode == "hero_move":
		var h: Dictionary = g.hero(mode_hero)
		map.reach = g.hero_reach(h)
		map.reach_col = UITheme.GOLD
		map.reach_origin = h.prov
		map.reach_fac = ""
		map.set_banner("%s se déplace%s · clic droit / Échap : annuler" % [h.name, _hero_tag(mode_hero, 1)])
	elif mode == "mj_place":
		map.set_banner("MJ : cliquez sur la province où placer %s · Échap : annuler" % ("la compagnie" if mj_place.get("kind") == "unit" else "le héros"))
	elif _halted():
		map.set_banner("Partie en pause (maître du jeu)" if paused else "Partie suspendue : en attente de %s" % ", ".join(waiting.values()))
	elif ai_running:
		map.set_banner("Maison %s joue…   (Échap : accélérer)" % g.fname(g.cur_pid()))
	else:
		map.set_banner("")
	map.queue_redraw()
	_fill_ctx()
	if open_pop == "inf":
		_fill_influence()
	elif open_pop == "info":
		_fill_info()
	elif open_pop == "stats":
		StatsView.fill(self, stats_box, g, me)
	elif open_pop == "end":
		_fill_end_screen()
	elif open_pop == "mj":
		_fill_mj()
	_fill_journal()
	_fill_away()
	_show_popups()
	_queue_fit()


## Un seul réajustement par image, quel que soit le nombre de changements.
var _fit_queued := false
func _queue_fit() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit_panels.call_deferred()


## Province et Journal prennent la hauteur de leur contenu (jusqu'à la taille choisie).
func _fit_panels() -> void:
	await get_tree().process_frame   # tailles du nouveau contenu (texte replié) calculées
	_fit_queued = false
	for p in [ctx, journal_hud] + pops.values():
		if is_instance_valid(p) and p.visible:
			p.place()


func _fill_topbar() -> void:
	var P: Dictionary = g.players[me]
	house_lbl.text = ("MJ · vue %s" if is_mj else "Maison %s") % g.fname(me)
	house_lbl.add_theme_color_override("font_color", _fc(me))
	if g.over:
		whose_lbl.text = "Partie terminée : %s l'emporte." % g.fname(g.winner)
		whose_lbl.add_theme_color_override("font_color", UITheme.GOLD_HI)
	else:
		whose_lbl.text = "À vous de jouer" if _my_turn() else "Maison %s joue…" % g.fname(g.cur_pid())
		whose_lbl.add_theme_color_override("font_color", UITheme.SUCCESS if _my_turn() else UITheme.MUTED)
		whose_lbl.tooltip_text = ""
		var wait := _still_to_play()
		if not _my_turn() and not wait.is_empty():
			whose_lbl.text += " · %d joueur%s avant le tour %d" % [wait.size(), "s" if wait.size() > 1 else "", g.turn + 1]
			whose_lbl.tooltip_text = "Pas encore fini leur tour : %s.\nLe tour %d commence quand toute la table a joué." % [", ".join(wait.map(_player_label)), g.turn + 1]
	stat_vals.turn[0].text = "%d" % g.turn
	stat_vals.turn[1].text = "/ %d" % GameData.MAX_TURN
	stat_vals.r[0].text = "%d R" % P.r
	stat_vals.r[1].text = "+%d/tour" % g.income(me)
	# Prestige : rang, ex æquo, écart avec le premier (ou avance sur le deuxième)
	var rank := 1
	var tied := 0
	var lead := ""
	var second := -1
	for pid in g.order:
		var q: int = g.players[pid].pr
		if q > P.pr:
			rank += 1
		elif q == P.pr and pid != me:
			tied += 1
		if pid != me and (lead == "" or q > g.players[lead].pr):
			lead = pid
		if pid != me:
			second = maxi(second, q)
	stat_vals.pr[0].text = "%d" % P.pr
	var prs := ("%de" % rank if rank > 1 else "1er") + (" ex æquo" if tied > 0 else "")
	if rank > 1 and lead != "":
		prs += " · %s %d (−%d)" % [g.fname(lead), g.players[lead].pr, g.players[lead].pr - P.pr]
	elif tied == 0 and second >= 0:
		prs += " · +%d" % (P.pr - second)
	stat_vals.pr[1].text = prs
	# Capitales : la menace la plus proche de la victoire militaire
	stat_vals.cap[0].text = "%d" % g.capitals_for_victory(me)
	var best := ""
	for pid in g.order:
		if pid != me and g.alive.get(pid, true) != false and (best == "" or g.capitals_for_victory(pid) > g.capitals_for_victory(best)):
			best = pid
	var capsub := "/ %d pour gagner" % GameData.CAPITAL_MAJORITY
	var danger := false
	if best != "":
		var bc: int = g.capitals_for_victory(best)
		capsub += " · max %s %d" % [g.fname(best), bc]
		danger = bc >= GameData.CAPITAL_MAJORITY - 2
	stat_vals.cap[1].text = capsub
	if danger:
		stat_vals.cap[1].add_theme_color_override("font_color", UITheme.DANGER)
	else:
		stat_vals.cap[1].remove_theme_color_override("font_color")
	stat_vals.cap[1].tooltip_text = "En rouge : une maison est à 2 capitales ou moins de la victoire militaire." if danger else ""
	# tour : prochain événement (5, 10, 15) et prochaine quête (tous les 3 tours)
	var nxt := _next_events()
	stat_vals.turn[1].text = "/ %d" % GameData.MAX_TURN + ((" · %s" % nxt[0]) if nxt[0] != "" else "")
	stat_vals.turn[1].tooltip_text = nxt[1]
	stat_vals.turn[1].mouse_filter = Control.MOUSE_FILTER_PASS
	if is_instance_valid(turn_bar):
		turn_bar.turn = g.turn
		turn_bar.marks = GameData.EVENTS.keys()
		turn_bar.queue_redraw()
	# cadre : liseré d'or à votre tour
	if top_sb:
		top_sb.set_border_width_all(2 if _my_turn() else 1)
		top_sb.border_width_left = 5
		top_sb.border_color = Look.col(me) if not _my_turn() else UITheme.GOLD_HI
	acts_lbl.text = _acts_text(P)
	acts_lbl.tooltip_text = "Pastilles : Actions d'Autorité restantes (or) et activation de héros (violet).%s
Clic : « Actions possibles », tout ce qui reste à jouer ce tour." % ("" if P.traded or P.acts < 1 else "
Une Action peut devenir une activation de héros de plus.")


## Bloc « Actions » de la barre du haut : ce qui reste (pastilles pleines), puis ce que
## vous avez à faire maintenant, en clair ; un clic ouvre « Actions possibles ».
func _acts_text(P: Dictionary) -> String:
	var mine := _my_turn() and not ai_running
	var pip := func(on: bool, col: Color) -> String:
		return "[color=%s]%s[/color]" % [_hex(col if on else UITheme.FAINT), "◆" if on else "◇"]
	var pips := ""
	for i in 3:
		pips += pip.call(i < P.acts, UITheme.GOLD_HI)
	var hero_on: bool = P.activ > 0 and g.heroes.any(func(h): return h.fac == me)
	var line1 := "[font_size=%d]%s %s [b]%d/3[/b]   %s %s[/font_size]" % [UITheme.FS_H3, _bbh("Actions", "acts"), pips, P.acts,
		_bbh("Héros", "activ"), pip.call(hero_on, UITheme.ETHER)]
	var line2 := ""
	if g.over:
		line2 = "[color=%s]Partie terminée[/color]" % _hex(UITheme.MUTED)
	elif _halted():
		line2 = "[color=%s]Partie suspendue[/color]" % _hex(UITheme.DANGER)
	elif not mine:
		var cur: String = g.cur_pid()
		line2 = "[color=%s]En attente · %s joue[/color]" % [_hex(UITheme.MUTED), "[color=%s]%s[/color]" % [_hex(_fc(cur)), _player_label(cur)]]
	else:
		var n: int = _todo_items().size() if P.acts > 0 or hero_on else 0
		if n > 0:
			line2 = "[color=%s]À vous · %d possible%s ›[/color]" % [_hex(UITheme.SUCCESS), n, "s" if n > 1 else ""]
		else:
			line2 = "[color=%s]Tout est joué · %s : fin du tour[/color]" % [_hex(UITheme.GOLD_HI), _kb_any("end_turn")]
	return line1 + "\n[font_size=%d]%s[/font_size]" % [UITheme.FS_SMALL, line2]


## [court, détail] : prochain événement et prochaine quête, pour la barre du haut.
func _next_events() -> Array:
	var lines := []
	var short := ""
	var ev_t := -1
	for t in GameData.EVENTS.keys():
		if t >= g.turn and (ev_t < 0 or t < ev_t):
			ev_t = t
	if ev_t >= 0:
		var name: String = GameData.EVENTS[ev_t][0]
		short = ("%s ce tour" % name) if ev_t == g.turn else "%s dans %d" % [name, ev_t - g.turn]
		lines.append("Événement au tour %d : %s." % [ev_t, name])
	var q_t := g.turn + 1
	while q_t % 3 != 0:
		q_t += 1
	if q_t <= GameData.MAX_TURN:
		lines.append("Prochaine quête annoncée au tour %d (dans %d)." % [q_t, q_t - g.turn])
	lines.append("Fin de la partie au tour %d : %d tour%s après celui-ci." % [GameData.MAX_TURN, GameData.MAX_TURN - g.turn, "s" if GameData.MAX_TURN - g.turn > 1 else ""])
	return [short, "\n".join(lines)]


## Avancée de la partie sous le numéro du tour : remplie jusqu'au tour en cours, un cran
## à chaque événement (or : déjà passé).
class TurnBar extends Control:
	var turn := 1
	var marks: Array = []

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), UITheme.SUNKEN)
		draw_rect(Rect2(0, 0, w * clampf(turn / float(GameData.MAX_TURN), 0.0, 1.0), h), UITheme.GOLD)
		for t in marks:
			var x: float = w * t / float(GameData.MAX_TURN)
			draw_rect(Rect2(x - 1.0, -1.0, 2.0, h + 2.0), UITheme.GOLD_HI if t <= turn else UITheme.ETHER)


func _fill_hero_bar() -> void:
	_clear(hero_bar)
	var mine: Array = g.heroes.filter(func(x): return x.fac == me)
	if mine.size() != _hero_n:
		_hero_n = mine.size()
		_fit_heroes()
	for h in mine:
		var act: bool = g.active_hero == h.id and g.hap > 0
		var shown: bool = ctx.visible and ctx_kind == "hero" and ctx_hero == h.id
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.94), 8, Vector4(4, 4, 4, 4), UITheme.GOLD if act or shown else UITheme.BORDER, 2 if act or shown else 1))
		hero_bar.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		pc.add_child(v)
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.icon = Look.hero_tex(h)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(cfg.portrait, cfg.portrait)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s · Comb %d · PV %d/%d · à %s%s\nClic : sa fiche et ses actions." % [h.name, g.comb(h), h.pv, g.max_pv(h), g.provinces[h.prov].name, "\nACTIVÉ : %d action(s)" % g.hap if act else ""]
		b.pressed.connect(_show_hero.bind(h.id))
		v.add_child(b)
		var pv := _nowrap(_label(("● %d act." % g.hap) if act else "PV %d/%d" % [h.pv, g.max_pv(h)], "MutedLabel", UITheme.GOLD_HI if act else (UITheme.DANGER if h.pv < g.max_pv(h) else null)))
		pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_theme_font_size_override("font_size", 12)
		pv.custom_minimum_size = Vector2(cfg.portrait, 0)
		v.add_child(pv)


## Le panneau des héros grandit pour montrer tous les portraits : d'abord en
## largeur (4 colonnes au plus), puis en hauteur, sans descendre sur la carte de
## la sélection quand elle est dessous ; au-delà, il défile. Il ne rapetisse pas tout seul.
func _fit_heroes() -> void:
	var cell: float = cfg.portrait + 8.0
	var vp := get_viewport_rect().size
	var want_cols := clampi(_hero_n, 1, 4)
	var want_w := want_cols * (cell + 6.0) + 32.0
	var ch: Vector2 = heroes_hud.chosen()
	if ch.x < want_w and want_w <= vp.x * 0.3:
		ch.x = want_w
	var cols := maxi(1, int((ch.x - 28.0 - 10.0 + 6.0) / (cell + 6.0)))
	var rows := ceili(maxf(1.0, _hero_n) / cols)
	var need := rows * (cell + 18.0) + (rows - 1) * 6.0 + 30.0 + 6.0 + 22.0
	var cap := vp.y * 0.5
	var hp: Vector2 = heroes_hud.position
	var cp: Vector2 = ctx.position
	if ctx.visible and cp.y > hp.y and cp.x < hp.x + ch.x and hp.x < cp.x + ctx.size.x:
		cap = minf(cap, maxf(cell + 18.0 + 58.0, cp.y - hp.y - 8.0))   # une rangée au moins
	if need > ch.y and ch.y < cap:
		ch.y = minf(need, cap)
	if ch != heroes_hud.chosen():
		heroes_hud.set_chosen(ch)
	heroes_hud.place()


func _fill_end() -> void:
	turn_btn.icon = null if g.over else Icons.tex("end_arrow", 26, Color.WHITE)
	turn_btn.disabled = not g.over and (ai_running or not _my_turn())
	var P: Dictionary = g.players[me]
	var left := []
	if not g.over and _my_turn() and not ai_running:
		if P.acts > 0:
			left.append("%d Action%s" % [P.acts, "s" if P.acts > 1 else ""])
		if P.activ > 0 and g.heroes.any(func(h): return h.fac == me):
			left.append("%d activation" % P.activ)
	# un seul compteur : les points de la barre du haut ; le bouton dit ce qui reste en mots
	# (« 2 Actions · Fin du tour »), l'encart du dessus ne sert plus qu'aux messages passagers
	turn_btn.text = "Nouvelle partie" if g.over else (("%s · Fin du tour" % left[0]) if not left.is_empty() else "Fin du tour")
	if turn_btn.disabled:   # grisé : qui joue en ce moment, à la place de « Fin du tour »
		var cur: String = g.cur_pid()
		var who := _player_label(cur)
		turn_btn.text = "Partie suspendue" if _halted() else "%s joue…" % (who if who.length() <= 28 else g.fname(cur))
		turn_btn.icon = Icons.tex("hourglass", 22, Color.WHITE)
		turn_btn.tooltip_text = "Pas votre tour : %s joue%s.\nLe bouton s'allume quand c'est à vous." % [who, " (ordinateur)" if ctrl.get(cur, "ai") == "ai" else ""]
		turn_btn.add_theme_color_override("font_disabled_color", Color.WHITE)
	else:
		turn_btn.remove_theme_color_override("font_disabled_color")
	turn_hint.text = ""
	turn_hint.visible = false
	turn_badge.visible = false
	_turn_glow(not g.over and _my_turn() and not ai_running and left.is_empty())
	_clear(todo_list)
	var poss: Array = _possible() if not left.is_empty() else []
	var n_todo: int = _todo_items().size() if not left.is_empty() else 0
	# toujours là, pour chaque joueur : grisé hors de son tour ou quand plus rien n'est possible
	todo_btn.visible = not g.over
	todo_btn.text = str(n_todo)
	todo_btn.disabled = n_todo == 0
	if not _my_turn():
		todo_btn.tooltip_text = "Actions possibles : pas votre tour (%s joue). Le bouton s'allume à votre tour." % _player_label(g.cur_pid())
	elif n_todo == 0:
		todo_btn.tooltip_text = "Actions possibles : plus rien ce tour. Il reste à finir le tour."
	else:
		todo_btn.tooltip_text = "Actions possibles (%d) : tout ce qui reste possible ce tour ; un clic le joue ou vous y amène%s" % [n_todo, _kb_paren("todo")]
	var head := "Nouvelle partie" if g.over else ("Fin du tour · l'ordinateur joue…" if ai_running else "Fin du tour")
	if not turn_btn.disabled:   # grisé : l'infobulle « qui joue » posée plus haut reste
		turn_btn.tooltip_text = head + _kb_paren("end_turn") + ("
Reste : " + " · ".join(left) if not left.is_empty() else "") + "".join(poss.map(func(it): return "
• " + it[0]))
	_fill_alerts(poss)
	todo_pc.visible = turn_hint.visible
	todo_list.visible = true
	_place_toasts.call_deferred()
	_fit_todo.call_deferred()
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)
	undo_btn.visible = _can_undo()
	if undo_btn.visible:
		undo_btn.text = "↶ Annuler : %s" % undo_stack.back().what


## Bandeau d'alertes, au centre sous la barre du haut : une pastille par chose encore
## possible ce tour (recruter, marcher, bataille, quête, Influence) ; un clic y mène.
# --- Table des joueurs : sous la barre du haut, une puce par maison, dans l'ordre du tour ---

var players_bar: HBoxContainer
func _build_players(parent: Control) -> void:
	players_bar = HBoxContainer.new()
	players_bar.add_theme_constant_override("separation", UITheme.SP_1)
	players_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(players_bar)
	players_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	players_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	players_bar.offset_top = TOP_H + 2.0


## Nom du joueur d'une maison ("" : aucun joueur humain nommé).
func _seat_name(pid: String) -> String:
	for id in net.lobby:
		if net.lobby[id].get("house", "") == pid:
			return net.name_of(id)
	var nm: String = seat_names.get(pid, "")
	if nm == "" and pid == home and not net.is_online():
		nm = player_name.strip_edges()
	return nm


## Qui joue la maison, en clair : [texte, icône, couleur].
func _seat_who(pid: String) -> Array:
	if waiting.has(pid):
		return ["%s · déconnecté" % waiting[pid], "warn", UITheme.DANGER]
	match ctrl.get(pid, "ai"):
		"player":
			var nm := _seat_name(pid)
			if pid == home:
				nm = ("%s (vous)" % nm) if nm != "" else "Vous"
			return [nm if nm != "" else "Joueur", "player", UITheme.TEXT]
		"mj":
			return ["MJ" + ((" · %s" % mj_name) if mj_name != "" else ""), "crown", UITheme.GOLD_HI]
		"idle":
			return ["Vide", "close", UITheme.FAINT]
	return ["Ordinateur" + (" (absent)" if away.has(pid) else ""), "bot", UITheme.MUTED]


## Qui tient la maison f, pour la fiche d'une province (BBCode) : le joueur (nom, « vous »),
## l'ordinateur, le MJ ; une maison neutre : neutre, ou l'allié qui la commande et qui le joue.
func _owner_who(f: String) -> String:
	var who: Array
	var pre := "Jouée par"
	if g.kind(f) == "neutral":
		var a: String = g.allies.get(f, "")
		if a == "":
			return "%s [color=%s]Maison neutre : personne ne la joue[/color]" % [Icons.img("dot", 16, UITheme.MUTED), _hex(UITheme.MUTED)]
		who = _seat_who(a)
		pre = "Alliée de [color=%s]%s[/color], jouée par" % [_hex(_fc(a)), g.fname(a)]
	else:
		who = _seat_who(f)
	return "%s %s [color=%s][b]%s[/b][/color]" % [Icons.img(who[1], 16, who[2]), pre, _hex(who[2]), who[0]]


## Une puce par maison : son nom, qui la joue, à qui le tour (liseré d'or, ▶), déjà joué
## ce tour (estompée), joueur déconnecté (en rouge). Clic : sa capitale sur la carte.
func _fill_players() -> void:
	if not is_instance_valid(players_bar) or g == null:
		return
	_clear(players_bar)
	var cur: String = "" if g.over else g.cur_pid()
	for i in g.order.size():
		var pid: String = g.order[i]
		var now := pid == cur
		var done := not g.over and i < g.cur
		var who := _seat_who(pid)
		var chip := PanelContainer.new()
		var sb := UITheme.box(Color(UITheme.SURFACE, 0.94), UITheme.R_CTRL, Vector4(10, 4, 10, 4), UITheme.GOLD_HI if now else UITheme.BORDER, 2 if now else 1)
		sb.border_width_left = 4
		sb.border_color = Look.col(pid) if not now else UITheme.GOLD_HI
		chip.add_theme_stylebox_override("panel", sb)
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.modulate.a = 0.62 if done else 1.0
		var Q: Dictionary = g.players[pid]
		chip.tooltip_text = "Ordre du tour : %d sur %d\n%s · %s\nPrestige %d · %d R · %d capitale(s)\n%s\nClic : sa capitale sur la carte" % [
			i + 1, g.order.size(), g.fname(pid), who[0], Q.pr, Q.r, g.owned_capitals(pid).size(),
			"Joue en ce moment" if now else ("A joué ce tour" if done else "Joue plus tard ce tour")]
		chip.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				var cap: int = g.capital_of(pid)
				if cap >= 0:
					_select_prov(cap, true))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(v)
		var top := _nowrap(_label("%d %s%s" % [i + 1, "▶ " if now else "· ", g.fname(pid)], "BodyLabel", UITheme.GOLD_HI if now else _fc(pid)))   # rang dans l'ordre du tour
		top.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITheme.SP_1)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		var ic := TextureRect.new()
		ic.texture = Icons.tex(who[1], 14, who[2])
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var nm: String = who[0]
		var wl := _nowrap(_label(nm if nm.length() <= 18 else nm.left(17) + "…", "MutedLabel", who[2]))
		wl.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(wl)
		players_bar.add_child(chip)
	# comme les alertes : pas pendant un ordre (bandeau de la carte) ni sous une fenêtre centrale
	players_bar.visible = mode == "" and open_pop == "" and not (is_instance_valid(away_panel) and away_panel.visible)
	players_bar.reset_size()
	players_bar.offset_left = -players_bar.size.x / 2.0
	players_bar.offset_right = players_bar.size.x / 2.0
	if map:
		map.banner_y = _below_players() - 2.0


## Haut de ce qui se place sous la table des joueurs (alertes, bandeau de la carte).
func _below_players() -> float:
	if is_instance_valid(players_bar) and players_bar.visible and layer.visible:
		return TOP_H + 2.0 + players_bar.size.y + UITheme.SP_1
	return TOP_H + 2.0


var menu_btn: Button   # barre du bas : ouvre le menu d'Échap (le tutoriel le montre)
var alerts: HBoxContainer
func _build_alerts(hud: Control) -> void:
	alerts = HBoxContainer.new()
	alerts.add_theme_constant_override("separation", UITheme.SP_1)
	alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(alerts)
	alerts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	alerts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	alerts.offset_top = TOP_H + 2.0


func _fill_alerts(poss: Array) -> void:
	if not is_instance_valid(alerts):
		return
	_clear(alerts)
	for it in poss:
		var b := Button.new()
		b.theme_type_variation = "AlertButton"
		b.icon = Icons.tex(it[2], 18, Color.WHITE)
		b.text = it[3]
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s
Clic : y aller" % it[0]
		b.pressed.connect(it[1])
		alerts.add_child(b)
	# pas pendant un ordre en cours (bandeau de la carte au même endroit) ni sous une fenêtre centrale
	alerts.visible = not poss.is_empty() and mode == "" and open_pop == ""
	alerts.offset_top = _below_players()
	alerts.reset_size()
	alerts.offset_left = -alerts.size.x / 2.0
	alerts.offset_right = alerts.size.x / 2.0


## L'encart au-dessus du bouton de fin du tour ne montre plus que les messages passagers
## (« Entrée à nouveau… ») ; ce qui reste est écrit sur le bouton.
func _fit_todo() -> void:
	if not is_instance_valid(todo_pc) or g == null:
		return
	todo_pc.visible = turn_hint.visible
	todo_list.visible = true


func _on_view_resized() -> void:
	if g != null:
		_fit_todo.call_deferred()


## Les notifications s'empilent au centre, juste au-dessus de la barre du bas ; une
## fenêtre centrale ouverte (règles, Influence…) les cache le temps qu'elle reste ouverte.
func _place_toasts() -> void:
	if is_instance_valid(toasts):
		toasts.offset_left = -JOURNAL_W / 2.0
		toasts.offset_right = JOURNAL_W / 2.0
		toasts.offset_bottom = -(DOCK_H + 8.0)
		toasts.visible = open_pop == ""


# --- Menu « Actions possibles » (clic sur « Reste », sur Actions, ou sa touche) ----

var _acts_meta := false   # le clic sur « Actions » (barre du haut) visait un lien de règle
var _todo_menu: Control   # voile (clic à côté : fermer) et sa carte ; null si fermé
const TODO_W := 440.0


## Tout ce qui reste possible ce tour, d'après les *_reason() du moteur, par groupe :
## [groupe, libellé, icône, Callable, direct (l'action se joue tout de suite), infobulle].
func _todo_items() -> Array:
	var out := []
	var P: Dictionary = g.players[me]
	for p in g.owned_capitals(me):
		for t in GameData.RECRUITABLE:
			if g.recruit_reason(me, p, t) == "":
				var ut: Dictionary = GameData.UNITS[t]
				out.append(["Recruter", "%s à %s · %d R" % [ut.s, g.provinces[p].name, ut.c], "recruit",
					func(): _act("recruit", [p, t]), true, "1 Action ; arrive au prochain tour. En jeu : %d/%d" % [g.count_type(me, t), g.type_limit(me, t)]])
	var ready := {}   # province -> compagnies qui peuvent marcher
	for u in g.units:
		if g.ctrl(u.fac) == me and g.move_reason(me, [u.id], -1) == "":
			ready[u.prov] = ready.get(u.prov, []) + [u.id]
	for p in ready:
		var ids: Array = ready[p]
		out.append(["Marcher", "Depuis %s · %d compagnie%s" % [g.provinces[p].name, ids.size(), "s" if ids.size() > 1 else ""], "move",
			_todo_move.bind(p, ids), false, "Sélectionne ces compagnies ; cliquez ensuite sur une province en vert"])
	for pr in g.provinces:
		for t in g.battle_targets(me, pr.id):
			if g.battle_reason(me, pr.id, t) == "":
				var od: Dictionary = g.battle_odds(me, pr.id, [], t)
				out.append(["Batailles", "%s à %s · victoire %d %%" % [g.fname(t), pr.name, od.win * 10], "attack",
					_todo_go.bind(pr.id), false, "Ouvre les ordres de %s : choisissez les compagnies, puis Attaquer\n\n%s" % [pr.name, _odds_detail(od)]])
	for pr in g.provinces:
		if g.resupply_reason(me, pr.id) == "":
			var n: int = g.resupply_targets(me, pr.id).size()
			out.append(["Ravitailler", "%s · %d compagnie%s · %d R" % [pr.name, n, "s" if n > 1 else "", 2 * n], "supply",
				func(): _act("resupply", [pr.id]), true, _tip("supply")])
	for h in g.heroes:
		if h.fac != me:
			continue
		var quest: bool = g.quest_reason(me, h.id) == ""
		if quest or g.hero_ready_reason(me, h.id) == "":
			var cost: String = {"action": "déjà activé", "free": "activation gratuite", "act": "1 Action"}.get(g.hero_cost(me, h.id), "")
			out.append(["Héros", "%s%s · %s" % [h.name, " · quête ici" if quest else "", cost], "quest" if quest else "heroes",
				_todo_hero.bind(h.id), false, "Ouvre sa fiche et ses ordres"])
	for f in g.alive:
		if g.influence_reason(me, f) == "":
			out.append(["Influence", "+1 palier %s · %d R" % [g.fname(f), g.infl_cost(me, f)], "influence",
				func(): _act("influence", [f]), true, "1 Action. Palier actuel : %d" % int(P.inf.get(f, 0))])
	return out


func _todo_move(p: int, ids: Array) -> void:
	_todo_close()
	_select_prov(p, true)
	sel_units.clear()
	for id in ids:
		sel_units[id] = true
	_begin_move()


func _todo_go(p: int) -> void:
	_todo_close()
	_select_prov(p, true)
	ctx.set_open(true)
	_refresh()


func _todo_hero(hid: int) -> void:
	_todo_close()
	_show_hero(hid)
	ctx.set_open(true)
	_refresh()


func _todo_toggle() -> void:
	if _todo_menu and is_instance_valid(_todo_menu):
		_todo_close()
	else:
		_todo_open()


func _todo_close() -> void:
	if _todo_menu and is_instance_valid(_todo_menu):
		_todo_menu.queue_free()
	_todo_menu = null


## Ouvre (ou reconstruit) le menu, au-dessus du bouton de fin du tour.
func _todo_open() -> void:
	var keep := _todo_menu != null and is_instance_valid(_todo_menu)
	_todo_close()
	if g == null or g.over or not _my_turn() or ai_running:
		return
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev):
		# un clic à côté ferme ; la molette ne ferme pas (et ne va pas à la carte dessous)
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_todo_close())
	ov_root.add_child(veil)
	_todo_menu = veil
	var card := PanelContainer.new()
	# opaque (même boîte que _card, sans l'opacité des panneaux) : rien ne transparaît dessous
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.CARD, 1.0), UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.GOLD, 1))
	card.custom_minimum_size = Vector2(TODO_W, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP   # un conteneur laisse passer : la molette remonterait au voile
	veil.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	card.add_child(v)
	var P: Dictionary = g.players[me]
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := _nowrap(_label("Actions possibles", "HeadingLabel"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := _icon_btn("close", "Fermer", "Échap ou clic à côté.")
	x.custom_minimum_size = Vector2(30, 30)
	x.pressed.connect(_todo_close)
	head.add_child(x)
	var left := "Reste %d Action%s · %d activation · %d R" % [P.acts, "s" if P.acts > 1 else "", P.activ, P.r]
	v.add_child(_nowrap(_label(left, "MutedLabel")))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	var items := _todo_items()
	var grp := ""
	for it in items:
		if it[0] != grp:
			grp = it[0]
			list.add_child(_label(grp.to_upper(), "SectionLabel"))
		var b := _obtn(it[1], it[2], _todo_pick.bind(it[3], it[4]), "", it[5] + ("\nClic : le faire tout de suite" if it[4] else "\nClic : y aller"), "FlatButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_color_override("font_color", UITheme.TEXT)
		if not it[4]:
			b.text += "  ›"
		list.add_child(b)
	if items.is_empty():
		list.add_child(_label("Plus rien à jouer ce tour.", "BodyLabel"))
		list.add_child(_btn("Fin du tour" + _kb_paren("end_turn"), func(): _todo_close(); _enter_end_turn(), "", "", "PrimaryButton"))
	var foot := _label("Les actions marquées › vous amènent sur place ; les autres se jouent d'un clic.", "MutedLabel")
	foot.custom_minimum_size = Vector2(TODO_W - 28, 0)
	v.add_child(foot)
	var vp := get_viewport_rect().size
	var place := func():
		var max_h: float = vp.y * 0.6
		sc.custom_minimum_size = Vector2(0, minf(list.get_combined_minimum_size().y, max_h))
		card.reset_size()
		var r := _rect(turn_btn)
		card.position = Vector2(clampf(r.end.x - card.size.x, 8, vp.x - card.size.x - 8), clampf(r.position.y - card.size.y - 8, TOP_H, vp.y - card.size.y - 8))
	UITheme.keep_fitted(card, place)
	place.call_deferred()
	if fx and not keep:
		fx.pop_in(card, 0.97, 0.12)


## Une ligne choisie : jouée tout de suite (le menu se met à jour et reste ouvert),
## ou le joueur est amené sur place (le menu se ferme, voir _todo_move…).
func _todo_pick(cb: Callable, direct: bool) -> void:
	cb.call()
	if direct:
		_refresh()   # le menu ouvert s'y reconstruit


## « Actions possibles » : ce que les *_reason() du moteur permettent encore ce tour,
## [libellé, Callable]. Au plus 5 lignes.
func _possible() -> Array:
	var out := []
	var cap := _my_capital()
	if cap >= 0 and g.provinces[cap].owner == me and GameData.RECRUITABLE.any(func(t): return g.recruit_reason(me, cap, t) == ""):
		out.append(["Recruter à %s" % g.provinces[cap].name, _select_prov.bind(cap, true), "recruit", "Recruter"])
	var ready: Array = g.units.filter(func(u): return g.ctrl(u.fac) == me and g.move_reason(me, [u.id], -1) == "")
	if not ready.is_empty():
		out.append(["%d compagnie(s) peuvent marcher (N)" % ready.size(), _next_ready, "move", "%d prête%s" % [ready.size(), "s" if ready.size() > 1 else ""]])
	var fights := []
	for pr in g.provinces:
		for t in g.battle_targets(me, pr.id):
			if g.battle_reason(me, pr.id, t) == "" and not fights.has(pr.id):
				fights.append(pr.id)
	if not fights.is_empty():
		out.append(["Bataille possible à %s%s" % [g.provinces[fights[0]].name, " (+%d)" % (fights.size() - 1) if fights.size() > 1 else ""], _select_prov.bind(fights[0], true), "attack", "Bataille" + (" ×%d" % fights.size() if fights.size() > 1 else "")])
	for h in g.heroes:
		if h.fac == me and g.quest_reason(me, h.id) == "":
			out.append(["Quête : %s" % h.name, _show_hero.bind(h.id), "quest", "Quête"])
			break
	if g.alive.keys().any(func(f): return g.influence_reason(me, f) == ""):
		out.append(["Influence possible" + _kb_paren("p_inf"), _open_pop.bind("inf"), "influence", "Influence"])
	return out.slice(0, 5)


func _fill_ctx() -> void:
	_clear(ctx_box)
	_clear(ctx_foot)
	_clear(ord_box)
	_fill_sel()
	if ord_box.get_child_count() == 0:
		var why := "Ce n'est pas votre tour." if not _my_turn() else "Choisissez une province où se trouvent vos compagnies, votre capitale ou un portrait de héros : les ordres possibles s'affichent ici."
		ord_box.add_child(_label(why, "MutedLabel"))


func _fill_sel() -> void:
	if ctx_kind == "recap":
		if not recap.is_empty() and _my_turn():
			ctx.title_lbl.text = "Depuis votre dernier tour"
			_fill_recap()
			return
		ctx_kind = "prov"
	if ctx_kind == "hero":
		var h: Dictionary = g.hero(ctx_hero)
		if not h.is_empty() and h.fac == me:
			ctx.title_lbl.text = "Héros · %s" % h.name
			_fill_hero(h)
			return
		ctx_kind = "prov"
	ctx.title_lbl.text = "Sélection"
	_fill_province()


func _unit_line(u: Dictionary) -> String:
	var ut: Dictionary = GameData.UNITS[u.type]
	var s := "%s  ·  Att %d  Déf %d" % [ut.s, ut.a, ut.d]
	if u.fac != me and g.ctrl(u.fac) == me:
		s += "  ·  allié %s" % g.fname(u.fac)
	if u.dis:
		s += "  ·  désorganisée"
	if g.ctrl(u.fac) == me:
		s += "  ·  %d/2 dépl." % u.moves
	return s


func _fill_province() -> void:
	var box := ctx_box
	if sel_prov < 0:
		box.add_child(_label("Cliquez sur une province de la carte.", "MutedLabel"))
		return
	var folded: bool = _steps_fold == 1 or (_steps_fold == -1 and g.turn > 1)
	if cfg.first_steps and g.turn <= 3 and _my_turn() and folded:
		# replié (par le joueur, ou d'office après le premier tour) : une ligne, la province d'abord
		box.add_child(_btn("Premiers pas ›", func(): _steps_fold = 0; _refresh(), "", "Déplier les gestes de base", "FlatButton"))
	elif cfg.first_steps and g.turn <= 3 and _my_turn():
		var fpc := PanelContainer.new()
		fpc.theme_type_variation = "ParchmentCard"
		box.add_child(fpc)
		var fs := VBoxContainer.new()
		fpc.add_child(fs)
		var fh := HBoxContainer.new()
		fs.add_child(fh)
		var ft := _label("Premiers pas", "ParchmentHeading")
		ft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fh.add_child(ft)
		var fold := _btn("▴", func(): _steps_fold = 1; _refresh(), "", "Replier « Premiers pas » (une ligne les rouvre)", "ParchmentButton")   # flèche seule : la colonne est étroite
		fold.focus_mode = Control.FOCUS_NONE
		fh.add_child(fold)
		fs.add_child(_label("1. %s : votre capitale. Recrutez plus bas dans cette colonne (la compagnie arrive au tour suivant).
2. Cochez des compagnies ici, cliquez sur « Déplacer » juste en dessous, puis sur une province en vert. %s : la prochaine compagnie qui peut marcher.
3. Un portrait de héros ouvre ses actions ; sa première action l'active.
4. %s : fin du tour. %s annule une action sans dé. Échap : menu (tutoriel complet)." % [_kb_any("home"), _kb_any("next_ready"), _kb_any("end_turn"), _kb_any("undo")], "ParchmentLabel"))
		var fr := HBoxContainer.new()
		fs.add_child(fr)
		fr.add_child(_wrap_btn(_btn("Compris, ne plus montrer", func(): _set_cfg("first_steps", false); _refresh(), "", "", "ParchmentButton")))
	var p: Dictionary = g.provinces[sel_prov]
	var reg: Dictionary = g.regions[p.region]
	var head := _card(box, Look.col(p.owner))
	_faction_title(head, p.owner, "%s%s" % [p.name, "  ·  capitale" if p.capital else ""])
	var st: String = g.status(sel_prov, me)
	head.add_child(_rich("Région %s  ·  [color=%s]%s[/color]  ·  %s  ·  %s" % [reg.name, _hex(_fc(p.owner)), g.fname(p.owner), _bbh(st, st), _bbh("rapporte", "r") + " " + Icons.res("R", "%d R" % p.inc)]))
	head.add_child(_rich(_owner_who(p.owner)))
	for q in g.quests:
		if q.kind == "prov" and not q.closed and q.prov == sel_prov:
			head.add_child(_label("Quête ici : il faut un %s et 2 actions de héros." % GameData.HERO_TYPES[q.req].n, "BodyLabel", UITheme.GOLD_HI))
	if g.ether_prov == sel_prov:
		head.add_child(_rich("[color=%s]Émanation d'Éther : un héros sur place peut, pour 1 action, gagner[/color] %s [color=%s]ou[/color] %s." % [_hex(UITheme.ETHER), Icons.res("R", "3 R"), _hex(UITheme.ETHER), Icons.res("palier", "+2 paliers")]))

	# compagnies et héros présents
	var here: Array = g.units_in(sel_prov)
	_section(box, "Compagnies")
	if here.is_empty():
		box.add_child(_label("Aucune.", "MutedLabel"))
	var mine := false
	for u in here:
		if g.ctrl(u.fac) == me:
			mine = true
			var cb := CheckBox.new()
			cb.text = _unit_line(u)
			_wrap_btn(cb)   # colonne étroite (20 % de la vue) : la ligne passe à la ligne
			cb.tooltip_text = _tip(u.type) + ("\n\n" + _tip("dis") if u.dis else "")
			cb.button_pressed = sel_units.has(u.id)
			cb.disabled = not _my_turn()
			cb.toggled.connect(func(on):
				if on: sel_units[u.id] = true
				else: sel_units.erase(u.id)
				_refresh())  # en déplacement, la portée suit la sélection
			box.add_child(cb)
		else:
			box.add_child(_hintify(_label("%s  ·  %s" % [g.fname(u.fac), _unit_line(u)], "BodyLabel", _fc(u.fac)), u.type))
	var own_here: Array = here.filter(func(u): return g.ctrl(u.fac) == me)
	if own_here.size() > 1 and _my_turn():
		var all_on := own_here.all(func(u): return sel_units.has(u.id))
		box.add_child(_btn("Tout décocher" if all_on else "Tout cocher", func():
			for u in own_here:
				if all_on: sel_units.erase(u.id)
				else: sel_units[u.id] = true
			_refresh(), "", "", "FlatButton"))
	var hs: Array = g.heroes_in(sel_prov)
	if not hs.is_empty():
		_section(box, "Héros")
		for h in hs:
			var line := "◆ %s  ·  %s  ·  Comb %d  ·  PV %d/%d" % [h.name, g.fname(h.fac), g.comb(h), h.pv, g.max_pv(h)]
			if h.fac == me:
				var b := _btn(line, _show_hero.bind(h.id), "", "Ouvrir sa fiche", "FlatButton")
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_wrap_btn(b)
				b.add_theme_color_override("font_color", _fc(h.fac))
				box.add_child(b)
			else:
				box.add_child(_hintify(_label(line, "BodyLabel", _fc(h.fac)), "comb"))
	if not _my_turn():
		return
	if not recap.is_empty():
		box.add_child(_btn("Résumé des autres maisons (%d)" % recap.size(), func(): ctx_kind = "recap"; _refresh(), "", "Ce que les autres maisons ont fait depuis votre dernier tour", "FlatButton"))

	# ordres et recrutement : sous la province, dans la même colonne ; les chances restent au-dessus
	var foot := ord_box
	if mine:
		_section(foot, "Ordres")
		var ids := sel_units.keys()
		var row := []
		if mode == "move":
			row.append(_obtn("Annuler le déplacement", "close", func(): _cancel_mode(); _refresh(), "", "Échap ou clic droit"))
		else:
			var r: String = g.move_reason(me, ids, -1)
			var left: int = g.move_budget_left()
			var txt := "Déplacer (%d)" % ids.size() + (" · 1 action" if g.move_needs_new_order(ids) else " · ordre en cours, reste %d" % left)
			row.append(_obtn(txt, "move", _begin_move, r, _tip("move"), "PrimaryButton" if r == "" else ""))
		var rt: Array = g.resupply_targets(me, sel_prov)
		if not rt.is_empty():
			row.append(_obtn("Ravitailler %d (%d R)" % [rt.size(), 2 * rt.size()], "supply", func(): _act("resupply", [sel_prov]); _refresh(), g.resupply_reason(me, sel_prov), _tip("supply")))
		for b in row:
			foot.add_child(b)
		_why(foot, row)
		if not g.battle_targets(me, sel_prov).is_empty():
			_section(foot, "Bataille")
			foot.add_child(_label("Engagées : %s." % ("les %d cochées" % sel_units.size() if not sel_units.is_empty() else "toutes vos compagnies ici (aucune n'est cochée)"), "MutedLabel"))
		for t in g.battle_targets(me, sel_prov):
			var od: Dictionary = g.battle_odds(me, sel_prov, sel_units.keys(), t)
			var att := _obtn("Attaquer %s  ·  %d %% de victoire" % [g.fname(t), od.win * 10], "attack", _attack.bind(t), g.battle_reason(me, sel_prov, t), "Les compagnies cochées sont engagées (toutes si aucune ne l'est).\n\n" + _odds_detail(od), "DangerButton")
			foot.add_child(att)
			_why(foot, [att])
			var ol := _label("Contre %s : %s · survol : le calcul" % [g.fname(t), _odds_text(od)], "MutedLabel")
			ol.tooltip_text = _odds_detail(od)
			ol.mouse_filter = Control.MOUSE_FILTER_STOP
			ol.mouse_default_cursor_shape = Control.CURSOR_HELP
			box.add_child(ol)
	if p.capital and p.owner == me:
		_section(foot, "Recruter · arrive au prochain tour")
		var rr := []
		for t in GameData.RECRUITABLE:
			var ut: Dictionary = GameData.UNITS[t]
			rr.append(_obtn("%s · %d R  (%d/%d en jeu)" % [ut.s, ut.c, g.count_type(me, t), g.type_limit(me, t)], "recruit", func(): _act("recruit", [sel_prov, t]); _refresh(), g.recruit_reason(me, sel_prov, t), "En jeu : %d/%d\n\n%s" % [g.count_type(me, t), g.type_limit(me, t), _tip(t)]))
		for b in rr:
			foot.add_child(b)
		_why(foot, rr)
		var pend: Array = g.players[me].pending
		if not pend.is_empty():
			box.add_child(_label("En route : " + ", ".join(pend.map(func(x): return GameData.UNITS[x.type].s)), "MutedLabel"))


## Début de mon tour : les entrées du journal des autres depuis la fin du précédent.
func _build_recap() -> void:
	recap = []
	for l in g.logs:
		if l == _recap_top:
			break
		if l.k in RECAP_SKIP or l.f == me:
			continue
		recap.push_front(l)
	_recap_top = null
	if recap.size() > 80:
		recap = recap.slice(recap.size() - 80)
	if recap.is_empty():
		return
	ctx_kind = "recap"
	if open_pop == "":
		ctx.set_open(true)
	else:
		_ctx_by_pop = true


func _recap_flash() -> Dictionary:
	var out := {}
	for l in recap:
		if l.p >= 0 and l.k in RECAP_SHOW:
			out[l.p] = Look.col(l.f) if l.f != "" else UITheme.GOLD
	return out


## Ligne du résumé : la carte se centre sur la province, le résumé reste ouvert.
func _recap_go(p: int) -> void:
	if p < 0:
		return
	map.focus(p)
	map.peek = p
	map.queue_redraw()


## Carte « Depuis votre dernier tour » : par maison, ce qu'elle a fait (compté), puis
## les faits marquants (clic : la province) ; en or, ce qui te touche.
func _fill_recap() -> void:
	var box := ctx_box
	var mine_name: String = g.fname(me)
	var houses: Array = g.order.filter(func(f): return f != me) + [""]
	for f in houses:
		var ls: Array = recap.filter(func(l): return l.f == f)
		if ls.is_empty():
			continue
		var n := {}
		for l in ls:
			n[l.k] = n.get(l.k, 0) + 1
		var parts := []
		for k in n:
			parts.append("%d %s" % [n[k], RECAP_NOUN.get(k, k)])
		var card := _card(box, Look.col(f) if f != "" else UITheme.GOLD)
		card.add_child(_label(g.fname(f) if f != "" else "Événements", "HeadingLabel", _fc(f) if f != "" else UITheme.GOLD_HI))
		card.add_child(_label(" · ".join(parts), "MutedLabel"))
		for l in ls:
			if not l.k in RECAP_SHOW and not mine_name in l.m:
				continue
			var b := _btn(l.m, _recap_go.bind(int(l.p)), "", "Clic : centre la carte sur la province" if l.p >= 0 else "", "FlatButton")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
			if mine_name in l.m:
				b.add_theme_color_override("font_color", UITheme.GOLD_HI)
			card.add_child(b)
	ctx_foot.add_child(_btn("Fermer le résumé", func(): ctx_kind = "prov"; _refresh(), "", "Le rouvrir : bouton en haut de la carte de la province", "FlatButton"))


## Chances lues dans game.battle_odds (jets sur 10, donc par pas de 10 %).
func _odds_text(od: Dictionary) -> String:
	var n: Dictionary = od.n
	var s := "Attaque %d contre Défense %d · victoire %d %% · statu quo %d %% · repli %d %%" % [od.A, od.Df, od.win * 10, od.draw * 10, od.lose * 10]
	if n.get(2, 0) > 0:
		s += " (dont perte d'une compagnie %d %%)" % (n[2] * 10)
	if n.get(10, 0) > 0:
		s += " · l'ennemi perd une compagnie %d %%" % (n[10] * 10)
	if od.att_dis > 0 and od.lose > 0:
		s += " · en cas de repli, %d compagnie(s) désorganisée(s) détruite(s)" % od.att_dis
	if od.def_dis > 0 and od.win > 0:
		s += " · en cas de victoire, %d compagnie(s) ennemie(s) détruite(s)" % od.def_dis
	return s


## Comment le pourcentage d'une bataille est obtenu : forces détaillées, jets du D10 par issue.
func _odds_detail(od: Dictionary) -> String:
	var side := func(list: Array, hero: Array, total: int, what: String) -> String:
		var by := {}
		for u in list:
			by[u[0]] = by.get(u[0], 0) + 1
		var parts := []
		for t in by:
			parts.append("%s%s %d" % ["%d × " % by[t] if by[t] > 1 else "", GameData.UNITS[t].s, by[t] * GameData.UNITS[t][what]])
		if hero[2] > 0:
			parts.append("héros %s (%s) +%d" % [hero[0], GameData.HERO_TYPES[hero[1]].n, hero[2]])
		return "%d = %s" % [total, " + ".join(parts) if not parts.is_empty() else "aucune compagnie"]
	var span := func(rolls: Array) -> String:
		if rolls.is_empty():
			return "aucun jet"
		return ("jet %d" % rolls[0]) if rolls.size() == 1 else "jets %d à %d" % [rolls[0], rolls[-1]]
	var d: int = od.A - od.Df
	var r: Dictionary = od.get("rolls", {})
	var lines := [
		"Calcul : 1D10 + Attaque − Défense, lu sur la table des batailles (sous 2 : 2 ; au-dessus de 10 : 10).",
		"Attaque " + side.call(od.get("att", []), od.get("att_hero", ["", "", 0]), od.A, "a"),
		"Défense " + side.call(od.get("def", []), od.get("def_hero", ["", "", 0]), od.Df, "d"),
		"Écart %+d : le D10 (1 à 10) donne un résultat de %d à %d." % [d, 1 + d, 10 + d],
		"• Victoire (7 à 10) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("win", [])), od.win, od.win * 10],
		"• Statu quo (5 et 6) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("draw", [])), od.draw, od.draw * 10],
		"• Repli ou défaite (2 à 4) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("lose", [])), od.lose, od.lose * 10],
		"Chaque face du D10 vaut 10 %."]
	return "\n".join(lines)


## Comment le pourcentage d'un duel est obtenu : les 36 paires de D6.
func _duel_detail(hid: int, tid: int) -> String:
	var od: Dictionary = g.duel_odds(hid, tid)
	var cb := func(x: Dictionary) -> String:
		return "%s : Combativité %d (%s %d%s)" % [x.name, g.comb(x), GameData.HERO_TYPES[x.type].n, GameData.HERO_TYPES[x.type].c, (" + %d de quête" % x.cb) if x.cb > 0 else ""]
	var pc := func(x: int) -> String: return "%d sur 36 = %d %%" % [x, roundi(x * 100.0 / 36.0)]
	return "\n".join([
		"Calcul : chaque héros lance 1D6 + sa Combativité ; on compte les 36 paires de dés possibles.",
		cb.call(g.hero(hid)), cb.call(g.hero(tid)),
		"• Gagner (vous menez de 4 ou plus) : %s, dont de 7 ou plus (−2 PV et recul adverse) %s" % [pc.call(od.win1 + od.win2), pc.call(od.win2)],
		"• Écart de 0 à 3 (−1 PV chacun) : %s" % pc.call(od.both),
		"• Perdre (il mène de 4 ou plus) : %s, dont de 7 ou plus %s" % [pc.call(od.lose1 + od.lose2), pc.call(od.lose2)]])


func _duel_text(hid: int, tid: int) -> String:
	var o: Dictionary = g.duel_odds(hid, tid)
	var pc := func(x: int) -> int: return roundi(x * 100.0 / 36.0)
	return "Gagner %d %% (dont adversaire −2 PV et recul %d %%) · les deux −1 PV %d %% · perdre %d %% (dont −2 PV %d %%)" % [pc.call(o.win1 + o.win2), pc.call(o.win2), pc.call(o.both), pc.call(o.lose1 + o.lose2), pc.call(o.lose2)]


func _begin_move() -> void:
	if not _act("start_move"):
		return
	mode = "move"
	_refresh()


## Attaquer : on choisit d'abord les compagnies engagées (cochées d'office : celles déjà
## cochées dans la province, sinon toutes), avec les chances recalculées à chaque case.
## Une seule compagnie sur place : pas de question.
func _attack(t: String) -> void:
	var p := sel_prov
	var own: Array = g.units_in(p).filter(func(u): return g.ctrl(u.fac) == me)
	if own.size() <= 1:
		_do_attack(p, [], t)
		return
	var picked := {}
	for u in own:
		if sel_units.is_empty() or sel_units.has(u.id):
			picked[u.id] = true
	var d := ConfirmationDialog.new()
	d.title = "Bataille à %s contre %s" % [g.provinces[p].name, g.fname(t)]
	d.ok_button_text = "Attaquer"
	d.cancel_button_text = "Annuler"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	d.add_child(v)
	var intro := _label("Quelles compagnies engagez-vous ? Celles qui restent hors de la bataille ne risquent rien.", "BodyLabel")
	intro.custom_minimum_size = Vector2(520, 0)
	v.add_child(intro)
	var odds := _rich("")
	odds.custom_minimum_size = Vector2(520, 0)
	var foes: Array = g.units_in(p).filter(func(u): return g.ctrl(u.fac) == t)
	var upd := func():
		var ids: Array = picked.keys()
		d.get_ok_button().disabled = ids.is_empty()
		if ids.is_empty():
			odds.text = "[color=%s]Cochez au moins une compagnie.[/color]" % _hex(UITheme.DANGER)
			return
		var od: Dictionary = g.battle_odds(me, p, ids, t)
		odds.text = "[b]Victoire %d %%[/b] · statu quo %d %% · repli %d %%\n[color=%s]%s[/color]" % [od.win * 10, od.draw * 10, od.lose * 10, _hex(UITheme.MUTED), _odds_detail(od).replace("[", "[lb]")]
	for u in own:
		var cb := CheckBox.new()
		cb.text = _unit_line(u)
		cb.button_pressed = picked.has(u.id)
		cb.toggled.connect(func(on):
			if on:
				picked[u.id] = true
			else:
				picked.erase(u.id)
			upd.call())
		v.add_child(cb)
	v.add_child(_label("En face : " + ", ".join(foes.map(func(u): return "%s (Déf %d)" % [GameData.UNITS[u.type].s, GameData.UNITS[u.type].d])), "MutedLabel"))
	v.add_child(odds)
	upd.call()
	ov_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		if g != null and not picked.is_empty():
			_do_attack(p, picked.keys(), t))
	d.canceled.connect(d.queue_free)
	d.popup_centered(Vector2i(580, 0))
	# hauteur juste : le texte riche ne la connaît qu'après une mise en page
	(func(): if is_instance_valid(d): d.reset_size(); d.move_to_center()).call_deferred()


func _do_attack(p: int, ids: Array, t: String) -> void:
	_act("battle", [p, ids, t])
	sel_units.clear()
	_refresh()


func _on_province(id: int) -> void:
	if net_wait:
		return  # client : l'état de l'hôte n'est pas encore revenu
	if mode == "mj_place":
		mode = ""
		sel_prov = id
		_mj("mj_edit", ["move_unit" if mj_place.kind == "unit" else "move_hero", [mj_place.id, id]])
		_open_pop("mj")
		return
	if mode == "move" and map.reach.has(id):
		var ids := sel_units.keys()
		if _act("move_units", [ids, id]):
			mode = ""
			sel_prov = id
			sel_units.clear()
			for u in ids:
				sel_units[u] = true
		_refresh()
		return
	if mode == "hero_move" and map.reach.has(id):
		_act("hero_move", [mode_hero, id])
		mode = ""
		sel_prov = id
		_refresh()  # la fiche du héros reste ouverte : il lui reste peut-être une action
		return
	if mode in ["move", "hero_move"] and id != sel_prov and id >= 0:
		# hors de portée : on le dit, l'ordre reste ouvert
		sfx.play("error")
		_snack("%s est hors de portée : seules les provinces en surbrillance sont atteignables. Clic droit ou Échap : annuler." % g.provinces[id].name, "warn")
		return
	_close_pop()
	_select_prov(id, false)


## Survol d'une province : chances de bataille si tes compagnies y côtoient
## l'ennemi (les cochées si c'est la province choisie, sinon toutes).
func _on_map_hover(id: int) -> void:
	if g == null or id < 0 or mode != "":
		map.tooltip_text = ""
		return
	var p: Dictionary = g.provinces[id]
	var lines := [p.name]
	for q in g.quests:   # le cercle doré de la carte : ce qu'il demande
		if q.kind == "prov" and not q.closed and q.prov == id:
			var by: Array = q.done.map(func(f): return g.fname(f))
			lines.append("Quête (cercle doré) : un %s doit venir ici et y faire 2 actions de héros. 1er : +3 Prestige, 2e : +2.%s" % [
				GameData.HERO_TYPES[q.req].n, ("\n  Déjà faite par " + ", ".join(by) + ".") if not by.is_empty() else ""])
	if g.ether_prov == id:
		lines.append("Émanation d'Éther (cercle violet) : un de vos héros présent ici peut y puiser, une fois par partie : +3 R ou +2 paliers auprès d'une maison neutre.")
	var ids: Array = sel_units.keys() if id == sel_prov else []
	for t in g.battle_targets(me, id):
		var od: Dictionary = g.battle_odds(me, id, ids, t)
		lines.append("Attaquer %s : %d %% de victoire · statu quo %d %% · repli %d %%\n  Attaque %d contre Défense %d : 1D10 %+d, chaque face vaut 10 %% (détail au survol du bouton Attaquer)" % [g.fname(t), od.win * 10, od.draw * 10, od.lose * 10, od.A, od.Df, od.A - od.Df])
	map.tooltip_text = "
".join(lines) if lines.size() > 1 else ""


## Quitte le mode déplacement (l'Action est rendue si rien n'a bougé).
func _cancel_mode() -> void:
	if mode == "move":
		_act("close_orders")
	mode = ""


## Échap / clic droit : ferme la fenêtre centrale, sinon accélère l'ordinateur,
## sinon annule le déplacement en cours.
func _cancel() -> void:
	if open_pop != "":
		_close_pop()
		return
	if ai_running:
		ai_fast = true
		return
	if mode != "":
		_cancel_mode()
		_refresh()


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE:   # menu, ou fermer ce qui est ouvert (voir _escape)
		_escape()
		get_viewport().set_input_as_handled()
		return
	if _kb_capture != "":
		return   # Échap seul annule la capture (traitée dans _input)
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return   # on écrit : pas de raccourci
	if _run_action(Keybinds.find(k)):
		get_viewport().set_input_as_handled()


## Raccourcis liés à un bouton de souris : clic gauche et droit seulement là où
## l'interface ne les a pas pris (les autres boutons dans _input, avant elle).
func _unhandled_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or _kb_capture != "" or mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if _run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()


## Joue l'action id (scripts/app/keybinds.gd) ; faux si elle ne fait rien ici.
func _run_action(id: String) -> bool:
	if id == "" or menu.is_open() or saves_menu.is_open():
		return false
	if g == null:   # mise en place : règles, paramètres, sons
		match id:
			"p_rules":
				if rules_panel:
					rules_panel.set_open(not rules_panel.visible)
			"p_settings":
				if settings_panel:
					settings_panel.set_open(not settings_panel.visible)
			"p_keys":
				if keys_panel:
					keys_panel.set_open(not keys_panel.visible)
			"mute":
				_toggle_mute()
			"mute_music":
				_toggle_music()
			_:
				return false
		return true
	match id:
		"end_turn":
			if not turn_btn.disabled and not end_dlg.visible and not dlg.visible:
				_enter_end_turn()
		"p_ctx":
			_set_panel("ctx", not ctx.visible)
		"p_heroes":
			_set_panel("heroes", not heroes_hud.visible)
		"p_journal":
			_set_panel("journal", not journal_hud.visible)
		"p_inf":
			_toggle_pop("inf")
		"p_info":
			_toggle_pop("info")
		"p_stats":
			_toggle_pop("stats")
		"p_rules":
			_toggle_pop("rules")
		"mute":
			_toggle_mute()
		"mute_music":
			_toggle_music()
		"p_mj":
			if is_mj:
				_toggle_pop("mj")
		"p_settings":
			_toggle_pop("settings")
		"p_keys":
			_toggle_pop("keys")
		"hide":
			layer.visible = not layer.visible
			_sync_dock()
		"next_ready":
			_next_ready()
		"todo":
			_todo_toggle()
		"next_prov", "prev_prov", "next_prov_all", "prev_prov_all":
			_step_prov(1 if id.begins_with("next") else -1, id.ends_with("_all"))
		"undo":
			_undo()
		_:
			return map != null and map.key_action(id)
	return true


## Page suivante / précédente : choisit la province suivante où tu as quelque chose
## (tes provinces et celles où sont tes compagnies ou héros) ; Maj : toutes les provinces.
## La carte se centre dessus : on joue la carte au clavier.
func _step_prov(dir: int, everything: bool) -> void:
	if g == null or mode != "":
		return
	var ids := []
	for p in g.provinces:
		if everything or p.owner == me or not g.units_in(p.id).filter(func(u): return g.ctrl(u.fac) == me).is_empty() \
				or g.heroes_in(p.id).any(func(h): return h.fac == me):
			ids.append(p.id)
	if ids.is_empty():
		return
	ids.sort()
	var i := ids.find(sel_prov)
	var nxt: int = ids[0] if i < 0 and dir > 0 else (ids[-1] if i < 0 else ids[posmod(i + dir, ids.size())])
	_close_pop()
	_select_prov(nxt, true)


## N : province suivante (après celle choisie) où une de mes compagnies peut encore marcher.
func _next_ready() -> void:
	if not _my_turn() or ai_running or mode != "":
		return
	var ps := {}
	for u in g.units:
		if g.ctrl(u.fac) == me and g.move_reason(me, [u.id], -1) == "":
			ps[u.prov] = true
	if ps.is_empty():
		_snack("Aucune compagnie ne peut encore marcher ce tour.", "info")
		return
	var ids: Array = ps.keys()
	ids.sort()
	var nxt: int = ids[0]
	for p in ids:
		if p > sel_prov:
			nxt = p
			break
	_close_pop()
	_select_prov(nxt, true)


## Prix d'une action du héros, ajouté au texte du bouton.
func _hero_tag(hid: int, need: int) -> String:
	match g.hero_cost(me, hid):
		"action":
			return "  ·  %d action%s" % [need, "s" if need > 1 else ""]
		"free":
			return ""   # activation gratuite : rien à ajouter au bouton (l'Influence a son prix en R)
	return "  ·  l'active (1 Action)"


## Ce que coûtera la prochaine action du héros, en une phrase.
func _hero_cost_line(hid: int) -> String:
	var P: Dictionary = g.players[me]
	var other := ""
	if g.active_hero >= 0 and g.active_hero != hid and g.hap > 0:
		other = " Cela termine l'activation de %s." % g.hero(g.active_hero).name
	match g.hero_cost(me, hid):
		"action":
			return "Activé : %d action%s de héros restante%s." % [g.hap, "s" if g.hap > 1 else "", "s" if g.hap > 1 else ""]
		"free":
			return "Sa première action l'active : activation gratuite (%d restante), puis 2 actions de suite.%s" % [P.activ, other]
	var r: String = g.activate_reason(me, hid)
	if r != "":
		return r
	return "Sa première action l'active contre 1 Action d'Autorité, puis 2 actions de suite.%s" % other


## Fiche d'un héros du joueur. Pas d'étape « Activer » : sa première action
## l'active d'elle-même (game.gd), chaque bouton dit son prix.
func _fill_hero(h: Dictionary) -> void:
	var box := ctx_box
	var hid: int = h.id
	var act: bool = g.active_hero == hid and g.hap > 0
	var card := _card(box, UITheme.GOLD if act else Look.col(me))
	var top := HBoxContainer.new()
	card.add_child(top)
	var nm := _label(h.name, "TitleLabel", UITheme.GOLD_HI if act else UITheme.TEXT)   # passe à la ligne : colonne étroite
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	if act:
		card.add_child(_label("ACTIVÉ · %d action(s)" % g.hap, "SectionLabel", UITheme.GOLD_HI))
	card.add_child(_rich("%s · %s · %s · %s · à %s" % [GameData.HERO_TYPES[h.type].tal, _bbh("Comb %d" % g.comb(h), "comb"), _bbh("PV %d/%d" % [h.pv, g.max_pv(h)], "pv"), _bbh("bonus %d/3" % (h.cb + h.pb), "bonus"), g.provinces[h.prov].name]))
	if _my_turn():
		var obox := ord_box
		_section(obox, "Actions du héros")
		obox.add_child(_label(_hero_cost_line(hid), "MutedLabel", UITheme.GOLD_HI if act else null))
		var row := VBoxContainer.new()
		obox.add_child(row)
		var tag := _hero_tag(hid, 1)
		row.add_child(_obtn("Se déplacer" + tag, "move", func(): mode = "hero_move"; mode_hero = hid; map.focus(h.prov, map.SEL_ZOOM); _refresh(), g.hero_move_reason(me, hid, -1), "1er déplacement : 3 provinces, puis 2. Choisissez la destination sur la carte."))
		if not g.quest_here(h).is_empty():
			var qr: String = g.quest_reason(me, hid)
			var qtag := _hero_tag(hid, 2)
			row.add_child(_obtn("Quête +1 Comb" + qtag, "quest", func(): _act("do_quest", [hid, "cb"]); _refresh(), qr, "La quête prend les 2 actions d'une activation."))
			row.add_child(_obtn("Quête +1 PV" + qtag, "quest", func(): _act("do_quest", [hid, "pv"]); _refresh(), qr, "La quête prend les 2 actions d'une activation."))
		else:
			row.add_child(_obtn("Quête", "quest", func(): pass, g.quest_reason(me, hid)))
		var at_cap := false
		for f in g.alive:
			if g.alive[f] and g.capital_of(f) == h.prov:
				at_cap = true
				row.add_child(_obtn("Influence %s (%d R)%s" % [g.fname(f), g.infl_cost(me, f), tag], "influence", func(): _act("influence", [f, hid]); _refresh(), g.influence_reason(me, f, hid)))
		if not at_cap:
			# la capitale neutre la plus proche : la raison du moteur dit où aller
			var dm: Dictionary = g.dist_map(h.prov)
			var near := ""
			for f in g.alive:
				if g.alive[f] and (near == "" or dm.get(g.capital_of(f), 99) < dm.get(g.capital_of(near), 99)):
					near = f
			if near != "":
				row.add_child(_obtn("Influence", "influence", func(): pass, g.influence_reason(me, near, hid)))
		if g.ether_prov >= 0 and g.ether_prov != h.prov:
			row.add_child(_obtn("Éther", "ether", func(): pass, g.ether_reason(me, hid)))
		if g.duel_targets(h).is_empty():
			row.add_child(_obtn("Duel", "duel", func(): pass, g.duel_reason(me, hid, -1, false)))
		if g.ether_prov == h.prov:
			row.add_child(_obtn("Éther : 3 R" + tag, "ether", func(): _act("ether", [hid, "r"]); _refresh(), g.ether_reason(me, hid)))
			for f in g.alive:   # les maisons que le moteur accepte (ether_reason) ; Influence au maximum : sans objet
				if g.ether_reason(me, hid, f) == "" and g.players[me].inf[f] < 10:
					row.add_child(_obtn("Éther : +2 %s%s" % [g.fname(f), tag], "ether", func(): _act("ether", [hid, f]); _refresh(), ""))
		for o in g.duel_targets(h):
			row.add_child(_obtn("Duel : %s (Comb %d)%s" % [o.name, g.comb(o), tag], "duel", func(): _act("duel", [hid, o.id, false]); _refresh(), g.duel_reason(me, hid, o.id, false), "Chacun lance 1D6 + Combativité. Écart de 0 à 3 : −1 PV chacun ; de 4 à 6 : −1 PV au perdant ; 7 ou plus : −2 PV au perdant, qui recule.\n\n" + _duel_detail(hid, o.id), "DangerButton"))
			if h.type == "cha":
				row.add_child(_obtn("Défi gratuit : %s" % o.name, "duel", func(): _act("duel", [hid, o.id, true]); _refresh(), g.duel_reason(me, hid, o.id, true), "1 duel gratuit par tour, sans activation.", "DangerButton"))
		if act:
			row.add_child(_obtn("Terminer l'activation", "check", func(): _act("close_orders"); mode = ""; _refresh(), "", "Rend la main sans utiliser l'action qui reste", "FlatButton"))
		_why(obox, row.get_children())
		for o in g.duel_targets(h):
			var dl := _label("Contre %s : %s · survol : le calcul" % [o.name, _duel_text(hid, o.id)], "MutedLabel")
			dl.tooltip_text = _duel_detail(hid, o.id)
			dl.mouse_filter = Control.MOUSE_FILTER_STOP
			dl.mouse_default_cursor_shape = Control.CURSOR_HELP
			box.add_child(dl)
	box.add_child(_label("1 activation gratuite par tour, +1 contre une Action d'Autorité. Une activation donne 2 actions de héros à la suite ; toute autre action la termine.", "MutedLabel"))
	box.add_child(_wrap_btn(_btn("Voir la province (%s)" % g.provinces[h.prov].name, _select_prov.bind(h.prov, true), "", "", "FlatButton")))


func _fill_influence() -> void:
	_clear(inf_box)
	inf_box.add_child(_rich("[color=%s]%s[/color]" % [_hex(UITheme.MUTED), Icons.rich("Palier : 2 R (1–5), 3 R (6–10), −1 R avec votre Diplomate dans leur capitale. Neutres : 3 = compagnie offerte, 5 = alliance (+3 Prestige), 10 = intégration. Curie : 3 = passage, 5+ = Dhuir de la Curie, 10 = alliance sacrée.")]))
	var P: Dictionary = g.players[me]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	inf_box.add_child(grid)
	var fallen := []
	for f in g.alive:
		if not g.alive[f]:
			fallen.append(f)
			continue
		var n: int = P.inf[f]
		var ally: String = g.allies[f]
		var st := "votre alliée" if ally == me else ("alliée à %s" % g.fname(ally) if ally != "" else "indépendante")
		var card := _card(grid, Look.col(f))
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		card.add_child(top)
		var nm := _nowrap(_label(g.fname(f), "HeadingLabel", _fc(f)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		top.add_child(_nowrap(_label(st, "MutedLabel", UITheme.SUCCESS if ally == me else null)))
		# barre : ton palier, crans 3 · 5 · 10, et les autres maisons (triangles)
		var rivals := []
		for pid in g.order:
			if pid != me and g.players[pid].inf.get(f, 0) > 0:
				rivals.append([g.players[pid].inf[f], Look.col(pid), g.fname(pid)])
		var bar := InfBar.new()
		bar.n = n
		bar.fill = Look.col(f)
		bar.rivals = rivals
		bar.custom_minimum_size = Vector2(0, 22)
		bar.tooltip_text = "Votre palier : %d / 10" % n + "".join(rivals.map(func(r): return "
%s : %d" % [r[2], r[0]]))
		card.add_child(bar)
		var txt := "%d / 10" % n
		var star := TextureRect.new()   # palier : l'étoile de l'Influence, comme dans le journal
		star.texture = Icons.tex("influence_fill", 16, Icons.res_col("palier"))
		star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if not rivals.is_empty():
			rivals.sort_custom(func(x, y): return x[0] > y[0])
			txt += "  ·  " + ", ".join(rivals.map(func(r): return "%s %d" % [r[2], r[0]]))
		var lead: bool = not rivals.is_empty() and rivals[0][0] > n
		var tr := HBoxContainer.new()
		tr.add_theme_constant_override("separation", UITheme.SP_1)
		card.add_child(tr)
		star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # en face de la première ligne
		tr.add_child(star)
		var pl := _label(txt, "MutedLabel", UITheme.DANGER if lead and rivals[0][0] >= 4 else null)
		pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # sans largeur, le texte se coupait lettre par lettre
		pl.custom_minimum_size.x = 120
		tr.add_child(_hintify(pl, "palier"))
		if not _my_turn():
			continue
		var row := _flow()
		card.add_child(row)
		row.add_child(_btn("+1 palier (%d R)" % g.infl_cost(me, f), func(): _act("influence", [f]); _refresh(), g.influence_reason(me, f)))
		if ally == me and g.kind(f) == "neutral":
			row.add_child(_btn("Lever", func(): _act("levy", [f]); _refresh(), g.levy_reason(me, f), "1 action + 1 palier : la maison recrute 1 Clan Dhuir dans sa capitale."))
		if f == "curie" and n >= 5:
			row.add_child(_btn("Dhuir Curie", func(): _act("curie_dhuir"); _refresh(), g.curie_reason(me), "1 action + 3 paliers : un Dhuir de la Curie dans votre capitale, qui vous appartient."))
		_why(card, row.get_children())
	if not fallen.is_empty():
		inf_box.add_child(_label("Tombées : " + ", ".join(fallen.map(func(f): return g.fname(f))), "MutedLabel"))
	inf_box.add_child(_label("Crans : 3 · 5 · 10. Triangles : paliers des autres maisons ; en rouge, une rivale vous devance.", "MutedLabel"))


## Barre d'Influence : remplissage jusqu'à mon palier, crans aux paliers clés,
## un triangle par maison rivale à son palier.
## Graphique de fin de partie : une ligne de Prestige par maison, tour par tour
## (game.pr_hist) ; la tienne plus épaisse, avec un point à chaque tour.
class PrChart extends Control:
	var series: Array = []   # [valeurs, couleur, est-ce moi, nom]

	func _draw() -> void:
		var top := 0
		var n := 0
		for s in series:
			for v in s[0]:
				top = maxi(top, int(v))
			n = maxi(n, s[0].size())
		if n < 2:
			return
		top = maxi(top, 1)
		var pad := Vector2(34, 10)
		var w: float = size.x - pad.x - 8
		var h: float = size.y - pad.y - 22
		var font := get_theme_default_font()
		draw_rect(Rect2(pad.x, pad.y, w, h), UITheme.SUNKEN)
		for k in 5:   # graduations du Prestige
			var val := roundi(top * k / 4.0)
			var y := pad.y + h - h * val / float(top)
			draw_line(Vector2(pad.x, y), Vector2(pad.x + w, y), Color(UITheme.BORDER, 0.6), 1.0)
			draw_string(font, Vector2(0, y + 5), str(val), HORIZONTAL_ALIGNMENT_RIGHT, pad.x - 6, 12, UITheme.FAINT)
		for t in range(0, n, maxi(1, n / 10)):   # tours sur l'axe du bas
			var x := pad.x + w * t / float(n - 1)
			# point t : Prestige au début du tour t + 1 ; le dernier : à la fin de la partie
			draw_string(font, Vector2(x - 14, pad.y + h + 16), "Fin" if t == n - 1 else "T%d" % (t + 1), HORIZONTAL_ALIGNMENT_CENTER, 28, 12, UITheme.FAINT)
		for s in series:
			var pts := PackedVector2Array()
			for i in s[0].size():
				pts.append(Vector2(pad.x + w * i / float(n - 1), pad.y + h - h * float(s[0][i]) / top))
			if pts.size() >= 2:
				draw_polyline(pts, s[1], 3.5 if s[2] else 2.0, true)
			if s[2]:
				for q in pts:
					draw_circle(q, 3.0, s[1])


class InfBar extends Control:
	var n := 0
	var fill := Color.WHITE
	var rivals: Array = []   # [palier, couleur, nom]

	func _draw() -> void:
		var y0 := 4.0
		var h := 10.0
		var w := size.x
		draw_rect(Rect2(0, y0, w, h), UITheme.SUNKEN)
		draw_rect(Rect2(0, y0, w * n / 10.0, h), fill)
		draw_rect(Rect2(0, y0, w, h), UITheme.BORDER, false, 1.0)
		for k in [3, 5, 10]:
			var x: float = w * k / 10.0 - (1.0 if k == 10 else 0.0)
			draw_line(Vector2(x, y0 - 3), Vector2(x, y0 + h + 3), UITheme.TEXT, 2.0)
		var seen := {}
		for r in rivals:
			var x: float = w * r[0] / 10.0
			var dy: float = seen.get(r[0], 0) * 6.0
			seen[r[0]] = seen.get(r[0], 0) + 1
			var tip := Vector2(clampf(x, 5, w - 5), y0 + h + 1 + dy)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, 7), tip + Vector2(5, 7)]), r[1])
			draw_polyline(PackedVector2Array([tip, tip + Vector2(-5, 7), tip + Vector2(5, 7), tip]), UITheme.BG, 1.0)


## Fin de partie : vainqueur et raison, classement, moments clés, nouvelle partie.
func _fill_end_screen() -> void:
	_clear(end_box)
	var won: bool = g.winner == me
	var head := _card(end_box, UITheme.GOLD)
	head.add_child(_label(("Victoire ! " if won else "") + "%s monte sur le trône d'Almyr." % g.fname(g.winner), "TitleLabel", UITheme.GOLD_HI if won else _fc(g.winner)))
	if end_text != "":
		head.add_child(_label(end_text, "BodyLabel"))
	_section(end_box, "Classement")
	_house_table(end_box)
	if not g.pr_hist.is_empty():
		_section(end_box, "Prestige tour par tour")
		var ch := PrChart.new()
		ch.series = []
		for pid in g.order:
			ch.series.append([g.pr_hist.get(pid, []), Look.col(pid), pid == me, g.fname(pid)])
		ch.custom_minimum_size = Vector2(0, 200)
		ch.tooltip_text = "
".join(g.order.map(func(pid): return "%s : %s" % [g.fname(pid), " · ".join(g.pr_hist.get(pid, []).map(func(x): return str(x)))]))
		end_box.add_child(ch)
	_section(end_box, "Moments clés")
	var keys: Array = g.logs.filter(func(l): return l.k in ["conquest", "end"] or (l.k in ["battle", "duel"] and g.fname(me) in l.m))
	keys = keys.slice(0, 14)
	keys.reverse()
	if keys.is_empty():
		end_box.add_child(_label("Aucune conquête.", "MutedLabel"))
	for l in keys:
		var b := _btn("T%d  %s" % [l.t, l.m], _recap_go.bind(int(l.p)), "", "Clic : la province sur la carte" if l.p >= 0 else "", "FlatButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		if l.f != "":
			b.add_theme_color_override("font_color", _fc(l.f))
		end_box.add_child(b)
	var row := _flow()
	end_box.add_child(row)
	row.add_child(_btn("Nouvelle partie", _on_turn_btn, "", "", "PrimaryButton"))
	row.add_child(_btn("Statistiques", _open_pop.bind("stats"), "", "Courbes de chaque statistique, comparaison, bilan des combats" + _kb_paren("p_stats"), "FlatButton"))
	row.add_child(_btn("Voir la carte", _close_pop, "", "Rouvrir : bouton « Nouvelle partie » en bas à droite, ou P pour la Partie", "FlatButton"))


## Tableau des maisons (Partie, fin de partie) : rang au Prestige, toi en or.
func _house_table(box: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for h in [["Maison", ""], ["Prestige", "pr"], ["Capitales", "cap"], ["Pour gagner", "cap"], ["Compagnies", ""], ["Richesses", "r"]]:
		var hl := _nowrap(_label(h[0], "SectionLabel"))
		grid.add_child(_hintify(hl, h[1]) if h[1] != "" else hl)
	var ranked: Array = g.order.duplicate()
	ranked.sort_custom(func(a, b): return g.players[a].pr > g.players[b].pr)
	var top_pr: int = g.players[ranked[0]].pr if not ranked.is_empty() else 0
	for pid in ranked:
		var Q: Dictionary = g.players[pid]
		var you: bool = pid == me
		var first: bool = Q.pr == top_pr
		var nm := _nowrap(_label(("▶ " if you else "") + g.fname(pid) + (" (vous)" if you else "") + ("  ★" if first else ""), "HeadingLabel" if you else "BodyLabel", _fc(pid)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if first:
			nm.tooltip_text = "En tête au Prestige"
		grid.add_child(nm)
		var need: int = maxi(0, GameData.CAPITAL_MAJORITY - g.capitals_for_victory(pid))
		var vals := [Q.pr, g.capitals_for_victory(pid), "%d capitale(s)" % need, g.own_units(pid).size(), "%d R" % Q.r]
		for i in vals.size():
			var col = UITheme.GOLD_HI if you else null
			if i == 2 and need <= 2 and not you:
				col = UITheme.DANGER   # proche de la victoire militaire
			elif i == 0:
				col = Icons.res_col("Prestige")
			elif i == 4:
				col = Icons.res_col("R")
			grid.add_child(_nowrap(_label(str(vals[i]), "BodyLabel", col)))


func _fill_info() -> void:
	_clear(info_box)
	_section(info_box, "Sauvegarde")
	if net.role == "client":
		info_box.add_child(_label("L'hôte enregistre la partie à chaque tour ; vous en recevez une copie pour pouvoir la reprendre vous-même.", "MutedLabel"))
	else:
		var sv := _btn("Sauvegarder maintenant", func():
			var err := _save_game()
			_toast({"title": "Sauvegarde", "text": err if err != "" else "Partie enregistrée%s." % (" ; chaque joueur en a reçu une copie" if net.in_game else ""), "kind": "info", "prov": -1}),
			"", "La partie s'enregistre aussi d'elle-même à chaque tour.")
		info_box.add_child(sv)
	_section(info_box, "Maisons")
	_house_table(info_box)

	_section(info_box, "Quêtes")
	if g.quests.filter(func(q): return not q.closed).is_empty():
		info_box.add_child(_label("Aucune quête en cours. Une nouvelle tous les 3 tours.", "MutedLabel"))
	for q in g.quests:
		if q.closed:
			continue
		if q.kind == "prov":
			var b := _btn("%s · pour un %s · retirée T%d · réussie par : %s" % [g.provinces[q.prov].name, GameData.HERO_TYPES[q.req].n, q.ann + 4, ", ".join(q.done.map(func(x): return g.fname(x))) if not q.done.is_empty() else "personne"],
				func(): _close_pop(); _select_prov(q.prov, true), "", "Voir sur la carte", "FlatButton")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_color_override("font_color", UITheme.GOLD_HI)
			info_box.add_child(b)
		else:
			info_box.add_child(_label("Duel : le premier héros qui gagne un duel prend +2 Prestige (retirée T%d)." % (q.ann + 4), "BodyLabel", UITheme.GOLD_HI))

	_section(info_box, "Événements")
	for t in GameData.EVENTS:
		var e: Array = GameData.EVENTS[t]
		var past: bool = g.turn > t
		info_box.add_child(_label("Tour %d · %s%s" % [t, e[0], " (passé)" if past else ""], "MutedLabel" if past else "BodyLabel"))

	_section(info_box, "Bataille")
	info_box.add_child(_label("D10 + (Attaque − Défense). 2 : l'attaquant perd 1 compagnie et recule · 3–4 : il recule · 5–6 : statu quo · 7–8 : le défenseur recule · 9 : repli imposé · 10 : le défenseur perd 1 compagnie et recule. Héros présent +2 (Stratège +3). Toutes les compagnies engagées sont désorganisées ; désorganisée + défaite = détruite.", "MutedLabel"))
	_section(info_box, "Carte")
	var legend := []
	for f in g.order + ["danebois", "hautecime", "lanceau", "carmes", "lucerne", "seurin", "curie"]:
		legend.append("%s : %s" % [g.fname(f), Look.EMBLEM_NAMES[Look.EMBLEM[f]]])
	info_box.add_child(_label("Repères : " + " · ".join(legend), "MutedLabel"))
	info_box.add_child(_label("Hachures = province disputée (des ennemis du propriétaire y sont). Grand disque = capitale. Pastille colorée = compagnies (* = désorganisées ; point vert = peut encore marcher). Figurine sur disque = héros. Anneau doré = quête, violet = Éther. Montagnes : pas de passage. La carte est provisoire : l'aide de jeu ne contient pas le plateau.", "MutedLabel"))
	_section(info_box, "Commandes")
	info_box.add_child(_label("Molette ou %s / %s : zoom · glisser : déplacer la carte · %s : défiler · %s : votre capitale · %s ou double-clic dans le vide : vue d'ensemble · %s : province choisie · %s : compagnies qui peuvent encore marcher (pastille verte) · %s / %s : votre province suivante / précédente (%s / %s : toutes les provinces) · %s : annuler la dernière action (seul) · %s : Influence · %s : Partie · %s : Statistiques · %s : journal · %s : masquer les panneaux · Tab : bouton suivant · Échap / clic droit : fermer, annuler · %s : fin du tour. Tout se change dans les Paramètres." % [_kb_any("zoom_in"), _kb_any("zoom_out"), " ".join(["pan_up", "pan_left", "pan_down", "pan_right"].map(func(i): return _kb_any(i))), _kb_any("home"), _kb_any("view_all"), _kb_any("recenter"), _kb_any("next_ready"), _kb_any("next_prov"), _kb_any("prev_prov"), _kb_any("next_prov_all"), _kb_any("prev_prov_all"), _kb_any("undo"), _kb_any("p_inf"), _kb_any("p_info"), _kb_any("p_stats"), _kb_any("p_journal"), _kb_any("hide"), _kb_any("end_turn")], "MutedLabel"))


# --- Journal ------------------------------------------------------------------

func _log_visible(l: Dictionary) -> bool:
	match journal_filter:
		"me":
			return l.f == me or l.k == "turn" or l.m.contains(g.fname(me))
		"war":
			return WAR_KINDS.has(l.k) or l.k == "turn"
	return true


func _fill_journal() -> void:
	if journal == null:
		return
	log_view = []
	var lines := []
	for l in g.logs:
		if log_view.size() >= 120:
			break
		if not _log_visible(l):
			continue
		if l.k == "turn":
			# séparateur de tour, sans lien ; inutile en tête d'un filtre vide
			if not lines.is_empty() and not lines[-1].begins_with("[font_size=12]"):
				lines.append("[font_size=12][color=%s]%s[/color][/font_size]" % [_hex(UITheme.FAINT), l.m])
			continue
		var i := log_view.size()
		log_view.append(l)
		var c: Color = UITheme.TEXT if l.f == me else (_fc(l.f) if l.f != "" else UITheme.MUTED)
		var mark := "[color=%s]●[/color] " % _hex(KIND_COL[l.k]) if KIND_COL.has(l.k) else ""
		var more := " [color=%s]›[/color]" % _hex(UITheme.FAINT) if l.d != "" else ""
		var body := "[color=%s]T%d[/color]  %s[color=%s]%s[/color]%s" % [_hex(UITheme.FAINT), l.t, mark, _hex(c), Icons.rich(str(l.m).replace("[", "[lb]"), 15), more]
		if sel_log != null and l == sel_log:
			body = "[bgcolor=%s]%s[/bgcolor]" % [_hex(UITheme.RAISED_HI), body]
		lines.append("[url=%d]%s[/url]" % [i, body])
	if not lines.is_empty() and lines[-1].begins_with("[font_size=12]"):
		lines.pop_back()
	journal.text = "\n".join(lines)
	_queue_fit()
	journal_detail.visible = sel_log != null
	if sel_log != null:
		var d: String = sel_log.d if sel_log.d != "" else sel_log.m
		var where := (" · %s" % g.provinces[sel_log.p].name) if sel_log.p >= 0 else ""
		journal_detail_lbl.text = "Tour %d%s\n%s" % [sel_log.t, where, d]


func _on_journal_meta(meta) -> void:
	var i := int(str(meta))
	if i < 0 or i >= log_view.size():
		return
	var l: Dictionary = log_view[i]
	sel_log = null if sel_log != null and sel_log == l else l
	if sel_log != null and l.p >= 0:
		_select_prov(l.p, true)
	else:
		_refresh()


## Survol d'une ligne du journal : sa province s'allume sur la carte.
func _peek_log(meta, on: bool) -> void:
	var i := int(str(meta))
	if i < 0 or i >= log_view.size():
		return
	map.peek = log_view[i].p if on else -1
	map.queue_redraw()


# --- Tours ------------------------------------------------------------------

func _on_turn_btn() -> void:
	if g.over:
		net.leave()
		_build_setup()
		return
	var left := _turn_left()
	if end_ask and not left.is_empty():
		var more := _turn_left_detail()
		end_msg.text = "Il vous reste %s.%s
Terminer le tour quand même ?" % [" et ".join(left), ("
• " + "
• ".join(more)) if not more.is_empty() else ""]
		end_dlg.popup_centered(Vector2i(480, 0))
		return
	_end_turn()


## Ce qu'il resterait concrètement à faire : compagnies qui peuvent marcher, héros prêts.
func _turn_left_detail() -> Array:
	var out := []
	var ready: Array = g.units.filter(func(u): return g.ctrl(u.fac) == me and g.move_reason(me, [u.id], -1) == "")
	if not ready.is_empty():
		var ps := {}
		for u in ready:
			ps[g.provinces[u.prov].name] = true
		out.append("%d compagnie(s) peuvent encore marcher (%s)" % [ready.size(), ", ".join(ps.keys())])
	var free: Array = g.heroes.filter(func(h): return h.fac == me and g.hero_ready_reason(me, h.id) == "")
	if g.players[me].activ > 0 and not free.is_empty():
		out.append("héros sans activation ce tour : %s" % ", ".join(free.map(func(h): return h.name)))
	return out


## Ce qui reste à jouer ce tour (vide : rien).
func _turn_left() -> Array:
	var P: Dictionary = g.players[me]
	var left := []
	if P.acts > 0:
		left.append("%d Action(s) d'Autorité" % P.acts)
	if P.activ > 0 and g.heroes.any(func(h): return h.fac == me):
		left.append("%d activation(s) de héros" % P.activ)
	return left


## Entrée : fin du tour. Sans fenêtre de confirmation et s'il reste à jouer, un
## second appui dans les 2 s est demandé (évite de finir le tour par mégarde).
func _enter_end_turn() -> void:
	if end_ask or _turn_left().is_empty() or Time.get_ticks_msec() - _enter_at < 2000:
		_enter_at = -10000
		_on_turn_btn()
		return
	_enter_at = Time.get_ticks_msec()
	turn_hint.text = "Entrée à nouveau pour finir le tour"
	turn_hint.visible = true
	get_tree().create_timer(2.0).timeout.connect(func():
		if g != null and is_instance_valid(turn_hint):
			_fill_end())


func _end_turn(fast := false) -> void:
	_cancel_mode()
	sel_units.clear()
	# repère du journal : le résumé du prochain tour partira d'ici
	_recap_top = g.logs[0].duplicate() if not g.logs.is_empty() else null
	recap = []
	if ctx_kind == "recap":
		ctx_kind = "prov"
	_say_waiting()
	if net.role == "client":
		_act("end_turn")
		_refresh()
		return
	g.end_turn()
	ai_fast = fast
	await _run_ai()
	_refresh()


## En ligne, à la fin de son tour : les autres joueurs qui doivent encore jouer avant
## que le tour de table se termine (et que le compteur des tours avance).
func _say_waiting() -> void:
	if g == null or g.over or not net.is_online():
		return
	var after := []
	for i in range(g.cur + 1, g.order.size()):
		var pid: String = g.order[i]
		if pid != home and ctrl.get(pid, "ai") in ["player", "mj"]:
			after.append(pid)
	if after.is_empty():
		return
	_snack("Tour fini. Encore %d joueur%s avant le tour %d : %s." % [after.size(), "s" if after.size() > 1 else "", g.turn + 1, ", ".join(after.map(_player_label))], "info")


## Les maisons de l'ordinateur jouent l'une après l'autre, avec une courte pause :
## bandeau « Maison X joue », provinces touchées teintées à sa couleur.
func _run_ai() -> void:
	var guard := 0
	ai_running = true
	while not g.over and not g.is_human_turn() and guard < 50:
		guard += 1
		while is_inside_tree() and (_halted() or (not ai_fast and is_instance_valid(dlg) and dlg.visible)):
			await get_tree().process_frame  # en pause, ou une fenêtre (tirage de l'ordre, événement) attend une réponse
		if g.over or g.is_human_turn():
			break
		var pid: String = g.cur_pid()
		_refresh()
		var before := _snapshot()
		if ctrl.get(pid, "ai") == "idle":
			g.log_msg("%s passe son tour (maison inactive)." % g.fname(pid), pid, -1, "turn")
		else:
			AI.play_turn(g, pid)
		var touched := _touched(before)
		g.end_turn()
		if ai_fast or not is_inside_tree():
			continue
		map.flash = {}
		for p in touched:
			map.flash[p] = Look.col(pid)
		_refresh()
		if cfg.ai_pause > 0.0:
			await get_tree().create_timer(cfg.ai_pause).timeout
		else:
			await get_tree().process_frame
		while is_instance_valid(dlg) and dlg.visible:  # un événement ou la fin de partie attend une réponse (dlg refait si l'écran est reconstruit)
			await get_tree().process_frame
	ai_running = false
	ai_fast = false
	if map:
		map.flash = {}


## Propriétaires et positions des compagnies et héros, pour voir ce qui a changé.
func _snapshot() -> Dictionary:
	var s := {"own": [], "u": {}, "h": {}}
	for p in g.provinces:
		s.own.append(p.owner)
	for u in g.units:
		s.u[u.id] = u.prov
	for h in g.heroes:
		s.h[h.id] = h.prov
	return s


func _touched(s: Dictionary) -> Dictionary:
	var out := {}
	for p in g.provinces:
		if s.own[p.id] != p.owner:
			out[p.id] = true
	var now := {}
	for u in g.units:
		now[u.id] = true
		if s.u.get(u.id, -1) != u.prov:
			out[u.prov] = true
			if s.u.has(u.id):
				out[s.u[u.id]] = true
	for id in s.u:
		if not now.has(id):
			out[s.u[id]] = true  # compagnie détruite
	for h in g.heroes:
		if s.h.get(h.id, -1) != h.prov:
			out[h.prov] = true
	return out


## Événements et fin de partie : fenêtre à valider. Le reste : notification.
func _show_popups() -> void:
	g.popups = g.popups.filter(_popup_mine)
	while not g.popups.is_empty() and not MODAL_KINDS.has(g.popups[0].kind):
		_toast(g.popups.pop_front())
	if dlg.visible or g.popups.is_empty():
		return
	var p: Dictionary = g.popups.pop_front()
	if p.kind == "end":
		end_text = p.text
		_open_pop("end")
		var won: bool = g.winner == me
		_banner("Victoire !" if won else "Fin de la partie", "%s monte sur le trône d'Almyr." % g.fname(g.winner), UITheme.GOLD_HI if won else _fc(g.winner), "victory" if won else "defeat")
		_show_popups.call_deferred()
		return
	dlg.title = p.title
	dlg.dialog_text = p.text
	dlg.popup_centered()
	sfx.play("notify")
	if p.prov >= 0:
		map.focus(p.prov)
		map.burst(p.prov, UITheme.ETHER)


func _toast(p: Dictionary) -> void:
	notif_log.push_front({"t": g.turn, "title": str(p.title), "text": str(p.text), "kind": p.kind, "prov": p.prov})
	if notif_log.size() > 200:
		notif_log.resize(200)
	if _notif_open():
		_fill_notifs()
	else:
		_notif_badge()
	if toasts.get_child_count() >= 3:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	# carte cliquable (pas un Button : le texte riche montre les ressources en couleur, avec icône)
	var b := PanelContainer.new()
	b.custom_minimum_size = Vector2(JOURNAL_W, 0)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var col: Color = KIND_COL.get(p.kind, UITheme.MUTED)
	var looks := {}
	for st in ["normal", "hover"]:
		var sb := UITheme.box(Color(UITheme.BG, 0.94) if st == "normal" else UITheme.CARD, 6, Vector4(12, 8, 12, 8), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = col
		looks[st] = sb
	b.add_theme_stylebox_override("panel", looks.normal)
	b.mouse_entered.connect(func(): b.add_theme_stylebox_override("panel", looks.hover))
	b.mouse_exited.connect(func(): b.add_theme_stylebox_override("panel", looks.normal))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(JOURNAL_W - 62, 0)   # largeur connue : hauteur juste dès la première mise en page
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	rt.add_theme_font_size_override("bold_font_size", UITheme.FS_SMALL)
	rt.text = "[b]%s[/b]\n%s" % [str(p.title).replace("[", "[lb]"), Icons.rich(str(p.text).replace("[", "[lb]"), 15)]
	row.add_child(rt)
	var x := _icon_btn("close", "Fermer", "Ferme cette notification (elle reste dans la liste de la cloche).")
	x.custom_minimum_size = Vector2(28, 28)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(x)
	b.tooltip_text = ("Clic : voir la province · clic droit : fermer" if p.prov >= 0 else "Clic : fermer") + "\nToutes les notifications restent dans « Notifications » (barre du bas, la cloche)."
	var wb: WeakRef = weakref(b)  # la notification peut être libérée avant la fin du minuteur
	var close := func():
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			fx.fade_free(n, 0.2)
	x.pressed.connect(close)
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			close.call()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if p.prov >= 0:
				_select_prov(p.prov, true)
			close.call())
	toasts.add_child(b)
	_place_toasts()
	(func():   # par wb : en jeu rapide, la notification peut être libérée avant l'appel différé
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			fx.pop_in(n, 0.9, 0.22, Vector2(n.size.x, n.size.y / 2.0))).call_deferred()
	# combats et conquêtes : leur son et leur éclat viennent du journal (_log_cues, _feedback),
	# les mêmes sur chaque écran en ligne ; ici, seulement les autres messages
	if not p.kind in ["battle", "duel", "conquest"]:
		sfx.play("notify")
	var mine: bool = p.kind in ["battle", "duel"] and g.fname(me) in (String(p.title) + " " + String(p.text))
	if mine:
		b.tooltip_text += "
Votre combat : reste affiché jusqu'au clic."
	else:
		var tm := Timer.new()   # en pause tant que la souris est dessus
		tm.one_shot = true
		tm.wait_time = cfg.toast
		tm.timeout.connect(close)
		b.add_child(tm)
		tm.start()
		b.mouse_entered.connect(func(): tm.paused = true)
		b.mouse_exited.connect(func(): tm.paused = false)
	if ai_running and p.prov >= 0:
		map.focus(p.prov)


## Pastille de la barre du bas : notifications pas encore vues dans la fenêtre.
func _notif_badge() -> void:
	var b: Button = dock_btns.get("notifs")
	if not is_instance_valid(b):
		return
	var n := notif_log.size() - notif_seen
	b.text = str(mini(n, 99)) if n > 0 else ""
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if n > 0 else HORIZONTAL_ALIGNMENT_CENTER   # la cloche, puis le nombre
	b.add_theme_color_override("font_color", UITheme.GOLD_HI)


## « Notifications » : petite liste au-dessus de la cloche de la barre du bas (comme
## « Actions possibles » : rien n'est voilé, un clic à côté ou Échap la ferme). Toutes,
## regroupées par tour (le plus récent en haut), à la couleur de leur sorte ; un clic
## montre la province.
const NOTIF_W := 460.0
var _notif_menu: Control   # voile transparent (clic à côté : fermer) et sa carte ; null si fermé


func _notif_open() -> bool:
	return _notif_menu != null and is_instance_valid(_notif_menu)


func _notif_close() -> void:
	if _notif_open():
		_notif_menu.queue_free()
	_notif_menu = null
	_sync_dock()


func _fill_notifs() -> void:
	var keep := _notif_open()
	if keep:
		_notif_menu.queue_free()
	_notif_menu = null
	if g == null:
		return
	notif_seen = notif_log.size()
	_notif_badge()
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_notif_close())
	ov_root.add_child(veil)
	_notif_menu = veil
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.CARD, 1.0), UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.GOLD, 1))
	card.custom_minimum_size = Vector2(NOTIF_W, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	card.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := _nowrap(_label("Notifications · %d" % notif_log.size(), "HeadingLabel"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if not notif_log.is_empty():
		head.add_child(_btn("Tout effacer", func(): notif_log.clear(); notif_seen = 0; _fill_notifs(), "", "Vide cette liste (le journal garde tout)", "FlatButton"))
	var x := _icon_btn("close", "Fermer", "Échap ou clic à côté.")
	x.custom_minimum_size = Vector2(30, 30)
	x.pressed.connect(_notif_close)
	head.add_child(x)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var notif_box := VBoxContainer.new()
	notif_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notif_box.add_theme_constant_override("separation", 2)
	sc.add_child(notif_box)
	var vp := get_viewport_rect().size
	var place := func():
		sc.custom_minimum_size = Vector2(0, minf(notif_box.get_combined_minimum_size().y, vp.y * 0.6))
		card.reset_size()
		var r := _rect(dock_btns.get("notifs"))
		var cx := r.get_center().x if r.size.x > 0 else vp.x / 2.0
		var top := r.position.y if r.size.y > 0 else vp.y - DOCK_H
		card.position = Vector2(clampf(cx - card.size.x / 2.0, 8, vp.x - card.size.x - 8), clampf(top - card.size.y - 8, TOP_H, vp.y - card.size.y - 8))
	UITheme.keep_fitted(card, place)
	place.call_deferred()
	if fx and not keep:
		fx.pop_in(card, 0.97, 0.12)
	_sync_dock()
	if notif_log.is_empty():
		var e := _label("Aucune pour l'instant. Les notifications en bas à droite s'effacent ; elles restent ici.", "MutedLabel")
		e.custom_minimum_size = Vector2(NOTIF_W - 28, 0)
		notif_box.add_child(e)
		return
	var turn := -1
	for n in notif_log:
		if n.t != turn:
			turn = n.t
			var count: int = notif_log.filter(func(q): return q.t == turn).size()
			_section(notif_box, "Tour %d · %d" % [turn, count])
		var nc := PanelContainer.new()
		var sb := UITheme.box(UITheme.CARD, 6, Vector4(12, 6, 12, 6), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = KIND_COL.get(n.kind, UITheme.MUTED)
		nc.add_theme_stylebox_override("panel", sb)
		notif_box.add_child(nc)
		var rt := _rich("[b]%s[/b]  %s" % [n.title.replace("[", "[lb]"), Icons.rich(n.text.replace("[", "[lb]").replace("\n", " · "), 15)])
		rt.custom_minimum_size = Vector2(NOTIF_W - 92, 0)   # largeur connue : hauteur juste
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nr := HBoxContainer.new()
		nr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nc.add_child(nr)
		nr.add_child(rt)
		var del := _icon_btn("trash", "Supprimer", "Retire cette notification de la liste (le journal la garde).")
		del.custom_minimum_size = Vector2(28, 28)
		del.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var entry: Dictionary = n
		del.pressed.connect(func():
			var k := notif_log.find(entry)
			if k >= 0:
				notif_log.remove_at(k)
				notif_seen = mini(notif_seen, notif_log.size())
			_fill_notifs())
		nr.add_child(del)
		if n.prov >= 0:
			nc.mouse_filter = Control.MOUSE_FILTER_STOP
			nc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			nc.tooltip_text = "Clic : %s sur la carte" % g.provinces[n.prov].name
			var pv: int = n.prov
			nc.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_notif_close()
					_select_prov(pv, true))


func _next_popup() -> void:
	_show_popups.call_deferred()


# --- Partie en ligne (scripts/net/net.gd) -----------------------------------------

func _my_turn() -> bool:
	if g.over or _halted() or g.cur_pid() != me:
		return false
	var c: String = ctrl.get(me, "player")
	return (c == "player" and me == home) or (c == "mj" and _is_lead())


## Ordre du joueur : appliqué ici (seul ou hôte), sinon envoyé à l'hôte.
## Côté client, renvoie vrai si l'ordre semble permis : l'hôte tranche.
func _act(method: String, args: Array = []):
	var why := _refusal(method, args)
	if why != "":   # refusé : on dit pourquoi (son d'erreur et bandeau), rien n'est joué ni envoyé
		sfx.play("error")
		_snack(why, "warn")
		return false
	if net.role == "client":
		_net_send(method, args)
		return true
	if method == "close_orders":
		g.close_orders()
		if _undo_open_move and g.move_order.is_empty() and not undo_stack.is_empty():
			undo_stack.pop_back()   # ordre de marche refermé sans rien bouger : l'Action est rendue
		_undo_open_move = false
		return true
	var snap := _undo_snap(method)
	var ok = g.callv(method, [me] + args)
	if snap and not ok:
		undo_stack.pop_back()
		_undo_open_move = false
	return ok


## Pourquoi un ordre serait refusé ("" : permis), d'après le *_reason() du moteur. Chaque
## écran le sait avant de jouer ou d'envoyer l'ordre : le joueur lit la raison au lieu d'un
## clic sans effet.
func _refusal(method: String, a: Array) -> String:
	if g == null:
		return ""
	if not _my_turn() and method != "close_orders":
		return "Ce n'est pas votre tour : %s joue." % _player_label(g.cur_pid())
	match method:
		"recruit":
			return g.recruit_reason(me, a[0], a[1])
		"resupply":
			return g.resupply_reason(me, a[0])
		"influence":
			return g.influence_reason(me, a[0], a[1] if a.size() > 1 else -1)
		"levy":
			return g.levy_reason(me, a[0])
		"curie_dhuir":
			return g.curie_reason(me)
		"hero_move":
			return g.hero_move_reason(me, a[0], a[1])
		"do_quest":
			return g.quest_reason(me, a[0])
		"duel":
			return g.duel_reason(me, a[0], a[1], a[2])
		"ether":
			return g.ether_reason(me, a[0], a[1])
		"battle":
			return g.battle_reason(me, a[0], a[2])
		"start_move":
			return g.start_move_reason(me)
		"move_units":
			return g.move_reason(me, a[0], a[1])
	return ""


## Seul : garde l'état avant une action sans dé pour pouvoir l'annuler (Ctrl+Z).
## Une bataille ou un duel (jets de dés) vide la pile. Vrai si un état a été gardé.
func _undo_snap(method: String) -> bool:
	if net.role != "":
		return false
	if method in ["battle", "duel"]:
		undo_stack.clear()
		_undo_open_move = false
		return false
	if not UNDO_WHAT.has(method):
		return false
	if method == "start_move":
		if not g.move_order.is_empty():
			return false
		_undo_open_move = true
	elif method == "move_units" and _undo_open_move:
		_undo_open_move = false   # l'état d'avant l'ordre de marche est déjà gardé
		return false
	undo_stack.append({"s": g.to_state(), "what": UNDO_WHAT[method]})
	if undo_stack.size() > UNDO_MAX:
		undo_stack.pop_front()
	return true


func _can_undo() -> bool:
	return net.role == "" and not undo_stack.is_empty() and not g.over and _my_turn() and not ai_running


## Ctrl+Z : revient à l'état d'avant la dernière action annulable.
func _undo() -> void:
	if mode == "move":
		_cancel_mode()   # rend l'Action si rien n'a bougé (et retire son état gardé)
	if not _can_undo():
		_refresh()
		return
	mode = ""
	_undo_open_move = false
	var what: String = undo_stack.back().what
	g.load_state(undo_stack.pop_back().s)
	for id in sel_units.keys():
		if g.unit(id).is_empty():
			sel_units.erase(id)
	sfx.play("undo")
	_snack("Annulé : %s." % what, "info")
	_refresh()


func _is_lead() -> bool:
	return net.role == "" or lead_peer == net.my_id()


## Le message p est-il pour moi ? MJ : tous ; meneur : aussi ceux des maisons qu'il joue.
func _popup_mine(p: Dictionary) -> bool:
	return is_mj or Game.popup_for(p, home if home != "" else me) or (_is_lead() and _to_mj(p))


func _to_mj(p: Dictionary) -> bool:
	return p.get("to", []).any(func(f): return ctrl.get(f, "") == "mj")


func _net_send(method: String, args: Array) -> void:
	net_wait = true
	_net_n += 1
	net.send_act(method, args)


func _pick() -> Dictionary:
	return {"mj": pick_mj, "name": player_name, "ready": pick_ready, "house": pick_house,
		"heroes": pick_heroes.keys(), "set": pick_set, "genders": pick_gender.duplicate()}


func _net_send_pick() -> void:
	var p := _pick()
	if p == _net_sent:
		return
	_net_sent = p  # avant l'envoi : l'hôte rappelle _setup_check() en retour
	if not net.set_pick(p):
		_net_sent = {}


## Maisons qu'on peut prendre dans une partie reprise ([] : nouvelle partie).
func _resume_houses() -> Array:
	if net.role == "client":
		return net.resume.get("houses", [])
	return _save_houses(resume_data) if not resume_data.is_empty() else []


## Réglage des maisons sans joueur d'une sauvegarde (maître du jeu, inactive).
func _save_seats(d: Dictionary) -> Dictionary:
	var out := {}
	var c: Dictionary = d.get("ctrl", {})
	for pid in c:
		if c[pid] in ["mj", "idle"]:
			out[pid] = c[pid]
	return out


## Maisons jouées par des joueurs dans une sauvegarde ; toutes si aucune.
func _save_houses(d: Dictionary) -> Array:
	var c: Dictionary = d.get("ctrl", {})
	var hs: Array = c.keys().filter(func(k): return c[k] == "player")
	return hs if not hs.is_empty() else Array(d.state.order).duplicate()


# --- Salon : cadre de droite de la mise en place --------------------------------

func _build_net_card(parent: Node) -> void:
	var v := _card(parent)
	v.custom_minimum_size = Vector2(420, 0)
	v.add_child(_label("À PLUSIEURS", "SectionLabel"))
	# mise à jour proposée (dernière version publiée, ou celle d'un hôte plus récent)
	var up := HBoxContainer.new()
	var up_lbl := _label("", "BodyLabel", UITheme.GOLD_HI)
	up_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up.add_child(up_lbl)
	var up_btn := _btn("Mettre à jour", func(): updater.install(), "", "Télécharge la nouvelle version, l'installe à la place de celle-ci et relance le jeu", "PrimaryButton")
	up.add_child(up_btn)
	v.add_child(up)
	v.add_child(_label("Jouer en ligne", "HeadingLabel"))
	var nr := HBoxContainer.new()
	nr.add_child(_nowrap(_label("Votre nom", "MutedLabel")))
	var nm := LineEdit.new()
	nm.text = player_name
	nm.max_length = 20
	nm.placeholder_text = "obligatoire pour jouer en ligne"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_changed.connect(func(t): player_name = t.strip_edges(); if net.is_online(): _setup_check())
	nr.add_child(nm)
	v.add_child(nr)

	# hors ligne : héberger, rejoindre, reprendre une sauvegarde
	var off := VBoxContainer.new()
	v.add_child(off)
	var rc := ConfigFile.new()
	if rc.load(reconnect_file) == OK and rc.get_value("last", "key", "") != "":
		var rr := HBoxContainer.new()
		var rl := _label("Partie en ligne en cours", "BodyLabel", UITheme.GOLD_HI)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rr.add_child(rl)
		rr.add_child(_btn("Reconnecter", _reconnect, "", "Reprendre votre place dans la partie, si l'hôte est toujours en ligne", "PrimaryButton"))
		rr.add_child(_btn("Oublier", func(): _stop_auto(); DirAccess.remove_absolute(ProjectSettings.globalize_path(reconnect_file)); net_msg = ""; rr.queue_free(); _setup_check(), "", "Ne plus proposer cette partie (arrête la reconnexion automatique)", "FlatButton"))
		off.add_child(rr)
	var intro := _label("Un joueur héberge la partie sur son ordinateur ; les autres la rejoignent avec son lien d'invitation. Dans le salon, chacun prend une maison libre, l'hôte comme les autres ; celles qui restent libres sont jouées par l'ordinateur.", "MutedLabel")
	intro.custom_minimum_size = Vector2(400, 0)
	off.add_child(intro)
	var hr := HBoxContainer.new()
	var port := LineEdit.new()
	port.text = str(Net.PORT)
	port.custom_minimum_size = Vector2(110, 0)
	port.tooltip_text = "Port UDP à ouvrir sur ce PC"
	hr.add_child(port)
	var hb := _btn("Héberger", func(): _net_host(), "", "Ouvre un salon sur ce PC et tente d'ouvrir le port sur la box (UPnP)", "PrimaryButton")
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(hb)
	off.add_child(hr)
	var jr := HBoxContainer.new()
	var addr := LineEdit.new()
	addr.placeholder_text = "Lien de l'hôte (caringie://join/…)"
	addr.secret = false
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.text_submitted.connect(func(_t): _net_join())
	jr.add_child(addr)
	jr.add_child(_btn("Rejoindre", _net_join))
	off.add_child(jr)
	var resume_row := HBoxContainer.new()
	var resume_lbl := _label("", "BodyLabel", UITheme.GOLD_HI)
	resume_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_row.add_child(resume_lbl)
	resume_row.add_child(_btn("Annuler", func(): resume_data = {}; pick_house = ""; _setup_check(), "", "Revenir à une nouvelle partie", "FlatButton"))
	off.add_child(resume_row)
	off.add_child(HSeparator.new())
	var sh := HBoxContainer.new()
	var shl := _label("Parties sauvegardées · seul ou en ligne", "HeadingLabel")
	shl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(shl)
	var all_btn := _btn("  Toutes…", _open_saves, "", "Toutes les sauvegardes, terminées comprises : reprendre, ou en supprimer plusieurs à la fois", "FlatButton")
	all_btn.icon = Icons.tex("folder", 18, UITheme.TEXT)
	sh.add_child(all_btn)
	off.add_child(sh)
	var saves_box := VBoxContainer.new()
	off.add_child(saves_box)

	# statut (erreurs hors ligne, état de la connexion en ligne)
	var st := _label("", "MutedLabel")
	st.custom_minimum_size = Vector2(400, 0)
	v.add_child(st)

	# en ligne : invitation, joueurs, discussion
	var on := VBoxContainer.new()
	v.add_child(on)
	# invitation : une seule chose à partager, le lien (adresse brouillée, voir net.encode_code)
	var cr := VBoxContainer.new()
	cr.add_child(_label("Lien d'invitation", "SectionLabel"))
	var lr := HBoxContainer.new()
	cr.add_child(lr)
	var code := LineEdit.new()
	code.editable = false
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.tooltip_text = "À coller dans la case « Lien de l'hôte » des autres joueurs, ou à cliquer (là où ce genre de lien est cliquable : le jeu s'ouvre et rejoint)"
	lr.add_child(code)
	var cp := _btn("  Copier le lien", func(): _copy(net.link(), "Lien d'invitation copié : envoyez-le aux autres joueurs."), "", "Copie le lien d'invitation : cliquable dans Discord et les autres messageries, il ouvre le jeu. L'adresse n'y est pas en clair ; sans son jeton, personne n'entre", "PrimaryButton")
	cp.icon = Icons.tex("copy", 18, UITheme.GOLD_INK)
	lr.add_child(cp)
	var ar := HBoxContainer.new()
	cr.add_child(ar)
	var pub := LineEdit.new()
	pub.placeholder_text = "Autre adresse pour le lien (facultatif)"
	pub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pub.tooltip_text = "À remplir seulement si vos amis jouent depuis chez eux et que le lien ne fonctionne pas.\nSaisissez l'adresse où ils peuvent vous joindre :\n• votre adresse IP publique, si vous avez ouvert le port dans votre box ;\n• ou votre adresse Tailscale / ZeroTier, si vous l'utilisez.\nPuis « Appliquer » : le lien d'invitation est recréé avec cette adresse."
	var apply_pub := func():
		var err: String = net.set_public_addr(pub.text)
		if err != "":
			_snack(err, "warn")
		else:
			pub.clear()
			_snack("Lien d'invitation recréé avec cette adresse : copiez-le à nouveau.", "ok")
	pub.text_submitted.connect(func(_t): apply_pub.call())
	ar.add_child(pub)
	ar.add_child(_btn("Appliquer", apply_pub, "", "Recréer le lien d'invitation avec cette adresse", "FlatButton"))
	# relais : facultatif, pour qui en fait tourner un (scripts/net/relay_server.gd, tools/relay/README.md)
	var rr := HBoxContainer.new()
	cr.add_child(rr)
	var rel := LineEdit.new()
	rel.placeholder_text = "Serveur relais (facultatif)"
	rel.text = net.saved_relay()
	rel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rel.tooltip_text = "Seulement si vous ou un ami faites tourner un serveur relais Caringie (sur un serveur loué, par exemple).\nSaisissez son adresse (nom ou IP, et :port s'il n'utilise pas %d), puis « Utiliser ».\nLe lien passe alors aussi par le relais : il fonctionne par Internet même si votre box reste fermée.\nGardé pour les prochaines parties ; videz le champ pour ne plus l'utiliser." % Relay.DEFAULT_PORT
	var apply_rel := func():
		var err: String = net.set_relay(rel.text)
		if err != "":
			_snack(err, "warn")
		else:
			_snack("Relais enregistré : le lien sera recréé dès qu'il répond." if rel.text.strip_edges() != "" else "Plus de relais.", "ok")
	rel.text_submitted.connect(func(_t): apply_rel.call())
	rr.add_child(rel)
	rr.add_child(_btn("Utiliser", apply_rel, "", "Passer aussi par ce serveur relais (gardé pour les prochaines parties)", "FlatButton"))
	on.add_child(cr)
	var lob := _label("", "BodyLabel")
	lob.custom_minimum_size = Vector2(400, 0)
	on.add_child(lob)
	var seats := VBoxContainer.new()
	seats.add_theme_constant_override("separation", UITheme.SP_1)
	on.add_child(seats)
	var mjc := CheckBox.new()
	mjc.text = "Je suis le maître du jeu"
	mjc.tooltip_text = "Un seul par partie. Voit tout, retouche la partie, met en pause, décide qui joue les maisons libres. Il peut aussi prendre une maison à gauche (un second clic la rend)."
	mjc.toggled.connect(func(b): pick_mj = b; pick_ready = false; _setup_check())
	on.add_child(mjc)
	var chat := RichTextLabel.new()
	chat.bbcode_enabled = true
	chat.scroll_following = true
	chat.custom_minimum_size = Vector2(400, 150)
	chat.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	on.add_child(chat)
	var sr := HBoxContainer.new()
	var say := LineEdit.new()
	say.placeholder_text = "Écrire au salon…"
	say.max_length = 300
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var send := func():
		net.say(say.text)
		say.clear()
	say.text_submitted.connect(func(_t): send.call())
	sr.add_child(say)
	sr.add_child(_btn("Envoyer", send))
	on.add_child(sr)
	on.add_child(_btn("Quitter le salon", func(): _stop_auto(); net.leave(); net_msg = ""; _net_sent = {}; resume_data = {}; pick_mj = false; pick_ready = false; _setup_check(), "", "", "FlatButton"))
	net_ui = {"off": off, "on": on, "port": port, "addr": addr, "status": st, "code_row": cr, "code": code,
		"lobby": lob, "seats": seats, "mj": mjc, "chat": chat, "resume_row": resume_row, "resume_lbl": resume_lbl,
		"saves": saves_box, "saves_all": all_btn, "up": up, "up_lbl": up_lbl, "up_btn": up_btn}
	_fill_chat()
	_fill_saves()


func _fill_saves() -> void:
	var box = net_ui.get("saves")
	if not is_instance_valid(box):
		return
	_clear(box)
	var saves := _list_saves()
	var n_all := _list_saves(true).size()
	net_ui.saves_all.text = "  Toutes (%d)…" % n_all if n_all > 0 else "  Toutes…"
	if saves.is_empty():
		box.add_child(_label("Aucune en cours. La partie s'enregistre à chaque tour ; en ligne, chaque joueur en reçoit une copie.", "MutedLabel"))
	var rows := []
	for d in saves.slice(0, 5):
		var row := HBoxContainer.new()
		var l := _label("%s\n%s" % [_save_title(d), _save_when(d.at)], "BodyLabel")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_btn("Seul", func(): _resume_solo(d), "", "Reprendre seul : les autres maisons passent à l'ordinateur"))
		row.add_child(_btn("Héberger", func(): _resume_host(d), "", "Reprendre en ligne : chacun reprend sa maison dans le salon"))
		row.add_child(_btn("Supprimer", func(): _confirm_delete(d), "", "Effacer cette sauvegarde de cet ordinateur", "DangerButton"))
		box.add_child(row)
		rows.append(row)
	if saves.size() > 5:
		var more := _label("… et %d autre%s en cours : « Toutes… »." % [saves.size() - 5, "s" if saves.size() > 6 else ""], "MutedLabel")
		box.add_child(more)
		rows.append(more)
	fx.stagger(rows, 0.04, 0.22)


## « Tour 5 / 20 · Ceste (Aubin), Framée » : maisons jouées, avec le nom du joueur s'il est connu.
func _save_title(d: Dictionary) -> String:
	var names: Dictionary = d.get("names", {})
	return "Tour %d / %d · %s" % [d.turn, GameData.MAX_TURN, ", ".join(_save_houses(d).map(func(f):
		var nm := str(names.get(f, ""))
		return GameData.FACTIONS[f].n + (" (%s)" % nm if nm != "" else "")))]


## Détails d'une sauvegarde pour la fenêtre : {facts: [[libellé, valeur]…],
## houses: [[maison, joué par, Prestige, capitales, Richesses]…]}. Une sauvegarde
## d'avant les noms et le résumé (2026-11-29) montre ce qu'elle contient : « — » sinon.
func _save_details(d: Dictionary) -> Dictionary:
	var st: Dictionary = d.state
	var facts := []
	facts.append(["Enregistrée", _save_when(d.at)])
	if d.has("online"):
		facts.append(["Mode", "en ligne (copie de l'hôte)" if d.online else "seul contre l'ordinateur"])
	var mj := str(d.get("mj", ""))
	if mj != "":
		facts.append(["Maître du jeu", mj])
	if st.get("over", false):
		var w := str(st.get("winner", ""))
		facts.append(["Résultat", (GameData.FACTIONS[w].n + " l'emporte" if GameData.FACTIONS.has(w) else "partie terminée")])
		var why := str(st.get("win_reason", "")).split("
")[0]
		if why != "":
			facts.append(["", why])
	else:
		facts.append(["Avancement", "tour %d sur %d" % [d.turn, GameData.MAX_TURN]])
	facts.append(["Version du jeu", str(d.get("version", "—")) if str(d.get("version", "")) != "" else "—"])
	facts.append(["Fichier", str(d.file)])
	var names: Dictionary = d.get("names", {})
	var sum: Dictionary = d.get("sum", {})
	var players: Dictionary = st.get("players", {})
	var who_of := {"player": "", "ai": "ordinateur", "mj": "maître du jeu", "idle": "inactive"}
	var houses := []
	for pid in st.get("order", []):
		var c := str(d.ctrl.get(pid, "ai"))
		var who: String = str(names.get(pid, "")) if c == "player" else who_of.get(c, c)
		if c == "player" and who == "":
			who = "joueur"
		elif c != "player" and str(names.get(pid, "")) != "":
			who += " (était %s)" % names[pid]   # joueur parti, maison confiée
		var row: Dictionary = sum.get(pid, {})
		var P: Dictionary = players.get(pid, {})
		houses.append([GameData.FACTIONS[pid].n if GameData.FACTIONS.has(pid) else str(pid), who,
			str(row.get("pr", P.get("pr", "—"))), str(row.get("caps", "—")), str(row.get("r", P.get("r", "—"))),
			c == "player"])
	houses.sort_custom(func(a, b): return int(a[2]) > int(b[2]) if a[2].is_valid_int() and b[2].is_valid_int() else false)
	return {"facts": facts, "houses": houses}


## Date d'une sauvegarde (« 2026-11-29T14:32:10 ») : aujourd'hui, hier, ou le jour.
func _save_when(at) -> String:
	var t := str(at)
	if t.length() < 16:
		return t
	var day := t.left(10)
	var hm := t.substr(11, 5)
	var today := Time.get_date_string_from_system()
	var yesterday := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + _utc_offset() - 86400)
	if day == today:
		return "aujourd'hui à " + hm
	if day == yesterday:
		return "hier à " + hm
	return "le %s/%s/%s à %s" % [day.substr(8, 2), day.substr(5, 2), day.left(4), hm]


## Demande confirmation, puis efface le fichier (seulement sur cet ordinateur).
func _confirm_delete(d: Dictionary) -> void:
	var c := ConfirmationDialog.new()
	c.title = "Supprimer la sauvegarde"
	c.dialog_text = "Supprimer la partie du tour %d (%s) ?\nLe fichier est effacé de cet ordinateur ; on ne peut pas revenir en arrière.\nLes copies des autres joueurs restent chez eux." % [d.turn, ", ".join(_save_houses(d).map(func(f): return GameData.FACTIONS[f].n))]
	c.ok_button_text = "Supprimer"
	c.cancel_button_text = "Garder"
	c.dialog_autowrap = true
	c.min_size = Vector2i(480, 0)
	add_child(c)
	c.confirmed.connect(func(): _delete_saves([d.file]))
	c.visibility_changed.connect(func(): if not c.visible: c.queue_free())
	c.popup_centered()


# --- Fenêtre des parties sauvegardées (scripts/ui/windows/saves_menu.gd) -------------------

func _open_saves() -> void:
	menu.close()
	saves_menu.open(_save_rows())
	sfx.play("open")


## Lignes de la fenêtre : toutes les sauvegardes, avec ce qui empêche de les reprendre.
func _save_rows() -> Array:
	var out := []
	for d in _list_saves(true):
		if d.get("bad", false):
			out.append({"file": d.file, "title": "Fichier illisible · " + d.file,
				"sub": "modifié %s · abîmé ou d'un format inconnu : on ne peut que le supprimer" % _save_when(d.at),
				"over": false, "bad": true, "current": false, "solo_reason": "", "host_reason": "", "d": d})
			continue
		var over: bool = d.state.get("over", false)
		var current: bool = g != null and d.id == game_id
		var solo := ""
		var host := ""
		if current:
			solo = "C'est la partie en cours."
			host = solo
		elif g == null and net.is_online():
			host = "Quittez d'abord le salon en ligne."
			if net.role == "client":
				solo = host
		var sub := _save_when(d.at) + (" · terminée" if over else " · en cours")
		if current:
			sub += " · la partie que vous jouez"
		out.append({"file": d.file, "title": _save_title(d), "sub": sub, "over": over, "bad": false, "current": current,
			"solo_reason": solo, "host_reason": host, "d": d, "details": _save_details(d)})
	return out


## Reprendre depuis la fenêtre : en pleine partie, on la quitte d'abord (enregistrée).
func _load_from_menu(d: Dictionary, how: String) -> void:
	saves_menu.close()
	if g == null:
		_resume_save(d, how)
		return
	_pending_load = {"d": d, "how": how}
	_ask_quit("load")


func _resume_save(d: Dictionary, how: String) -> void:
	if how == "host":
		_resume_host(d)
	else:
		_resume_solo(d)


## Efface des sauvegardes (noms de fichier de SAVE_DIR), puis met les listes à jour.
func _delete_saves(files: Array) -> void:
	var n := 0
	var fail := 0
	for file in files:
		if not (file is String and file.is_valid_filename() and file.ends_with(".save")):
			continue
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_DIR + file)) == OK:
			n += 1
			if resume_data.get("file", "") == file:
				resume_data = {}
		else:
			fail += 1
	if fail > 0:
		_snack("%d sauvegarde%s n'a pas pu être effacée." % [fail, "s" if fail > 1 else ""] if fail == 1 else "%d sauvegardes n'ont pas pu être effacées." % fail, "error")
	elif n > 0:
		_snack("%d sauvegarde%s supprimée%s." % [n, "s" if n > 1 else "", "s" if n > 1 else ""], "ok")
	if saves_menu.is_open():
		saves_menu.refresh(_save_rows())
	if g == null:
		_fill_saves()
		_setup_check()


## Revenir dans la partie en cours (clé reçue au lancement, voir _on_key_received).
func _reconnect() -> void:
	var rc := ConfigFile.new()
	if rc.load(reconnect_file) != OK:
		return
	net_msg = net.rejoin(rc.get_value("last", "addr", ""), rc.get_value("last", "key", ""))
	_net_sent = {}
	_setup_check()


func _on_key_received(key: String, gid: String) -> void:
	var rc := ConfigFile.new()
	rc.set_value("last", "addr", net.last_addr)
	rc.set_value("last", "key", key)
	rc.set_value("last", "game", gid)
	rc.set_value("last", "at", int(Time.get_unix_time_from_system()))
	rc.save(reconnect_file)


## Coupure en pleine partie : on retente seul de revenir à sa place (même maison, même
## état : l'hôte renvoie toute la partie). Arrêté par un refus de l'hôte, « Oublier »,
## « Quitter le salon », ou après AUTO_TRIES essais.
func _start_auto(tries: int) -> void:
	_auto_gen += 1
	auto_tries = tries
	_auto_step(_auto_gen, AUTO_DELAY)


func _stop_auto() -> void:
	_auto_gen += 1
	auto_tries = 0


func _auto_step(gen: int, delay: float) -> void:
	if gen != _auto_gen or auto_tries <= 0 or not FileAccess.file_exists(reconnect_file):
		auto_tries = 0
		return
	var n := AUTO_TRIES - auto_tries + 1
	net_msg = "Connexion perdue. Reconnexion automatique dans %d s (essai %d)… « Oublier » l'arrête." % [int(delay), n]
	if g == null:
		_setup_check()
	await get_tree().create_timer(delay).timeout
	if gen != _auto_gen or auto_tries <= 0 or net.is_online():
		return
	auto_tries -= 1
	_reconnect()


## Au lancement du jeu : si une partie en ligne n'a pas été finie, un essai pour y
## retourner (s'il échoue, « Reconnecter » reste proposé).
func _auto_reconnect_at_start() -> void:
	var rc := ConfigFile.new()
	if rc.load(reconnect_file) != OK or rc.get_value("last", "key", "") == "":
		return
	var age: int = int(Time.get_unix_time_from_system()) - int(rc.get_value("last", "at", 0))
	if age > AUTO_MAX_AGE or rc.get_value("last", "asked", false):
		return   # trop ancienne, ou déjà proposée une fois (le bouton « Reconnecter » reste)
	# jamais de reconnexion d'office : on demande, une seule fois par partie (la dernière
	# rejointe, reconnect_file), et seulement si son hôte répond encore
	if not await net.probe(str(rc.get_value("last", "addr", ""))):
		return   # hôte parti : rien à proposer ; on redemandera s'il revient d'ici là
	if not is_inside_tree() or g != null or net.is_online() or not FileAccess.file_exists(reconnect_file):
		return   # entre-temps : une partie lancée, un salon rejoint, ou le lien oublié
	rc.set_value("last", "asked", true)   # proposée : pas une deuxième fois au prochain lancement
	rc.save(reconnect_file)
	var d := ConfirmationDialog.new()
	d.title = "Partie en ligne en cours"
	d.ok_button_text = "Me reconnecter"
	d.cancel_button_text = "Pas maintenant"
	var l := _label("Vous avez quitté une partie en ligne il y a %s ; son hôte est toujours en ligne. Reprendre votre place (même maison, même état de la partie) ?\n\nCette question ne revient pas ; le bouton « Reconnecter » reste dans le cadre « Jouer en ligne »." % _ago(age))
	l.custom_minimum_size = Vector2(440, 0)
	d.add_child(l)
	ov_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		_stop_auto()
		_reconnect())
	d.canceled.connect(d.queue_free)
	d.popup_centered(Vector2i(500, 0))


## « 5 min », « 2 h 10 » : durée écoulée, courte.
func _ago(s: int) -> String:
	if s < 60:
		return "moins d'une minute"
	if s < 3600:
		return "%d min" % (s / 60)
	return "%d h %02d" % [s / 3600, (s % 3600) / 60]


func _forget_reconnect() -> void:
	if FileAccess.file_exists(reconnect_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(reconnect_file))


## Ligne « mise à jour » du cadre en ligne : version proposée, ou l'étape en cours.
func _fill_update_row() -> void:
	if not net_ui.has("up") or not is_instance_valid(updater):
		return   # updater libéré avant net à la fermeture du jeu
	var o: Dictionary = updater.offer
	var t: String = updater.message
	if t == "" and not o.is_empty():
		t = "Nouvelle version %s disponible (vous avez la %s)." % [o.v, Version.current()]
		if o.why != "":
			t += " " + o.why
	net_ui.up.visible = t != ""
	net_ui.up_lbl.text = t
	net_ui.up_btn.visible = not o.is_empty() and updater.state in ["", "error"]
	net_ui.up_btn.text = "Mettre à jour" if updater.state == "" else "Réessayer"


## Versions incompatibles (net.gd). Celui qui a le jeu le plus ancien se met à jour :
## vers la version de l'autre au moins, jamais vers une plus ancienne.
func _on_version_refused(upgrade: String, v: String) -> void:
	match upgrade:
		"me":
			updater.want(v, "Il faut au moins la %s pour jouer avec cette partie." % v)
		"both":
			updater.check_latest("Installez tous deux la dernière version pour jouer ensemble.")
	if g == null:
		_fill_net_card()


func _fill_net_card() -> void:
	if net_ui.is_empty():
		return
	var on: bool = net.is_online()
	net_ui.off.visible = not on
	net_ui.on.visible = on
	_fill_update_row()
	net_ui.status.text = net.status if net.status != "" else net_msg
	net_ui.status.visible = net_ui.status.text != ""
	net_ui.code_row.visible = net.role == "host" and net.code != ""
	net_ui.code.text = net.link()
	net_ui.resume_row.visible = not resume_data.is_empty() and not on
	if not resume_data.is_empty():
		net_ui.resume_lbl.text = "Reprise : partie au tour %d" % resume_data.turn
	var other_mj: int = net.mj_peer()
	net_ui.mj.set_pressed_no_signal(pick_mj)
	net_ui.mj.disabled = other_mj != 0 and other_mj != net.my_id()
	var n: int = net.lobby.size()
	var title := "Salon · %d joueur%s" % [n, "s" if n > 1 else ""]
	if not net.resume.is_empty():
		title += " · partie reprise au tour %d" % net.resume.turn
	net_ui.lobby.text = title
	net_ui.lobby.visible = n > 0
	_fill_seats()


## Table du salon : une ligne par maison, la même pour tous. Une maison est tenue par
## un joueur (l'hôte en est un comme les autres, marqué ★), libre (n'importe qui la
## prend) ou réservée par le meneur (le maître du jeu, sinon l'hôte). Pour chaque maison
## sans joueur, le meneur choisit qui la joue au lancement ; l'hôte peut faire sortir un joueur.
func _fill_seats() -> void:
	var box: VBoxContainer = net_ui.seats
	_clear(box)
	if not net.is_online():
		return
	var lead: bool = net.i_lead()
	var lead_name: String = "vous" if lead else net.name_of(net.lead_peer())
	var rh := _resume_houses()
	_lobby_roster(box)
	for f in GameData.PLAYERS:
		var holder: int = net.peer_of(f)
		var mine: bool = holder != 0 and holder == net.my_id()
		var card := PanelContainer.new()
		var sb := UITheme.box(UITheme.CARD if mine else Color(UITheme.SUNKEN, 0.6), 6, Vector4(10, 6, 8, 6), UITheme.GOLD if mine else UITheme.BORDER, 1)
		sb.border_width_left = 5
		sb.border_color = Look.col(f) if not mine else UITheme.GOLD
		card.add_theme_stylebox_override("panel", sb)
		box.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", UITheme.SP_1)
		card.add_child(v)
		var r := HBoxContainer.new()
		v.add_child(r)
		var nm := _nowrap(_label(GameData.FACTIONS[f].n, "BodyLabel", UITheme.fac_text(Look.col(f))))
		nm.custom_minimum_size = Vector2(96, 0)
		r.add_child(nm)
		var who := _nowrap(_label("", "BodyLabel"))
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.clip_text = true
		r.add_child(who)
		var gone: bool = not rh.is_empty() and not f in rh
		if holder != 0:
			var p: Dictionary = net.lobby[holder]
			who.text = net.name_of(holder) + (" ★" if holder == 1 else "") + (" (vous)" if mine else "") + (" · MJ" if p.get("mj", false) else "")
			who.tooltip_text = "★ : l'hôte, qui lance la partie" if holder == 1 else ""
			var st: String
			if holder == 1:
				st = "hôte"
			elif p.get("ready", false):
				st = "prêt ✓"
			else:
				st = "pas prêt"
			var heroes_ok: bool = not net.resume.is_empty() or p.get("heroes", []).size() == 2
			var sl := _nowrap(_label(st if heroes_ok else "choisit ses héros…", "MutedLabel", UITheme.SUCCESS if st == "prêt ✓" else null))
			r.add_child(sl)
			if mine:
				r.add_child(_btn("Rendre", func(): house_btns[f].button_pressed = false, "", "Laisser cette maison libre (vous restez dans le salon)", "FlatButton"))
			elif net.role == "host":
				r.add_child(_btn("Faire sortir", _confirm_exclude.bind(holder), "", "Faire sortir ce joueur du salon", "FlatButton"))
			continue
		var locked: bool = net.is_locked(f)
		who.text = "Pas dans la partie sauvegardée" if gone else ("Réservée" if locked else "Libre")
		who.add_theme_color_override("font_color", UITheme.FAINT if gone or locked else UITheme.SUCCESS)
		if not gone and not locked:
			var take := _btn("Prendre", func(): house_btns[f].button_pressed = true, "", "Jouer cette maison", "ChipButton")
			r.add_child(take)
		if gone:
			continue
		# au lancement, si personne ne l'a prise
		var r2 := HBoxContainer.new()
		v.add_child(r2)
		var al := _nowrap(_label("Sans joueur au lancement :", "MutedLabel"))
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r2.add_child(al)
		var opts := [["ai", "Ordinateur", "L'ordinateur joue cette maison."],
			["mj", "Jouée par %s" % lead_name, "%s joue cette maison, en plus de la sienne s'il en a une." % ("Le maître du jeu" if net.mj_peer() != 0 else "L'hôte")],
			["idle", "Vide", "Personne ne la joue : elle passe tous ses tours."]]
		if lead:
			var ob := OptionButton.new()
			for i in opts.size():
				ob.add_item(opts[i][1], i)
				ob.set_item_tooltip(i, opts[i][2])
				if net.seat(f) == opts[i][0]:
					ob.select(i)
			ob.tooltip_text = "Qui joue cette maison si aucun joueur ne la prend"
			ob.item_selected.connect(func(i): net.set_seat(f, opts[i][0]))
			r2.add_child(ob)
			var lk := Button.new()
			lk.text = "Réservée" if locked else "Réserver"
			lk.toggle_mode = true
			lk.theme_type_variation = "ChipButton"
			lk.set_pressed_no_signal(locked)
			lk.tooltip_text = "Réservée : aucun joueur ne peut la prendre ; elle va à « %s »." % opts[SEATS_IDX[net.seat(f)]][1]
			lk.toggled.connect(func(on): net.set_lock(f, on))
			r2.add_child(lk)
		else:
			for o in opts:
				if o[0] == net.seat(f):
					var ol := _nowrap(_label(o[1], "MutedLabel", UITheme.TEXT))
					ol.tooltip_text = "%s · choisi par %s" % [o[2], lead_name]
					ol.mouse_filter = Control.MOUSE_FILTER_STOP
					r2.add_child(ol)
	# joueurs sans maison : maître du jeu seul, ou encore en train de choisir
	var mj: int = net.mj_peer()
	var loose := []
	for id in net.lobby:
		if net.lobby[id].get("house", "") == "" and id != mj:
			loose.append(net.name_of(id) + (" ★" if id == 1 else "") + (" (vous)" if id == net.my_id() else ""))
	var foot := []
	if mj != 0:
		foot.append("Maître du jeu : %s%s" % [net.name_of(mj), " (vous)" if mj == net.my_id() else ""])
	if not loose.is_empty():
		foot.append("Sans maison : " + ", ".join(loose))
	if not foot.is_empty():
		box.add_child(_label(" · ".join(foot), "MutedLabel"))


const SEATS_IDX := {"ai": 0, "mj": 1, "idle": 2}


## Salon : une pastille par joueur connecté (initiale dans la couleur de sa maison),
## son nom, son rôle (hôte, MJ, maison) et s'il est prêt ; vous, liseré d'or.
func _lobby_roster(box: Node) -> void:
	var flow := _flow()
	flow.add_theme_constant_override("h_separation", UITheme.SP_2)
	flow.add_theme_constant_override("v_separation", UITheme.SP_1)
	box.add_child(flow)
	for id in net.lobby:
		var p: Dictionary = net.lobby[id]
		var house: String = p.get("house", "")
		var you: bool = id == net.my_id()
		var col: Color = Look.col(house) if house != "" else UITheme.RAISED_HI
		var chip := PanelContainer.new()
		var sb := UITheme.box(UITheme.CARD, 16, Vector4(4, 3, 10, 3), UITheme.GOLD if you else UITheme.BORDER, 2 if you else 1)
		chip.add_theme_stylebox_override("panel", sb)
		flow.add_child(chip)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", UITheme.SP_2)
		chip.add_child(h)
		var nm: String = net.name_of(id)
		var av := _nowrap(_label(nm.left(1).to_upper(), "BodyLabel", UITheme.ink_on(col)))
		av.add_theme_stylebox_override("normal", UITheme.box(col, 13, Vector4(0, 0, 0, 0)))
		av.custom_minimum_size = Vector2(26, 26)
		av.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		av.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(av)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		h.add_child(v)
		var top := _nowrap(_label(nm + (" (vous)" if you else ""), "BodyLabel", UITheme.GOLD_HI if you else UITheme.TEXT))
		top.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		v.add_child(top)
		var role := []
		if id == 1:
			role.append("hôte")
		if p.get("mj", false):
			role.append("maître du jeu")
		role.append(GameData.FACTIONS[house].n if house != "" else ("sans maison" if not p.get("mj", false) else ""))
		role = role.filter(func(x): return x != "")
		var ready: bool = id == 1 or p.get("ready", false)
		var sub := _nowrap(_label(" · ".join(role) + (" · prêt ✓" if ready and id != 1 else ("" if id == 1 else " · pas prêt")), "MutedLabel", UITheme.SUCCESS if ready and id != 1 else null))
		sub.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		v.add_child(sub)
		chip.tooltip_text = "%s%s\n%s" % [nm, " (vous)" if you else "", " · ".join(role)]


## Hôte : demande avant de faire sortir un joueur du salon.
func _confirm_exclude(id: int) -> void:
	var c := ConfirmationDialog.new()
	c.title = "Faire sortir"
	c.dialog_text = "Faire sortir %s du salon ?\nIl pourra revenir avec votre lien ; pour l'en empêcher, changez de partie (Quitter, puis Héberger)." % net.name_of(id)
	c.ok_button_text = "Faire sortir"
	c.cancel_button_text = "Annuler"
	c.confirmed.connect(func(): net.exclude(id))
	c.visibility_changed.connect(func(): if not c.visible: c.queue_free())
	add_child(c)
	c.popup_centered(Vector2i(460, 0))


func _fill_chat() -> void:
	# en partie, l'écran du salon n'existe plus (un refus de version y ajoute une ligne)
	if net_ui.is_empty() or not is_instance_valid(net_ui.get("chat")):
		return
	var out := []
	for e in net.chat:
		var t: String = str(e.text).replace("[", "[lb]")
		if e.who == "":
			out.append("[color=%s][i]%s[/i][/color]" % [_hex(UITheme.MUTED), t])
		else:
			out.append("[color=%s][b]%s[/b][/color] : %s" % [_hex(UITheme.GOLD_HI), str(e.who).replace("[", "[lb]"), t])
	net_ui.chat.text = "\n".join(out)


func _net_host() -> void:
	net_msg = net.host(net_ui.port.text.to_int())
	_net_sent = {}
	pick_ready = false
	_setup_check()


func _net_join() -> void:
	_stop_auto()
	var rc := ConfigFile.new()
	if rc.load(reconnect_file) == OK and rc.get_value("last", "key", "") != "" and Net.parse_link(net_ui.addr.text) == rc.get_value("last", "addr", ""):
		_reconnect()   # même partie : on reprend sa place au lieu d'entrer comme nouveau venu
		return
	net_msg = net.join(net_ui.addr.text)
	_net_sent = {}
	pick_ready = false
	_setup_check()


## Lien caringie://join/… reçu au lancement (voir _register_link).
func _join_link(arg: String) -> void:
	if net_ui.is_empty():
		return
	net_ui.addr.text = arg   # tel quel : le code décodé (adresse en clair) ne s'affiche pas
	_net_join()


func _resume_solo(d: Dictionary) -> void:
	resume_data = d
	var hs := _save_houses(d)
	pick_house = hs[0] if hs.size() == 1 else ""
	if hs.size() == 1:
		_start_game()
	else:
		_setup_check()


func _resume_host(d: Dictionary) -> void:
	resume_data = d
	pick_house = ""
	net_msg = net.host(net_ui.port.text.to_int(), {"houses": _save_houses(d), "turn": d.turn, "seats": _save_seats(d)})
	if net_msg != "":
		resume_data = {}
	_net_sent = {}
	_setup_check()


## Windows : associe les liens caringie:// à ce jeu, pour l'utilisateur courant
## (HKCU, sans droits d'administrateur). Refait seulement si la commande change.
func _register_link() -> void:
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return
	var cmd := "\"%s\"" % OS.get_executable_path().replace("/", "\\")
	if not OS.has_feature("template"):
		cmd += " --path \"%s\"" % ProjectSettings.globalize_path("res://").trim_suffix("/").replace("/", "\\")
	cmd += " -- \"--join=%1\""
	var mark := "user://link_cmd.txt"
	if FileAccess.file_exists(mark) and FileAccess.get_file_as_string(mark) == cmd:
		return
	var esc := cmd.replace("\\", "\\\\").replace("\"", "\\\"")
	var reg := "Windows Registry Editor Version 5.00\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s]\r\n@=\"URL:Caringie\"\r\n\"URL Protocol\"=\"\"\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s\\shell\\open\\command]\r\n@=\"%s\"\r\n" % [Net.SCHEME, Net.SCHEME, esc]
	var path := ProjectSettings.globalize_path("user://caringie_link.reg")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(PackedByteArray([0xFF, 0xFE]) + reg.to_utf16_buffer())
	f.close()
	if OS.execute("reg", ["import", path.replace("/", "\\")]) == 0:
		var m := FileAccess.open(mark, FileAccess.WRITE)
		if m != null:
			m.store_string(cmd)


# --- Sauvegardes ----------------------------------------------------------------

const SAVE_DIR := "user://saves/"


## Seul ou hôte : à chaque nouveau tour.
func _autosave() -> void:
	if net.role == "client" or g == null or g.over or g.turn == _saved_turn or game_id == "":
		return
	var targs := OS.get_cmdline_user_args()
	if "--shot" in targs or "--shot-sizes" in targs:   # captures d'écran : pas de sauvegarde dans la liste du joueur
		return
	_saved_turn = g.turn
	_save_game()


## Enregistre la partie ; en ligne, chaque joueur en reçoit une copie.
func _save_game() -> String:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var st: Dictionary = g.to_state()
	st.popups = []
	var d := {"v": 1, "id": game_id, "at": Time.get_datetime_string_from_system(false, true), "turn": g.turn,
		"state": st, "seed": g.rng.seed, "rng": g.rng.state, "sets": Look.sets.duplicate(),
		"genders": Look.genders.duplicate(), "ctrl": ctrl.duplicate(),
		"names": seat_names.duplicate(), "mj": mj_name, "online": net.role == "host" and net.in_game,
		"version": Version.current(), "sum": _save_summary()}
	var file := game_id + ".save"
	var f := FileAccess.open_compressed(SAVE_DIR + file, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "Sauvegarde impossible (%s)." % error_string(FileAccess.get_open_error())
	f.store_var(d)
	f.close()
	if net.role == "host" and net.in_game:
		net.send_save(file, FileAccess.get_file_as_bytes(SAVE_DIR + file))
	return ""


## Résumé gardé dans la sauvegarde (la fenêtre des sauvegardes le montre sans recharger
## la partie) : par maison, Prestige, Richesses, capitales et compagnies.
func _save_summary() -> Dictionary:
	var out := {}
	for pid in g.order:
		var P: Dictionary = g.players[pid]
		out[pid] = {"pr": P.pr, "r": P.r, "caps": g.owned_capitals(pid).size(), "units": g.own_units(pid).size()}
	return out


## Client : seule la sauvegarde de la partie en cours est acceptée ; un hôte ne peut
## pas écraser les autres parties de ce joueur.
func _on_save_received(file: String, data: PackedByteArray) -> void:
	if net.role != "client" or game_id == "" or file != game_id + ".save":
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_DIR + file, FileAccess.WRITE)
	if f != null:
		f.store_buffer(data)


## Décalage de l'heure locale (s) : les dates de fichier sont en UTC.
func _utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _read_save(file: String) -> Dictionary:
	var f := FileAccess.open_compressed(SAVE_DIR + file, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d = f.get_var()
	# tout ce que la liste et la fenêtre des sauvegardes lisent sans vérifier ; sinon « illisible »
	if not (d is Dictionary and d.get("state") is Dictionary and d.has("id") and d.get("turn") is int
			and d.get("ctrl") is Dictionary and d.get("at") is String and d.state.get("order") is Array):
		return {}
	var known := func(f): return f is String and GameData.FACTIONS.has(f)
	if not (Array(d.state.order).all(known) and d.ctrl.keys().all(known)):
		return {}
	return d


## Parties pas finies, la plus récente d'abord. every : aussi les terminées, et les
## fichiers illisibles ({file, bad, at}) pour qu'on puisse les supprimer.
func _list_saves(every := false) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return out
	for file in DirAccess.get_files_at(SAVE_DIR):
		if file.ends_with(".save"):
			var d := _read_save(file)
			if d.is_empty():
				if every:
					var mt := FileAccess.get_modified_time(SAVE_DIR + file)
					out.append({"file": file, "bad": true, "at": Time.get_datetime_string_from_unix_time(mt + _utc_offset())})
			elif every or not d.state.get("over", false):
				d["file"] = file
				out.append(d)
	out.sort_custom(func(a, b): return str(a.at) > str(b.at))
	return out


# --- Hôte : état envoyé aux clients ----------------------------------------------

## Envoie l'état à chaque client s'il a changé, avec les messages qui le concernent.
func _net_push(force := false) -> void:
	if net.role != "host" or not net.in_game or g == null:
		return
	force = force or _net_force
	_net_force = false
	var s: Dictionary = g.to_state()
	s.erase("popups")
	s["ai_running"] = ai_running
	s["flash"] = map.flash if map else {}
	s["ctrl"] = ctrl
	s["paused"] = paused
	s["waiting"] = waiting
	s["lead"] = lead_peer
	var raw := var_to_bytes(s)
	var out := {}
	for id in net.lobby:
		if id != 1:
			var e: Dictionary = net.lobby[id]
			var pid: String = e.get("house", "")
			var all: bool = e.get("mj", false)
			var lead: bool = id == lead_peer
			out[id] = g.popups.filter(func(p): return all or Game.popup_for(p, pid) or (lead and _to_mj(p)))
	g.popups = g.popups.filter(_popup_mine)
	var any_pop: bool = out.values().any(func(a): return not a.is_empty())
	if not force and not any_pop and raw == _net_last:
		return
	_net_last = raw
	var all_logs: Array = s.logs
	var owners: Array = g.provinces.map(func(p): return p.owner)
	for id in out:
		var c := s.duplicate()   # superficielle : seules les clés propres au client changent
		c["popups"] = out[id]
		c["ack"] = _net_acks.get(id, 0)
		# Client déjà servi : la carte ne change que par ses propriétaires (régions, noms,
		# positions, voisins fixés par _build_map), et le journal (les 3/4 de l'état) par ses
		# entrées nouvelles. Tout l'état la première fois, après un "resync" ou un grand saut.
		var base: int = _net_logs.get(id, -1)
		var add: int = g.log_seq - base
		if base >= 0:
			c.erase("provinces")
			c.erase("regions")
			c["owners"] = owners
		if base >= 0 and add >= 0 and add <= all_logs.size():
			c.erase("logs")
			c["logs_add"] = all_logs.slice(0, add)
			c["logs_from"] = base
		c["logs_seq"] = g.log_seq
		_net_logs[id] = g.log_seq
		net.send_state(id, c)


## Hôte : un client demande un ordre (ou une commande de MJ). Refusé si ce n'est pas
## à lui de jouer, en pause, ou mal formé ; l'état repart dans tous les cas (le client l'attend).
func _on_net_act(peer: int, method: String, args: Array) -> void:
	if g == null:
		return
	if method == "resync":   # journal du client désaccordé : tout le journal au prochain envoi
		_net_logs.erase(peer)
		_net_push(true)
		return
	if method == "dice":   # table des dés : seul le joueur d'une maison lance son dé, tiré ici, renvoyé à tous par l'état
		if args.size() == 1 and args[0] is String and net.lobby.get(peer, {}).get("house", "") == args[0] and g.order_roll_reason(args[0]) == "":
			g.order_roll(args[0])
			_net_push()
		return
	if method == "dice_done":
		_dice_done[peer] = true
		return
	_net_acks[peer] = _net_acks.get(peer, 0) + 1
	var e: Dictionary = net.lobby.get(peer, {})
	var mj: bool = e.get("mj", false)
	if method == "lead_away":
		if peer == lead_peer:
			await _lead_away(args)
	elif method.begins_with("mj_"):
		if mj:
			await _mj_apply(method, args)
	else:
		var pid: String = g.cur_pid()
		var c: String = ctrl.get(pid, "")
		var mine: bool = (c == "player" and e.get("house", "") == pid) or (c == "mj" and peer == lead_peer)
		var ok: bool = mine and not g.over and not ai_running and not _halted() and _net_args_ok(method, args)
		if ok and method == "end_turn":
			g.end_turn()
			await _run_ai()
		elif ok and method == "close_orders":
			g.close_orders()
		elif ok:
			g.callv(method, [pid] + args)
	if g != null:
		_net_force = true   # _refresh envoie l'état (une seule mise en octets)
		_refresh()


func _net_args_ok(method: String, args: Array) -> bool:
	if not NET_ACTS.has(method):
		return false
	var fits := false
	for sig in NET_ACTS[method]:
		if sig.size() != args.size():
			continue
		fits = true
		for i in sig.size():
			if typeof(args[i]) != sig[i]:
				fits = false
			elif sig[i] == TYPE_ARRAY and not args[i].all(func(x): return typeof(x) == TYPE_INT):
				fits = false
		if fits:
			break
	if fits and method == "ether":
		fits = args[1] == "r" or (g.allies.has(args[1]) and g.kind(args[1]) == "neutral")
	return fits


## Client : la partie commence, avec l'état initial de l'hôte.
func _on_net_started(cfg: Dictionary) -> void:
	var e: Dictionary = cfg.get("you", net.lobby.get(net.my_id(), {}))
	_stop_auto()
	net_msg = ""
	net.rejoin_key = ""
	is_mj = e.get("mj", false)
	ctrl = cfg.get("ctrl", {})
	game_id = cfg.get("id", "")
	paused = false
	Look.reset()
	Look.sets = Dictionary(cfg.get("sets", Look.DEFAULT)).duplicate()
	Look.genders = Dictionary(cfg.get("genders", {})).duplicate()
	g = Game.new()
	g.load_state(cfg.get("state", {}))
	home = e.get("house", "")
	me = home if home != "" else g.order[0]
	lead_peer = cfg.get("lead", 1)
	_last_cur = ""
	waiting = {}
	net_wait = false
	_net_n = 0
	_net_log_seq = -1   # le premier état de l'hôte apporte tout le journal
	_net_resync = false
	_build_game_ui()
	_play_music()
	sel_prov = _my_capital()
	_refresh()
	if cfg.get("fresh", false) and not await _show_dice():
		return
	if net.role == "client":
		net.send_act("dice_done", [])   # l'hôte attend chaque table fermée avant de jouer
	if g != null and g.turn <= 1:
		_offer_tutorial()


## Client : nouvel état de l'hôte. Les messages reçus s'ajoutent à ceux pas encore montrés.
func _on_net_state(s: Dictionary) -> void:
	if g == null or net.role != "client":
		return
	net_wait = s.get("ack", 0) < _net_n
	var keep: Array = g.popups
	var add = s.get("logs_add")
	if add is Array:   # entrées nouvelles du journal, sur celui déjà reçu
		if int(s.get("logs_from", -2)) == _net_log_seq:
			g.logs = add + g.logs
			if g.logs.size() > Game.LOG_MAX:
				g.logs.resize(Game.LOG_MAX)
			_net_log_seq = int(s.get("logs_seq", -1))
		elif not _net_resync:   # un envoi manqué : demander tout le journal
			_net_resync = true
			net.send_act("resync", [])
	elif s.get("logs") is Array:
		_net_log_seq = int(s.get("logs_seq", -1))
		_net_resync = false
	var owners = s.get("owners")
	if owners is Array:   # carte connue : seuls les propriétaires changent
		if owners.size() == g.provinces.size() and owners.all(func(o): return o is String):
			for i in owners.size():
				g.provinces[i].owner = owners[i]
		elif not _net_resync:
			_net_resync = true
			net.send_act("resync", [])
	g.load_state(s)
	g.popups = keep + s.get("popups", [])
	ai_running = s.get("ai_running", false)
	ctrl = s.get("ctrl", ctrl)
	paused = s.get("paused", false)
	waiting = s.get("waiting", {})
	lead_peer = s.get("lead", lead_peer)
	if map:
		map.flash = s.get("flash", {})
	if g.over:
		_forget_reconnect()
	if not _my_turn() and mode != "mj_place":
		mode = ""
	_refresh()


## Hôte : un joueur (ou le MJ) est parti en cours de partie. Sa maison passe à
## l'ordinateur ; si c'était le MJ, l'hôte devient le meneur et garde ses maisons « MJ ».
func _on_peer_lost(peer: int, e: Dictionary) -> void:
	if g == null:
		return
	var who: String = e.get("name", "") if e.get("name", "") != "" else ("Le maître du jeu" if e.get("mj", false) else "Le joueur")
	var t := "%s s'est déconnecté." % who
	if peer == lead_peer:
		lead_peer = 1
		paused = false
		_last_cur = ""
		if ctrl.values().has("mj"):
			t += " L'hôte joue désormais les maisons du maître du jeu."
	var pid: String = e.get("house", "")
	if pid != "" and ctrl.get(pid, "") == "player":
		away[pid] = true
		waiting[pid] = who
		t += " Partie suspendue : %s attend son retour ou confie la maison %s." % ["le maître du jeu" if net.mj_peer() != 0 else "l'hôte", g.fname(pid)]
	g.log_msg(t, "", -1, "mj")
	g.popup("Joueur déconnecté", t, "info")
	if not ai_running and not _halted():
		await _run_ai()
	_refresh()


## Hôte : un joueur revient avec sa clé. Il retrouve sa maison (même confiée entre-temps
## à l'ordinateur, au meneur ou laissée inactive), la partie reprend s'il était attendu,
## et le MJ redevient le meneur.
func _on_peer_back(peer: int, e: Dictionary) -> void:
	if g == null:
		return
	var who: String = e.get("name", "") if e.get("name", "") != "" else ("Le maître du jeu" if e.get("mj", false) else "Un joueur")
	var t := "%s revient dans la partie." % who
	var pid: String = e.get("house", "")
	if pid != "" and away.has(pid):
		away.erase(pid)
		waiting.erase(pid)
		ctrl[pid] = "player"
		g.humans[pid] = true
		t += " Il reprend la maison %s." % g.fname(pid)
	if e.get("mj", false):
		lead_peer = peer
		_last_cur = ""
	g.log_msg(t, pid, -1, "mj")
	g.popup("Retour", t, "info")
	net.send_rejoin(peer, {"state": g.to_state(), "sets": Look.sets, "genders": Look.genders, "ctrl": ctrl,
		"id": game_id, "lead": lead_peer, "you": e})
	_net_force = true
	_refresh()
	if not ai_running and not _halted():
		await _run_ai()
		_refresh()


func _halted() -> bool:
	return paused or not waiting.is_empty()


## Meneur : ne plus attendre le joueur de pid ; c : "ai", "idle" ou "mj" (le meneur la joue).
## S'il revient plus tard, il retrouve sa maison.
func _lead_decide(pid: String, c: String) -> void:
	if net.role == "client":
		_net_send("lead_away", [pid, c])
		return
	await _lead_away([pid, c])
	_refresh()


func _lead_away(args: Array) -> void:
	if args.size() != 2 or not args[0] is String or not args[1] is String:
		return
	var pid: String = args[0]
	var c: String = args[1]
	if not waiting.has(pid) or not c in ["ai", "idle", "mj"]:
		return
	waiting.erase(pid)
	ctrl[pid] = c
	g.humans[pid] = c == "mj"
	var to: String = {"ai": "l'ordinateur", "idle": "personne (elle passe ses tours)", "mj": "le maître du jeu" if net.mj_peer() != 0 else "l'hôte"}[c]
	g.log_msg("La maison %s est confiée à %s jusqu'au retour de son joueur." % [g.fname(pid), to], pid, -1, "mj")
	if not ai_running and not _halted():
		await _run_ai()


## Bandeau du haut pendant une attente : tout le monde le voit ; le meneur y choisit.
func _fill_away() -> void:
	if away_panel == null:
		return
	away_panel.visible = not waiting.is_empty() and not g.over
	if not away_panel.visible:
		return
	_clear(away_box)
	away_box.add_child(_label("Partie suspendue", "HeadingLabel"))
	for pid in waiting:
		away_box.add_child(_label("%s (maison %s) s'est déconnecté. La partie l'attend : de son côté, « Reconnecter » lui rend sa place." % [waiting[pid], g.fname(pid)], "BodyLabel", _fc(pid)))
		if not _is_lead():
			continue
		var row := _flow()
		row.add_child(_nowrap(_label("Ne plus attendre :", "MutedLabel")))
		row.add_child(_btn("L'ordinateur la joue", func(): _lead_decide(pid, "ai")))
		row.add_child(_btn("Maison inactive", func(): _lead_decide(pid, "idle"), "", "Elle passe ses tours."))
		row.add_child(_btn("Je la joue", func(): _lead_decide(pid, "mj"), "", "Vous la jouez en plus de votre maison."))
		away_box.add_child(row)
	if not _is_lead():
		away_box.add_child(_label("Le maître du jeu (ou l'hôte, s'il n'y en a pas) décide d'attendre ou non.", "MutedLabel"))


func _on_net_closed(reason: String) -> void:
	net_msg = reason
	var playing: bool = g != null and not g.over and net.role != "host"
	var can_back: bool = FileAccess.file_exists(reconnect_file) and not net.refused
	_build_setup()
	if can_back and playing:
		_start_auto(AUTO_TRIES)
	elif can_back and auto_tries > 0:
		_auto_step(_auto_gen, AUTO_DELAY)   # essai raté : le suivant
	else:
		auto_tries = 0


# --- Maître du jeu ----------------------------------------------------------------

func _mj_dock() -> Array:
	return [["mj", "crown", "Maître du jeu", "Maisons, retouches de la partie, pause.", "@p_mj"]] if is_mj else []


## Commande du MJ : appliquée ici s'il est l'hôte, sinon envoyée à l'hôte.
func _mj(method: String, args: Array = []) -> void:
	if net.role == "client":
		_net_send(method, args)
		return
	await _mj_apply(method, args)
	_refresh()


## Hôte : applique une commande du MJ. Les retouches de règles passent par game.mj_edit().
func _mj_apply(method: String, args: Array) -> void:
	match method:
		"mj_edit":
			if args.size() == 2 and args[0] is String and args[1] is Array:
				g.mj_edit(args[0], args[1])
		"mj_pause":
			if args.size() == 1 and args[0] is bool and args[0] != paused:
				paused = args[0]
				g.log_msg("MJ : partie en pause." if paused else "MJ : la partie reprend.", "", -1, "mj")
				if not _halted() and not ai_running:
					await _run_ai()
		"mj_end_turn":
			if not ai_running and not g.over:
				g.log_msg("MJ : fin du tour de %s imposée." % g.fname(g.cur_pid()), g.cur_pid(), -1, "mj")
				g.end_turn()
				await _run_ai()
		"mj_control":
			if args.size() != 2 or not args[0] is String or not args[1] is String:
				return
			var pid: String = args[0]
			var c: String = args[1]
			if not pid in g.order or not c in ["ai", "player", "mj", "idle"] or ctrl.get(pid, "") == c:
				return
			if c == "player" and net.peer_of(pid) == 0:
				return
			ctrl[pid] = c
			g.humans[pid] = c in ["player", "mj"]
			var who: String = {"ai": "l'ordinateur", "player": "son joueur", "mj": "le maître du jeu", "idle": "personne (elle passe ses tours)"}[c]
			g.log_msg("MJ : %s est désormais jouée par %s." % [g.fname(pid), who], pid, -1, "mj")
			if c in ["ai", "idle"] and g.cur_pid() == pid and not ai_running and not _halted():
				await _run_ai()


func _fill_mj() -> void:
	if mj_box == null:
		return
	_clear(mj_box)
	_section(mj_box, "Partie")
	mj_box.add_child(_label("Tour %d · %s joue%s" % [g.turn, g.fname(g.cur_pid()), " · en pause" if paused else ""], "BodyLabel"))
	var row := _flow()
	row.add_child(_btn("Reprendre" if paused else "Pause", func(): _mj("mj_pause", [not paused]), "", "En pause, personne ne joue, ni l'ordinateur.", "PrimaryButton"))
	row.add_child(_btn("Finir le tour de %s" % g.fname(g.cur_pid()), func(): _mj("mj_end_turn"), "L'ordinateur joue en ce moment." if ai_running else "", "La maison perd ce qui lui reste ce tour."))
	for t in GameData.EVENTS:
		if not g.fired.has(t):
			row.add_child(_btn("Déclencher : %s" % GameData.EVENTS[t][0], func(): _mj("mj_edit", ["event", [t]]), "", "Prévu au tour %d ; il n'aura pas lieu une seconde fois." % t))
	mj_box.add_child(row)

	_section(mj_box, "Maisons")
	mj_box.add_child(_label("Clic sur un nom : voir la partie comme cette maison. IA / Joueur / MJ : qui la joue.", "MutedLabel"))
	for pid in g.order:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_1)
		var nb := _btn(("▶ " if pid == me else "") + g.fname(pid) + (" (vous)" if pid == home else ""), func(): me = pid; _refresh(), "", "Voir la partie comme cette maison", "FlatButton")
		nb.add_theme_color_override("font_color", _fc(pid))
		nb.custom_minimum_size = Vector2(140, 0)
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.add_child(nb)
		for c in [["ai", "IA"], ["player", "Joueur"], ["mj", "MJ"], ["idle", "Inactive"]]:
			var why := "Aucun joueur connecté n'a pris cette maison." if c[0] == "player" and net.peer_of(pid) == 0 else ""
			var cb := _btn(c[1], func(): _mj("mj_control", [pid, c[0]]), why, "", "ChipButton")
			cb.toggle_mode = true
			cb.set_pressed_no_signal(ctrl.get(pid, "") == c[0])
			r.add_child(cb)
		var P: Dictionary = g.players[pid]
		r.add_child(_nowrap(_label("   %d R" % P.r)))
		for d in [-5, 5]:
			r.add_child(_btn("%+d" % d, func(): _mj("mj_edit", ["res", [pid, "r", d]])))
		r.add_child(_nowrap(_label("   %d Prestige" % P.pr)))
		for d in [-1, 1]:
			r.add_child(_btn("%+d" % d, func(): _mj("mj_edit", ["res", [pid, "pr", d]])))
		mj_box.add_child(r)

	_section(mj_box, "Province choisie")
	if sel_prov < 0:
		mj_box.add_child(_label("Cliquez sur une province de la carte.", "MutedLabel"))
		return
	var pr: Dictionary = g.provinces[sel_prov]
	var facs: Array = GameData.FACTIONS.keys()
	mj_box.add_child(_label("%s · à %s" % [pr.name, g.fname(pr.owner)], "BodyLabel", _fc(pr.owner)))
	var orow := HBoxContainer.new()
	orow.add_child(_nowrap(_label("Donner à", "MutedLabel")))
	var ob := OptionButton.new()
	for f in facs:
		ob.add_item(GameData.FACTIONS[f].n)
	ob.select(facs.find(pr.owner))
	ob.item_selected.connect(func(i): _mj("mj_edit", ["owner", [sel_prov, facs[i]]]))
	orow.add_child(ob)
	mj_box.add_child(orow)
	var arow := _flow()
	arow.add_child(_nowrap(_label("Ajouter pour", "MutedLabel")))
	var fb := OptionButton.new()
	for f in facs:
		fb.add_item(GameData.FACTIONS[f].n)
	var fac: String = mj_fac if mj_fac != "" else pr.owner
	fb.select(facs.find(fac))
	fb.item_selected.connect(func(i): mj_fac = facs[i])
	arow.add_child(fb)
	for t in GameData.UNITS:
		arow.add_child(_btn(GameData.UNITS[t].s, func(): _mj("mj_edit", ["add_unit", [t, mj_fac if mj_fac != "" else pr.owner, sel_prov]]), "", GameData.UNITS[t].n))
	mj_box.add_child(arow)
	for u in g.units_in(sel_prov):
		var ur := HBoxContainer.new()
		var ul := _label("%s · %s%s" % [GameData.UNITS[u.type].s, g.fname(u.fac), " · désorganisée" if u.dis else ""], "BodyLabel", _fc(u.fac))
		ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ur.add_child(ul)
		ur.add_child(_btn("Placer ailleurs", func(): _mj_place("unit", u.id)))
		ur.add_child(_btn("Retirer", func(): _mj("mj_edit", ["del_unit", [u.id]]), "", "", "DangerButton"))
		mj_box.add_child(ur)
	for h in g.heroes_in(sel_prov):
		var hr := HBoxContainer.new()
		var hl := _label("%s · %d/%d PV" % [h.name, h.pv, g.max_pv(h)], "BodyLabel", _fc(h.fac))
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hr.add_child(hl)
		for d in [-1, 1]:
			hr.add_child(_btn("%+d PV" % d, func(): _mj("mj_edit", ["hero_pv", [h.id, d]])))
		hr.add_child(_btn("Placer ailleurs", func(): _mj_place("hero", h.id)))
		mj_box.add_child(hr)


## Le prochain clic sur la carte choisit où poser la compagnie ou le héros.
func _mj_place(kind: String, id: int) -> void:
	mj_place = {"kind": kind, "id": id}
	_close_pop()
	mode = "mj_place"
	_refresh()


# --- Essais réseau sans écran -------------------------------------------------------
## godot --headless --path . -- --nettest-host        hôte, joue Ceste
##                          ... -- --nettest-join=ADR  client, joue Contus
##                          ... -- --nettest-mj=ADR    client maître du jeu : retouches,
##                                                     pause, prend Pertuisane et la joue
##                          ... -- --nettest-resume    reprend seul la dernière sauvegarde
## Chaque humain recrute un Dhuir à sa capitale puis termine son tour, jusqu'à la fin.
func _nettest(kind: String, addr: String) -> void:
	layout_io = false
	reconnect_file = "user://reconnect_%s.cfg" % kind
	var t0 := Time.get_ticks_msec()
	var waited := func(s: float) -> bool: return Time.get_ticks_msec() - t0 > s * 1000.0
	if kind == "resume":
		var saves := _list_saves()
		if saves.is_empty():
			print("nettest resume : aucune sauvegarde")
			get_tree().quit(1)
			return
		print("nettest resume : reprise de %s au tour %d" % [saves[0].id, saves[0].turn])
		var hs := _save_houses(saves[0])
		resume_data = saves[0]
		pick_house = hs[0]
		_start_game()
	else:
		player_name = {"host": "Hôte-test", "join": "Client-test", "mj": "MJ-test", "rejoin": "Revenant-test"}[kind]
		pick_mj = kind == "mj"
		pick_house = {"host": "ceste", "join": "contus", "mj": "pertuisane", "rejoin": "contus"}[kind]
		pick_heroes = {"str": true, "cha": true}
		# --nettest-port=N : un autre port, si le jeu tourne déjà sur celui par défaut
		var tport := Net.PORT
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--nettest-port="):
				tport = arg.get_slice("=", 1).to_int()
		var err: String = net.host(tport, {}, Net.TEST_TOKEN) if kind == "host" else net.join(addr if "/" in addr else "%s/%s" % [addr, Net.TEST_TOKEN])
		print("nettest %s : %s" % [kind, err if err != "" else "ok"])
		var said := false
		while g == null and not waited.call(30.0):
			if kind != "host" and net.lobby.has(net.my_id()):
				pick_ready = true
			_setup_check()
			if net.lobby.size() >= 2 and not said:
				net.say("Bonjour de %s" % player_name)
				said = true
			if kind == "mj" and net.i_lead() and net.seat("framee") != "mj":
				net.set_seat("framee", "mj")
				net.set_seat("bravecoeur", "idle")
				net.set_lock("bravecoeur", true)
			if kind == "host" and net.lobby.size() >= addr.get_slice(",", 0).to_int() and net.problems().is_empty():
				await get_tree().create_timer(0.5).timeout  # laisse arriver la discussion
				print("nettest host : maisons réservées au lancement %s" % [net.locked.keys()])
				if DisplayServer.get_name() != "headless":   # fenêtre : capture du salon
					get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_lobby.png")
				_start_game()
			await get_tree().create_timer(0.2).timeout
		print("nettest %s : discussion du salon : %s" % [kind, " | ".join(net.chat.map(func(e): return "%s: %s" % [e.who, e.text]))])
	if g == null:
		print("nettest %s : la partie n'a pas commencé (%s)" % [kind, net_msg if net_msg != "" else net.status])
		get_tree().quit(1)
		return
	print("nettest %s : partie lancée au tour %d, je joue %s (MJ %s)" % [kind, g.turn, me, is_mj])
	var mine := 0
	var mj_done := false
	var left_once := false
	while not g.over and not waited.call(300.0):
		await get_tree().create_timer(0.05).timeout
		if dlg.visible:
			dlg.hide()
			_next_popup()
		if kind == "host" and not waiting.is_empty() and addr.contains("decide"):
			var t1: int = g.turn
			print("nettest host : partie suspendue au tour %d, en attente de %s" % [t1, waiting.values()])
			await get_tree().create_timer(4.0).timeout
			print("nettest host : toujours au tour %d après 4 s d'attente (%s)" % [g.turn, "figée" if g.turn == t1 else "PAS figée"])
			_lead_decide(waiting.keys()[0], "ai")
			continue
		if is_mj and not mj_done and not net_wait:
			mj_done = true
			_mj("mj_edit", ["res", ["ceste", "r", 5]])
			_mj("mj_edit", ["add_unit", ["levee", "contus", g.capital_of("contus")]])
			_mj("mj_pause", [true])
			await get_tree().create_timer(0.5).timeout
			print("nettest mj : en pause chez l'hôte : %s" % paused)
			_mj("mj_pause", [false])
			continue
		if kind == "rejoin" and mine == 5 and not left_once:
			left_once = true
			print("nettest rejoin : je pars au tour %d" % g.turn)
			net._fail("Coupure simulée (nettest).")   # comme une vraie coupure : reconnexion automatique
			print("nettest rejoin : après la coupure, essais automatiques restants %d" % auto_tries)
			while g == null and not waited.call(200.0):
				await get_tree().create_timer(0.2).timeout
			if g == null:
				print("nettest rejoin : pas de retour (%s)" % net_msg)
				get_tree().quit(1)
				return
			print("nettest rejoin : revenu au tour %d, maison %s jouée par %s" % [g.turn, home, ctrl.get(home, "?")])
			continue
		if _my_turn() and not ai_running and not net_wait:
			mine += 1
			_act("recruit", [_my_capital(), "dhuir"])
			_refresh()
			await get_tree().create_timer(0.1).timeout
			_end_turn(true)
	if kind == "host":
		print("nettest host : retours dans le journal : %s" % [g.logs.filter(func(l): return str(l.m).contains("revient") or str(l.m).contains("déconnecté")).map(func(l): return "T%d %s" % [l.t, l.m])])
	var mj_logs: int = g.logs.filter(func(l): return str(l.m).begins_with("MJ :")).size()
	var idle: int = g.logs.filter(func(l): return str(l.m).contains("maison inactive")).size()
	print("nettest %s : %d tours passés par une maison inactive, meneur %d" % [kind, idle, lead_peer])
	print("nettest %s : tour %d, fini %s, %d tours joués, %d lignes MJ au journal, maisons %s, %d sauvegarde(s) · %s" % [kind, g.turn, g.over, mine, mj_logs, ctrl, DirAccess.get_files_at(SAVE_DIR).size() if DirAccess.dir_exists_absolute(SAVE_DIR) else 0, g.win_reason.split("\n")[0]])
	# même empreinte chez l'hôte et chaque client : journal et carte bien suivis (envois allégés)
	print("nettest %s : empreinte journal %s (%d entrées), carte %s" % [kind, var_to_bytes(g.logs).hex_encode().sha256_text().left(12), g.logs.size(),
		var_to_bytes(g.provinces).hex_encode().sha256_text().left(12)])
	var done: bool = g.over
	await get_tree().create_timer(1.0).timeout  # l'hôte peut partir avant : g redevient null
	net.leave()
	get_tree().quit(0 if done else 1)
