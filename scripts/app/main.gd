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
##
## Racine de composition : garde la partie (g), le réseau (net) et l'enchaînement des
## tours, et délègue chaque fenêtre à un composant qui la bâtit, la remplit et garde son
## état (setup, lobby_card, top_bar, hero_bar, sel_card, influence_win, end_screen,
## info_win, rules_win, settings_win, keys_win, journal_panel, mj_panel, todo_menu,
## players_table), les sauvegardes à save_store, le retour en ligne à
## reconnect, les modes d'essai à dev. Chaque composant reçoit main et lit par lui ce
## qu'il affiche ; main appelle ses fonctions publiques (build, fill, open…).
var game: Game
# calque permanent (gardé d'un écran à l'autre) : sons, effets, bandeau, menu Échap, tutoriel
var overlay: CanvasLayer
var overlay_root: Control       # racine du calque, porte le thème
var sfx
var fx
var snackbar
var menu
var saves_menu   # Control (scripts/ui/windows/saves_menu.gd)
var _pending_load := {}   # {d, how} : partie à reprendre après avoir quitté celle en cours
var tutorial
var dice_table                 # table des dés du début de partie (scripts/ui/windows/dice_table.gd)
var dice_test := false         # --tutotest : la table des dés joue aussi pendant l'essai
var quit_dlg: ConfirmationDialog
var _quit_action := ""     # "main", "quit" ou "load" (voir _pending_load) : ce que quit_dlg confirme
var _seen := {}            # dernier état vu par _feedback : positions, propriétaires, ressources
var turn_banner: PanelContainer
var acting_house := ""
var map
var sel_prov := -1
var sel_units := {}
var mode := ""          # "", "move", "hero_move"
var mode_hero := -1

# barre du haut
# panneaux flottants (scripts/ui/components/hud_panel.gd)
var hud_layer: Control             # tout ce que H masque d'un coup
var _ctx_by_pop := false       # carte de la sélection masquée le temps d'une fenêtre centrale
var _hid_by_pop: Array = []    # panneaux de côté que la fenêtre centrale couvrait : masqués, puis rendus
var _recap_flash_on := false   # la carte teinte les provinces du résumé
var center_windows := {}                 # "inf" / "info" -> HudPanel au centre
var open_center_window := ""
var stats_box: VBoxContainer    # fenêtre centrale « stats » (scripts/ui/windows/stats_view.gd)
var notif_log: Array = []       # notifications montrées, la plus récente d'abord : {t, title, text, kind, prov}
var notif_seen := 0             # combien en avaient été vues à la dernière ouverture
var dock_btns := {}            # clé -> bouton à bascule de la barre du bas
var layout_io := true          # lire et écrire LAYOUT_FILE (pas pendant --shot)
# règles (mise en place et jeu)
## Réglages du joueur (SETTINGS_FILE) ; valeurs par défaut ici.
var settings := {"fullscreen": false, "scale": 1.0, "opacity": 0.96, "portrait": 64,
	"ai_pause": 0.7, "toast": 9.0, "confirm_end": true, "emblems": true, "first_steps": true,
	"scale_mode": "native", "text": "net", "tip_delay": 0.5, "sound_volume": 0.7, "mute": false, "music_volume": 0.7, "mute_music": false,
	"anim": true, "palette": "parchemin", "follow_sel": true, "tutorial_ask": true, "tutorial_done": false, "dice": "manual", "voices": true}
const MUSIC := "res://assets/musics/kiravale-medieval-music-593694-free-of-rights-pixabay.mp3"
## Fenêtres « Paramètres » et « Licences » (scripts/ui/windows/settings_window.gd).
var settings_win := SettingsWindow.new(self)
## Fenêtre « Raccourcis » (scripts/ui/windows/keybinds_window.gd).
var keys_win := KeybindsWindow.new(self)
## Fenêtre des règles (scripts/ui/windows/rules_window.gd).
var rules_win := RulesWindow.new(self)
## LobbyCard (scripts/ui/windows/lobby_card.gd).
var lobby_card := LobbyCard.new(self)
## AutoReconnect (scripts/net/auto_reconnect.gd).
var reconnect := AutoReconnect.new(self)
## SaveStore (scripts/app/save_store.gd).
var save_store := SaveStore.new(self)
## JournalPanel (scripts/ui/windows/journal_panel.gd).
var journal_panel := JournalPanel.new(self)
## GameMasterPanel (scripts/ui/windows/game_master_panel.gd).
var mj_panel := GameMasterPanel.new(self)
## PlayersTable (scripts/ui/components/players_table.gd).
var players_table := PlayersTable.new(self)
## SetupScreen (scripts/ui/windows/setup_screen.gd).
var setup := SetupScreen.new(self)
## TodoMenu (scripts/ui/windows/todo_menu.gd).
var todo_menu := TodoMenu.new(self)
## InfluenceWindow (scripts/ui/windows/influence_window.gd).
var influence_win := InfluenceWindow.new(self)
## EndScreen (scripts/ui/windows/end_screen.gd).
var end_screen := EndScreen.new(self)
## GameInfoWindow (scripts/ui/windows/game_info_window.gd).
var info_win := GameInfoWindow.new(self)
## SelectionCard (scripts/ui/windows/selection_card.gd).
var sel_card := SelectionCard.new(self)
## TopBar (scripts/ui/components/top_bar.gd).
var top_bar := TopBar.new(self)
## HeroBar (scripts/ui/components/hero_bar.gd).
var hero_bar := HeroBar.new(self)
## NetSync (scripts/net/net_sync.gd).
var net_sync := NetSync.new(self)
## Modes d'essai et de capture (--autotest, --shot…), voir scripts/dev/dev_modes.gd.
var dev := DevModes.new(self)
var settings_io := true        # lire et écrire SETTINGS_FILE (pas pendant les essais)
# fin du tour, fenêtres
var turn_btn: Button
var turn_badge: Label          # pastille « reste N Actions » sur le bouton de fin du tour
var turn_hint: Label
var popup_dlg: AcceptDialog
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

var hero_cbs := {}        # mise en place : case de chaque profil de héros

var ai_running := false
var ai_fast := false      # Échap pendant le tour de l'ordinateur : plus de pause
var net                   # Node (scripts/net/net.gd) : partie en réseau, garde ses liens d'un écran à l'autre
var net_msg := ""         # dernière raison de déconnexion, montrée à la mise en place
var updater               # Node (scripts/app/updater.gd) : versions publiées sur GitHub
var player_name := ""     # nom montré au salon
var is_mj := false
var player_house := ""            # maison du joueur ("" : maître du jeu sans maison)
var lead_peer := 1        # meneur : joue les maisons à "mj" (le MJ, sinon l'hôte)
var _last_cur := ""       # maison dont c'était le tour au dernier rafraîchissement
var house_control := {}            # maison -> "ai", "player" ou "mj" : qui la joue
var seat_names := {}      # maison -> nom de son joueur (au lancement) ; "" : sans nom donné
var mj_name := ""         # nom du maître du jeu ("" : aucun)
var paused := false       # MJ : partie en pause
var waiting := {}         # maison -> nom de son joueur déconnecté : partie suspendue tant que le meneur attend
var away_panel: PanelContainer   # bandeau « partie suspendue » (choix du meneur)
var away_box: VBoxContainer
var game_id := ""         # nom du fichier de sauvegarde
var resume_data := {}     # sauvegarde à reprendre ({} : nouvelle partie)
var away := {}            # hôte : maisons reprises par l'ordinateur au départ de leur joueur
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
	net.lobby_changed.connect(func(): if game == null and not lobby_card.ui.is_empty(): setup.check())
	net.status_changed.connect(func(): if game == null and not lobby_card.ui.is_empty(): setup.check())
	net.started.connect(net_sync.on_started)
	net.state_received.connect(net_sync.on_state)
	net.act_received.connect(net_sync.on_act)
	net.peer_lost.connect(net_sync.on_peer_lost)
	net.closed.connect(_on_net_closed)
	net.save_received.connect(save_store.on_save_received)
	net.peer_back.connect(net_sync.on_peer_back)
	net.key_received.connect(reconnect.on_key_received)
	net.chat_changed.connect(lobby_card.fill_chat)
	net.version_refused.connect(_on_version_refused)
	updater = Updater.new()
	updater.name = "Updater"
	add_child(updater)
	updater.changed.connect(func(): if game == null: lobby_card.fill())
	if settings_io:
		updater.check_latest()   # pas pendant les essais (--autotest, --nettest-*, --shot)
	var args := OS.get_cmdline_user_args()
	## Lancé par un lien caringie:// : son texte arrive dans les arguments ; un lien piégé
	## ne doit pas pouvoir y glisser d'autres options (ouvrir une partie, tests…).
	var link: Array = Array(args).filter(func(a: String): return a.begins_with("--join="))
	if not link.is_empty():
		setup.build()
		_join_link(link[0].substr(7))
		_register_link()
		return
	if "--autotest" in args:
		dev.autotest()
		return
	setup.build()
	if "--shot" in args:
		dev.shot()
	if "--shot-sizes" in args:
		dev.shot_sizes()
	if "--shot-panels" in args:
		dev.shot_panels()
	if "--shot-catalog" in args:
		dev.shot_catalog()
	if "--tutotest" in args:
		dev.tutotest()
	if "--updatetest" in args:
		dev.updatetest()
	for arg in args:
		if arg.begins_with("--trailer"):   # vidéos de présentation (scripts/app/trailer.gd)
			# sous la racine : l'écran de jeu, bâti plus tard, vide les enfants de main
			var trailer := Trailer.new(self)
			get_tree().root.add_child.call_deferred(trailer)
			trailer.run.call_deferred(arg.get_slice("=", 1) if arg.contains("=") else "bande")
			return
	var test := false
	for arg in args:
		if arg == "--nettest-resume" or arg.begins_with("--nettest-host"):
			test = true
			dev.nettest("resume" if arg == "--nettest-resume" else "host", arg.get_slice("=", 1) if arg.contains("=") else "2")
		elif arg.begins_with("--nettest-join=") or arg.begins_with("--nettest-mj=") or arg.begins_with("--nettest-rejoin="):
			test = true
			dev.nettest(arg.get_slice("=", 0).trim_prefix("--nettest-"), arg.get_slice("=", 1))
	# aucun mode de capture (--shot, --shot-sizes, --shot-panels…) : ni lien enregistré ni
	# retour automatique dans une partie en ligne laissée par un autre essai
	if not test and not "--tutotest" in args and not Array(args).any(func(a): return a.begins_with("--shot")):
		_register_link()
		reconnect.try_at_launch()


func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.name = "Overlay"
	overlay.layer = 10
	add_child(overlay)
	# le thème de la fenêtre ne traverse pas un CanvasLayer : une racine qui le porte
	overlay_root = Control.new()
	overlay_root.name = "Racine"
	overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.theme = get_window().theme
	overlay.add_child(overlay_root)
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
	fx.layer = overlay_root
	overlay.add_child(fx)
	fx.denied.connect(func(_b, r): _snack(r, "warn"))
	tutorial = Tutorial.new()
	tutorial.fx = fx
	tutorial.sfx = sfx
	overlay_root.add_child(tutorial)
	tutorial.finished.connect(_on_tutorial_end)
	tutorial.step_changed.connect(_on_tuto_step)
	dice_table = DiceTable.new()
	dice_table.fx = fx
	dice_table.sfx = sfx
	dice_table.roll_requested.connect(_on_dice_roll)
	dice_table.skip_requested.connect(_dice_finish)
	overlay_root.add_child(dice_table)
	snackbar = Snackbar.new()
	overlay_root.add_child(snackbar)
	menu = PauseMenu.new()
	menu.fx = fx
	overlay_root.add_child(menu)
	menu.chosen.connect(_on_menu)
	saves_menu = SavesMenu.new()
	saves_menu.fx = fx
	overlay_root.add_child(saves_menu)
	saves_menu.load_solo.connect(func(d): save_store.load_from_menu(d, "solo"))
	saves_menu.load_host.connect(func(d): save_store.load_from_menu(d, "host"))
	saves_menu.delete_files.connect(save_store.delete_files)
	quit_dlg = ConfirmationDialog.new()
	quit_dlg.min_size = Vector2i(460, 0)
	quit_dlg.confirmed.connect(_do_quit)
	overlay_root.add_child(quit_dlg)


## Bandeau bref en bas au centre (voir scripts/ui/components/snackbar.gd).
func _snack(text: String, kind := "info") -> void:
	if snackbar == null:
		return
	snackbar.bottom = DOCK_H + 26.0 if game != null else 36.0
	snackbar.show_msg(text, kind)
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
	if keys_win.capturing != "":
		keys_win.capture_input(ev)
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
	overlay_root.add_child(pc)
	var h := HBoxContainer.new()
	pc.add_child(h)
	var l := Widgets.label(text, "BodyLabel")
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
	if todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.close()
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
	if game == null:
		if rules_win.panel and rules_win.panel.visible:
			rules_win.panel.visible = false
		elif settings_win.panel and settings_win.panel.visible:
			settings_win.panel.visible = false
		elif keys_win.panel and keys_win.panel.visible:
			keys_win.panel.visible = false
		elif settings_win.licences_panel and settings_win.licences_panel.visible:
			settings_win.licences_panel.visible = false
		else:
			_open_menu()
		return
	if popup_dlg.visible or end_dlg.visible:
		return
	if ai_running and not ai_fast:
		ai_fast = true
		_snack("L'ordinateur joue sans pause. Échap à nouveau : menu.", "info")
		return
	if mode != "" or open_center_window != "":
		_cancel()
		return
	_open_menu()


func _open_menu() -> void:
	var items := []
	if game == null:
		items = [["resume", "Retour", "play", "Fermer ce menu", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, texte, sons, animations, partie" + Keybinds.hint("p_settings"), ""],
			["keys", "Raccourcis", "keys", "Touches et boutons de la souris de chaque commande, à changer" + Keybinds.hint("p_keys"), ""],
			["tutorial", "Partie d'apprentissage", "tutorial", "Lance une partie en solo, guidée pas à pas par le tutoriel", ""],
			["saves", "Parties sauvegardées", "folder", "Reprendre une partie, ou en supprimer une ou plusieurs", ""],
			["licences", "Licences", "info", "Licences de la police Alegreya et du moteur Godot", ""],
			"-",
			["quit", "Quitter le jeu", "quit", "Fermer Caringie", "DangerButton"]]
		menu.open("Mise en place", items)
	else:
		items = [["resume", "Reprendre la partie", "play", "Fermer ce menu (Échap)", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, texte, sons, animations, partie" + Keybinds.hint("p_settings"), ""],
			["keys", "Raccourcis", "keys", "Touches et boutons de la souris de chaque commande, à changer" + Keybinds.hint("p_keys"), ""],
			["tutorial", "Tutoriel", "tutorial", "Visite guidée de l'interface et des gestes du jeu, sur cette partie", ""]]
		if net.role != "client" and not game.over:
			items.append(["save", "Sauvegarder maintenant", "save", "La partie s'enregistre aussi d'elle-même à chaque tour", ""])
		items.append(["saves", "Parties sauvegardées", "folder", "Reprendre une autre partie (celle-ci est enregistrée d'abord), ou en supprimer", ""])
		items.append(["licences", "Licences", "info", "Licences de la police Alegreya et du moteur Godot", ""])
		items += ["-", ["main", "Menu principal", "exit", "Quitter cette partie (en ligne : quitter le salon)", ""],
			["quit", "Quitter le jeu", "quit", "Fermer Caringie", "DangerButton"]]
		var sub := "Tour %d / %d · Maison %s" % [game.turn, GameData.MAX_TURN, game.fname(acting_house)]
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
			if game == null:
				rules_win.open()
			else:
				_set_panel("rules", true)
		"settings":
			if game == null:
				settings_win.panel.set_open(true)
			else:
				_set_panel("settings", true)
		"keys":
			keys_win.open()
		"licences":
			if game == null:
				settings_win.licences_panel.set_open(true)
			else:
				_set_panel("licences", true)
		"tutorial":
			if game == null:
				_learning_game()
			else:
				_start_tutorial()
		"saves":
			save_store.open_window()
		"save":
			var err := save_store.save_game()
			_snack(err if err != "" else "Partie enregistrée (tour %d)." % game.turn, "error" if err != "" else "ok")
		"main", "quit":
			_ask_quit(id)


## Menu principal ou quitter : demande confirmation (sauf à la mise en place).
func _ask_quit(what: String) -> void:
	_quit_action = what
	if what != "load":
		_pending_load = {}
	if game == null:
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
	elif game.over:
		msg = "La partie est terminée."
	quit_dlg.dialog_text = msg
	quit_dlg.dialog_autowrap = true
	quit_dlg.popup_centered(Vector2i(480, 0))


func _do_quit() -> void:
	if game != null and net.role != "client" and not game.over and game_id != "" and settings_io:
		save_store.save_game()
	if _quit_action == "quit":
		get_tree().quit()
		return
	tutorial.stop(false)
	dice_table.close(false)
	reconnect.stop()
	net.leave()
	setup.build()
	if _quit_action == "load" and not _pending_load.is_empty():
		var pl := _pending_load
		_pending_load = {}
		save_store.resume(pl.d, pl.how)


# --- Tutoriel et table des dés du début de partie ------------------------------------------

## Début de partie : proposer le tutoriel (sauf si le joueur a dit « ne plus demander »).
func _offer_tutorial() -> void:
	if not settings.tutorial_ask or not settings_io or tutorial.running():
		return
	var d := ConfirmationDialog.new()
	d.title = "Tutoriel"
	d.ok_button_text = "Suivre le tutoriel"
	d.cancel_button_text = "Pas maintenant"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var l := Widgets.label("Une visite guidée de l'interface sur cette partie : la carte, les ressources, recruter, déplacer, attaquer, les héros, la fin du tour. Environ 5 minutes ; vous jouez pendant les explications.%s" % ("" if not settings.tutorial_done else "\n\nVous l'avez déjà suivi une fois."))
	l.custom_minimum_size = Vector2(440, 0)
	v.add_child(l)
	var never := CheckBox.new()
	never.text = "Ne plus demander (le tutoriel reste dans le menu Échap et les Paramètres)"
	v.add_child(never)
	d.add_child(v)
	overlay_root.add_child(d)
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
	if setup.pick_house == "":
		setup.pick_house = GameData.PLAYERS[0]
	if setup.pick_heroes.size() != 2:
		setup.pick_heroes = {"str": true, "cha": true}
	set_meta("tuto_pending", true)
	_start_game()


## Nouvelle partie : la table des dés rejoue le tirage de l'ordre du tour (Game.start_rolls).
## Faux si la partie a été quittée entre-temps : l'appelant s'arrête là.
func _show_dice() -> bool:
	if game == null or game.start_rolls.is_empty() or (not settings_io and not dice_test):
		_dice_finish()
		return true
	var seats: Array = GameData.PLAYERS.filter(func(p): return game.order.has(p))
	var mine := player_house if house_control.get(player_house, "") == "player" else ""
	var online: bool = net.is_online()
	# la même table partout : chaque joueur lance son dé sur son écran, les autres le voient rouler
	dice_table.open(seats, _dice_src, mine, online or settings.dice == "manual", game.fname, online)
	if net.role != "client":
		_dice_drive()   # l'ordinateur lance ses dés ; pas attendu : la table vit sa vie
	var done: bool = await dice_table.closed
	return done and game != null


## Ce que la table des dés lit à chaque image (l'état de g, remplacé en ligne à chaque envoi).
func _dice_src() -> Dictionary:
	if game == null:
		return {"rounds": [], "wait": false, "order": []}
	return {"rounds": game.start_rolls, "wait": game.dice_wait, "order": game.order}


## Ordre encore à tirer sans table (pas d'affichage, partie reprise) : tous les dés d'ici.
func _dice_finish() -> void:
	if game != null and game.dice_wait and net.role != "client":
		game.order_roll_all()
		net_sync.push(true)


## Un dé que lance son joueur, sur son écran (personne d'autre, sans limite de temps) :
## une maison jouée par un joueur, en ligne, ou la sienne en mode « Je lance mon dé ».
func _dice_clicker(pid: String) -> bool:
	if house_control.get(pid, "") != "player":
		return false
	return net.is_online() or (pid == player_house and settings.dice == "manual")


## Hôte (ou seul), table ouverte : les dés des maisons sans joueur roulent dès leur lancer.
func _dice_drive() -> void:
	while game != null and game.dice_wait and dice_table.is_open():
		var rolled := false
		for pid in game.order_dice_group():
			if game.order_roll_reason(pid) == "" and not _dice_clicker(pid):
				game.order_roll(pid)
				rolled = true
		if rolled:
			net_sync.push()
		await get_tree().process_frame


## Le joueur de cet écran lance son dé : tiré ici (hôte, seul), sinon demandé à l'hôte.
func _on_dice_roll(pid: String) -> void:
	if net.role == "client":
		net.send_act("dice", [pid])
		return
	if game != null and game.order_roll_reason(pid) == "":
		game.order_roll(pid)
		net_sync.push()


## Hôte, après la table des dés : la partie (l'ordinateur) ne commence que quand chaque
## joueur a fermé sa table, ou après DICE_WAIT secondes. Le tutoriel attend aussi.
const DICE_WAIT := 45.0
var _dice_done := {}   # hôte : pair -> table des dés fermée
func _wait_dice_all() -> void:
	var t0 := Time.get_ticks_msec()
	var told := false
	while game != null and is_inside_tree() and (Time.get_ticks_msec() - t0) < DICE_WAIT * 1000.0:
		var left: Array = net.lobby.keys().filter(func(id): return id != 1 and not _dice_done.has(id))
		if left.is_empty():
			return
		if not told:
			told = true
			_snack("En attente des autres joueurs : ils regardent encore la table des dés (%s)." % ", ".join(left.map(net.name_of)), "info")
		await get_tree().process_frame


func _start_tutorial() -> void:
	if game == null:
		return
	menu.close()
	_close_pop()
	hud_layer.visible = true
	for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
		p.set_open(true)
	_sync_dock()
	tutorial.set_steps(_tutorial_steps())
	tutorial.start()


func _on_tutorial_end(completed: bool) -> void:
	if completed:
		settings.tutorial_done = true
		_save_settings()
		_snack("Tutoriel terminé. Il reste dans le menu Échap. Bonne partie !", "ok")
	elif game != null:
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
	if sel_card.kind != "prov" or sel_prov < 0:
		_select_prov(sel_prov if sel_prov >= 0 else _my_capital(), true)


## Chaque étape du tutoriel : l'interface visible (H l'a peut-être masquée), la fenêtre
## centrale fermée si l'étape montre quelque chose, et le panneau montré ouvert.
func _on_tuto_step(i: int) -> void:
	if game == null or i < 0 or i >= tutorial.steps.size():
		return
	var s: Dictionary = tutorial.steps[i]
	if not hud_layer.visible:
		hud_layer.visible = true
	if s.has("target") and open_center_window != "":
		_close_pop()
	if s.has("panel"):
		_set_panel(s.panel, true)
	_sync_dock()


## Les étapes du tutoriel : texte, élément montré, geste attendu (facultatif).
func _tutorial_steps() -> Array:
	var cap := _my_capital()
	var pend0: int = game.players[acting_house].pending.size()
	var turn0: int = game.turn
	var st := []
	st.append({"t": "Bienvenue en Caringie", "b": "Vous dirigez la maison %s. Objectif : le plus de Prestige au tour %d, ou %d capitales sur 12 pour une victoire immédiate. Ce tutoriel présente l'interface pas à pas ; vous jouez réellement pendant les explications.\n\nSuivant pour continuer, Précédent pour revenir en arrière. La croix ferme le tutoriel." % [game.fname(acting_house), GameData.MAX_TURN, GameData.CAPITAL_MAJORITY]})
	st.append({"t": "La carte", "b": "Glisser (clic gauche ou droit maintenu) : déplacer la carte. Molette ou + / − : zoomer. Flèches ou ZQSD : faire défiler. F ou double clic dans le vide : toute la carte.\n\nLes couleurs sont celles des maisons ; une province hachurée est disputée (des ennemis y campent).", "target": func(): return Rect2(get_viewport_rect().size * Vector2(0.3, 0.3), get_viewport_rect().size * Vector2(0.4, 0.4))})
	st.append({"t": "Votre maison et vos ressources", "b": "En haut : le tour, vos Richesses (R) et votre revenu par tour, votre Prestige et votre rang, les capitales tenues. Survolez un terme souligné pour l'expliquer ; un clic ouvre la règle correspondante.", "target": func(): return _rect(top_bar.house_lbl.get_parent().get_parent().get_parent())})
	st.append({"t": "Actions d'Autorité", "b": "Vous disposez de 3 Actions d'Autorité par tour : recruter, déplacer, ravitailler, influencer… coûtent chacun une Action. Les héros ont en plus une activation gratuite par tour.", "target": func(): return _rect(top_bar.acts_lbl)})
	st.append({"t": "Choisir une province", "b": "Un clic sur une province la choisit : la carte s'en rapproche et se centre dessus. ⌂ dans la barre du bas (ou Origine) ramène à votre capitale.", "todo": "Cliquez sur votre capitale, %s." % game.provinces[cap].name if cap >= 0 else "Cliquez sur une province.",
		"target": func(): return map.screen_rect(cap), "wait": func(): return sel_prov == cap and sel_card.kind == "prov",
		"enter": func(): map.focus(cap)})
	st.append({"t": "Ce qu'il y a ici", "b": "La colonne « Sélection », à droite, indique ce qui s'y trouve : propriétaire, revenu, compagnies (à cocher pour leur donner un ordre), héros, quête, chances de bataille.", "target": func(): return _rect(sel_card.panel), "panel": "ctx", "enter": _tuto_prov_card})
	st.append({"t": "Ce que vous pouvez ordonner", "b": "Sous la province, dans la même colonne : les ordres possibles. Sous un bouton grisé, la raison est indiquée (elle s'affiche aussi au clic).", "target": _ord_rect, "panel": "ctx", "enter": _tuto_prov_card})
	st.append({"t": "Recruter", "b": "Dans votre capitale, recrutez une compagnie : elle coûte des Richesses et une Action, et arrive au tour suivant.", "todo": "Recrutez une compagnie (Sélection → Recruter).",
		"target": _ord_rect, "panel": "ctx", "wait": func(): return game.players[acting_house].pending.size() > pend0 or game.turn != turn0,
		"enter": func(): if cap >= 0 and (sel_prov != cap or sel_card.kind != "prov"): _select_prov(cap, true)})
	st.append({"t": "Déplacer", "b": "Cochez des compagnies dans la Sélection, puis cliquez sur « Déplacer » juste en dessous : les provinces atteignables passent en vert et le chemin suit la souris. Cliquez sur la destination. Échap ou clic droit : annuler.\n\nN : la prochaine province où une compagnie peut encore marcher (pastille verte sur la carte).", "target": func(): return _rect(sel_card.panel), "panel": "ctx"})
	st.append({"t": "Batailles", "b": "Quand vos compagnies partagent une province avec l'ennemi, « Attaquer » apparaît sous les compagnies, avec vos chances de victoire. Survoler la province sur la carte les affiche aussi. Les compagnies cochées sont engagées (toutes si aucune n'est cochée).", "target": func(): return _rect(sel_card.panel), "panel": "ctx"})
	st.append({"t": "Vos héros", "b": "Leurs portraits sont ici. Un clic sur un portrait ouvre la fiche du héros et ses actions dans la Sélection, à droite : se déplacer, quête, Influence, duel, Éther. Sa première action l'active.", "todo": "Cliquez sur un portrait de héros.",
		"target": func(): return _rect(hero_bar.panel), "panel": "heroes", "wait": func(): return sel_card.kind == "hero"})
	st.append({"t": "Influence et Partie", "b": "Ces boutons ouvrent l'Influence (paliers auprès des autres maisons : alliance, intégration) et la Partie (classement, quêtes, événements). Survolez un bouton de la barre du bas pour voir son nom et son raccourci.", "target": func(): return _dock_pair("inf", "info")})
	st.append({"t": "Le journal", "b": "Tout ce qui s'est passé, filtrable (Moi, Combats). Un clic sur une ligne la détaille et montre la province sur la carte.", "target": func(): return _rect(journal_panel.panel), "panel": "journal"})
	st.append({"t": "La barre du bas", "b": "Elle ouvre et ferme chaque panneau (chacun a son raccourci, affiché au survol et modifiable dans les Paramètres). Les panneaux se déplacent par leur titre, se replient (double clic) et se redimensionnent par leur coin. %s masque tout, %s coupe les sons et %s la musique, un clic milieu épingle une infobulle. Les Règles%s ont leur bouton ici (un terme souligné les ouvre aussi, sur son passage) ; Paramètres%s est dans le menu (Échap)." % [Keybinds.first_label("hide"), Keybinds.first_label("mute"), Keybinds.first_label("mute_music"), Keybinds.hint("p_rules"), Keybinds.hint("p_settings")], "target": func(): return _rect(dock_btns["ctx"].get_parent().get_parent()) if dock_btns.has("ctx") else Rect2()})
	st.append({"t": "Finir le tour", "b": "Le bouton indique ce qu'il vous reste (« 2 Actions · Fin du tour »)%s. Les actions encore possibles : clic sur « Actions », en haut%s. %s annule une action sans dé. Le bouton pulse quand tout est joué." % [Keybinds.hint("end_turn"), Keybinds.hint("todo"), Keybinds.first_label("undo")], "target": func(): return _rect(end_v)})
	st.append({"t": "Le menu", "b": "Échap, ou ce bouton à droite de la barre du bas, ouvre le menu : reprendre, règles, paramètres (taille de l'interface, rendu du texte, sons, animations, vitesse des infobulles…), ce tutoriel, sauvegarder, menu principal, quitter. La version du jeu (%s) y est écrite, comme sur l'écran d'accueil.\n\nÀ vous de jouer !" % Version.current(), "target": func(): return _rect(menu_btn)})
	return st


# --- Retours visuels ------------------------------------------------------------

## Compare la partie à ce qui était affiché au dernier rafraîchissement : figurines
## qui marchent, éclats des conquêtes et des pertes, chiffres flottants des ressources.
## Marche pour tout ce qui change la partie (ses ordres, l'ordinateur, l'hôte en ligne).
func _feedback() -> void:
	var P: Dictionary = game.players[acting_house]
	var now := {"u": {}, "h": {}, "own": [], "r": P.r, "pr": P.pr, "me": acting_house}
	for u in game.units:
		now.u[u.id] = [u.prov, u.fac, u.type]
	for h in game.heroes:
		now.h[h.id] = h.prov
	for p in game.provinces:
		now.own.append(p.owner)
	var old := _seen
	_seen = now
	if old.is_empty() or old.me != acting_house or ai_fast or map == null or old.own.size() != now.own.size():
		return
	var moves := 0
	for id in now.u:
		if old.u.has(id) and old.u[id][0] != now.u[id][0] and moves < 16:
			map.travel(old.u[id][0], now.u[id][0], Look.unit_tex(now.u[id][1], now.u[id][2]), Look.col(now.u[id][1]))
			moves += 1
	for id in now.h:
		if old.h.has(id) and old.h[id] != now.h[id]:
			var h: Dictionary = game.hero(id)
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
	var top = game.logs[0] if not game.logs.is_empty() else null
	var old = _cue_top
	_cue_top = top
	if old == null or top == null or old == top or ai_fast or map == null:
		return
	var fresh := []
	for l in game.logs:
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
	if d == 0 or not top_bar.stat_vals.has(key):
		return
	var l: Label = top_bar.stat_vals[key][0]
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
	if game == null or game.over or not settings.voices:
		return
	var n: int = (game.turn - 1) * game.order.size() + game.cur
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
	if game == null or game.over or not net.is_online():
		return out
	for i in range(game.cur, game.order.size()):
		var pid: String = game.order[i]
		if pid != acting_house and pid != player_house and house_control.get(pid, "ai") in ["player", "mj"]:
			out.append(pid)
	return out


## « Bérénice (Contus) » : le joueur d'une maison, sinon la maison seule.
func _player_label(pid: String) -> String:
	var nm := ""
	if house_control.get(pid, "") == "mj":
		nm = "MJ"
	else:
		for id in net.lobby:
			if net.lobby[id].get("house", "") == pid:
				nm = net.name_of(id)
		if nm == "":
			nm = seat_names.get(pid, "")
	return "%s (%s)" % [nm, game.fname(pid)] if nm != "" else game.fname(pid)


func _turn_cue() -> void:
	sfx.play("turn")
	fx.pulse(top_bar.house_lbl, 1.25, _fc(acting_house))
	fx.pulse(top_bar.whose_lbl, 1.4, UITheme.SUCCESS)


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
	var t := Widgets.nowrap(Widgets.label(text, "TitleLabel", col))
	t.add_theme_font_size_override("font_size", UITheme.FS_H1 + 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var s := Widgets.nowrap(Widgets.label(sub, "MutedLabel", UITheme.TEXT))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	overlay_root.add_child(pc)
	overlay_root.move_child(pc, 0)   # sous le menu, le tutoriel et le bandeau bref
	pc.reset_size()
	var vp := get_viewport_rect().size
	pc.position = Vector2(roundf((vp.x - pc.size.x) / 2.0), TOP_H + 40.0)
	turn_banner = pc
	sfx.play(sound)
	if not settings.anim:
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
	if on and settings.anim:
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
	if hud_layer.visible:
		for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
			if p.visible and p.position.x < vp.x * 0.3:
				l = maxf(l, p.position.x + p.size.x)
		for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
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


# --- Briques d'interface liées à la partie, infobulles des termes (le reste : Widgets) -----

func _clear(n: Node) -> void:
	for c in n.get_children():
		if c == net or c == overlay or c == updater:
			continue
		n.remove_child(c)
		c.queue_free()


## En-tête de maison : l'emblème de la maison (forme, couleur) devant le titre ;
## sans maison (province neutre), le titre seul.
func _faction_title(parent: Node, fid: String, text: String) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	if fid != "" and game != null and game.players.has(fid):
		var em := Control.new()
		em.custom_minimum_size = Vector2(26, 26)
		em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		em.tooltip_text = "Maison %s" % game.fname(fid)
		em.draw.connect(func(): Look.draw_emblem(em, fid, em.size / 2.0, 11.0, Look.col(fid), UITheme.BG))
		h.add_child(em)
	var t := Widgets.label(text, "TitleLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)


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
	var term_name := key
	var sec := ""
	if HINTS.has(key):
		term_name = HINTS[key][0]
		sec = HINTS[key][1]
	elif GameData.UNITS.has(key):
		term_name = UNIT_TIP.get(key, GameData.UNITS[key].n)
		sec = "Troupes"
	var e: Array = idx.get(term_name, ["", ""])
	if e[0] == "":
		return ""
	if sec == "":
		sec = e[1]
	var title: String = term_name.replace("R = ", "")
	var txt: String = e[0]
	if key == "cap":
		txt += " Ce prototype : %d capitales sur 12." % GameData.CAPITAL_MAJORITY
	if GameData.UNITS.has(key):
		var ut: Dictionary = GameData.UNITS[key]
		title = "%s · Att %d · Déf %d%s" % [ut.n, ut.a, ut.d, (" · %d R" % ut.c) if ut.c > 0 else ""]
	return Widgets.wrap_tip("%s\n%s%s" % [title, txt, ("\n\nClic : règle « %s »" % sec) if sec != "" else ""])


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
			rules_win.open(sec, _tip_name(key)))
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
			rules_win.open(sec, _tip_name(m.substr(6)))


# --- Réglages : palette, settings.cfg, taille de l'interface, son et musique ---------------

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


## Palette à poser avant de construire le thème : celle des réglages, ou --palette=nom
## (captures), sinon le parchemin.
func _peek_palette(targs: PackedStringArray) -> String:
	for a in targs:
		if a.begins_with("--palette="):
			return a.get_slice("=", 1)
	var cf := ConfigFile.new()
	if not ("--shot" in targs or "--shot-sizes" in targs or "--shot-panels" in targs) and cf.load(SETTINGS_FILE) == OK:
		settings.palette = str(cf.get_value("ui", "palette", "parchemin"))
	return settings.palette


## Change de thème en jeu : nouveau thème, puis l'écran en cours reconstruit
## (Paramètres rouverts) pour que chaque contrôle reprenne les couleurs.
func _apply_palette() -> void:
	UITheme.use_palette(settings.palette)
	var th := UITheme.build()
	get_window().theme = th
	if overlay_root:
		overlay_root.theme = th
	menu.restyle()   # menu Échap et bulle du tutoriel : fonds posés à leur création
	tutorial.restyle()
	var tuto_at: int = tutorial.idx if tutorial.running() else -1
	tutorial.stop(false, true)   # l'interface est reconstruite : le tutoriel reprend à la même étape
	if game == null:
		setup.build()
		if settings_win.panel:
			settings_win.panel.set_open(true)
	else:
		_build_game_ui()
		_set_panel("settings", true)
		if tuto_at >= 0:
			tutorial.set_steps(_tutorial_steps())
			tutorial.start(tuto_at)
	sfx.play("confirm")


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if settings_io and cf.load(SETTINGS_FILE) == OK:
		for k in settings:
			var v = cf.get_value("ui", k, settings[k])
			if typeof(v) == typeof(settings[k]) or (v is float and settings[k] is int) or (v is int and settings[k] is float):
				settings[k] = type_convert(v, typeof(settings[k]))
		if not cf.has_section_key("ui", "sound_volume") and cf.has_section_key("ui", "volume"):
			settings.sound_volume = float(cf.get_value("ui", "volume", settings.sound_volume))   # réglage d'avant la musique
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
	for k in settings:
		cf.set_value("ui", k, settings[k])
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
		if settings.fullscreen != fs:
			w.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	HudPanel.opacity = settings.opacity
	HudPanel.animate = settings.anim and settings_io   # essais (--shot…) : tailles posées d'un coup
	if UITheme.text_mode != settings.text:
		UITheme.apply_text(settings.text)
		var th := w.theme
		w.theme = null   # les contrôles reprennent leurs polices (re-mise en forme du texte)
		w.theme = th
		if overlay_root:
			overlay_root.theme = null
			overlay_root.theme = th
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", settings.tip_delay)   # fenêtres créées ensuite
	if sfx:
		sfx.sound_volume = 0.0 if settings.mute else settings.sound_volume
		sfx.music_volume = 0.0 if settings.mute_music else settings.music_volume
	_sync_mute_btns()
	if fx:
		fx.anim = settings.anim
		snackbar.anim = settings.anim
	if map:
		map.anim = settings.anim
	if game != null and sel_card.panel != null:
		for p in _panels():
			p.restyle()
		hero_bar._shown_count = -1   # la taille des portraits a pu changer
		hero_bar.fill()
	elif settings_win.panel:
		settings_win.panel.restyle()
		if keys_win.panel:
			keys_win.panel.restyle()
		if settings_win.licences_panel:
			settings_win.licences_panel.restyle()
		if rules_win.panel:
			rules_win.panel.restyle()


## Applique « Taille de l'interface », réduite s'il le faut pour que le canevas reste
## au moins MIN_CANVAS dans cette fenêtre. Rappelé à chaque changement de taille.
## « Mise à l'échelle » : fit, le canevas de base 1600×900 suit la taille de la fenêtre ;
## native, un pixel du canevas est un pixel de l'écran (× DPI de l'écran / 96), le
## plus net, et la taille de l'interface peut monter jusqu'à 300 % sur un grand écran.
func _fit_scale() -> void:
	var w := get_window()
	var base := Vector2i(1600, 900)
	var k := 1.0
	if settings.scale_mode == "native" and DisplayServer.get_name() != "headless" and w.size.x > 0 and w.size.y > 0:
		base = w.size
		k = maxf(1.0, DisplayServer.screen_get_dpi(w.current_screen) / 96.0)
	if w.content_scale_size != base:
		w.content_scale_size = base
	var c1 := get_viewport_rect().size * w.content_scale_factor   # canevas à 100 %
	var cap := minf(c1.x / MIN_CANVAS.x, c1.y / MIN_CANVAS.y)
	var f := minf(settings.scale * k, maxf(cap, 0.5))
	if absf(w.content_scale_factor - f) > 0.005:
		w.content_scale_factor = f
	if settings_win.scale_note and is_instance_valid(settings_win.scale_note):
		settings_win.scale_note.visible = f < settings.scale * k - 0.005
		settings_win.scale_note.text = "Fenêtre trop petite pour %d %% : %d %% appliqués. Agrandissez-la (ou choisissez « Pixels de l'écran ») pour aller plus loin." % [roundi(settings.scale * k * 100), roundi(f * 100)]


## Mise en place : cadres côte à côte, ou l'un sous l'autre si le canevas est trop étroit.
func _stack_setup() -> void:
	if setup.columns != null and is_instance_valid(setup.columns):
		setup.columns.vertical = get_viewport_rect().size.x < SETUP_W


func _set_cfg(k: String, v) -> void:
	settings[k] = v
	if k == "palette":
		_save_settings()
		_apply_palette.call_deferred()
		return
	if k == "sound_volume":
		settings.mute = false   # choisir un volume rétablit les sons
	if k == "music_volume":
		settings.mute_music = false   # de même pour la musique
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
	return settings.mute or settings.sound_volume <= 0.001


## Musique de fond d'une partie (neuve, reprise ou en ligne) ; continue si elle joue
## déjà. Pas dans les vidéos (--trailer) : leur musique est ajoutée au montage.
func _play_music() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--trailer")):
		sfx.play_music(MUSIC)


func _music_silent() -> bool:
	return settings.mute_music or settings.music_volume <= 0.001


func _toggle_mute() -> void:
	if _silent():
		settings.mute = false
		if settings.sound_volume <= 0.001:
			settings.sound_volume = 0.7
	else:
		settings.mute = true
	_apply_settings()
	_save_settings()
	sfx.play("confirm")
	if is_instance_valid(snackbar):
		snackbar.show_msg("Sons coupés (%s pour les rétablir)" % Keybinds.first_label("mute") if _silent() else "Sons rétablis")


func _toggle_music() -> void:
	if _music_silent():
		settings.mute_music = false
		if settings.music_volume <= 0.001:
			settings.music_volume = 0.7
	else:
		settings.mute_music = true
	_apply_settings()
	_save_settings()
	sfx.play("confirm")
	if is_instance_valid(snackbar):
		snackbar.show_msg("Musique coupée (%s pour la rétablir)" % Keybinds.first_label("mute_music") if _music_silent() else "Musique rétablie")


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
	cf.set_value("gui", "timers/tooltip_delay_sec", settings.tip_delay)
	cf.save(ENGINE_FILE)


func _restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _tutorial_from_settings() -> void:
	if game != null:
		_start_tutorial()
	else:
		settings_win.panel.set_open(false)
		_learning_game()


func _reset_layout() -> void:
	if game == null or sel_card.panel == null:
		for p in [rules_win.panel, settings_win.panel, keys_win.panel, settings_win.licences_panel]:
			if p:
				p.reset()
		return
	for p in _panels():
		p.reset()
	for p in [sel_card.panel, hero_bar.panel]:
		p.visible = true
	journal_panel.panel.visible = false
	hud_layer.visible = true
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


# --- Lancement d'une partie (nouvelle ou reprise) ------------------------------------------

## Seul ou hôte : met la partie en place (nouvelle ou reprise) avec les choix du salon.
## Client : le même bouton dit « je suis prêt ».
func _start_game() -> void:
	if net.role == "client":
		setup.pick_ready = not setup.pick_ready
		setup.check()
		return
	var fresh := resume_data.is_empty()
	var picks: Dictionary = net.lobby if net.role == "host" else {1: net_sync.pick()}
	var claimed := {}
	for id in picks:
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
		game = Game.new()
		game.setup(hh, 0, true)   # l'ordre du tour : dé par dé, à la table des dés (_show_dice)
		for h in game.heroes:
			if claimed.has(h.fac):
				Look.genders[h.id] = picks[claimed[h.fac]].genders.get(h.type, "m")
		game_id = "%s_%06x" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("T", "-"), randi() & 0xffffff]
		save_store.saved_turn = -1
	else:
		var d: Dictionary = resume_data
		game = Game.new()
		game.load_state(d.state)
		game.popups = []
		game.rng.seed = d.seed
		game.rng.state = d.rng
		Look.reset()
		Look.sets = Dictionary(d.sets).duplicate()
		Look.genders = Dictionary(d.genders).duplicate()
		game_id = d.id
		save_store.saved_turn = game.turn
		game.log_msg("Partie reprise au tour %d." % game.turn, "", -1, "turn")
	house_control = {}
	for pid in game.order:
		var c := "ai"
		if claimed.has(pid):
			c = "player"
		elif net.role == "host":
			c = net.seat(pid)
		house_control[pid] = c
		game.humans[pid] = c in ["player", "mj"]
	player_house = picks[1].get("house", "")
	acting_house = player_house if player_house != "" else game.order[0]
	lead_peer = net.lead_peer() if net.role == "host" else 1
	_last_cur = ""
	resume_data = {}
	if net.role == "host":
		net_sync._last_sent = PackedByteArray()
		net_sync._acks = {}
		net_sync._logs_sent = {}
		away = {}
		waiting = {}
		net.start({"state": game.to_state(), "sets": Look.sets, "genders": Look.genders, "ctrl": house_control, "id": game_id, "lead": lead_peer, "fresh": fresh})
	_build_game_ui()
	_play_music()
	sel_prov = _my_capital()
	_refresh()
	if map:
		map.focus.call_deferred(sel_prov, 1.4)
	var guided: bool = get_meta("tuto_pending", false)
	set_meta("tuto_pending", false)
	_dice_done = {}
	var shown: bool = fresh and not game.start_rolls.is_empty() and (settings_io or dice_test)   # comme _show_dice
	if not fresh:
		_dice_finish()   # partie reprise en plein tirage : les dés restants tirés d'ici
	if fresh and not await _show_dice():
		return
	if net.role == "host" and shown:
		await _wait_dice_all()
		if game == null:
			return
	await _run_ai()
	_refresh()
	while is_inside_tree() and is_instance_valid(popup_dlg) and popup_dlg.visible:  # tirage de l'ordre du tour lu d'abord
		await get_tree().process_frame
	if game != null and not game.over:
		if guided:
			_start_tutorial()
		elif game.turn <= 1:
			_offer_tutorial()


# --- Interface de jeu --------------------------------------------------------

func _build_game_ui() -> void:
	_clear(self)
	if tutorial:
		tutorial.stop(false)
	journal_panel.selected = null
	sel_card.kind = "prov"
	open_center_window = ""
	_ctx_by_pop = false
	_hid_by_pop.clear()
	sel_card.recap = []
	sel_card.recap_since = null
	center_windows = {}
	dock_btns = {}
	hero_bar._shown_count = -1
	map = MapView.new()
	map.game = game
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
	hud_layer = Control.new()
	hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_layer)
	end_ask = settings.confirm_end
	top_bar.build(hud)
	players_table.build(hud_layer)
	_build_alerts(hud)
	hero_bar.build(hud_layer)
	sel_card.build(hud_layer)
	journal_panel.build(hud_layer)
	_build_scrim(hud_layer)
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
	influence_win.box = _build_pop(hud_layer, "inf", "Influence")
	info_win.box = _build_pop(hud_layer, "info", "Partie")
	stats_box = _build_pop(hud_layer, "stats", "Statistiques")
	if _notif_open():   # liste d'une partie précédente
		_notif_menu.queue_free()
	_notif_menu = null
	notif_log = []
	notif_seen = 0
	end_screen.box = _build_pop(hud_layer, "end", "Fin de partie")
	away_panel = Widgets.float_panel(hud)
	away_panel.custom_minimum_size = Vector2(560, 0)
	away_box = VBoxContainer.new()
	away_panel.add_child(away_box)
	away_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(TOP_H) + 8)
	away_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	away_panel.visible = false
	mj_panel.box = _build_pop(hud_layer, "mj", "Maître du jeu") if is_mj else null
	center_windows["rules"] = rules_win.build(hud_layer, TOP_H / 2.0)
	center_windows["rules"].changed.connect(_on_panel_changed)
	center_windows["settings"] = settings_win.build(hud_layer, TOP_H / 2.0)
	center_windows["settings"].visible = false
	center_windows["settings"].changed.connect(_on_panel_changed)
	center_windows["keys"] = keys_win.build(hud_layer, TOP_H / 2.0)
	center_windows["keys"].changed.connect(_on_panel_changed)
	center_windows["licences"] = settings_win.build_licences(hud_layer, TOP_H / 2.0)
	center_windows["licences"].changed.connect(_on_panel_changed)
	for p in _panels():
		p.top_min = TOP_H
		_pop_on_show(p)
	for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
		p.max_frac.x = 0.4   # panneaux de côté : la carte reste visible
		p.changed.connect(_sync_view_offset.call_deferred)
	sel_card.panel.max_frac.x = RAIL_FRAC
	sel_card.panel.bottom_min = END_RESERVE   # le bouton de fin du tour ne couvre pas les ordres
	for p in center_windows.values():
		p.bottom_min = DOCK_H   # fenêtres centrales : la barre du bas ne couvre pas leurs dernières lignes
	_build_dock(hud)
	_load_layout()
	_build_dialogs()
	_seen = {}
	_cue_top = null
	map.anim = settings.anim
	_sync_view_offset.call_deferred()


## Un panneau qui s'ouvre apparaît en fondu (et le son d'ouverture).
func _pop_on_show(p: Control) -> void:
	p.visibility_changed.connect(func():
		if p.visible and fx:
			fx.pop_in(p, 0.97, 0.14))


## Cadre du tutoriel sur les ordres : la colonne défile jusqu'à eux, puis leur partie
## visible ; la colonne entière s'ils sont hors de vue.
func _ord_rect() -> Rect2:
	var sc := sel_card.orders_box.get_parent().get_parent() as ScrollContainer
	if sc:
		sc.ensure_control_visible(sel_card.orders_box)
	var r := _rect(sel_card.orders_box).intersection(_rect(sel_card.panel))
	return r if r.has_area() else _rect(sel_card.panel)


## Recentre la carte sur la sélection (province, ou celle du héros), zoom de sélection.
func _focus_sel() -> void:
	if game == null:
		return
	var p := sel_prov
	if sel_card.kind == "hero":
		var h: Dictionary = game.hero(sel_card.hero_id)
		if not h.is_empty():
			p = h.prov
	if p < 0:
		return
	_sync_view_offset()
	map.focus(p, MapView.SEL_ZOOM)
	map.ripple(game.provinces[p].pos, UITheme.GOLD_HI)


## Bouton ou case dont le texte passe à la ligne : il ne force pas la largeur de la
## colonne de sélection (bornée à RAIL_FRAC de la vue).
func _wrap_btn(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Bouton d'ordre : pleine largeur, icône à gauche ; grisé avec sa raison (_btn).
func _obtn(t: String, icon: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := Widgets.btn(t, cb, reason, tip, variation)
	var col := UITheme.GOLD_INK if variation == "PrimaryButton" else (Color("#ffd9d1") if variation == "DangerButton" else UITheme.GOLD_HI)
	b.icon = Icons.tex(icon, 20, col if reason == "" else UITheme.DISABLED)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("h_separation", 10)
	return b


## Bouton de fin du tour, en bas à droite, avec ce qui reste à jouer.
func _build_end(hud: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_END   # la boîte garde sa plus grande hauteur : le bouton reste collé en bas
	hud.add_child(v)
	undo_btn = Widgets.btn("", _undo, "", "Revient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z")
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
			todo_menu.toggle())
	v.add_child(todo_pc)
	todo_box = VBoxContainer.new()
	todo_box.add_theme_constant_override("separation", 0)
	todo_pc.add_child(todo_box)
	turn_hint = Widgets.nowrap(Widgets.label("", "MutedLabel", UITheme.TEXT))
	turn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	todo_box.add_child(turn_hint)
	todo_list = VBoxContainer.new()
	todo_list.add_theme_constant_override("separation", 0)
	todo_box.add_child(todo_list)
	end_v = v
	# ce qui reste, en mots, puis la flèche : « 2 Actions · Fin du tour → » (_fill_end)
	turn_btn = Widgets.btn("Fin du tour", _on_turn_btn, "", "Fin du tour", "PrimaryIconButton")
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
	todo_btn.pressed.connect(todo_menu.toggle)
	todo_btn.visible = false
	row.add_child(todo_btn)
	row.add_child(turn_btn)
	turn_badge = Widgets.nowrap(Widgets.label("", "Badge"))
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
	center_windows[key] = p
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
	return [sel_card.panel, hero_bar.panel, journal_panel.panel] + center_windows.values()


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
	for spec in DOCK + mj_panel.dock():
		if spec[0] in DOCK_MENU_ONLY:
			continue   # paramètres et raccourcis : touches et menu (Échap), la barre reste courte
		var b := _icon_btn(spec[1], spec[2], spec[3], spec[4])
		b.toggle_mode = true
		b.toggled.connect(func(on): _set_panel(spec[0], on))
		h.add_child(b)
		dock_btns[spec[0]] = b
	h.add_child(VSeparator.new())
	var hide_btn := _icon_btn("hide", "Masquer les panneaux", "Masque ou réaffiche tous les panneaux : la carte seule.", "@hide")
	hide_btn.toggle_mode = true
	hide_btn.toggled.connect(func(on): hud_layer.visible = not on; _sync_dock())
	h.add_child(hide_btn)
	dock_btns["hide"] = hide_btn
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
		keys_win.tip_btns.append(b)
		key = Keybinds.text(key.substr(1), " ou ")
	b.tooltip_text = Widgets.wrap_tip("%s\n%s%s" % [title, desc, ("\nRaccourci : " + key) if key != "" else ""], 52)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 40)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = "IconButton"
	return b


## Ouvre ou ferme un panneau ; en ouvrir un réaffiche les panneaux masqués (H).
func _set_panel(k: String, on: bool) -> void:
	if on and not hud_layer.visible:
		hud_layer.visible = true
	match k:
		"ctx":
			if on and open_center_window != "":
				_close_pop()   # la fenêtre centrale rend sa place
			sel_card.panel.set_open(on)
			if on:
				_refresh()
		"heroes":
			hero_bar.panel.set_open(on)
		"journal":
			journal_panel.panel.set_open(on)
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
			return sel_card.panel.visible
		"heroes":
			return hero_bar.panel.visible
		"journal":
			return journal_panel.panel.visible
		"hide":
			return not hud_layer.visible
		"notifs":
			return _notif_open()
	return open_center_window == k


func _sync_dock() -> void:
	for k in dock_btns:
		dock_btns[k].set_pressed_no_signal(_panel_open(k))


func _on_panel_changed() -> void:
	open_center_window = ""
	for k in center_windows:
		if center_windows[k].visible:
			open_center_window = k
	if open_center_window == "":
		_restore_ctx()   # fenêtre centrale fermée par sa croix
	_sync_scrim()
	_sync_dock()
	_save_layout()
	if game != null and is_instance_valid(turn_btn):
		_fill_end()   # le panneau Ordres a pu bouger : l'encart de fin du tour se réajuste


## Disposition des panneaux (ouverts, repliés, tailles) dans user:// ; les
## fenêtres centrales gardent leur taille mais rouvrent fermées.
func _save_layout() -> void:
	if not layout_io or sel_card.panel == null:
		return
	var cf := ConfigFile.new()
	for p in _panels():
		var st: Dictionary = p.save_state()
		if (p == sel_card.panel and _ctx_by_pop) or p in _hid_by_pop:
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
			if old and p in [sel_card.panel, journal_panel.panel]:
				continue
			var d = cf.get_value("panels", p.key, {})
			if d is Dictionary and not d.is_empty():
				p.load_state(d)
			elif d is bool:   # ancien format : la barre des héros ne gardait que « ouverte »
				p.visible = d
	elif get_viewport_rect().size.y < SMALL_H:
		journal_panel.panel.set_collapsed(true)   # petit écran, première partie : la carte d'abord
	for p in center_windows.values():
		p.visible = false
	_sync_dock()


func _build_dialogs() -> void:
	popup_dlg = AcceptDialog.new()
	popup_dlg.min_size = Vector2i(540, 0)
	popup_dlg.confirmed.connect(_next_popup)
	popup_dlg.canceled.connect(_next_popup)
	add_child(popup_dlg)
	end_dlg = ConfirmationDialog.new()
	end_dlg.title = "Fin du tour"
	end_dlg.ok_button_text = "Terminer le tour"
	end_dlg.cancel_button_text = "Continuer à jouer"
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", UITheme.SP_3)
	end_msg = Widgets.label("")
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
	move_child(dim, popup_dlg.get_index())
	var sync := func(): dim.visible = is_instance_valid(popup_dlg) and (popup_dlg.visible or end_dlg.visible)
	popup_dlg.visibility_changed.connect(sync)
	end_dlg.visibility_changed.connect(sync)


## Une fenêtre centrale prend la place de la carte de la sélection (masquée, pas
## fermée) : elles ne s'empilent plus ; la carte revient quand la fenêtre se ferme.
func _open_pop(key: String) -> void:
	open_center_window = key
	if sel_card.panel.visible:
		_ctx_by_pop = true
		sel_card.panel.visible = false
	for k in center_windows:
		center_windows[k].visible = k == key
	_sync_scrim()
	_sync_dock()
	_refresh()
	_hide_covered.call_deferred(key)


## Une fenêtre centrale ne se pose pas sur les panneaux de côté : ceux qu'elle couvre
## se masquent le temps qu'elle reste ouverte (une seule grande chose à la fois).
func _hide_covered(key: String) -> void:
	if open_center_window != key or not center_windows.has(key):
		return
	var r: Rect2 = center_windows[key].get_global_rect().grow(-4)
	for p in [journal_panel.panel, hero_bar.panel]:
		if is_instance_valid(p) and p.visible and p.get_global_rect().intersects(r):
			p.visible = false
			_hid_by_pop.append(p)
	_sync_dock()


func _close_pop() -> void:
	open_center_window = ""
	for k in center_windows:
		center_windows[k].visible = false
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
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and open_center_window != "end":
			_close_pop())
	parent.add_child(scrim)


func _sync_scrim() -> void:
	if not is_instance_valid(scrim):
		return
	scrim.visible = open_center_window != "" and center_windows.has(open_center_window)
	if scrim.visible:
		scrim.move_to_front()
		center_windows[open_center_window].move_to_front()


func _restore_ctx() -> void:
	if _ctx_by_pop and sel_card.panel != null:
		_ctx_by_pop = false
		sel_card.panel.visible = true
	for p in _hid_by_pop:
		if is_instance_valid(p):
			p.visible = true
	_hid_by_pop.clear()


func _toggle_pop(key: String) -> void:
	_set_panel(key, open_center_window != key)


## Capitale à recentrer : celle de départ si on la tient, sinon la première tenue.
func _my_capital() -> int:
	var capital: int = game.capital_of(acting_house)
	if capital >= 0 and game.provinces[capital].owner == acting_house:
		return capital
	var caps: Array = game.owned_capitals(acting_house)
	return caps[0] if not caps.is_empty() else capital


func _go_capital() -> void:
	if game == null:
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
	sel_card.kind = "prov"
	if open_center_window != "":
		_close_pop()
	sel_card.panel.set_open(true)
	_sync_view_offset()
	if focus:
		map.focus(p, map.SEL_ZOOM if settings.follow_sel else 0.0)
	elif settings.follow_sel:
		map.ensure_visible(p, _map_safe())
	sfx.play("select")
	_refresh()


func _show_hero(hid: int) -> void:
	var h: Dictionary = game.hero(hid)
	if h.is_empty():
		return
	if mode == "move":
		_cancel_mode()
	sel_card.kind = "hero"
	sel_card.hero_id = hid
	if h.prov != sel_prov:
		sel_units.clear()
	sel_prov = h.prov
	if open_center_window != "":
		_close_pop()
	sel_card.panel.set_open(true)
	_sync_view_offset()
	map.focus(h.prov, map.SEL_ZOOM if settings.follow_sel else 0.0)
	sfx.play("select")
	_refresh()


func _refresh() -> void:
	if game == null:
		return
	if not game.over and game.cur_pid() != _last_cur:
		_last_cur = game.cur_pid()
		undo_stack.clear()   # on n'annule que dans son propre tour
		_undo_open_move = false
		if house_control.get(_last_cur, "") == "mj" and _is_lead():
			acting_house = _last_cur
		elif player_house != "":
			acting_house = player_house
		if _last_cur == acting_house and sel_card.recap_since != null and not ai_running:
			sel_card.build_recap()
		if _my_turn() and not ai_running:
			_turn_cue()
		_maybe_voice()
	_feedback()
	_log_cues()
	if sel_card.kind == "recap" and sel_card.panel.visible and not ai_running:
		map.flash = sel_card.recap_flash()
		_recap_flash_on = true
	elif _recap_flash_on:
		map.flash = {}
		_recap_flash_on = false
	save_store.autosave()
	net_sync.push()
	top_bar.fill()
	hero_bar.fill()
	players_table.fill()
	_fill_end()
	if todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.open()   # menu « Actions possibles » ouvert : à jour (fermé si ce n'est plus ton tour)
	map.selected = sel_prov
	map.ready_pid = acting_house if _my_turn() and not ai_running else ""
	map.emblems = settings.emblems
	map.reach = {}
	map.reach_origin = -1
	if mode == "move":
		map.reach = game.unit_reach(acting_house, sel_units.keys())
		map.reach_col = UITheme.SUCCESS
		map.reach_origin = sel_prov
		map.reach_fac = acting_house
		var left: int = game.move_budget_left()
		map.set_banner("Déplacement de %d compagnie(s)%s · clic droit / Échap : annuler" % [sel_units.size(), (" · cet ordre peut encore en bouger %d" % left) if left > 0 and left < 3 else ""])
	elif mode == "hero_move":
		var h: Dictionary = game.hero(mode_hero)
		map.reach = game.hero_reach(h)
		map.reach_col = UITheme.GOLD
		map.reach_origin = h.prov
		map.reach_fac = ""
		map.set_banner("%s se déplace%s · clic droit / Échap : annuler" % [h.name, sel_card.hero_tag(mode_hero, 1)])
	elif mode == "mj_place":
		map.set_banner("MJ : cliquez sur la province où placer %s · Échap : annuler" % ("la compagnie" if mj_panel.placing.get("kind") == "unit" else "le héros"))
	elif _halted():
		map.set_banner("Partie en pause (maître du jeu)" if paused else "Partie suspendue : en attente de %s" % ", ".join(waiting.values()))
	elif ai_running:
		map.set_banner("Maison %s joue…   (Échap : accélérer)" % game.fname(game.cur_pid()))
	else:
		map.set_banner("")
	map.queue_redraw()
	sel_card.fill()
	if open_center_window == "inf":
		influence_win.fill()
	elif open_center_window == "info":
		info_win.fill()
	elif open_center_window == "stats":
		StatsView.fill(self, stats_box, game, acting_house)
	elif open_center_window == "end":
		end_screen.fill()
	elif open_center_window == "mj":
		mj_panel.fill()
	journal_panel.fill()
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
	for p in [sel_card.panel, journal_panel.panel] + center_windows.values():
		if is_instance_valid(p) and p.visible:
			p.place()


func _fill_end() -> void:
	turn_btn.icon = null if game.over else Icons.tex("end_arrow", 26, Color.WHITE)
	turn_btn.disabled = not game.over and (ai_running or not _my_turn())
	var P: Dictionary = game.players[acting_house]
	var left := []
	if not game.over and _my_turn() and not ai_running:
		if P.acts > 0:
			left.append("%d Action%s" % [P.acts, "s" if P.acts > 1 else ""])
		if P.activ > 0 and game.heroes.any(func(h): return h.fac == acting_house):
			left.append("%d activation" % P.activ)
	# un seul compteur : les points de la barre du haut ; le bouton dit ce qui reste en mots
	# (« 2 Actions · Fin du tour »), l'encart du dessus ne sert plus qu'aux messages passagers
	turn_btn.text = "Nouvelle partie" if game.over else (("%s · Fin du tour" % left[0]) if not left.is_empty() else "Fin du tour")
	if turn_btn.disabled:   # grisé : qui joue en ce moment, à la place de « Fin du tour »
		var cur: String = game.cur_pid()
		var who := _player_label(cur)
		turn_btn.text = "Partie suspendue" if _halted() else "%s joue…" % (who if who.length() <= 28 else game.fname(cur))
		turn_btn.icon = Icons.tex("hourglass", 22, Color.WHITE)
		turn_btn.tooltip_text = "Pas votre tour : %s joue%s.\nLe bouton s'allume quand c'est à vous." % [who, " (ordinateur)" if house_control.get(cur, "ai") == "ai" else ""]
		turn_btn.add_theme_color_override("font_disabled_color", Color.WHITE)
	else:
		turn_btn.remove_theme_color_override("font_disabled_color")
	turn_hint.text = ""
	turn_hint.visible = false
	turn_badge.visible = false
	_turn_glow(not game.over and _my_turn() and not ai_running and left.is_empty())
	_clear(todo_list)
	var poss: Array = todo_menu.possible() if not left.is_empty() else []
	var n_todo: int = todo_menu.items().size() if not left.is_empty() else 0
	# toujours là, pour chaque joueur : grisé hors de son tour ou quand plus rien n'est possible
	todo_btn.visible = not game.over
	todo_btn.text = str(n_todo)
	todo_btn.disabled = n_todo == 0
	if not _my_turn():
		todo_btn.tooltip_text = "Actions possibles : pas votre tour (%s joue). Le bouton s'allume à votre tour." % _player_label(game.cur_pid())
	elif n_todo == 0:
		todo_btn.tooltip_text = "Actions possibles : plus rien ce tour. Il reste à finir le tour."
	else:
		todo_btn.tooltip_text = "Actions possibles (%d) : tout ce qui reste possible ce tour ; un clic le joue ou vous y amène%s" % [n_todo, Keybinds.hint("todo")]
	var head := "Nouvelle partie" if game.over else ("Fin du tour · l'ordinateur joue…" if ai_running else "Fin du tour")
	if not turn_btn.disabled:   # grisé : l'infobulle « qui joue » posée plus haut reste
		turn_btn.tooltip_text = head + Keybinds.hint("end_turn") + ("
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
# --- Places des maisons, alertes et bandeaux -----------------------------------------------

## Nom du joueur d'une maison ("" : aucun joueur humain nommé).
func _seat_name(pid: String) -> String:
	for id in net.lobby:
		if net.lobby[id].get("house", "") == pid:
			return net.name_of(id)
	var nm: String = seat_names.get(pid, "")
	if nm == "" and pid == player_house and not net.is_online():
		nm = player_name.strip_edges()
	return nm


## Qui joue la maison, en clair : [texte, icône, couleur].
func _seat_who(pid: String) -> Array:
	if waiting.has(pid):
		return ["%s · déconnecté" % waiting[pid], "warn", UITheme.DANGER]
	match house_control.get(pid, "ai"):
		"player":
			var nm := _seat_name(pid)
			if pid == player_house:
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
	if game.kind(f) == "neutral":
		var a: String = game.allies.get(f, "")
		if a == "":
			return "%s [color=%s]Maison neutre : personne ne la joue[/color]" % [Icons.img("dot", 16, UITheme.MUTED), _hex(UITheme.MUTED)]
		who = _seat_who(a)
		pre = "Alliée de [color=%s]%s[/color], jouée par" % [_hex(_fc(a)), game.fname(a)]
	else:
		who = _seat_who(f)
	return "%s %s [color=%s][b]%s[/b][/color]" % [Icons.img(who[1], 16, who[2]), pre, _hex(who[2]), who[0]]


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
	alerts.visible = not poss.is_empty() and mode == "" and open_center_window == ""
	alerts.offset_top = players_table.bottom()
	alerts.reset_size()
	alerts.offset_left = -alerts.size.x / 2.0
	alerts.offset_right = alerts.size.x / 2.0


## L'encart au-dessus du bouton de fin du tour ne montre plus que les messages passagers
## (« Entrée à nouveau… ») ; ce qui reste est écrit sur le bouton.
func _fit_todo() -> void:
	if not is_instance_valid(todo_pc) or game == null:
		return
	todo_pc.visible = turn_hint.visible
	todo_list.visible = true


func _on_view_resized() -> void:
	if game != null:
		_fit_todo.call_deferred()


## Les notifications s'empilent au centre, juste au-dessus de la barre du bas ; une
## fenêtre centrale ouverte (règles, Influence…) les cache le temps qu'elle reste ouverte.
func _place_toasts() -> void:
	if is_instance_valid(toasts):
		toasts.offset_left = -JOURNAL_W / 2.0
		toasts.offset_right = JOURNAL_W / 2.0
		toasts.offset_bottom = -(DOCK_H + 8.0)
		toasts.visible = open_center_window == ""


# --- Ordres à la souris et au clavier : attaque, marche, choix de province -------------------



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
	var own: Array = game.units_in(p).filter(func(u): return game.ctrl(u.fac) == acting_house)
	if own.size() <= 1:
		_do_attack(p, [], t)
		return
	var picked := {}
	for u in own:
		if sel_units.is_empty() or sel_units.has(u.id):
			picked[u.id] = true
	var d := ConfirmationDialog.new()
	d.title = "Bataille à %s contre %s" % [game.provinces[p].name, game.fname(t)]
	d.ok_button_text = "Attaquer"
	d.cancel_button_text = "Annuler"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	d.add_child(v)
	var intro := Widgets.label("Quelles compagnies engagez-vous ? Celles qui restent hors de la bataille ne risquent rien.", "BodyLabel")
	intro.custom_minimum_size = Vector2(520, 0)
	v.add_child(intro)
	var odds := _rich("")
	odds.custom_minimum_size = Vector2(520, 0)
	var foes: Array = game.units_in(p).filter(func(u): return game.ctrl(u.fac) == t)
	var upd := func():
		var ids: Array = picked.keys()
		d.get_ok_button().disabled = ids.is_empty()
		if ids.is_empty():
			odds.text = "[color=%s]Cochez au moins une compagnie.[/color]" % _hex(UITheme.DANGER)
			return
		var od: Dictionary = game.battle_odds(acting_house, p, ids, t)
		odds.text = "[b]Victoire %d %%[/b] · statu quo %d %% · repli %d %%\n[color=%s]%s[/color]" % [od.win * 10, od.draw * 10, od.lose * 10, _hex(UITheme.MUTED), sel_card.odds_detail(od).replace("[", "[lb]")]
	for u in own:
		var cb := CheckBox.new()
		cb.text = sel_card.unit_line(u)
		cb.button_pressed = picked.has(u.id)
		cb.toggled.connect(func(on):
			if on:
				picked[u.id] = true
			else:
				picked.erase(u.id)
			upd.call())
		v.add_child(cb)
	v.add_child(Widgets.label("En face : " + ", ".join(foes.map(func(u): return "%s (Déf %d)" % [GameData.UNITS[u.type].s, GameData.UNITS[u.type].d])), "MutedLabel"))
	v.add_child(odds)
	upd.call()
	overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		if game != null and not picked.is_empty():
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
	if net_sync.waiting_host:
		return  # client : l'état de l'hôte n'est pas encore revenu
	if mode == "mj_place":
		mode = ""
		sel_prov = id
		mj_panel.send("mj_edit", ["move_unit" if mj_panel.placing.kind == "unit" else "move_hero", [mj_panel.placing.id, id]])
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
		_snack("%s est hors de portée : seules les provinces en surbrillance sont atteignables. Clic droit ou Échap : annuler." % game.provinces[id].name, "warn")
		return
	_close_pop()
	_select_prov(id, false)


## Survol d'une province : chances de bataille si tes compagnies y côtoient
## l'ennemi (les cochées si c'est la province choisie, sinon toutes).
func _on_map_hover(id: int) -> void:
	if game == null or id < 0 or mode != "":
		map.tooltip_text = ""
		return
	var p: Dictionary = game.provinces[id]
	var lines := [p.name]
	for q in game.quests:   # le cercle doré de la carte : ce qu'il demande
		if q.kind == "prov" and not q.closed and q.prov == id:
			var by: Array = q.done.map(func(f): return game.fname(f))
			lines.append("Quête (cercle doré) : un %s doit venir ici et y faire 2 actions de héros. 1er : +3 Prestige, 2e : +2.%s" % [
				GameData.HERO_TYPES[q.req].n, ("\n  Déjà faite par " + ", ".join(by) + ".") if not by.is_empty() else ""])
	if game.ether_prov == id:
		lines.append("Émanation d'Éther (cercle violet) : un de vos héros présent ici peut y puiser, une fois par partie : +3 R ou +2 paliers auprès d'une maison neutre.")
	var ids: Array = sel_units.keys() if id == sel_prov else []
	for t in game.battle_targets(acting_house, id):
		var od: Dictionary = game.battle_odds(acting_house, id, ids, t)
		lines.append("Attaquer %s : %d %% de victoire · statu quo %d %% · repli %d %%\n  Attaque %d contre Défense %d : 1D10 %+d, chaque face vaut 10 %% (détail au survol du bouton Attaquer)" % [game.fname(t), od.win * 10, od.draw * 10, od.lose * 10, od.A, od.Df, od.A - od.Df])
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
	if open_center_window != "":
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
	if keys_win.capturing != "":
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
	if mb == null or keys_win.capturing != "" or mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if _run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()


## Joue l'action id (scripts/app/keybinds.gd) ; faux si elle ne fait rien ici.
func _run_action(id: String) -> bool:
	if id == "" or menu.is_open() or saves_menu.is_open():
		return false
	if game == null:   # mise en place : règles, paramètres, sons
		match id:
			"p_rules":
				if rules_win.panel:
					rules_win.panel.set_open(not rules_win.panel.visible)
			"p_settings":
				if settings_win.panel:
					settings_win.panel.set_open(not settings_win.panel.visible)
			"p_keys":
				if keys_win.panel:
					keys_win.panel.set_open(not keys_win.panel.visible)
			"mute":
				_toggle_mute()
			"mute_music":
				_toggle_music()
			_:
				return false
		return true
	match id:
		"end_turn":
			if not turn_btn.disabled and not end_dlg.visible and not popup_dlg.visible:
				_enter_end_turn()
		"p_ctx":
			_set_panel("ctx", not sel_card.panel.visible)
		"p_heroes":
			_set_panel("heroes", not hero_bar.panel.visible)
		"p_journal":
			_set_panel("journal", not journal_panel.panel.visible)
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
			hud_layer.visible = not hud_layer.visible
			_sync_dock()
		"next_ready":
			_next_ready()
		"todo":
			todo_menu.toggle()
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
	if game == null or mode != "":
		return
	var ids := []
	for p in game.provinces:
		if everything or p.owner == acting_house or not game.units_in(p.id).filter(func(u): return game.ctrl(u.fac) == acting_house).is_empty() \
				or game.heroes_in(p.id).any(func(h): return h.fac == acting_house):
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
	for u in game.units:
		if game.ctrl(u.fac) == acting_house and game.move_reason(acting_house, [u.id], -1) == "":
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


# --- Tours : fin du tour, ordinateur, notifications ----------------------------------------

func _on_turn_btn() -> void:
	if game.over:
		net.leave()
		setup.build()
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
	var ready_units: Array = game.units.filter(func(u): return game.ctrl(u.fac) == acting_house and game.move_reason(acting_house, [u.id], -1) == "")
	if not ready_units.is_empty():
		var ps := {}
		for u in ready_units:
			ps[game.provinces[u.prov].name] = true
		out.append("%d compagnie(s) peuvent encore marcher (%s)" % [ready_units.size(), ", ".join(ps.keys())])
	var free: Array = game.heroes.filter(func(h): return h.fac == acting_house and game.hero_ready_reason(acting_house, h.id) == "")
	if game.players[acting_house].activ > 0 and not free.is_empty():
		out.append("héros sans activation ce tour : %s" % ", ".join(free.map(func(h): return h.name)))
	return out


## Ce qui reste à jouer ce tour (vide : rien).
func _turn_left() -> Array:
	var P: Dictionary = game.players[acting_house]
	var left := []
	if P.acts > 0:
		left.append("%d Action(s) d'Autorité" % P.acts)
	if P.activ > 0 and game.heroes.any(func(h): return h.fac == acting_house):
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
		if game != null and is_instance_valid(turn_hint):
			_fill_end())


func _end_turn(fast := false) -> void:
	_cancel_mode()
	sel_units.clear()
	# repère du journal : le résumé du prochain tour partira d'ici
	sel_card.recap_since = game.logs[0].duplicate() if not game.logs.is_empty() else null
	sel_card.recap = []
	if sel_card.kind == "recap":
		sel_card.kind = "prov"
	_say_waiting()
	if net.role == "client":
		_act("end_turn")
		_refresh()
		return
	game.end_turn()
	ai_fast = fast
	await _run_ai()
	_refresh()


## En ligne, à la fin de son tour : les autres joueurs qui doivent encore jouer avant
## que le tour de table se termine (et que le compteur des tours avance).
func _say_waiting() -> void:
	if game == null or game.over or not net.is_online():
		return
	var after := []
	for i in range(game.cur + 1, game.order.size()):
		var pid: String = game.order[i]
		if pid != player_house and house_control.get(pid, "ai") in ["player", "mj"]:
			after.append(pid)
	if after.is_empty():
		return
	_snack("Tour fini. Encore %d joueur%s avant le tour %d : %s." % [after.size(), "s" if after.size() > 1 else "", game.turn + 1, ", ".join(after.map(_player_label))], "info")


## Les maisons de l'ordinateur jouent l'une après l'autre, avec une courte pause :
## bandeau « Maison X joue », provinces touchées teintées à sa couleur.
func _run_ai() -> void:
	var guard := 0
	ai_running = true
	while not game.over and not game.is_human_turn() and guard < 50:
		guard += 1
		while is_inside_tree() and (_halted() or (not ai_fast and is_instance_valid(popup_dlg) and popup_dlg.visible)):
			await get_tree().process_frame  # en pause, ou une fenêtre (tirage de l'ordre, événement) attend une réponse
		if game.over or game.is_human_turn():
			break
		var pid: String = game.cur_pid()
		_refresh()
		var before := _snapshot()
		if house_control.get(pid, "ai") == "idle":
			game.log_msg("%s passe son tour (maison inactive)." % game.fname(pid), pid, -1, "turn")
		else:
			AI.play_turn(game, pid)
		var touched := _touched(before)
		game.end_turn()
		if ai_fast or not is_inside_tree():
			continue
		map.flash = {}
		for p in touched:
			map.flash[p] = Look.col(pid)
		_refresh()
		if settings.ai_pause > 0.0:
			await get_tree().create_timer(settings.ai_pause).timeout
		else:
			await get_tree().process_frame
		while is_instance_valid(popup_dlg) and popup_dlg.visible:  # un événement ou la fin de partie attend une réponse (dlg refait si l'écran est reconstruit)
			await get_tree().process_frame
	ai_running = false
	ai_fast = false
	if map:
		map.flash = {}


## Propriétaires et positions des compagnies et héros, pour voir ce qui a changé.
func _snapshot() -> Dictionary:
	var s := {"own": [], "u": {}, "h": {}}
	for p in game.provinces:
		s.own.append(p.owner)
	for u in game.units:
		s.u[u.id] = u.prov
	for h in game.heroes:
		s.h[h.id] = h.prov
	return s


func _touched(s: Dictionary) -> Dictionary:
	var out := {}
	for p in game.provinces:
		if s.own[p.id] != p.owner:
			out[p.id] = true
	var now := {}
	for u in game.units:
		now[u.id] = true
		if s.u.get(u.id, -1) != u.prov:
			out[u.prov] = true
			if s.u.has(u.id):
				out[s.u[u.id]] = true
	for id in s.u:
		if not now.has(id):
			out[s.u[id]] = true  # compagnie détruite
	for h in game.heroes:
		if s.h.get(h.id, -1) != h.prov:
			out[h.prov] = true
	return out


## Événements et fin de partie : fenêtre à valider. Le reste : notification.
func _show_popups() -> void:
	game.popups = game.popups.filter(_popup_mine)
	while not game.popups.is_empty() and not MODAL_KINDS.has(game.popups[0].kind):
		_toast(game.popups.pop_front())
	if popup_dlg.visible or game.popups.is_empty():
		return
	var p: Dictionary = game.popups.pop_front()
	if p.kind == "end":
		end_screen.reason = p.text
		_open_pop("end")
		var won: bool = game.winner == acting_house
		_banner("Victoire !" if won else "Fin de la partie", "%s monte sur le trône d'Almyr." % game.fname(game.winner), UITheme.GOLD_HI if won else _fc(game.winner), "victory" if won else "defeat")
		_show_popups.call_deferred()
		return
	popup_dlg.title = p.title
	popup_dlg.dialog_text = p.text
	popup_dlg.popup_centered()
	sfx.play("notify")
	if p.prov >= 0:
		map.focus(p.prov)
		map.burst(p.prov, UITheme.ETHER)


func _toast(p: Dictionary) -> void:
	notif_log.push_front({"t": game.turn, "title": str(p.title), "text": str(p.text), "kind": p.kind, "prov": p.prov})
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
	var mine: bool = p.kind in ["battle", "duel"] and game.fname(acting_house) in (String(p.title) + " " + String(p.text))
	if mine:
		b.tooltip_text += "
Votre combat : reste affiché jusqu'au clic."
	else:
		var tm := Timer.new()   # en pause tant que la souris est dessus
		tm.one_shot = true
		tm.wait_time = settings.toast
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
	if game == null:
		return
	notif_seen = notif_log.size()
	_notif_badge()
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_notif_close())
	overlay_root.add_child(veil)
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
	var t := Widgets.nowrap(Widgets.label("Notifications · %d" % notif_log.size(), "HeadingLabel"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if not notif_log.is_empty():
		head.add_child(Widgets.btn("Tout effacer", func(): notif_log.clear(); notif_seen = 0; _fill_notifs(), "", "Vide cette liste (le journal garde tout)", "FlatButton"))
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
		var e := Widgets.label("Aucune pour l'instant. Les notifications en bas à droite s'effacent ; elles restent ici.", "MutedLabel")
		e.custom_minimum_size = Vector2(NOTIF_W - 28, 0)
		notif_box.add_child(e)
		return
	var turn := -1
	for n in notif_log:
		if n.t != turn:
			turn = n.t
			var count: int = notif_log.filter(func(q): return q.t == turn).size()
			Widgets.section(notif_box, "Tour %d · %d" % [turn, count])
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
			nc.tooltip_text = "Clic : %s sur la carte" % game.provinces[n.prov].name
			var pv: int = n.prov
			nc.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_notif_close()
					_select_prov(pv, true))


func _next_popup() -> void:
	_show_popups.call_deferred()


# --- Partie en ligne : ordres (_act), annulation, envoi à l'hôte ---------------------------

func _my_turn() -> bool:
	if game.over or _halted() or game.cur_pid() != acting_house:
		return false
	var c: String = house_control.get(acting_house, "player")
	return (c == "player" and acting_house == player_house) or (c == "mj" and _is_lead())


## Ordre du joueur : appliqué ici (seul ou hôte), sinon envoyé à l'hôte.
## Côté client, renvoie vrai si l'ordre semble permis : l'hôte tranche.
func _act(method: String, args: Array = []):
	var why := _refusal(method, args)
	if why != "":   # refusé : on dit pourquoi (son d'erreur et bandeau), rien n'est joué ni envoyé
		sfx.play("error")
		_snack(why, "warn")
		return false
	if net.role == "client":
		net_sync.send(method, args)
		return true
	if method == "close_orders":
		game.close_orders()
		if _undo_open_move and game.move_order.is_empty() and not undo_stack.is_empty():
			undo_stack.pop_back()   # ordre de marche refermé sans rien bouger : l'Action est rendue
		_undo_open_move = false
		return true
	var snap := _undo_snap(method)
	var ok = game.callv(method, [acting_house] + args)
	if snap and not ok:
		undo_stack.pop_back()
		_undo_open_move = false
	return ok


## Pourquoi un ordre serait refusé ("" : permis), d'après le *_reason() du moteur. Chaque
## écran le sait avant de jouer ou d'envoyer l'ordre : le joueur lit la raison au lieu d'un
## clic sans effet.
func _refusal(method: String, a: Array) -> String:
	if game == null:
		return ""
	if not _my_turn() and method != "close_orders":
		return "Ce n'est pas votre tour : %s joue." % _player_label(game.cur_pid())
	match method:
		"recruit":
			return game.recruit_reason(acting_house, a[0], a[1])
		"resupply":
			return game.resupply_reason(acting_house, a[0])
		"influence":
			return game.influence_reason(acting_house, a[0], a[1] if a.size() > 1 else -1)
		"levy":
			return game.levy_reason(acting_house, a[0])
		"curie_dhuir":
			return game.curie_reason(acting_house)
		"hero_move":
			return game.hero_move_reason(acting_house, a[0], a[1])
		"do_quest":
			return game.quest_reason(acting_house, a[0])
		"duel":
			return game.duel_reason(acting_house, a[0], a[1], a[2])
		"ether":
			return game.ether_reason(acting_house, a[0], a[1])
		"battle":
			return game.battle_reason(acting_house, a[0], a[2])
		"start_move":
			return game.start_move_reason(acting_house)
		"move_units":
			return game.move_reason(acting_house, a[0], a[1])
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
		if not game.move_order.is_empty():
			return false
		_undo_open_move = true
	elif method == "move_units" and _undo_open_move:
		_undo_open_move = false   # l'état d'avant l'ordre de marche est déjà gardé
		return false
	undo_stack.append({"s": game.to_state(), "what": UNDO_WHAT[method]})
	if undo_stack.size() > UNDO_MAX:
		undo_stack.pop_front()
	return true


func _can_undo() -> bool:
	return net.role == "" and not undo_stack.is_empty() and not game.over and _my_turn() and not ai_running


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
	game.load_state(undo_stack.pop_back().s)
	for id in sel_units.keys():
		if game.unit(id).is_empty():
			sel_units.erase(id)
	sfx.play("undo")
	_snack("Annulé : %s." % what, "info")
	_refresh()


func _is_lead() -> bool:
	return net.role == "" or lead_peer == net.my_id()


## Le message p est-il pour moi ? MJ : tous ; meneur : aussi ceux des maisons qu'il joue.
func _popup_mine(p: Dictionary) -> bool:
	return is_mj or Game.popup_for(p, player_house if player_house != "" else acting_house) or (_is_lead() and _to_mj(p))


func _to_mj(p: Dictionary) -> bool:
	return p.get("to", []).any(func(f): return house_control.get(f, "") == "mj")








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


# --- Salon : héberger, rejoindre, reprendre, lien caringie:// ------------------------------

## Versions incompatibles (net.gd). Celui qui a le jeu le plus ancien se met à jour :
## vers la version de l'autre au moins, jamais vers une plus ancienne.
func _on_version_refused(upgrade: String, v: String) -> void:
	match upgrade:
		"me":
			updater.want(v, "Il faut au moins la %s pour jouer avec cette partie." % v)
		"both":
			updater.check_latest("Installez tous deux la dernière version pour jouer ensemble.")
	if game == null:
		lobby_card.fill()


const SEATS_IDX := {"ai": 0, "mj": 1, "idle": 2}


func _net_host() -> void:
	net_msg = net.host(lobby_card.ui.port.text.to_int())
	net_sync._pick_sent = {}
	setup.pick_ready = false
	setup.check()


func _net_join() -> void:
	reconnect.stop()
	var rc := ConfigFile.new()
	if rc.load(reconnect.file) == OK and rc.get_value("last", "key", "") != "" and Net.parse_link(lobby_card.ui.addr.text) == rc.get_value("last", "addr", ""):
		reconnect.reconnect()   # même partie : on reprend sa place au lieu d'entrer comme nouveau venu
		return
	net_msg = net.join(lobby_card.ui.addr.text)
	net_sync._pick_sent = {}
	setup.pick_ready = false
	setup.check()


## Lien caringie://join/… reçu au lancement (voir _register_link).
func _join_link(arg: String) -> void:
	if lobby_card.ui.is_empty():
		return
	lobby_card.ui.addr.text = arg   # tel quel : le code décodé (adresse en clair) ne s'affiche pas
	_net_join()


func _resume_solo(d: Dictionary) -> void:
	resume_data = d
	var hs := _save_houses(d)
	setup.pick_house = hs[0] if hs.size() == 1 else ""
	if hs.size() == 1:
		_start_game()
	else:
		setup.check()


func _resume_host(d: Dictionary) -> void:
	resume_data = d
	setup.pick_house = ""
	net_msg = net.host(lobby_card.ui.port.text.to_int(), {"houses": _save_houses(d), "turn": d.turn, "seats": _save_seats(d)})
	if net_msg != "":
		resume_data = {}
	net_sync._pick_sent = {}
	setup.check()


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


# --- Hôte : état envoyé aux clients, ordres reçus, joueurs partis --------------------------
















func _halted() -> bool:
	return paused or not waiting.is_empty()


## Meneur : ne plus attendre le joueur de pid ; c : "ai", "idle" ou "mj" (le meneur la joue).
## S'il revient plus tard, il retrouve sa maison.
func _lead_decide(pid: String, c: String) -> void:
	if net.role == "client":
		net_sync.send("lead_away", [pid, c])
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
	house_control[pid] = c
	game.humans[pid] = c == "mj"
	var to: String = {"ai": "l'ordinateur", "idle": "personne (elle passe ses tours)", "mj": "le maître du jeu" if net.mj_peer() != 0 else "l'hôte"}[c]
	game.log_msg("La maison %s est confiée à %s jusqu'au retour de son joueur." % [game.fname(pid), to], pid, -1, "mj")
	if not ai_running and not _halted():
		await _run_ai()


## Bandeau du haut pendant une attente : tout le monde le voit ; le meneur y choisit.
func _fill_away() -> void:
	if away_panel == null:
		return
	away_panel.visible = not waiting.is_empty() and not game.over
	if not away_panel.visible:
		return
	_clear(away_box)
	away_box.add_child(Widgets.label("Partie suspendue", "HeadingLabel"))
	for pid in waiting:
		away_box.add_child(Widgets.label("%s (maison %s) s'est déconnecté. La partie l'attend : de son côté, « Reconnecter » lui rend sa place." % [waiting[pid], game.fname(pid)], "BodyLabel", _fc(pid)))
		if not _is_lead():
			continue
		var row := _flow()
		row.add_child(Widgets.nowrap(Widgets.label("Ne plus attendre :", "MutedLabel")))
		row.add_child(Widgets.btn("L'ordinateur la joue", func(): _lead_decide(pid, "ai")))
		row.add_child(Widgets.btn("Maison inactive", func(): _lead_decide(pid, "idle"), "", "Elle passe ses tours."))
		row.add_child(Widgets.btn("Je la joue", func(): _lead_decide(pid, "mj"), "", "Vous la jouez en plus de votre maison."))
		away_box.add_child(row)
	if not _is_lead():
		away_box.add_child(Widgets.label("Le maître du jeu (ou l'hôte, s'il n'y en a pas) décide d'attendre ou non.", "MutedLabel"))


func _on_net_closed(reason: String) -> void:
	net_msg = reason
	var playing: bool = game != null and not game.over and net.role != "host"
	var can_back: bool = FileAccess.file_exists(reconnect.file) and not net.refused
	setup.build()
	if can_back and playing:
		reconnect.start(AutoReconnect.AUTO_TRIES)
	elif can_back and reconnect.tries_left > 0:
		reconnect.retry()   # essai raté : le suivant
	else:
		reconnect.tries_left = 0
