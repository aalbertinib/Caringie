class_name Main
extends Control
## Setup screen, game UI and turn sequencing.
## "Full map" layout: the map fills the whole screen; on top of it,
## the top bar (resources), hero portraits on the left, selection at the bottom
## left, journal at the top right, end of turn at the bottom right, bottom bar
## in the centre (views, panels); Influence, « Partie », Rules and Settings open
## in the centre. Panels move (title bar), fold, close
## and resize (scripts/ui/components/hud_panel.gd). Settings: SETTINGS_FILE.
## Colours, sizes and styles: scripts/ui/theme/ui_theme.gd (set on the root window).
##
## Composition root: holds the game (g), the network (net) and the turn
## sequencing, and delegates each window to a component that builds it, fills it and keeps its
## state (setup, lobby_card, top_bar, hero_bar, sel_card, influence_win, end_screen,
## info_win, rules_win, settings_win, keys_win, journal_panel, mj_panel, todo_menu,
## players_table), saves to save_store, going back online to
## reconnect, test modes to dev. Each component receives main and reads through it what
## it shows; main calls its public functions (build, fill, open…).
var game: Game
# permanent layer (kept from one screen to the next): sounds, effects, banner, Escape menu, tutorial
var overlay: CanvasLayer
var overlay_root: Control       # layer root, carries the theme
var sfx
var fx
var snackbar
var menu
var saves_menu   # Control (scripts/ui/windows/saves_menu.gd)
var _pending_load := {}   # {d, how}: game to resume after leaving the current one
var tutorial
var learning := false        # learning game: map cut to the player's domain, other houses idle, not saved
var _learning_next := false  # the next _start_game makes a learning game
var learn_camp := -1         # province of the Routiers to chase
var learn_seen := {}         # what the player did in the learning game ("recruit", "prov_12"…), for the tutorial
var dice_table                # game-start dice table (scripts/ui/windows/dice_table.gd). Build/open/close/fill/save_state/load_state.
var dice_log                  # dice log window (scripts/ui/windows/dice_log.gd). For detailed dice roll history.
var dice_test := false        # --tutotest: the dice table also plays during the test
var quit_dlg: ConfirmationDialog
var _quit_action := ""     # "main", "quit" or "load" (see _pending_load): what quit_dlg confirms
var _seen := {}            # last state seen by _feedback: positions, owners, resources
var turn_banner: PanelContainer
const FOLLOW_ZOOM := 2.4   # the camera follows another house's action (_follow) at least this close
const END_BANNER_S := 2.2   # banner shown before the results window (_banner: 0.35 + 1.3 + 0.4 s)
var acting_house := ""
var map
var sel_prov := -1
var sel_units := {}
var _banner_base := ""   # move banner without the hovered province's line
var mode := ""          # "", "move", "hero_move"
var mode_hero := -1

# top bar
# floating panels (scripts/ui/components/hud_panel.gd)
var hud_layer: Control             # everything H hides at once
var _ctx_by_pop := false       # selection card hidden while a central window is open
var _hid_by_pop: Array = []    # side panels the central window covered: hidden, then given back
var _recap_flash_on := false   # the map tints the provinces of the recap
var center_windows := {}                 # "inf" / "info" -> HudPanel in the centre
var center_host: Control                 # parent of the central windows: the map view, between the pinned columns
var win_btn: Button                     # « Fenêtres » of the bottom bar
var win_pop: PopupPanel                 # its list of windows
var dock_pc: PanelContainer              # bottom bar, full width
## Pinned columns, tab column, icon rail (scripts/ui/components/panel_layout.gd).
var panel_layout := PanelLayout.new(self)
var open_center_window := ""
var stats_box: VBoxContainer    # central « stats » window (scripts/ui/windows/stats_view.gd)
var notif_log: Array = []       # notifications shown, most recent first: {t, title, text, kind, prov}
var notif_seen := 0             # how many had been seen at the last opening
var dock_btns := {}            # key -> toggle button of the bottom bar
var layout_io := true          # read and write LAYOUT_FILE (not during --shot)
# rules (setup and game)
## Player settings (SETTINGS_FILE); default values here.
var settings := {"fullscreen": false, "scale": 1.0, "opacity": 0.96, "portrait": 64,
	"ai_pause": 0.7, "toast": 9.0, "confirm_end": true, "emblems": true, "map_cb": false, "first_steps": true,
	"scale_mode": "native", "text": "net", "tip_delay": 0.5, "sound_volume": 0.7, "mute": false, "music_volume": 0.5, "mute_music": false,
	"anim": true, "follow_others": true, "palette": "parchemin", "follow_sel": true, "tutorial_ask": true, "tutorial_done": false, "dice": "manual", "voices": true, "layout": "pinned", "col_w": 280, "beta": false, "map_mode": ""}.merged(MapView.LOOK_DEFAULT)
const MUSIC_DIR := "res://assets/musics/"   # every track in it is the game's playlist
## « Paramètres » and « Licences » windows (scripts/ui/windows/settings_window.gd).
var settings_win := SettingsWindow.new(self)
## « Raccourcis » window (scripts/ui/windows/keybinds_window.gd).
var keys_win := KeybindsWindow.new(self)
## Rules window (scripts/ui/windows/rules_window.gd).
var rules_win := RulesWindow.new(self)
var err_win := ErrorWindow.new(self)   # error details, copy, report (CrashReport.watch)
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
## TitleMenu (scripts/ui/windows/title_menu.gd): the screen at launch.
var title := TitleMenu.new(self)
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
var command_bar := CommandBar.new(self)   # bottom bar: hero medallions and the orders of the selection
## NetSync (scripts/net/net_sync.gd).
var net_sync := NetSync.new(self)
## Test and capture modes (--autotest, --shot…), see scripts/dev/dev_modes.gd.
var dev := DevModes.new(self)
var settings_io := true        # read and write SETTINGS_FILE (not during the tests)
# end of turn, windows
var turn_btn: Button
var turn_badge: Label          # badge « reste N Actions » (N Actions left) on the end-of-turn button
var popup_dlg: AcceptDialog
var popup_rt: RichTextLabel   # popup_dlg text, lore in italics
var end_ask := true       # ask for confirmation if Actions remain
var _enter_at := -10000   # ms of the last Enter press that had no effect (see _enter_end_turn)
var undo_stack: Array = []   # solo: [{s: Game.to_state(), what}] before each undoable action
var _undo_open_move := false # the last kept state is the one from before the move order in progress
var undo_btn: Button
var end_row: HBoxContainer     # its last row: notifications bell, end of turn
## Dice-free actions that can be undone (solo) -> what the button shows.
const UNDO_WHAT := {"start_move": "déplacement", "move_units": "déplacement", "recruit": "recrutement",
	"resupply": "ravitaillement", "influence": "Influence", "levy": "levée", "curie_dhuir": "Dhuir de la Curie",
	"hero_move": "déplacement du héros", "do_quest": "quête", "ether": "Éther"}
const UNDO_MAX := 30
var toasts: VBoxContainer

var hero_cbs := {}        # setup: checkbox for each hero profile

var ai_running := false
var ai_fast := false      # Escape during the computer's turn: no more pauses
var net                   # Node (scripts/net/net.gd): online game, keeps its links from one screen to the next
var net_msg := ""         # last disconnection reason, shown at setup
var updater               # Node (scripts/app/updater.gd): versions published on GitHub
var player_name := ""     # name shown in the lobby
var is_mj := false
var player_house := ""            # the player's house ("": game master without a house)
var lead_peer := 1        # lead: plays the houses set to "mj" (the game master, otherwise the host)
var _last_cur := ""       # house whose turn it was at the last refresh
var house_control := {}            # house -> "ai", "player" or "mj": who plays it
var seat_names := {}      # house -> name of its player (at launch); "": no name given
var mj_name := ""         # name of the game master ("": none)
var paused := false       # game master: game paused
var waiting := {}         # house -> name of its disconnected player: game suspended while the lead waits
var away_panel: PanelContainer   # « game suspended » banner (lead's choice)
var away_box: VBoxContainer
var game_id := ""         # name of the save file
var resume_data := {}     # save to resume ({}: new game)
var away := {}            # host: houses taken over by the computer when their player left
const MODAL_KINDS := ["event", "end"]   # the other messages go to notifications
const WAR_KINDS := ["battle", "conquest", "duel"]
var KIND_COL := {"battle": UITheme.DANGER, "conquest": UITheme.GOLD, "duel": UITheme.GOLD,
	"quest": UITheme.GOLD, "influence": UITheme.ETHER, "event": UITheme.ETHER}
const TOP_H := 56.0       # height of the top bar, fixed along the top edge
const DOCK_H := 66.0      # height reserved for the bottom bar (margin included): the selection opens above it
## Smallest canvas the interface is drawn for: « Taille de l'interface » does not
## enlarge it past that (at 100 %, the canvas is at least 1600×900).
const MIN_CANVAS := Vector2(1280, 720)
## Smallest window (pixels): below that, the text becomes too small to read.
const MIN_WINDOW := Vector2i(1280, 720)
const SETUP_W := 1460.0   # canvas width below which the setup frames stack
const SMALL_H := 800.0     # canvas height below which the journal starts folded (without a saved layout)
const CTX_H := 410.0
const JOURNAL_W := 410.0
const JOURNAL_H := 300.0
const ORD_H := 270.0
const RAIL_W := 320.0     # wanted width of the selection column…
const RAIL_FRAC := 0.22   # … at most 22 % of the view, so « Sélection » fits beside its buttons at 1280 (measured: map covered below 25 % at 100 % and 150 %)
const LAYOUT_VERSION := 3 # 3: larger centre windows, two pinned columns; an older layout is not restored
const LAYOUT_FILE := "user://interface.cfg"   # open, folded panels, sizes, places
const SETTINGS_FILE := "user://settings.cfg"
## Choices offered by Settings: [value, label].
const OPT := {
	# « Suit la fenêtre »: 125 % gives the 1280×720 canvas (MIN_CANVAS), beyond that the window must
	# be larger; « Pixels de l'écran »: up to 300 % on a large screen
	"scale": [[0.5, "50 %"], [0.6, "60 %"], [0.7, "70 %"], [0.8, "80 %"], [0.9, "90 %"], [1.0, "100 %"], [1.1, "110 %"], [1.25, "125 %"],
		[1.5, "150 %"], [1.75, "175 %"], [2.0, "200 %"], [2.5, "250 %"], [3.0, "300 %"]],
	"scale_mode": [["fit", "Suit la fenêtre"], ["native", "Pixels de l'écran (le plus net)"]],
	"text": [["net", "Net (recommandé)"], ["lisse", "Lisse"], ["lcd", "Écran LCD (sous-pixels)"], ["msdf", "Vectoriel (MSDF)"]],
	"tip_delay": [[0.05, "Immédiat"], [0.25, "Rapide"], [0.5, "Normal"], [0.9, "Lent"], [1.5, "Très lent"]],
	"palette": [["parchemin", "Parchemin (chaud)"], ["sombre", "Sombre neutre"]],
	"opacity": [[0.75, "75 %"], [0.85, "85 %"], [0.96, "96 %"], [1.0, "Opaque"]],
	"portrait": [[44, "Petits"], [64, "Moyens"], [84, "Grands"]],
	"ai_pause": [[1.4, "Lent"], [0.7, "Normal"], [0.3, "Rapide"], [0.0, "Instantané"]],
	"dice": [["manual", "Je lance mes dés"], ["auto", "Automatique"]],
	"toast": [[5.0, "5 s"], [9.0, "9 s"], [15.0, "15 s"], [30.0, "30 s"]],
	"layout": [["pinned", "Deux colonnes épinglées"], ["tabs", "Une colonne à onglets"], ["rail", "Rail d'icônes et colonne"], ["float", "Panneaux flottants"]],
	"col_w": [[280, "Étroites"], [320, "Moyennes"], [380, "Larges"]],
	"map_mode": [["", "Royaumes"], ["inf", "Influence"], ["threat", "Menaces"]],
}

## Terms explained on hover: key -> [index entry, rules section].
## The texts come from the game aid (rules_data.gd): the aid's tooltips,
## then the « [b]Terme[/b] : … » lines of its tables.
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
## Readings of the prototype, where the aid does not decide (keep in line with the code).
const PROTO := {"t": "Dans ce prototype", "sub": "lectures retenues", "body": "• [b]Victoire militaire[/b] : 7 capitales sur 12 (data.gd, CAPITAL_MAJORITY) ; l'aide ne chiffre pas ce seuil.\n• [b]Jet de bataille hors table[/b] : un résultat inférieur à 2 compte comme 2 ; supérieur à 10, comme 10.\n• [b]Héros à 0 PV[/b] : il rentre à sa capitale avec ses PV remis au maximum.\n• [b]Activation de héros[/b] : 1 par tour, +1 contre une Action d'Autorité. Pas d'étape « Activer » : la première action d'un héros l'active automatiquement.\n• [b]Actions de héros[/b] : chaque héros fait chaque action (Influence, duel, quête, Éther) au plus 1 fois par tour, jamais 2 fois dans la même activation ; seuls les déplacements se répètent. L'Influence « 1 fois par tour » se compte par héros : deux héros peuvent chacun gagner un palier. Le Défi du Champion compte comme son duel du tour.\n• Les maisons sans joueur humain sont jouées par l'ordinateur (en solo, les quatre autres ; en ligne, celles que personne n'a prises)."}
var _terms := {}   # term -> [description, section] (index built on demand)


func _ready() -> void:
	var targs := OS.get_cmdline_user_args()
	UITheme.use_palette(_peek_palette(targs))
	get_window().theme = UITheme.build()
	settings_io = not ("--shot" in targs or "--shot-mine" in targs or "--shot-sizes" in targs or "--shot-panels" in targs or "--shot-rules" in targs or "--shot-catalog" in targs or "--shot-look" in targs or "--shot-march" in targs or "--shot-tuto" in targs or "--autotest" in targs or "--tutotest" in targs or "--lifetest" in targs or "--clicktest" in targs or "--routetest" in targs or "--followtest" in targs or "--edgetest" in targs or "--toasttest" in targs or "--updatetest" in targs or Array(targs).any(func(a): return a.begins_with("--nettest") or a.begins_with("--trailer")))
	if not settings_io:
		SaveStore.save_dir = "user://test_saves/"   # tests never fill the player's saves list
	var w := get_window()
	if not settings_io and ProjectSettings.get_setting("display/window/size/no_focus", false):
		# tools/godot_quiet.sh opens it on another monitor; with only one, out of sight
		# (moving it to another screen from here would take the focus)
		if DisplayServer.get_screen_count() == 1:
			w.position = Vector2i(-20000, -20000)
	_idle_timer = Timer.new()
	_idle_timer.wait_time = 5.0
	_idle_timer.autostart = true
	_idle_timer.timeout.connect(_idle_check)
	add_child(_idle_timer)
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
	updater.beta = settings.beta
	add_child(updater)
	updater.changed.connect(func(): if game == null: lobby_card.fill(); title.fill_update())
	if settings_io:
		updater.check_latest()   # not during the tests (--autotest, --nettest-*, --shot)
	var args := OS.get_cmdline_user_args()
	## Launched by a caringie:// link: its text arrives in the arguments; a booby-trapped link
	## must not be able to slip other options in there (open a game, tests…).
	var link: Array = Array(args).filter(func(a: String): return a.begins_with("--join="))
	if not link.is_empty():
		setup.build()
		_join_link(link[0].substr(7))
		_register_link()
		return
	if "--autotest" in args:
		dev.autotest()
		return
	if settings_io:
		var crashed := CrashReport.begin()
		var et := Timer.new()
		et.wait_time = 0.5
		et.autostart = true
		et.timeout.connect(err_win.check)
		overlay.add_child(et)   # main's own children go at each screen change (_clear)
		title.build()
		if crashed != "":
			_crash_dialog(crashed)
	else:
		setup.build()   # test and shot modes start on the setup screen
	if "--shot" in args:
		dev.shot()
	if "--shot-mine" in args:
		dev.shot_mine()
	if "--shot-sizes" in args:
		dev.shot_sizes()
	if "--shot-panels" in args:
		dev.shot_panels()
	if "--shot-catalog" in args:
		dev.shot_catalog()
	if "--shot-rules" in args:
		dev.shot_rules()
	if "--shot-look" in args:
		dev.shot_look()
	if "--shot-march" in args:
		dev.shot_march()
	if "--shot-tuto" in args:
		dev.shot_tuto()
	if "--tutotest" in args:
		dev.tutotest()
	if "--lifetest" in args:
		dev.lifetest()
	if "--routetest" in args:
		dev.routetest()
	if "--followtest" in args:
		dev.followtest()
	if "--edgetest" in args:
		dev.edgetest()
	if "--toasttest" in args:
		dev.toasttest()
	if "--clicktest" in args:
		dev.clicktest()
	if "--updatetest" in args:
		dev.updatetest()
	for arg in args:
		if arg.begins_with("--trailer"):   # presentation videos (scripts/app/trailer.gd)
			# under the root: the game screen, built later, clears main's children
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
	# no capture mode (--shot, --shot-sizes, --shot-panels…): neither a registered link nor an
	# automatic return to an online game left by another test
	if not test and not "--tutotest" in args and not "--lifetest" in args and not "--clicktest" in args and not "--routetest" in args and not "--followtest" in args and not "--edgetest" in args and not "--toasttest" in args and not Array(args).any(func(a): return a.begins_with("--shot")):
		_register_link()
		reconnect.try_at_launch()


func _build_overlay() -> void:
	overlay = CanvasLayer.new()
	overlay.name = "Overlay"
	overlay.layer = 10
	add_child(overlay)
	# the window theme does not cross a CanvasLayer: a root that carries it
	overlay_root = Control.new()
	overlay_root.name = "Racine"
	overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.theme = get_window().theme
	overlay.add_child(overlay_root)
	# icons rendered fine enough for the screen (2× at least, 3× on a 4K screen)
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
	tutorial.busy = _tuto_busy
	tutorial.safe = func(): return _map_safe() if game != null and map != null else get_viewport_rect()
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
	Widgets.dialog_buttons(quit_dlg, "DangerButton")
	quit_dlg.confirmed.connect(_do_quit)
	overlay_root.add_child(quit_dlg)


## Short banner at the bottom centre (see scripts/ui/components/snackbar.gd).
func _snack(text: String, kind := "info") -> void:
	if snackbar == null:
		return
	_snack_spot()
	snackbar.show_msg(text, kind)
	if kind == "ok" or kind == "copy":
		sfx.play("copy" if kind == "copy" else "confirm")


## Where the short banner goes: above the bottom bar wherever it is (lifted on narrow
## screens); under the top bar when a centre window fills the middle, over its title row
## rather than its text.
func _snack_spot() -> void:
	snackbar.bottom = 36.0
	if game != null and is_instance_valid(dock_pc) and dock_pc.is_visible_in_tree():
		snackbar.bottom = get_viewport_rect().size.y - dock_pc.get_global_rect().position.y + UITheme.SP_3
	snackbar.top = TOP_H + UITheme.SP_2 if game != null and open_center_window != "" else -1.0
	var safe := _map_safe() if game != null else get_viewport_rect()
	snackbar.left_limit = safe.position.x + (PanelLayout.EDGE_W if game != null else 0.0)
	snackbar.right_limit = safe.end.x - (PanelLayout.EDGE_W if game != null else 0.0)
	if is_instance_valid(toasts) and toasts.visible and toasts.get_child_count() > 0:
		snackbar.right_limit = minf(snackbar.right_limit, toasts.get_global_rect().position.x)
	snackbar.ceiling = TOP_H + UITheme.SP_2
	snackbar.avoid = _open_menu_rects() if game != null else []
	if game != null and is_instance_valid(toasts) and toasts.visible and toasts.get_child_count() > 0:
		var th := toasts.get_combined_minimum_size().y   # from the offsets: the box sorts one frame later
		var vp := get_viewport_rect().size
		snackbar.avoid.append(Rect2(vp.x + toasts.offset_left, vp.y + toasts.offset_bottom - th, JOURNAL_W, th))


## Copy to the clipboard, with visible and audible feedback.
func _copy(text: String, what: String) -> void:
	if text == "":
		_snack("Rien à copier pour l'instant.", "warn")
		return
	DisplayServer.clipboard_set(text)
	_snack(what, "copy")


## Pinned tooltips: a middle click on anything with a tooltip keeps it open
## in a small card (3 at most), closed by its cross or Escape.
const PIN_MAX := 3
var pinned: Array = []
## Online, your turn and no input for IDLE_NUDGE seconds: pendulum sound and the
## taskbar entry flashes, again every IDLE_REPEAT seconds (the others are waiting).
const IDLE_NUDGE := 90.0
const IDLE_REPEAT := 45.0
var _idle_since := 0.0


var _idle_timer: Timer   # kept across screens (_clear)


func _idle_check() -> void:
	if game == null or game.over or not net.is_online() or not _my_turn() or ai_running or _halted():
		_idle_since = Time.get_ticks_msec() / 1000.0
		return
	var idle := Time.get_ticks_msec() / 1000.0 - _idle_since
	if idle >= IDLE_NUDGE and fmod(idle - IDLE_NUDGE, IDLE_REPEAT) < 5.0:   # timer ticks every 5 s
		sfx.play("clock")
		DisplayServer.window_request_attention()


func _input(ev: InputEvent) -> void:
	if (ev is InputEventMouseButton or ev is InputEventKey) and ev.is_pressed():
		_idle_since = Time.get_ticks_msec() / 1000.0
	if keys_win.capturing != "":
		keys_win.capture_input(ev)
		return
	# Enter after clicking an order: the order button keeps focus and would replay it; drop
	# that focus so Enter reaches its shortcut (end of turn) instead
	if ev is InputEventKey and ev.pressed and Keybinds.find(ev) == "end_turn" and is_instance_valid(sel_card.panel):
		var fo := get_viewport().gui_get_focus_owner()
		if fo is BaseButton and sel_card.panel.is_ancestor_of(fo):
			fo.release_focus()
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and not _owns_right_click(get_viewport().gui_get_hovered_control()) and _close_top():
		get_viewport().set_input_as_handled()
		return
	# shortcut bound to a mouse button other than left / right (wheel, middle, 4, 5)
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


## Escape: closes whatever is open (menu, window, mode), speeds up the computer,
## otherwise opens the menu.
func _escape() -> void:
	if _notif_open():
		_notif_close()
		return
	if todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.close()
		return
	pinned = pinned.filter(func(p): return is_instance_valid(p))
	if not pinned.is_empty():   # pinned tooltips first, the most recent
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
		if not _close_setup_window():
			_open_menu()
		return
	if popup_dlg.visible:
		return
	if ai_running and not ai_fast:
		ai_fast = true
		_snack("L'ordinateur joue sans pause. Échap à nouveau : menu.", "info")
		return
	if mode != "" or open_center_window != "":
		_cancel()
		return
	_open_menu()


## Right click: closes the topmost menu, pop-up or window; false if none is open.
func _close_top() -> bool:
	if _notif_open():
		_notif_close()
	elif todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.close()
	elif pinned.any(func(p): return is_instance_valid(p)):
		pinned = pinned.filter(func(p): return is_instance_valid(p))
		pinned.pop_back().queue_free()
	elif saves_menu.is_open():
		saves_menu.close()
	elif menu.is_open():
		menu.close()
	elif game == null:
		return _close_setup_window()
	elif open_center_window != "":
		_close_pop()
	else:
		return false
	return true


## Setup screen: hides its open rules, settings, shortcuts or licences window.
func _close_setup_window() -> bool:
	for p in [rules_win.panel, settings_win.panel, keys_win.panel, settings_win.licences_panel]:
		if p and p.visible:
			p.visible = false
			return true
	return false


## Controls with their own right click (text fields, toasts, shortcut chips).
func _owns_right_click(c: Control) -> bool:
	while c != null:
		if c is LineEdit or c is TextEdit or c.has_meta("own_right_click"):
			return true
		c = c.get_parent() as Control
	return false


func _open_menu() -> void:
	var items := []
	if game == null:
		# short, as in most strategy games: shortcuts, tutorial and licences are in Paramètres
		items = [["resume", "Retour", "play", "Fermer ce menu", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, sons, aide et tutoriel, raccourcis, licences" + Keybinds.hint("p_settings"), ""],
			["saves", "Parties sauvegardées", "folder", "Reprendre une partie, ou en supprimer une ou plusieurs", ""],
			"-"]
		if not title.shown():
			items.append(["main", "Menu principal", "exit", "Retour à l'écran titre (en ligne : quitter le salon)", ""])
		items.append(["quit", "Quitter le jeu", "quit", "Fermer le jeu", "DangerButton"])
		menu.open("Mise en place" if not title.shown() else "Menu", items)
	else:
		# sounds and music: their keys and the bottom bar; shortcuts, tutorial, licences: Paramètres
		items = [["resume", "Reprendre la partie", "play", "Fermer ce menu (Échap)", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, sons, aide et tutoriel, raccourcis, licences" + Keybinds.hint("p_settings"), ""],
			]
		if learning and not tutorial.running():
			items.append(["tuto", "Reprendre le tutoriel", "tutorial", "La visite guidée, à la première étape pas encore faite", ""])
		elif net.role != "client" and not game.over and not learning:
			items.append(["save", "Sauvegarder maintenant", "save", "La partie s'enregistre aussi d'elle-même à chaque tour", ""])
		items.append(["saves", "Parties sauvegardées", "folder", "Reprendre une autre partie (celle-ci est enregistrée d'abord), ou en supprimer", ""])
		items += ["-", ["main", "Menu principal", "exit", "Quitter cette partie (en ligne : quitter le salon)", ""],
			["quit", "Quitter le jeu", "quit", "Fermer le jeu", "DangerButton"]]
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
		"licences":
			if game == null:
				settings_win.licences_panel.set_open(true)
			else:
				_set_panel("licences", true)
		"tuto":
			_start_tutorial()
		"saves":
			save_store.open_window()
		"save":
			var err := save_store.save_game()
			_snack(err if err != "" else "Partie enregistrée (tour %d)." % game.turn, "error" if err != "" else "ok")
		"main", "quit":
			_ask_quit(id)


func _new_game_id() -> String:
	return "%s_%06x" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("T", "-"), randi() & 0xffffff]


## Main menu or quit: asks for confirmation (except at setup).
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
	elif learning:
		msg = "La partie d'apprentissage n'est pas enregistrée."
	elif net.role == "host":
		msg = "Vous hébergez : quitter arrête la partie pour tous les joueurs. Elle est enregistrée ; vous pourrez la reprendre."
	elif game.over:
		msg = "La partie est terminée."
	quit_dlg.dialog_text = msg
	quit_dlg.dialog_autowrap = true
	quit_dlg.popup_centered(Vector2i(480, 0))


func _exit_tree() -> void:
	CrashReport.finish()


## Last session ended without quitting: say where its report is.
func _crash_dialog(zip: String) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Arrêt inattendu"
	d.dialog_text = "La dernière session du jeu s'est arrêtée sans passer par « Quitter » (plantage, jeu figé fermé de force, coupure).\n\nUn rapport a été préparé ; envoyez-le au développeur :\n%s" % zip
	d.dialog_autowrap = true
	d.min_size = Vector2i(520, 0)
	d.ok_button_text = "Ouvrir le dossier"
	d.cancel_button_text = "Fermer"
	Widgets.dialog_buttons(d)
	d.confirmed.connect(func(): CrashReport.open_folder(zip))
	overlay_root.add_child(d)
	d.popup_centered(Vector2i(520, 0))


func _do_quit() -> void:
	if game != null and net.role != "client" and not game.over and game_id != "" and settings_io:
		save_store.save_game()
	if _quit_action == "quit":
		get_tree().quit()
		return
	tutorial.stop(false, true)
	dice_table.close(false)
	reconnect.stop()
	net.leave()
	if _quit_action == "load" and not _pending_load.is_empty():
		setup.build()
		var pl := _pending_load
		_pending_load = {}
		save_store.resume(pl.d, pl.how)
	else:
		title.build()


# --- Tutorial and game-start dice table ----------------------------------------------------

## First solo game (« ne plus demander » aside): offers the learning game instead of this one.
func _offer_tutorial(force := false) -> void:
	if learning or tutorial.running() or net.is_online() or (not force and (not settings.tutorial_ask or settings.tutorial_done or not settings_io)):
		return
	var d := ConfirmationDialog.new()
	d.title = "Première partie ?"
	d.ok_button_text = "Partie d'apprentissage"
	d.cancel_button_text = "Jouer cette partie"
	Widgets.dialog_buttons(d)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var l := Widgets.label("La partie d'apprentissage se joue sur votre seul domaine, avec cette maison et ces héros, contre une bande de Routiers : la carte, recruter, marcher, attaquer, les héros, l'Influence, la fin du tour. Environ 5 minutes.\n\nCette partie-ci est alors abandonnée (elle vient de commencer).")
	l.custom_minimum_size = Vector2(440, 0)
	v.add_child(l)
	var never := CheckBox.new()
	never.text = "Ne plus demander (la partie d'apprentissage reste au menu principal)"
	v.add_child(never)
	d.add_child(v)
	overlay_root.add_child(d)
	var done := func(start: bool):
		if never.button_pressed:
			_set_cfg("tutorial_ask", false)
		d.queue_free()
		if start and game != null and not learning:
			if game_id != "":   # its turn-1 autosave goes with it
				DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.save_dir + game_id + ".save"))
			var house := acting_house
			var hs := {}
			for h in game.heroes:
				if h.fac == house:
					hs[h.type] = true
			game_id = ""
			game = null
			setup.build()
			setup.pick_house = house   # same house and heroes
			setup.pick_heroes = hs
			_learning_game()
	d.confirmed.connect(done.bind(true))
	d.canceled.connect(done.bind(false))
	d.popup_centered(Vector2i(500, 0))


## Learning game, solo only: the house and heroes picked at setup, else the first house with Stratège and Champion.
func _learning_game() -> void:
	if net.is_online():
		_snack("Quittez d'abord le salon en ligne pour lancer une partie d'apprentissage.", "warn")
		return
	resume_data = {}
	if setup.pick_house == "":
		setup.pick_house = GameData.PLAYERS[0]
	if setup.pick_heroes.size() != 2:
		setup.pick_heroes = {"str": true, "cha": true}
	_learning_next = true
	_start_game()


## New game: the dice table replays the turn-order draw (Game.start_rolls).
## False if the game was left in the meantime: the caller stops there.
func _show_dice() -> bool:
	if game == null or game.start_rolls.is_empty() or (not settings_io and not dice_test):
		_dice_finish()
		return true
	var seats: Array = GameData.PLAYERS.filter(func(p): return game.order.has(p))
	var mine := player_house if house_control.get(player_house, "") == "player" else ""
	var online: bool = net.is_online()
	# same table everywhere: each player rolls their die on their screen, the others see it roll
	dice_table.open(seats, _dice_src, mine, online or settings.dice == "manual", game.fname, online)
	if net.role != "client":
		_dice_drive()   # the computer rolls its dice; not awaited: the table lives its own life
	var done: bool = await dice_table.closed
	return done and game != null


## What the dice table reads every frame (the state of g, replaced online at each push).
func _dice_src() -> Dictionary:
	if game == null:
		return {"rounds": [], "wait": false, "order": []}
	return {"rounds": game.start_rolls, "wait": game.dice_wait, "order": game.order}


## Order still to draw without a table (no display, resumed game): all the dice from here.
func _dice_finish() -> void:
	if game != null and game.dice_wait and net.role != "client":
		game.order_roll_all()
		net_sync.push(true)


## A die rolled by its player, on their screen (nobody else, no time limit):
## a house played by a player, online, or their own in « Je lance mes dés » mode.
func _dice_clicker(pid: String) -> bool:
	if house_control.get(pid, "") != "player":
		return false
	return net.is_online() or (pid == player_house and settings.dice == "manual")


## Host (or solo), table open: the dice of houses without a player roll as soon as they are thrown.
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


## This screen's player rolls their die: drawn here (host, solo), otherwise requested from the host.
func _on_dice_roll(pid: String) -> void:
	if net.role == "client":
		net.send_act("dice", [pid])
		return
	if game != null and game.order_roll_reason(pid) == "":
		game.order_roll(pid)
		net_sync.push()


## Host, after the dice table: the game (the computer) only starts once every
## player has closed their table, or after DICE_WAIT seconds. The tutorial waits too.
const DICE_WAIT := 45.0
var _dice_done := {}   # host: peer -> dice table closed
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


## The guided tour, in a learning game only; resumes at the first step not done.
func _start_tutorial() -> void:
	if game == null or not learning:
		_snack("Le tutoriel se suit dans une « Partie d'apprentissage » : menu principal, ou mise en place en solo.", "info")
		return
	menu.close()
	_close_pop()
	hud_layer.visible = true
	tutorial.set_steps(_tutorial_steps())
	tutorial.start(tutorial.first_open())


func _on_tutorial_end(completed: bool) -> void:
	if completed:
		settings.tutorial_done = true
		_save_settings()
	if game == null or not learning or game.over:
		return
	var d := ConfirmationDialog.new()
	d.title = "Tutoriel terminé" if completed else "Tutoriel quitté"
	d.ok_button_text = "Continuer en partie libre"
	d.cancel_button_text = "Rester ici"
	Widgets.dialog_buttons(d)
	if not completed:
		d.add_button("Reprendre le tutoriel", false, "tuto")
	d.add_button("Menu principal", false, "main")
	var l := Widgets.label("En partie libre, cette partie continue sur toute la carte : les autres maisons se mettent à jouer et elle s'enregistre à chaque tour.\n\nRester ici garde la partie d'apprentissage ; le tutoriel se reprend par Échap.")
	l.custom_minimum_size = Vector2(440, 0)
	d.add_child(l)
	overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		_learning_free())
	d.canceled.connect(d.queue_free)
	d.custom_action.connect(func(a):
		d.queue_free()
		if a == "tuto":
			_start_tutorial()
		elif a == "main":
			_quit_action = "main"
			_do_quit())
	d.popup_centered(Vector2i(500, 0))


## The learning game becomes an ordinary solo game: whole map, the other houses play, saved.
func _learning_free() -> void:
	if game == null or not learning:
		return
	learning = false
	game.learn_camp = -1
	tutorial.stop(false, true)
	for pid in house_control:
		if house_control[pid] == "idle":
			house_control[pid] = "ai"
	game_id = _new_game_id()
	save_store.saved_turn = -1
	map.scope = {}
	game.log_msg("La partie d'apprentissage devient une partie libre : les autres maisons entrent en jeu.", "", -1, "turn")
	_snack("Partie libre : toute la carte, les autres maisons jouent dès leur tour.", "ok")
	_refresh()


## Provinces of the learning map: the player's region and its neighbours.
func _learning_scope() -> Dictionary:
	var sc := {}
	var cap: int = game.capital_of(acting_house)
	if cap < 0:
		return sc
	for p in game.regions[game.provinces[cap].region].provs:
		sc[p] = true
		for n in game.provinces[p].adj:
			sc[n] = true
	return sc


## A window, the menu or the dice table over the game: the tutorial steps aside.
func _tuto_busy() -> bool:
	if menu.is_open() or dice_table.is_open() or saves_menu.is_open():
		return true
	for c in overlay_root.get_children() + get_children():
		if c is Window and c.visible:
			return true
	return false


func _rect(c) -> Rect2:
	return c.get_global_rect() if c is Control and is_instance_valid(c) and c.is_visible_in_tree() else Rect2()


## Each step: the interface visible (H may have hid it), the province it is about on screen.
func _on_tuto_step(i: int) -> void:
	if game == null or i < 0 or i >= tutorial.steps.size():
		return
	var s: Dictionary = tutorial.steps[i]
	if not hud_layer.visible:
		hud_layer.visible = true
	if s.has("prov") and s.prov >= 0 and map:
		map.ensure_visible(s.prov, _map_safe())
	_sync_dock()


## The steps: text, element shown, gesture expected. A gesture is checked on the game's state
## or on orders really played (learn_seen), so it counts whenever and in whatever order it is made.
func _tutorial_steps() -> Array:
	var cap: int = game.capital_of(acting_house)
	var camp := learn_camp
	var cname: String = game.provinces[cap].name if cap >= 0 else "votre capitale"
	var kname: String = game.provinces[camp].name if camp >= 0 else "la province voisine"
	var prov_r := func(p): return map.screen_rect(p) if p >= 0 and map else Rect2()
	var st := []
	st.append({"t": "Partie d'apprentissage", "b": "Vous dirigez la maison %s. En partie normale, gagne qui a le plus de Prestige au tour %d, ou tient %d capitales sur 12.\n\nIci, la carte se limite à votre domaine et à ses voisins, et les autres maisons attendent. Des Routiers campent à %s : vous allez les chasser.\n\nChaque étape demande un geste ; faites-le quand vous voulez, même dans le désordre : l'étape se coche toute seule. « Passer » saute une étape." % [game.fname(acting_house), GameData.MAX_TURN, GameData.CAPITAL_MAJORITY, kname]})
	st.append({"t": "Vos ressources", "b": "En haut : le tour, vos Richesses (R) et leur revenu par tour, votre Prestige et votre rang, vos capitales. Survolez un terme souligné pour son explication.\n\nChaque tour donne 3 Actions d'Autorité (affichées dans la barre du bas) : recruter, déplacer, attaquer, ravitailler ou influencer en coûte une. S'y ajoute une activation de héros gratuite.",
		"target": func(): return _rect(top_bar.panel)})
	st.append({"t": "Choisir une province", "b": "Un clic choisit une province ; la Sélection montre son propriétaire, son revenu, ses compagnies et ses héros (épée : Attaque, bouclier : Défense).\n\nGlisser déplace la carte, la molette zoome, %s montre toute la carte, ⌂ dans la barre du bas, ou %s, ramène à votre capitale. Les hachures marquent une province disputée, comme %s." % [Keybinds.first_label("view_all"), Keybinds.first_label("home"), kname],
		"todo": "Cliquez sur votre capitale, %s." % cname, "prov": cap,
		"target": prov_r.bind(cap), "wait": func(): return learn_seen.has("prov_%d" % cap)})
	st.append({"t": "Recruter", "b": "Les ordres de la province choisie sont dans la barre du bas ; un ordre grisé dit pourquoi au survol.\n\nOn recrute dans une capitale : 1 Action et des Richesses. La compagnie arrive au début de votre prochain tour, grisée d'ici là.",
		"todo": "%s choisie, cliquez « Recruter » et prenez une compagnie." % cname,
		"target": _ord_rect, "wait": func(): return learn_seen.has("recruit")})
	st.append({"t": "Marcher", "b": "Cochez des compagnies (en bas à gauche, ou dans la Sélection) : jusqu'à 3, même de provinces différentes, pour une seule Action. « Déplacer » montre en vert où elles peuvent aller ; cliquez la destination. Entrer chez l'ennemi arrête la marche.\n\nÉchap ou clic droit annule ; %s coche la prochaine compagnie qui peut marcher." % Keybinds.first_label("next_ready"),
		"todo": "Envoyez des compagnies de %s à %s." % [cname, kname], "prov": camp,
		"target": func(): return prov_r.call(camp).merge(prov_r.call(cap)) if prov_r.call(camp).has_area() and prov_r.call(cap).has_area() else prov_r.call(camp), "wait": func(): return learn_seen.has("move_units")})
	st.append({"t": "Attaquer", "b": "Avec l'ennemi dans la province, « Attaquer » apparaît dans la barre du bas. La fenêtre de bataille vous fait choisir les compagnies et un héros présent (+2, Stratège +3) et donne vos chances avant le dé.\n\nLe vaincu se replie ou perd des compagnies ; la victoire rapporte 2 de Prestige. Ici, contre ces Routiers, le dé vous est acquis.",
		"todo": "Choisissez %s, puis « Attaquer »." % kname, "prov": camp,
		"target": prov_r.bind(camp), "wait": func(): return learn_seen.has("battle") or not game.units.any(func(u): return u.fac == "routiers")})
	st.append({"t": "Vos héros", "b": "Vos héros sont au centre de la barre du bas. Leur fiche donne leurs actions : se déplacer, quête, Influence, duel. Activer un héros lui donne 2 actions ; la première activation du tour est gratuite, une seconde coûte 1 Action.\n\nCasque : Combativité, cœur : Points de vie.",
		"todo": "Cliquez sur un de vos héros.",
		"target": func(): return _rect(command_bar.hub), "wait": func(): return sel_card.kind == "hero"})
	st.append({"t": "Influence et Partie", "b": "« Fenêtres », en bas, ouvre les autres panneaux. L'Influence : vos paliers auprès des maisons neutres et de la Curie, jusqu'à l'alliance. La Partie : classement, quêtes, événements à venir.",
		"todo": "Ouvrez la fenêtre Influence.",
		"target": func(): return _rect(win_btn), "wait": func(): return open_center_window == "inf"})
	st.append({"t": "Finir le tour", "b": "Ce bouton%s dit ce qu'il vous reste ; s'il reste des ordres possibles, il les liste d'abord. %s annule un ordre joué sans dé.\n\nLes autres maisons jouent, puis la compagnie recrutée arrive. Le Journal raconte tout ; un clic sur une ligne montre la province." % [Keybinds.hint("end_turn"), Keybinds.first_label("undo")],
		"todo": "Finissez le tour.",
		"target": func(): return _rect(end_row), "wait": func(): return game.turn > 1})
	st.append({"t": "À vous de jouer", "b": "Échap ouvre le menu : règles, paramètres, reprendre ce tutoriel, quitter.\n\n« Terminer » propose de continuer cette partie en partie libre (toute la carte, les autres maisons jouent) ou de revenir au menu.",
		"target": func(): return _rect(menu_btn)})
	return st


# --- Visual feedback ------------------------------------------------------------

## Compares the game with what was shown at the last refresh: marching figures,
## bursts for conquests and losses, floating resource numbers.
## Works for everything that changes the game (its orders, the computer, the online host).
func _feedback() -> void:
	var P: Dictionary = game.players[acting_house]
	var now := {"u": {}, "h": {}, "own": [], "r": P.r, "pr": P.pr, "me": acting_house, "cur": "" if game.over else game.cur_pid()}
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
	var others: bool = old.get("cur", "") != acting_house
	var quiet: bool = others and settings.ai_pause <= 0.0
	map.travel_k = _pace_k() if others else 1.0
	map.anim = settings.anim and not quiet
	var moves := 0
	var spots := {}   # provinces where something happened
	for id in now.u:
		if not old.u.has(id):
			spots[now.u[id][0]] = true
		elif old.u[id][0] != now.u[id][0]:
			spots[old.u[id][0]] = true
			spots[now.u[id][0]] = true
			if moves < 16:
				map.travel(old.u[id][0], now.u[id][0], Look.unit_tex(now.u[id][1], now.u[id][2]), Look.col(now.u[id][1]), false, game.ctrl(now.u[id][1]))
				moves += 1
	for id in now.h:
		if old.h.has(id) and old.h[id] != now.h[id]:
			var h: Dictionary = game.hero(id)
			map.travel(old.h[id], now.h[id], Look.hero_tex(h), Look.col(h.fac), true)
			spots[old.h[id]] = true
			spots[now.h[id]] = true
			moves += 1
	map.chosen = {}
	if moves > 0 and not quiet:
		sfx.play("march")
	var lost: Array = old.u.keys().filter(func(id): return not now.u.has(id))
	for id in lost:
		spots[old.u[id][0]] = true
	for id in lost.slice(0, 8):
		map.burst(old.u[id][0], UITheme.DANGER)
	var taken := false
	for i in now.own.size():
		if old.own[i] != now.own[i]:
			map.burst(i, Look.col(now.own[i]) if now.own[i] != "" else UITheme.GOLD, true)
			spots[i] = true
			taken = true
	map.anim = settings.anim
	if others and not quiet:
		_follow(spots)
	if taken and not quiet:
		sfx.play("conquest")
	_stat_delta("r", now.r - old.r, " R")
	_stat_delta("pr", now.pr - old.pr, " Prestige")


## Another house acted (computer, other player): the camera glides to where it happened.
var _followed := false
func _follow(spots: Dictionary) -> void:
	if spots.is_empty() or not settings.follow_others:
		return
	_sync_view_offset()
	map.follow(spots.keys(), FOLLOW_ZOOM, _pace_glide())
	_followed = true


## Pace of the other houses (settings.ai_pause, « Lent » … « Instantané »): camera glide (s), march speed factor.
func _pace_glide() -> float:
	return clampf(settings.ai_pause, 0.35, 1.0)


func _pace_k() -> float:
	return clampf(settings.ai_pause / 0.7, 0.5, 1.5)


## New combats in the journal (the same on every screen: the host sends it to all): sound
## and burst on the map for everyone, not only the houses involved.
var _cue_top = null   # most recent journal entry already handled
func _log_cues() -> void:
	var top = game.logs[0] if not game.logs.is_empty() else null
	var old = _cue_top
	_cue_top = top
	if old == null or top == null or old == top or ai_fast or map == null or (ai_running and settings.ai_pause <= 0.0):
		return
	var fresh := []
	for l in game.logs:
		if l == old:
			break
		fresh.append(l)
		if fresh.size() > 40:
			return   # journal sent back in full (resume): nothing to replay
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
		return   # top bar not laid out yet (first frames)
	var col := UITheme.SUCCESS if d > 0 else UITheme.DANGER
	# under the top bar, drifting down: rising would cover the figure it reports
	var at := Vector2(l.get_global_position().x + l.size.x / 2.0, TOP_H + 18.0)   # before the pulse (scale)
	at.x = maxf(at.x, _map_safe().position.x + 48.0)   # over the map, not on a pinned column's title bar
	fx.pulse(l, 1.3, col)
	var rk := "R" if key == "r" else "Prestige"
	fx.float_text(at, "%+d%s" % [d, suffix], col, UITheme.FS_H3, Icons.tex(Icons.RES[rk][0], 20, Icons.res_col(rk)), 26.0)
	if key == "r":
		sfx.play("coin", 1.0 if d < 0 else 1.12)


## « À toi de jouer »: in the top bar only (sound + pulse of the house name and
## the status line), with no banner covering the map.
## Voice (assets/sounds) at the start of a house's turn: one at random, or none; never
## the same twice in a row, at most one every VOICE_GAP house turns (all houses
## together). Draw derived from the game id and the turn rank:
## online, every screen hears the same voice at the same moment, with no network message.
const VOICE_FILES := [
	"res://assets/sounds/voix_1.wav", "res://assets/sounds/voix_2.wav", "res://assets/sounds/voix_3.wav",
	 "res://assets/sounds/abattez_citadelle.wav"
	]
const VOICE_GAP := 2
var _voices: Array = []
var _voice_n := -1             # last house turn already handled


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


## Players (other than this screen) who have not finished their turn yet in this round:
## the house playing and those after it, when a human holds them. Offline: none.
func _still_to_play() -> Array:
	var out := []
	if game == null or game.over or not net.is_online():
		return out
	for i in range(game.cur, game.order.size()):
		var pid: String = game.order[i]
		if pid != acting_house and pid != player_house and house_control.get(pid, "ai") in ["player", "mj"]:
			out.append(pid)
	return out


## « Bérénice (Contus) »: a house's player, otherwise the house alone.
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


## Large banner at the top centre: victory, defeat…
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
	overlay_root.move_child(pc, 0)   # under the menu, the tutorial and the short banner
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
	tw.set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "modulate:a", 1.0, 0.25)
	tw.tween_property(pc, "position:y", y, 0.35)
	tw.chain().tween_interval(1.3)
	tw.chain().tween_property(pc, "modulate:a", 0.0, 0.4)
	tw.chain().tween_callback(pc.queue_free)


## The end-of-turn button breathes when nothing is left to play.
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


## Area of the map the panels do not cover: the chosen province is centred in it
## (map.view_offset) and a click brings it back inside if it leaves.
func _map_safe() -> Rect2:
	var vp := get_viewport_rect().size
	var l0 := panel_layout.left
	var r0 := vp.x - panel_layout.right
	var l := l0
	var r := r0
	if hud_layer.visible:
		for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
			if p.pinned():
				continue   # beside the map, not over it
			if p.visible and p.position.x < vp.x * 0.3:
				l = maxf(l, p.position.x + p.size.x)
		for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
			if not p.pinned() and p.visible and p.position.x + p.size.x > vp.x * 0.7:
				r = minf(r, p.position.x)
	if r - l < (r0 - l0) * 0.35:   # panels too wide: the whole view
		l = l0
		r = r0
	return Rect2(l, TOP_H, r - l, vp.y - TOP_H - _dock_h())


func _sync_view_offset() -> void:
	if map == null:
		return
	var s := _map_safe()
	var vp := get_viewport_rect().size
	map.view_offset = s.get_center() - Vector2((panel_layout.left + vp.x - panel_layout.right) / 2.0, vp.y / 2.0)
	# overscroll only as far as floating panels and bars hide the map (pinned columns hide nothing)
	var mr: Rect2 = map.get_global_rect()
	var cov := Vector2(maxf(s.position.x - mr.position.x, mr.end.x - s.end.x), maxf(s.position.y - mr.position.y, mr.end.y - s.end.y))
	map.pan_pad = (cov / (mr.size / 2.0).max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2(map.PAN_PAD, map.PAN_PAD))
	map._layout()


# --- Game-related UI bricks, term tooltips (the rest: Widgets) ---------------------------

func _clear(n: Node) -> void:
	for c in n.get_children():
		if c == net or c == overlay or c == updater or c == _idle_timer:
			continue
		n.remove_child(c)
		c.queue_free()


## House header: the house crest before the title;
## without a house (neutral province), the title alone.
func _faction_title(parent: Node, fid: String, text: String) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	if fid != "" and game != null and game.players.has(fid):
		var em := TextureRect.new()
		em.texture = Icons.crest(fid, 28, Look.col(fid))
		em.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		em.tooltip_text = "Maison %s" % game.fname(fid)
		h.add_child(em)
	var t := Widgets.label(text, "TitleLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)


## Rich text of one or more lines (colours in BBCode, [hint] on hover), height adjusted.
func _rich(t: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_PASS  # the wheel scrolls the panel
	r.text = t
	r.theme_type_variation = "NoteRich"
	r.meta_underlined = false
	r.meta_clicked.connect(_on_rule_meta)
	return r


## Rules menu themes, in display order; a section not listed here goes to the last one.
const RULE_GROUPS := [
	["La partie", ["Mise en place", "Déroulé du tour", "Prestige", "Événements"]],
	["Armées et territoire", ["Actions d'Autorité", "Troupes", "Bataille", "Provinces et conquête"]],
	["Héros", ["Héros", "Quêtes"]],
	["Politique", ["Influence", "Maisons neutres", "Diplomatie"]],
	["Références", ["Lexique", "Choix de cette version", "Dans ce prototype"]],
]


func _rule_sections() -> Array:
	var all: Array = RulesData.SECTIONS + [PROTO]
	var out := []
	for g in RULE_GROUPS:
		for t in g[1]:
			out.append_array(all.filter(func(s): return s.t == t))
	out.append_array(all.filter(func(s): return not out.has(s)))
	return out


## Theme of a rules section (RULE_GROUPS).
func _rule_group(title: String) -> String:
	for g in RULE_GROUPS:
		if title in g[1]:
			return g[0]
	return RULE_GROUPS[-1][0]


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


## Tooltip of a term: key of HINTS, unit name or term from the aid.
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
		title = "%s · Attaque %d · Défense %d%s" % [ut.n, ut.a, ut.d, (" · %d R" % ut.c) if ut.c > 0 else ""]
	return Widgets.wrap_tip("%s\n%s%s" % [title, txt, ("\n\nClic : règle « %s »" % sec) if sec != "" else ""])


## The term as the rule writes it (to find its passage): « Richesses (R) »…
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


## Makes an explanatory control: tooltip of the term, help cursor, click = its rule.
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


## Term underlined with dots in rich text, with its tooltip.
func _bbh(text: String, key: String) -> String:
	var t := _tip(key).replace("\"", "'").replace("]", ")").replace("[", "(")
	if t == "":
		return text
	if _tip_sec(key) != "":
		t += " — Clic : la règle"
		return "[url=regle:%s][hint=\"%s\"]%s[/hint][/url]" % [key, t, text]
	return "[hint=\"%s\"]%s[/hint]" % [t, text]   # [hint] draws its own dotted underline (hint_underlined)


## Icon of each unit and hero stat: shown in place of its abbreviation (Att, Déf, Comb, PV).
const STAT_ICONS := {"att": "attack", "def": "shield", "comb": "helm", "pv": "heart"}


## Stat for a rich text: its icon and value, the rule term as hover hint;
## link: a click opens the rule (not in a line that is itself clickable).
func _stat_bb(key: String, val: String, col: Color, link := false) -> String:
	var t := "%s\u00a0%s" % [Icons.img(STAT_ICONS[key], 14, col), val]   # icon and value stay on one line
	if link:
		return _bbh(t, key)
	var tip := _tip(key).get_slice("\n\nClic", 0).replace("\"", "'").replace("]", ")").replace("[", "(")
	return "[hint=\"%s\"]%s[/hint]" % [tip, t] if tip != "" else t


## Stat as nodes (icon, then value) for a plain row; tooltip: the rule term.
func _stat_chip(key: String, val: String, col: Color, variation := "MutedLabel") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	var ic := TextureRect.new()
	ic.texture = Icons.tex(STAT_ICONS[key], 14, col)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := Widgets.nowrap(Widgets.label(val, variation, col))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	h.tooltip_text = _tip(key)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


## A body-size rich line (unit, hero) in colour col.
func _line_rich(bb: String, col: Color) -> RichTextLabel:
	var r := _rich(bb)
	r.add_theme_font_size_override("normal_font_size", UITheme.FS_BODY)
	r.add_theme_color_override("default_color", col)
	return r


## Check box with a rich label (stat icons), which toggles it too: [row, box, label].
func _check_row(bb: String, col: Color, min_w := 0.0) -> Array:
	var row := PanelContainer.new()   # the hover band covers the box and its text, as on a plain CheckBox
	var calm: StyleBox = get_window().theme.get_stylebox("normal", "CheckBox")
	var lit: StyleBox = get_window().theme.get_stylebox("hover", "CheckBox")
	row.add_theme_stylebox_override("panel", calm)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)   # box to text, as CheckBox's own h_separation
	row.add_child(hb)
	var cb := CheckBox.new()
	cb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for st in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		cb.add_theme_stylebox_override(st, StyleBoxEmpty.new())   # the row draws the band and its padding
	hb.add_child(cb)
	var r := _line_rich(bb, col)
	r.custom_minimum_size.x = min_w   # wrapped height known before a dialog is measured
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	r.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not cb.disabled:
			cb.button_pressed = not cb.button_pressed)
	hb.add_child(r)
	var inside := {}   # the box or the text under the mouse: moving from one to the other keeps it lit
	for c in [cb, r]:
		var hl := func(on: bool):
			if on: inside[c] = true
			else: inside.erase(c)
			row.add_theme_stylebox_override("panel", lit if not inside.is_empty() and not cb.disabled else calm)
		c.mouse_entered.connect(hl.bind(true))
		c.mouse_exited.connect(hl.bind(false))
	return [row, cb, r]


## Click on an underlined term of a rich text (_bbh): the rule section; hero:<id>: his sheet.
func _on_rule_meta(meta) -> void:
	var m := str(meta)
	if m.begins_with("hero:"):
		_show_hero(int(m.substr(5)))
		return
	if m.begins_with("regle:"):
		var sec := _tip_sec(m.substr(6))
		if sec != "":
			rules_win.open(sec, _tip_name(m.substr(6)))


# --- Settings: palette, settings.cfg, interface size, sound and music ---------------------

## Icon of each rules section (exact title), and of the subtitles that name an action.
const RULE_ICONS := {
	"Déroulé du tour": "hourglass", "Actions d'Autorité": "orders", "Bataille": "attack",
	"Provinces et conquête": "map", "Troupes": "recruit", "Héros": "heroes", "Quêtes": "quest",
	"Influence": "influence", "Maisons neutres": "crown", "Prestige": "prestige",
	"Événements": "ether", "Diplomatie": "chat", "Mise en place": "play", "Lexique": "journal",
	"Choix de cette version": "info", "Dans ce prototype": "game",
	"Début de tour": "hourglass", "Revenus": "coin", "Fin de tour": "end_turn",
	"Recruter": "recruit", "Déplacer": "move", "Ravitailler": "supply", "Duel": "duel",
}


## Palette to set before building the theme: the settings one, or --palette=name
## (captures), otherwise parchment.
func _peek_palette(targs: PackedStringArray) -> String:
	for a in targs:
		if a.begins_with("--palette="):
			return a.get_slice("=", 1)
	var cf := ConfigFile.new()
	if not ("--shot" in targs or "--shot-sizes" in targs or "--shot-panels" in targs) and cf.load(SETTINGS_FILE) == OK:
		settings.palette = str(cf.get_value("ui", "palette", "parchemin"))
	return settings.palette


## Changes the theme in game: new theme, then the current screen rebuilt
## (Settings reopened) so that every control takes the colours again.
func _apply_palette() -> void:
	UITheme.use_palette(settings.palette)
	var th := UITheme.build()
	get_window().theme = th
	if overlay_root:
		overlay_root.theme = th
	menu.restyle()   # Escape menu and tutorial bubble: backgrounds set at their creation
	tutorial.restyle()
	var tuto_at: int = tutorial.idx if tutorial.running() else -1
	tutorial.stop(false, true)   # the interface is rebuilt: the tutorial resumes at the same step
	if game == null:
		if title.shown():
			title.build()
		else:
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
			settings.sound_volume = float(cf.get_value("ui", "volume", settings.sound_volume))   # setting from before the music
	var keys := {}   # shortcuts changed by the player: action -> [bindings]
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


## Applies the display settings (window, panels, portraits).
func _apply_settings() -> void:
	var w := get_window()
	_fit_scale()
	if DisplayServer.get_name() != "headless":
		var fs: bool = w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		if settings.fullscreen != fs:
			w.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	HudPanel.opacity = settings.opacity
	Look.cb = settings.map_cb
	if map:
		if map.mode != settings.map_mode:
			map.set_mode(settings.map_mode)
		map.queue_redraw()
	HudPanel.animate = settings.anim and settings_io   # tests (--shot…): sizes set at once
	if UITheme.text_mode != settings.text:
		UITheme.apply_text(settings.text)
		var th := w.theme
		w.theme = null   # controls take their fonts again (text re-layout)
		w.theme = th
		if overlay_root:
			overlay_root.theme = null
			overlay_root.theme = th
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", settings.tip_delay)   # windows created afterwards
	if sfx:
		sfx.sound_volume = 0.0 if settings.mute else settings.sound_volume
		sfx.music_volume = 0.0 if settings.mute_music else settings.music_volume
	if fx:
		fx.anim = settings.anim
		snackbar.anim = settings.anim
	if map:
		map.anim = settings.anim
		MapView.set_look(map.board_mat, settings)
	if game != null and sel_card.panel != null:
		for p in _panels():
			p.restyle()
		hero_bar._shown_count = -1   # the portrait size may have changed
		hero_bar.fill()
	elif settings_win.panel:
		settings_win.panel.restyle()
		if keys_win.panel:
			keys_win.panel.restyle()
		if settings_win.licences_panel:
			settings_win.licences_panel.restyle()
		if rules_win.panel:
			rules_win.panel.restyle()


## Applies « Taille de l'interface », reduced if needed so that the canvas stays
## at least MIN_CANVAS in this window. Called again on every size change.
## « Mise à l'échelle »: fit, the 1600×900 base canvas follows the window size;
## native, one canvas pixel is one screen pixel (× screen DPI / 96), the
## sharpest, and the interface size can go up to 300 % on a large screen.
func _fit_scale() -> void:
	var w := get_window()
	var base := Vector2i(1600, 900)
	var k := 1.0
	if settings.scale_mode == "native" and DisplayServer.get_name() != "headless" and w.size.x > 0 and w.size.y > 0:
		base = w.size
		k = maxf(1.0, DisplayServer.screen_get_dpi(w.current_screen) / 96.0)
	if w.content_scale_size != base:
		w.content_scale_size = base
	var c1 := get_viewport_rect().size * w.content_scale_factor   # canvas at 100 %
	var cap := minf(c1.x / MIN_CANVAS.x, c1.y / MIN_CANVAS.y)
	var f := minf(settings.scale * k, maxf(cap, 0.5))
	if absf(w.content_scale_factor - f) > 0.005:
		w.content_scale_factor = f
	if settings_win.scale_note and is_instance_valid(settings_win.scale_note):
		settings_win.scale_note.visible = f < settings.scale * k - 0.005
		settings_win.scale_note.text = "Fenêtre trop petite pour %d %% : %d %% appliqués. Agrandissez-la (ou choisissez « Pixels de l'écran ») pour aller plus loin." % [roundi(settings.scale * k * 100), roundi(f * 100)]


## Rules, settings, shortcuts and licences windows: built with the title and setup screens.
func build_menu_windows() -> void:
	rules_win.build(self)
	settings_win.build(self)
	keys_win.build(self)
	settings_win.build_licences(self)
	_pop_on_show(settings_win.licences_panel)
	_pop_on_show(rules_win.panel)
	_pop_on_show(settings_win.panel)
	_pop_on_show(keys_win.panel)


## Setup: frames side by side, or one under the other if the canvas is too narrow.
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
		settings.mute = false   # choosing a volume restores the sounds
	if k == "music_volume":
		settings.mute_music = false   # likewise for the music
	if k == "confirm_end":
		end_ask = v
	if k == "tip_delay":
		_write_engine_cfg()
	if k == "beta" and updater:
		updater.set_beta(v)
	if k == "layout" and game != null and sel_card.panel != null:
		_reset_layout()   # each mode starts from its own places
	elif k == "col_w":
		panel_layout.apply()
	_apply_settings()
	_save_settings()
	if k == "sound_volume" and sfx:
		sfx.play("confirm")


## Sounds and music muted separately: bottom-bar buttons (and setup),
## M and Shift+M keys. Restoring gives back the chosen volume (70 % if it was 0).
func _silent() -> bool:
	return settings.mute or settings.sound_volume <= 0.001


## Background music of a game (new, resumed or online); keeps going if it is already
## playing. Not in the videos (--trailer): their music is added at editing.
func _play_music() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--trailer")):
		sfx.play_music(music_tracks())


## The tracks of MUSIC_DIR (list_directory also sees them in an exported game).
static func music_tracks() -> PackedStringArray:
	var out := PackedStringArray()
	for f in ResourceLoader.list_directory(MUSIC_DIR):
		if f.get_extension() in ["mp3", "ogg", "wav"]:
			out.append(MUSIC_DIR + f)
	return out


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
			settings.music_volume = 0.5
	else:
		settings.mute_music = true
	_apply_settings()
	_save_settings()
	sfx.play("confirm")
	if is_instance_valid(snackbar):
		snackbar.show_msg("Musique coupée (%s pour la rétablir)" % Keybinds.first_label("mute_music") if _music_silent() else "Musique rétablie")


## Settings that Godot only reads at launch (tooltip delay): file read by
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
	sel_card.panel.visible = true
	hero_bar.panel.visible = false   # the medallions of the bottom bar stand for it
	journal_panel.panel.visible = settings.layout == "pinned"
	hud_layer.visible = true
	panel_layout.folded = {}
	panel_layout.reset_pins()
	panel_layout.apply()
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


## Colour of a house, readable on the panels.
func _fc(f: String) -> Color:
	return UITheme.fac_text(Look.col(f))


# --- Starting a game (new or resumed) ------------------------------------------------------

## Solo or host: sets the game up (new or resumed) with the lobby's choices.
## Client: the same button says "I'm ready".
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
	# player names, for the saves; a resume keeps those of the houses not taken over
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
		learning = _learning_next and net.role == "" and claimed.size() == 1
		learn_seen = {}
		learn_camp = -1
		if learning:
			learn_camp = game.setup_learning(hh, claimed.keys()[0])
		else:
			game.setup(hh, 0, true)   # turn order: die by die, at the dice table (_show_dice)
		AI.assign(game, net.ai_styles if net.role == "host" else setup.ai_styles)
		for h in game.heroes:
			if claimed.has(h.fac):
				Look.genders[h.id] = picks[claimed[h.fac]].genders.get(h.type, "m")
		game_id = "" if learning else _new_game_id()
		save_store.saved_turn = -1
	else:
		learning = false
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
		elif learning:
			c = "idle"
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
	_learning_next = false
	_build_game_ui()
	_play_music()
	sel_prov = _my_capital()
	_refresh()
	if map and learning:
		map.follow.call_deferred(map.scope.keys(), 1.6, 0.6)
	elif map:
		map.focus.call_deferred(sel_prov, 1.4)
	var guided := learning
	_learning_next = false
	if guided:
		tutorial.reset()
	_dice_done = {}
	var shown: bool = fresh and not game.start_rolls.is_empty() and (settings_io or dice_test)   # as _show_dice
	if not fresh:
		_dice_finish()   # game resumed mid-draw: the remaining dice drawn from here
	if fresh and not await _show_dice():
		return
	if net.role == "host" and shown:
		await _wait_dice_all()
		if game == null:
			return
	await _run_ai()
	_refresh()
	while is_inside_tree() and is_instance_valid(popup_dlg) and popup_dlg.visible:  # turn-order draw read first
		await get_tree().process_frame
	if game != null and not game.over:
		if guided:
			_start_tutorial()
		elif game.turn <= 1:
			_offer_tutorial()


# --- Game UI -----------------------------------------------------------------

func _build_game_ui() -> void:
	_clear(self)
	if tutorial:
		tutorial.stop(false, true)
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
	map.scope = _learning_scope() if learning else {}
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.banner_y = TOP_H + 4
	map.province_clicked.connect(_on_province)
	map.hovered.connect(_on_map_hover)
	map.cancel_requested.connect(_cancel)
	map.home_requested.connect(_go_capital)
	map.mode_changed.connect(func(m): _set_cfg("map_mode", m))
	add_child(map)
	map.set_mode(settings.map_mode)
	MapView.set_look(map.board_mat, settings)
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
	hero_bar.build(hud_layer)
	sel_card.build(hud_layer)
	journal_panel.build(hud_layer)
	center_host = Control.new()
	center_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(center_host)
	_build_scrim(center_host)
	_build_end()
	toasts = VBoxContainer.new()
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.custom_minimum_size = Vector2(JOURNAL_W, 0)
	hud.add_child(toasts)
	hud.move_child(toasts, 0)   # drawn first: rules, windows and panels go over them
	toasts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place_toasts()
	influence_win.box = _build_pop(center_host, "inf", "Influence")
	info_win.box = _build_pop(center_host, "info", "Partie")
	stats_box = _build_pop(center_host, "stats", "Statistiques", Vector2(1120, 780))
	Widgets.scroll_fade(stats_box.get_parent(), center_windows.stats, UITheme.SURFACE)   # long page: show there is more below
	if _notif_open():   # list from a previous game
		_notif_menu.queue_free()
	_notif_menu = null
	notif_log = []
	notif_seen = 0
	end_screen.box = _build_pop(center_host, "end", "Fin de partie", Vector2(1120, 720))
	away_panel = Widgets.float_panel(hud)
	away_panel.custom_minimum_size = Vector2(560, 0)
	away_box = VBoxContainer.new()
	away_panel.add_child(away_box)
	away_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(TOP_H) + 8)
	away_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	away_panel.visible = false
	mj_panel.box = _build_pop(center_host, "mj", "Maître du jeu") if is_mj else null
	center_windows["rules"] = rules_win.build(center_host, TOP_H / 2.0)
	center_windows["rules"].changed.connect(_on_panel_changed)
	center_windows["settings"] = settings_win.build(center_host, TOP_H / 2.0)
	center_windows["settings"].visible = false
	center_windows["settings"].changed.connect(_on_panel_changed)
	center_windows["keys"] = keys_win.build(center_host, TOP_H / 2.0)
	center_windows["keys"].changed.connect(_on_panel_changed)
	center_windows["licences"] = settings_win.build_licences(center_host, TOP_H / 2.0)
	center_windows["licences"].changed.connect(_on_panel_changed)
	for p in _panels():
		p.top_min = TOP_H
		_pop_on_show(p)
	for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
		p.max_frac.x = 0.4   # side panels: the map stays visible
		p.changed.connect(_sync_view_offset.call_deferred)
	sel_card.panel.max_frac.x = RAIL_FRAC
	for p in _panels():
		p.bottom_min = DOCK_H   # until the bar is built: then PanelLayout.apply, its real height
	_build_dock(hud)
	_load_layout()
	panel_layout.build(hud_layer)
	_build_dialogs()
	_seen = {}
	_cue_top = null
	map.anim = settings.anim
	_sync_view_offset.call_deferred()


## A panel that opens fades in (and plays the opening sound).
func _pop_on_show(p: Control) -> void:
	p.visibility_changed.connect(func():
		if p.visible and fx:
			fx.pop_in(p, 0.97, 0.14))


## Tutorial frame on the orders: the column scrolls to them, then their visible
## part; the whole column if they are out of view.
func _ord_rect() -> Rect2:
	var r := _rect(command_bar.hub)
	for c in [command_bar.orders_l, command_bar.orders_r]:
		if _rect(c).has_area():
			r = _rect(c) if not r.has_area() else r.merge(_rect(c))
	return r if r.has_area() else _rect(dock_pc)


## Recentres the map on the selection (province, or the hero's), selection zoom.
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


## Button or checkbox whose text wraps: it does not force the width of the
## selection column (bounded to RAIL_FRAC of the view).
func _wrap_btn(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Order button: full width, icon on the left; greyed out with its reason (_btn).
func _obtn(t: String, icon: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := Widgets.btn(t, cb, reason, tip, variation)
	var col := UITheme.GOLD_INK if variation == "PrimaryButton" else (UITheme.DANGER_TEXT if variation == "DangerButton" else UITheme.GOLD_HI)
	b.icon = Icons.tex(icon, 20, col if reason == "" else UITheme.DISABLED)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("h_separation", 10)
	return b


## « Fin du tour » and undo, put in the bottom bar by _build_dock.
func _build_end() -> void:
	undo_btn = Widgets.btn("", _undo, "", "Revient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z")
	undo_btn.focus_mode = Control.FOCUS_NONE
	undo_btn.visible = false
	# « Fin du tour → » (_fill_end)
	turn_btn = Widgets.btn("Fin du tour", _on_turn_btn, "", "Fin du tour", "PrimaryIconButton")
	turn_btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_btn.add_theme_constant_override("h_separation", UITheme.SP_2)
	turn_btn.custom_minimum_size = Vector2(0, 44)
	turn_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	turn_btn.add_theme_font_size_override("font_size", UITheme.FS_H3)
	# one button: with something still possible it opens « Actions possibles » (_on_turn_btn)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_2)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_row = row
	row.add_child(turn_btn)
	turn_badge = Widgets.nowrap(Widgets.label("", "Badge"))
	turn_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_badge.visible = false
	turn_btn.add_child(turn_badge)
	# right of the text, where an arrow used to be (_fill_end makes room for it)
	turn_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
	turn_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	turn_badge.grow_vertical = Control.GROW_DIRECTION_BOTH
	turn_badge.offset_right = -10.0


## Central window (Influence, « Partie »): only one open at a time, Escape closes,
## resizable by its bottom right corner.
func _build_pop(parent: Control, key: String, title: String, sz := Vector2(1040, 760)) -> VBoxContainer:
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build(key, title, Vector2i(0, 0), Vector2(0, TOP_H / 2.0), sz, Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	p.changed.connect(_on_panel_changed)
	center_windows[key] = p
	return _fit_scroll(p)


## Scrolling content of a central window, which takes its height at first opening
## (HudPanel.grow_fit): nothing hidden as long as the screen allows it.
func _fit_scroll(p) -> VBoxContainer:
	var v := _scroll(p.body)
	p.grow_fit = true
	p.fit = func() -> float:
		if not v.is_inside_tree() or v.size.x < 10.0:
			return -1.0
		return v.get_combined_minimum_size().y + float(UITheme.SP_2)
	v.minimum_size_changed.connect(_queue_fit)
	return v


## Height of the bottom bar (DOCK_H before it is built).
func _dock_h() -> float:
	return dock_pc.get_combined_minimum_size().y if is_instance_valid(dock_pc) and dock_pc.visible else DOCK_H


## Floating panels of the game UI.
func _panels() -> Array:
	return [sel_card.panel, hero_bar.panel, journal_panel.panel] + center_windows.values()


## Bottom bar across the screen (CommandBar): selection, hero hub and orders, then
## Actions, undo, « Fenêtres », bell and « Fin du tour ».
func _build_dock(hud: Control) -> void:
	var pc := PanelContainer.new()
	var sb := UITheme.box(UITheme.SURFACE, 0, Vector4(8, 6, 8, 6))
	sb.border_color = UITheme.FRAME
	sb.border_width_top = 1
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(pc)
	command_bar.build(pc)
	var bar: HBoxContainer = command_bar.turn_zone
	var cap_btn := _icon_btn("home", "Votre capitale", "Recentre la carte sur votre capitale et la sélectionne.", "@home")
	cap_btn.custom_minimum_size = Vector2(44, 44)
	cap_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap_btn.pressed.connect(_go_capital)
	bar.add_child(cap_btn)
	# undo: an icon in the turn zone, what it undoes in its tooltip (_fill_end)
	undo_btn.icon = Icons.tex("undo", 20, Color.WHITE)
	undo_btn.theme_type_variation = "IconButton"
	undo_btn.custom_minimum_size = Vector2(40, 44)
	undo_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(undo_btn)
	# window icons: one « Fenêtres » button, their list opens above it
	win_btn = _icon_btn("panels", "Fenêtres", "Sélection, journal, Influence, Partie, statistiques, règles ; chaque fenêtre garde son raccourci.")
	win_btn.custom_minimum_size = Vector2(44, 44)
	win_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(win_btn)
	win_pop = PopupPanel.new()
	win_pop.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(8, 8, 8, 8), UITheme.BORDER, 1))
	hud.add_child(win_pop)
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	win_pop.add_child(h)
	command_bar.hook(win_pop, "win")
	command_bar.toggler(win_btn, "win", func(): command_bar.above(win_pop, win_btn))
	var row := func(b: Button, name: String) -> void:
		b.text = name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.theme_type_variation = "FlatButton"
		b.add_theme_constant_override("h_separation", UITheme.SP_2)
		b.custom_minimum_size = Vector2(220, 36)
		h.add_child(b)
	var all_btn := _icon_btn("map", "Toute la carte", "Vue d'ensemble : toute la carte, sans zoom.", "@view_all")
	all_btn.pressed.connect(func(): map.reset_view())
	all_btn.pressed.connect(win_pop.hide)
	row.call(all_btn, "Toute la carte")
	h.add_child(HSeparator.new())
	for spec in DOCK + mj_panel.dock():
		if spec[0] in DOCK_MENU_ONLY:
			continue   # settings and shortcuts: keys and menu (Escape)
		var b := _icon_btn(spec[1], spec[2], spec[3], spec[4])
		b.toggle_mode = true
		b.toggled.connect(func(on): _set_panel(spec[0], on))
		if spec[0] == "notifs":   # beside « Fin du tour »: its list and the toasts open there
			b.custom_minimum_size = Vector2(34, 44)
			end_row.add_child(b)
			end_row.move_child(b, 0)
		else:
			b.toggled.connect(func(_on): win_pop.hide())
			row.call(b, spec[2])
		b.visible = spec[0] != "heroes"   # the medallions of the bar open the heroes
		dock_btns[spec[0]] = b
	h.add_child(HSeparator.new())
	var hide_btn := _icon_btn("hide", "Masquer les panneaux", "Masque ou réaffiche tous les panneaux : la carte seule.", "@hide")
	hide_btn.toggle_mode = true
	hide_btn.toggled.connect(func(on): hud_layer.visible = not on; _sync_dock(); panel_layout.apply(); win_pop.hide())
	row.call(hide_btn, "Masquer les panneaux")
	dock_btns["hide"] = hide_btn
	# « Fin du tour » and the bell end the row
	end_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(end_row)
	pc.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE)
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock_pc = pc


## Panels without a bottom-bar button (F1, F10, Escape menu): shorter bar.
const DOCK_MENU_ONLY := ["settings", "keys"]
## Bottom bar: [key, icon, name, description, shortcut].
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


## Icon button (bottom bar, setup): name, description and shortcut on hover.
## key « @id »: the keys of action id (scripts/app/keybinds.gd), followed on every change.
func _icon_btn(icon: String, title: String, desc: String, key := "") -> Button:
	var b := Button.new()
	b.icon = Icons.tex(icon, 22, Color.WHITE)   # white: tinted by icon_*_color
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


## Opens or closes a panel; opening one shows the hidden panels again (H).
func _set_panel(k: String, on: bool) -> void:
	if on and not hud_layer.visible:
		hud_layer.visible = true
	if on and panel_layout.in_folded(k):
		panel_layout.unfold(k)
	if on and settings.layout == "tabs" and k in ["ctx", "heroes", "journal"]:
		for o in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
			o.visible = o.key == k   # one tab of the column at a time
	match k:
		"ctx":
			if on and open_center_window != "":
				_close_pop()   # the central window gives its place back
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
			return sel_card.panel.visible and not panel_layout.in_folded(k)
		"heroes":
			return hero_bar.panel.visible and not panel_layout.in_folded(k)
		"journal":
			return journal_panel.panel.visible and not panel_layout.in_folded(k)
		"hide":
			return not hud_layer.visible
		"notifs":
			return _notif_open()
	return open_center_window == k


func _sync_dock() -> void:
	for k in dock_btns:
		dock_btns[k].set_pressed_no_signal(_panel_open(k))
	panel_layout.sync_buttons()


func _on_panel_changed() -> void:
	open_center_window = ""
	for k in center_windows:
		if center_windows[k].visible:
			open_center_window = k
	if open_center_window == "":
		_restore_ctx()   # central window closed by its cross
	_sync_scrim()
	_sync_dock()
	panel_layout.apply()
	_save_layout()
	if game != null and is_instance_valid(turn_btn):
		_fill_end()   # the Orders panel may have moved: the end-of-turn box readjusts


## Panel layout (open, folded, sizes) in user://; central
## windows keep their size but reopen closed.
func _save_layout() -> void:
	if not layout_io or sel_card.panel == null:
		return
	var cf := ConfigFile.new()
	for p in _panels():
		var st: Dictionary = p.save_state()
		if (p == sel_card.panel and _ctx_by_pop) or p in _hid_by_pop:
			st.open = true   # only hidden by a central window
		cf.set_value("panels", p.key, st)
	cf.set_value("meta", "version", LAYOUT_VERSION)
	cf.set_value("meta", "layout", settings.layout)
	cf.set_value("meta", "pins", panel_layout.pins)
	cf.set_value("meta", "folded", panel_layout.folded)
	cf.save(LAYOUT_FILE)


func _load_layout() -> void:
	var cf := ConfigFile.new()
	if layout_io and cf.load(LAYOUT_FILE) == OK:
		# layout from before the selection column (v1): the selection was at the bottom
		# left and the journal at the top right; they go back to their original place
		var old: bool = int(cf.get_value("meta", "version", 1)) < LAYOUT_VERSION
		var pins = cf.get_value("meta", "pins", {})
		if not old and cf.get_value("meta", "layout", "") == settings.layout and pins is Dictionary:
			panel_layout.pins = pins   # pins chosen by hand, for this same mode
			var fo = cf.get_value("meta", "folded", {})
			panel_layout.folded = fo if fo is Dictionary else {}
		if old and settings.layout == "pinned":
			journal_panel.panel.visible = true   # older layout: back to the two default columns
		for p in _panels():
			if old:
				continue
			var d = cf.get_value("panels", p.key, {})
			if d is Dictionary and not d.is_empty():
				p.load_state(d)
			elif d is bool:   # old format: the hero bar only kept "open"
				p.visible = d
	elif get_viewport_rect().size.y < SMALL_H:
		journal_panel.panel.set_collapsed(true)   # small screen, first game: the map first
	elif settings.layout == "pinned":
		journal_panel.panel.visible = true   # first game: the left column holds Héros and Journal
	hero_bar.panel.visible = false   # the bottom bar's medallions stand for it
	for p in center_windows.values():
		p.visible = false
	_sync_dock()


func _build_dialogs() -> void:
	popup_dlg = AcceptDialog.new()
	popup_dlg.min_size = Vector2i(540, 0)
	popup_rt = Widgets.lore_rich("")
	popup_rt.custom_minimum_size = Vector2(508, 0)   # known width: right height from the first layout
	popup_dlg.add_child(popup_rt)
	popup_dlg.confirmed.connect(_next_popup)
	popup_dlg.canceled.connect(_next_popup)
	popup_dlg.window_input.connect(func(ev):   # right click: same as OK
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			popup_dlg.get_ok_button().pressed.emit())
	add_child(popup_dlg)
	# veil over the map while a window waits for an answer
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)
	move_child(dim, popup_dlg.get_index())
	var sync := func(): dim.visible = is_instance_valid(popup_dlg) and popup_dlg.visible
	popup_dlg.visibility_changed.connect(sync)


## A central window takes the place of the selection card (hidden, not
## closed): they no longer stack; the card comes back when the window closes.
func _open_pop(key: String) -> void:
	if open_center_window != key and snackbar != null:
		snackbar.dismiss()   # a message from before the window sits over its title row
	open_center_window = key
	if sel_card.panel.visible and not sel_card.panel.pinned():   # a pinned column stays beside the window
		_ctx_by_pop = true
		sel_card.panel.visible = false
	for k in center_windows:
		center_windows[k].visible = k == key
	_sync_scrim()
	_sync_dock()
	_refresh()
	_hide_covered.call_deferred(key)


## A central window does not sit on top of the side panels: those it covers
## are hidden while it stays open (one big thing at a time).
func _hide_covered(key: String) -> void:
	if open_center_window != key or not center_windows.has(key):
		return
	var r: Rect2 = center_windows[key].get_global_rect().grow(-4)
	for p in [journal_panel.panel, hero_bar.panel]:
		# a pinned column beside the window area stays (the window's first, wider size would hide it)
		if is_instance_valid(p) and p.pinned() and not p.get_global_rect().intersects(center_host.get_global_rect().grow(-4)):
			continue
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


## Veil under the central window: the map darkens behind it (readable text, one
## thing to read); a click on it closes the window, except the end screen.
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
	if snackbar != null:   # a banner already shown moves out of the window's way, or back
		_snack_spot()
		snackbar.place()
	if not is_instance_valid(scrim):
		return
	scrim.visible = open_center_window != "" and center_windows.has(open_center_window)
	if scrim.visible:
		# center_host is the map area between the pinned columns; at the end of the game the
		# scrim also dims the columns (and sits above them), so the result stands alone
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if open_center_window == "end":
			hud_layer.move_child(center_host, -1)
			scrim.global_position = hud_layer.global_position
			scrim.size = hud_layer.size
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


## Capital to recentre on: the starting one if held, otherwise the first held.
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


## Chooses a province: selection card on it, map centred if focus.
## Ticked companies standing in the chosen province (ticks elsewhere count only for a march).
func _sel_here() -> Array:
	return sel_units.keys().filter(func(id): return game.unit(id).get("prov", -1) == sel_prov)


func _select_prov(p: int, focus: bool) -> void:
	_cancel_mode()
	sel_prov = p
	sel_card.kind = "prov"
	if open_center_window != "":
		_close_pop()
	sel_card.panel.set_open(true)
	_sync_view_offset()
	if focus:
		map.focus(p, map.SEL_ZOOM if settings.follow_sel else 0.0)
	elif settings.follow_sel:
		map.ensure_visible(p, Rect2(_map_safe().position - Vector2(panel_layout.left, 0), _map_safe().size))   # in the map's own coordinates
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
		undo_stack.clear()   # one can only undo within one's own turn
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
	command_bar.fill()
	panel_layout.fill_rail()
	players_table.fill()
	_fill_end()
	if todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.open()   # « Actions possibles » menu open: updated (closed if it is no longer your turn)
	for id in sel_units.keys():   # ticks on companies gone or no longer yours (battle, other turns)
		if game.unit(id).is_empty() or game.ctrl(game.unit(id).fac) != acting_house:
			sel_units.erase(id)
	map.selected = sel_prov
	map.ready_pid = acting_house if _my_turn() and not ai_running else ""
	map.viewer = acting_house
	map.emblems = settings.emblems
	map.reach = {}
	map.reach_starts = []
	map.why = {}
	if mode == "move":
		map.reach = game.unit_reach(acting_house, sel_units.keys())
		map.reach_col = UITheme.SUCCESS
		for id in sel_units:
			if not game.unit(id).is_empty() and not map.reach_starts.has(game.unit(id).prov):
				map.reach_starts.append(game.unit(id).prov)
		map.reach_fac = acting_house
		var left: int = game.move_budget_left()
		_banner_base = "Déplacement de %s%s · clic droit / Échap : annuler" % [Game.nb(sel_units.size(), "compagnie"), (" · cet ordre peut encore en bouger %d" % left) if left > 0 and left < 3 else ""]
		_move_banner()
	elif mode == "hero_move":
		var h: Dictionary = game.hero(mode_hero)
		map.reach = game.hero_reach(h)
		map.reach_col = UITheme.GOLD
		map.reach_starts = [h.prov]
		map.reach_fac = ""
		_banner_base = "%s se déplace%s · clic droit / Échap : annuler" % [h.name, sel_card.hero_tag(mode_hero, 1)]
		_move_banner()
	elif mode == "mj_place":
		map.set_banner("MJ : cliquez sur la province où placer %s · Échap : annuler" % ("la compagnie" if mj_panel.placing.get("kind") == "unit" else "le héros"), true)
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


## One readjustment per frame, however many changes there are.
var _fit_queued := false
func _queue_fit() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit_panels.call_deferred()


## Province and Journal take the height of their content (up to the chosen size).
func _fit_panels() -> void:
	await get_tree().process_frame   # sizes of the new content (wrapped text) computed
	_fit_queued = false
	for p in [sel_card.panel, journal_panel.panel] + center_windows.values():
		if is_instance_valid(p) and p.visible:
			p.place()


func _fill_end() -> void:
	turn_btn.icon = null
	turn_btn.disabled = not game.over and (ai_running or not _my_turn())
	var P: Dictionary = game.players[acting_house]
	var left := []
	if not game.over and _my_turn() and not ai_running:
		if P.acts > 0:
			left.append("%d Action%s" % [P.acts, "s" if P.acts > 1 else ""])
		if P.activ > 0 and game.heroes.any(func(h): return h.fac == acting_house):
			left.append("%d activation" % P.activ)
	# what is left is already counted in the top bar and on the badge: the button only says what it does
	turn_btn.text = "Nouvelle partie" if game.over else "Fin du tour"
	if turn_btn.disabled:   # greyed out: who is playing right now, in place of « Fin du tour »
		var cur: String = game.cur_pid()
		var who := _player_label(cur)
		turn_btn.text = "Partie suspendue" if _halted() else "%s joue…" % (who if who.length() <= 28 else game.fname(cur))
		turn_btn.icon = Icons.tex("hourglass", 22, Color.WHITE)
		turn_btn.tooltip_text = "Pas votre tour : %s joue%s.\nLe bouton s'allume quand c'est à vous." % [who, " (ordinateur)" if house_control.get(cur, "ai") == "ai" else ""]
		turn_btn.add_theme_color_override("font_disabled_color", Color.WHITE)
	else:
		turn_btn.remove_theme_color_override("font_disabled_color")
	_turn_glow(not game.over and _my_turn() and not ai_running and left.is_empty())
	var poss: Array = todo_menu.possible() if not left.is_empty() else []
	# badge: orders still possible, idle heroes left out (a hero with nothing to do kept it from ever reaching 0)
	var n_todo: int = todo_menu.items().filter(func(it): return it[2] != "heroes").size() if not left.is_empty() else 0
	turn_badge.text = str(n_todo)
	turn_badge.visible = n_todo > 0 and _my_turn() and not ai_running and not game.over
	_fit_turn_btn()
	var head := "Nouvelle partie" if game.over else ("Fin du tour · l'ordinateur joue…" if ai_running else "Fin du tour")
	if not turn_btn.disabled:   # greyed out: the « who is playing » tooltip set above stays
		turn_btn.tooltip_text = head + Keybinds.hint("end_turn") + ("
Reste : " + " · ".join(left) if not left.is_empty() else "") + ("
La pastille %d : ordres encore possibles ce tour (héros sans ordre utile non comptés)." % n_todo if turn_badge.visible else "") + "".join(poss.map(func(it): return "
• " + it[0]))
	_place_toasts.call_deferred()
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)
	undo_btn.visible = _can_undo() and mode != "move"   # during a march the bar's « Annuler » does it
	if undo_btn.visible:
		undo_btn.text = ""
		undo_btn.tooltip_text = "Annuler : %s\nRevient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z" % undo_stack.back().what


## « Fin du tour » as wide as its text, plus the count of orders left on its right.
func _fit_turn_btn() -> void:
	turn_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if turn_badge.visible else HORIZONTAL_ALIGNMENT_CENTER
	turn_btn.custom_minimum_size.x = 0.0
	if turn_badge.visible:
		turn_btn.custom_minimum_size.x = turn_btn.get_minimum_size().x + turn_badge.get_combined_minimum_size().x + UITheme.SP_2
	turn_badge.reset_size()


# --- House seats and banners -------------------------------------------------------

## Name of a house's player ("": no named human player).
func _seat_name(pid: String) -> String:
	for id in net.lobby:
		if net.lobby[id].get("house", "") == pid:
			return net.name_of(id)
	var nm: String = seat_names.get(pid, "")
	if nm == "" and pid == player_house and not net.is_online():
		nm = player_name.strip_edges()
	return nm


## Who plays the house, in plain words: [text, icon, colour].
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


## Who holds house f, for a province's card (BBCode): the player (name, « vous »),
## the computer, the game master; a neutral house: neutral, or the ally who commands it and who plays it.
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


var menu_btn: Button   # top bar: opens the Escape menu (the tutorial shows it)
func _on_view_resized() -> void:
	if game != null:
		panel_layout.apply.call_deferred()
		top_bar._fit_scores.call_deferred()


## Notifications stack at the centre, just above the bottom bar; an open
## central window (rules, Influence…) hides them while it stays open.
func _place_toasts() -> void:
	if is_instance_valid(toasts):
		# bottom right, above the end-of-turn corner (its height changes with « Reste ») and the bar,
		# left of the Selection panel when it is open
		var vp := get_viewport_rect().size
		var top := vp.y - _dock_h()
		var safe := _map_safe()
		var right := safe.end.x - 12.0 - PanelLayout.EDGE_W
		var sp: Control = sel_card.panel
		if is_instance_valid(sp) and sp.is_visible_in_tree() and sp.get_global_rect().end.y > top - 80.0 and sp.get_global_rect().position.x > safe.position.x:
			right = minf(right, sp.get_global_rect().position.x - 8.0)
		right = maxf(right, safe.position.x + PanelLayout.EDGE_W + 12.0 + JOURNAL_W)   # never left of the map's own edge
		var bottom := top - 8.0
		var h := toasts.get_combined_minimum_size().y
		for a: Rect2 in _open_menu_rects():
			if a.end.x <= right - JOURNAL_W or a.position.x >= right or a.position.y >= bottom or a.end.y <= bottom - h:
				continue
			if a.position.y - 8.0 - h >= TOP_H + 8.0:
				bottom = a.position.y - 8.0   # rest on the open menu
			elif a.position.x - 8.0 - JOURNAL_W >= safe.position.x:
				right = a.position.x - 8.0   # no room above: beside it
		toasts.offset_left = right - vp.x - JOURNAL_W
		toasts.offset_right = right - vp.x
		toasts.offset_bottom = bottom - vp.y
		toasts.visible = open_center_window == "" and not _notif_open()   # the bell list shows them already


## Bar pop-ups open now (orders, Recruter, heroes ring, Fenêtres) and the bell list: notifications keep clear of them.
func _open_menu_rects() -> Array:
	var out := []
	for p in [command_bar._popup, command_bar._ring, win_pop]:
		if is_instance_valid(p) and p.visible:
			out.append(Rect2(p.position, p.size))
	if _notif_open() and _notif_menu.get_child_count() > 0:
		out.append((_notif_menu.get_child(0) as Control).get_global_rect())
	return out


## Re-places the toasts and the banner when a menu opens or closes.
func _place_notes() -> void:
	if game == null:
		return
	_place_toasts()
	if is_instance_valid(snackbar):
		_snack_spot()
		snackbar.place()


# --- Mouse and keyboard orders: attack, march, province choice -------------------------------



func _begin_move() -> void:
	if not _act("start_move"):
		return
	mode = "move"
	_refresh()


## Attack: first choose the companies involved (ticked by default: those already
## ticked in the province, otherwise all), with the odds recomputed at each checkbox.
## Only one company there: no question.
func _attack(t: String) -> void:
	var p := sel_prov
	var own: Array = game.units_in(p).filter(func(u): return game.ctrl(u.fac) == acting_house)
	var my_heroes: Array = game.heroes_in(p).filter(func(h): return h.fac == acting_house)
	# no choice to make: attack at once, unless it cannot be won (the dialog then shows the odds before anything happens)
	if own.size() <= 1 and my_heroes.is_empty() and game.battle_odds(acting_house, p, [], t, -1).win > 0:
		_do_attack(p, [], t, -1)
		return
	var hero := [-1]   # hero who declares: none unless chosen
	var picked := {}
	var here := _sel_here()
	for u in own:
		if here.is_empty() or here.has(u.id):
			picked[u.id] = true
	var d := ConfirmationDialog.new()
	d.title = "Bataille à %s contre %s" % [game.provinces[p].name, game.fname(t)]
	d.ok_button_text = "Attaquer"
	d.cancel_button_text = "Annuler"
	Widgets.dialog_buttons(d)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	d.add_child(v)
	var intro := Widgets.label("Quelles compagnies engagez-vous ? Celles qui restent hors de la bataille ne risquent rien.", "BodyLabel")
	intro.custom_minimum_size = Vector2(520, 0)
	v.add_child(intro)
	var odds := _rich("")
	odds.custom_minimum_size = Vector2(520, 0)
	var detail := _rich("")   # how the odds are obtained: folded, the result line is enough to decide
	detail.custom_minimum_size = Vector2(520, 0)
	detail.visible = false
	var obar := Widgets.outcome_bar([])
	var foes: Array = game.units_in(p).filter(func(u): return game.ctrl(u.fac) == t)
	var upd := func():
		var ids: Array = picked.keys()
		d.get_ok_button().disabled = ids.is_empty()
		if ids.is_empty():
			odds.text = "[color=%s]Cochez au moins une compagnie.[/color]" % _hex(UITheme.DANGER)
			return
		var od: Dictionary = game.battle_odds(acting_house, p, ids, t, hero[0])
		Widgets.set_outcomes(obar, sel_card.battle_parts(od))
		odds.text = "[b]Victoire %d %%[/b] · statu quo %d %% · repli %d %%" % [od.win * 10, od.draw * 10, od.lose * 10]
		detail.text = "[color=%s]%s[/color]" % [_hex(UITheme.MUTED), sel_card.odds_detail(od).replace("[", "[lb]")]
	# companies and heroes in a scrolling list, capped (deferred below): a big stack keeps the title, odds and buttons on screen
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lst := VBoxContainer.new()
	lst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(lst)
	for u in own:
		var crow: Array = _check_row(sel_card.unit_line(u), UITheme.TEXT, 460.0)
		var cb: CheckBox = crow[1]
		cb.button_pressed = picked.has(u.id)
		cb.toggled.connect(func(on):
			if on:
				picked[u.id] = true
			else:
				picked.erase(u.id)
			upd.call())
		lst.add_child(crow[0])
	if not my_heroes.is_empty():   # heroes are never engaged by default: +2 (Stratège +3), but hurt if you lose
		var hl := Widgets.label("Un héros se déclare-t-il ? +2 à l'attaque (Stratège +3), mais il perd 1 PV si vous perdez.", "MutedLabel")
		hl.custom_minimum_size.x = 500   # its wrapped height is known before the list is measured
		lst.add_child(hl)
		var grp := ButtonGroup.new()
		for hid in [-1] + my_heroes.map(func(h): return h.id):
			var rb := CheckBox.new()
			rb.button_group = grp
			rb.text = "Aucun héros" if hid < 0 else "%s · %s · +%d" % [game.hero(hid).name, GameData.HERO_TYPES[game.hero(hid).type].n, 3 if game.hero(hid).type == "str" else 2]
			rb.button_pressed = hid == -1
			rb.toggled.connect(func(on):
				if on:
					hero[0] = hid
					upd.call())
			lst.add_child(rb)
	v.add_child(_rich("En face : " + ", ".join(foes.map(func(u): return "%s %s" % [GameData.UNITS[u.type].s, _stat_bb("def", str(GameData.UNITS[u.type].d), UITheme.MUTED)]))))
	v.add_child(obar)
	v.add_child(odds)
	var fold := Widgets.btn("▸ Détail du calcul", func(): pass, "", "Forces engagées, écart, jets du D10 pour chaque issue", "FlatButton")
	fold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fold.pressed.connect(func():
		detail.visible = not detail.visible
		fold.text = ("▾ " if detail.visible else "▸ ") + "Détail du calcul"
		d.reset_size()
		d.move_to_center())
	v.add_child(fold)
	v.add_child(detail)
	upd.call()
	overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		if game != null and not picked.is_empty():
			_do_attack(p, picked.keys(), t, hero[0]))
	d.canceled.connect(d.queue_free)
	d.popup_centered(Vector2i(580, 0))
	# exact height: rich text only knows it after a layout pass; the list at most 40 % of the screen
	(func():
		if is_instance_valid(d):
			sc.custom_minimum_size.y = minf(lst.get_combined_minimum_size().y, get_viewport_rect().size.y * 0.4)
			d.reset_size()
			d.move_to_center()).call_deferred()


func _do_attack(p: int, ids: Array, t: String, hid := -1) -> void:
	_act("battle", [p, ids, t, hid])
	sel_units.clear()
	_refresh()


func _on_province(id: int) -> void:
	if net_sync.waiting_host:
		return  # client: the host's state has not come back yet
	if mode == "mj_place":
		mode = ""
		sel_prov = id
		mj_panel.send("mj_edit", ["move_unit" if mj_panel.placing.kind == "unit" else "move_hero", [mj_panel.placing.id, id]])
		_open_pop("mj")
		return
	if learning:
		learn_seen["prov_%d" % id] = true
	if mode == "move" and map.reach.has(id):
		var ids := sel_units.keys()
		map.commit_path(id)
		if _act("move_units", [ids, id]):
			mode = ""
			sel_prov = id
			sel_units.clear()
			for u in ids:
				sel_units[u] = true
		_refresh()
		return
	if mode == "hero_move" and map.reach.has(id):
		map.commit_path(id)
		_act("hero_move", [mode_hero, id])
		mode = ""
		sel_prov = id
		_refresh()  # the hero's card stays open: they may have an action left
		return
	if mode in ["move", "hero_move"] and id != sel_prov and id >= 0:
		# out of range: we say so, the order stays open
		sfx.play("error")
		var why: String = game.move_reason(acting_house, sel_units.keys(), id) if mode == "move" else game.hero_move_reason(acting_house, mode_hero, id)
		_snack("%s Seules les provinces en surbrillance sont atteignables. Clic droit ou Échap : annuler." % (why if why != "" else "%s est hors de portée." % game.provinces[id].name), "warn")
		return
	_close_pop()
	_select_prov(id, false)


## Hovering a province: battle odds if your companies stand alongside
## the enemy (the ticked ones if it is the chosen province, otherwise all).
func _on_map_hover(id: int) -> void:
	if game != null and mode in ["move", "hero_move"]:
		map.tooltip_text = ""
		_move_banner()
		return
	if game == null or id < 0 or mode != "":
		map.tooltip_text = ""
		return
	var p: Dictionary = game.provinces[id]
	var lines := [p.name]
	for q in game.quests:   # the map's golden circle: what it asks for
		if q.kind == "prov" and not q.closed and q.prov == id:
			var by: Array = q.done.map(func(f): return game.fname(f))
			lines.append("Quête%s (cercle doré) : %s doit venir ici et y faire 2 actions de héros. 1er : +3 Prestige, 2e : +2.%s" % [
				" « %s »" % q.title if q.get("title", "") != "" else "", game.quest_who(q.req),("\n  Déjà faite par " + ", ".join(by) + ".") if not by.is_empty() else ""])
	if game.ether_prov == id and game.ether_open(acting_house):
		lines.append("Émanation d'Éther (cercle violet) : un de vos héros présent ici peut y puiser, une fois par partie : +3 R ou +2 paliers auprès d'une maison neutre.")
	var ids: Array = _sel_here() if id == sel_prov else []
	for t in game.battle_targets(acting_house, id):
		var od: Dictionary = game.battle_odds(acting_house, id, ids, t, -1)
		lines.append("Attaquer %s : %d %% de victoire · statu quo %d %% · repli %d %%\n  Attaque %d contre Défense %d : 1D10 %+d, chaque face vaut 10 %% (détail au survol du bouton Attaquer)" % [game.fname(t), od.win * 10, od.draw * 10, od.lose * 10, od.A, od.Df, od.A - od.Df])
	map.tooltip_text = "
".join(lines) if lines.size() > 1 else ""


## Move banner plus what the hovered province says (MapView.hint: why out of reach, other marches).
func _move_banner() -> void:
	var id: int = map.hover
	map.why = {}
	if id >= 0 and not map.reach.has(id) and id != sel_prov:
		map.why = game.move_why(acting_house, sel_units.keys(), id) if mode == "move" else game.hero_why(game.hero(mode_hero), id)
	var h: String = map.hint() if map.hover >= 0 else ""
	map.set_banner(_banner_base + ("\n" + h if h != "" else ""), true)


## Leaves move mode (the Action is given back if nothing moved).
func _cancel_mode() -> void:
	if mode == "move":
		_act("close_orders")
	mode = ""


## Escape / right click: closes the central window, otherwise speeds up the computer,
## otherwise cancels the move in progress, otherwise drops the selection.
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
	elif sel_prov >= 0 or sel_card.kind == "hero":   # nothing to cancel: drops the selection, the bottom bar shows what is left to play
		sel_prov = -1
		sel_card.kind = "prov"
		sel_units.clear()
		_refresh()


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE:   # menu, or close whatever is open (see _escape)
		_escape()
		get_viewport().set_input_as_handled()
		return
	if keys_win.capturing != "":
		return   # Escape alone cancels the capture (handled in _input)
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return   # typing: no shortcut
	if _run_action(Keybinds.find(k)):
		get_viewport().set_input_as_handled()


## Shortcuts bound to a mouse button: left and right click only where
## the interface did not take them (the other buttons in _input, before it).
func _unhandled_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or keys_win.capturing != "" or mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if _run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()


## Plays action id (scripts/app/keybinds.gd); false if it does nothing here.
func _run_action(id: String) -> bool:
	if id == "" or menu.is_open() or saves_menu.is_open():
		return false
	if game == null:   # setup: rules, settings, sounds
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
			if not turn_btn.disabled and not popup_dlg.visible:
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
		"next_path":
			if map == null or not map.key_action(id):
				return false
			_move_banner()
		_:
			return map != null and map.key_action(id)
	return true


## Page down / up: chooses the next / previous province where you have something
## (your provinces and those where your companies or heroes are); Shift: all provinces.
## The map centres on it: the map is played with the keyboard.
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


## N: next province (after the chosen one) where one of my companies can still march.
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


# --- Turns: end of turn, computer, notifications ----------------------------------------

func _on_turn_btn() -> void:
	if game.over:
		net.leave()
		title.build()
		return
	# something still possible: the list opens, its last row ends the turn anyway
	if end_ask and not _turn_left().is_empty() and not todo_menu.items().is_empty():
		if todo_menu.menu and is_instance_valid(todo_menu.menu):
			todo_menu.close()
			_end_turn()   # second press with the list open: end the turn
		else:
			todo_menu.open()
		return
	todo_menu.close()
	_end_turn()


## What is left to play this turn (empty: nothing).
func _turn_left() -> Array:
	var P: Dictionary = game.players[acting_house]
	var left := []
	if P.acts > 0:
		left.append(Game.nb(P.acts, "Action") + " d'Autorité")
	if P.activ > 0 and game.heroes.any(func(h): return h.fac == acting_house):
		left.append(Game.nb(P.activ, "activation") + " de héros")
	return left


## Enter: end of turn. Without a confirmation window and if something is left to play, a
## second press within 2 s is asked for (avoids ending the turn by mistake).
func _enter_end_turn() -> void:
	if end_ask or _turn_left().is_empty() or Time.get_ticks_msec() - _enter_at < 2000:
		_enter_at = -10000
		_on_turn_btn()
		return
	_enter_at = Time.get_ticks_msec()
	snackbar.show_msg("Entrée à nouveau pour finir le tour")


func _end_turn(fast := false) -> void:
	_cancel_mode()
	sel_units.clear()
	# log marker: the next turn's recap will start from here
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


## Online, at the end of one's turn: the other players who still have to play before
## the round ends (and the turn counter advances).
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


## The computer's houses play one after the other, with a short pause:
## « Maison X joue » banner, touched provinces tinted in its colour.
func _run_ai() -> void:
	var guard := 0
	var g0 := game
	if g0 == null:
		return
	ai_running = true
	while game == g0 and not game.over and not game.is_human_turn() and guard < 50:
		guard += 1
		while is_inside_tree() and (_halted() or (not ai_fast and is_instance_valid(popup_dlg) and popup_dlg.visible)):
			await get_tree().process_frame  # paused, or a window (order draw, event) waits for an answer
		if game != g0 or game.over or game.is_human_turn():
			break
		var pid: String = game.cur_pid()
		_refresh()
		var before := _snapshot()
		if house_control.get(pid, "ai") == "idle":
			game.log_msg("%s passe son tour (maison inactive)." % game.fname(pid), pid, -1, "turn")
		elif not ai_fast and settings.anim and settings.follow_others and settings.ai_pause > 0.0:
			var g := game
			map.flash = {}
			var n := 0
			while n < 10 and game == g and AI.step(game, pid):
				n += 1
				await _ai_beat()
			if game != g or not is_inside_tree():
				break
			AI.finish(game, pid)
			await _ai_beat()
			if game != g or not is_inside_tree():
				break
		else:
			AI.play_turn(game, pid)
		if game != g0:
			break
		var touched := _touched(before)
		game.end_turn()
		if ai_fast or not is_inside_tree() or house_control.get(pid, "ai") == "idle":
			continue
		map.flash = {}
		for p in touched:
			map.flash[p] = Look.col(pid)
		_refresh()
		if settings.ai_pause > 0.0:
			await get_tree().create_timer(settings.ai_pause).timeout
		else:
			await get_tree().process_frame
		while is_instance_valid(popup_dlg) and popup_dlg.visible:  # an event or the end of the game waits for an answer (dlg redone if the screen is rebuilt)
			await get_tree().process_frame
	if game != g0 and game != null:
		return   # another game started meanwhile: its own loop owns ai_running
	ai_running = false
	ai_fast = false
	if map:
		map.flash = {}


## One computer order shown: the camera goes to it, then a pause to read it (Échap: no pause).
func _ai_beat() -> void:
	_followed = false
	_refresh()
	if _followed and not ai_fast:
		await get_tree().create_timer(_pace_glide() + settings.ai_pause).timeout
	while is_inside_tree() and (_halted() or (not ai_fast and is_instance_valid(popup_dlg) and popup_dlg.visible)):
		await get_tree().process_frame


## Owners and positions of companies and heroes, to see what changed.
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
			out[s.u[id]] = true  # company destroyed
	for h in game.heroes:
		if s.h.get(h.id, -1) != h.prov:
			out[h.prov] = true
	return out


## Events and end of game: window to confirm. The rest: notification.
func _show_popups() -> void:
	game.popups = game.popups.filter(_popup_mine)
	while not game.popups.is_empty() and not MODAL_KINDS.has(game.popups[0].kind):
		_toast(game.popups.pop_front())
	if popup_dlg.visible or game.popups.is_empty():
		return
	var p: Dictionary = game.popups.pop_front()
	if p.kind == "end":
		end_screen.reason = p.text
		var won: bool = game.winner == acting_house
		_banner("Victoire" if won else "Fin de la partie", "%s monte sur le trône d'Almyr" % game.fname(game.winner), UITheme.GOLD_HI if won else _fc(game.winner), "victory" if won else "defeat")
		# the results window opens once the banner is gone, so it does not cover its title
		var g := game
		get_tree().create_timer(END_BANNER_S).timeout.connect(func(): if game == g: _open_pop("end"))
		_show_popups.call_deferred()
		return
	popup_dlg.title = p.title
	popup_rt.text = Widgets.lore(str(p.text).replace("[", "[lb]"))
	popup_dlg.reset_size()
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
	# clickable card (not a Button: the rich text shows the resources in colour, with an icon)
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
	rt.custom_minimum_size = Vector2(JOURNAL_W - 62, 0)   # known width: right height from the first layout
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	rt.add_theme_font_size_override("bold_font_size", UITheme.FS_SMALL)
	rt.add_theme_font_size_override("italics_font_size", UITheme.FS_SMALL)
	rt.text = "[b]%s[/b]\n%s" % [str(p.title).replace("[", "[lb]"), Icons.rich(Widgets.lore(str(p.text).replace("[", "[lb]")), 15)]
	row.add_child(rt)
	var x := _icon_btn("close", "Fermer", "Ferme cette notification (elle reste dans la liste de la cloche).")
	x.custom_minimum_size = Vector2(28, 28)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(x)
	b.tooltip_text = ("Clic : voir la province · clic droit : fermer" if p.prov >= 0 else "Clic : fermer") + "\nToutes les notifications restent dans « Notifications » (barre du bas, la cloche)."
	var wb: WeakRef = weakref(b)  # the notification may be freed before the timer ends
	var close := func():
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			fx.fade_free(n, 0.2)
	x.pressed.connect(close)
	b.set_meta("own_right_click", true)
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			close.call()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if p.prov >= 0:
				_select_prov(p.prov, true)
			close.call())
	toasts.add_child(b)
	_place_notes()
	(func():   # via wb: in fast play, the notification may be freed before the deferred call
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			fx.pop_in(n, 0.9, 0.22, Vector2(n.size.x, n.size.y / 2.0))).call_deferred()
	# combats and conquests: their sound and burst come from the journal (_log_cues, _feedback),
	# the same on every screen online; here, only the other messages
	if not p.kind in ["battle", "duel", "conquest"]:
		sfx.play("notify")
	var mine: bool = p.kind in ["battle", "duel"] and game.fname(acting_house) in (String(p.title) + " " + String(p.text))
	if mine:
		b.tooltip_text += "
Votre combat : reste affiché jusqu'au clic."
	else:
		var tm := Timer.new()   # paused while the mouse is over it
		tm.one_shot = true
		tm.wait_time = settings.toast
		tm.timeout.connect(close)
		b.add_child(tm)
		tm.start()
		b.mouse_entered.connect(func(): tm.paused = true)
		b.mouse_exited.connect(func(): tm.paused = false)
	if ai_running and p.prov >= 0:
		map.focus(p.prov)


## Bottom-bar chip: notifications not yet seen in the window.
func _notif_badge() -> void:
	var b: Button = dock_btns.get("notifs")
	if not is_instance_valid(b):
		return
	var n := notif_log.size() - notif_seen
	b.text = str(mini(n, 99)) if n > 0 else ""
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if n > 0 else HORIZONTAL_ALIGNMENT_CENTER   # the bell, then the number
	b.add_theme_color_override("font_color", UITheme.GOLD_HI)


## « Notifications »: small list above the bottom bar's bell (like
## « Actions possibles »: nothing is veiled, a click elsewhere or Escape closes it). All of them,
## grouped by turn (most recent on top), in the colour of their kind; a click
## shows the province.
const NOTIF_W := 460.0
var _notif_menu: Control   # transparent veil (click elsewhere: close) and its card; null if closed


func _notif_open() -> bool:
	return _notif_menu != null and is_instance_valid(_notif_menu)


func _notif_close() -> void:
	if _notif_open():
		_notif_menu.queue_free()
	_notif_menu = null
	_place_notes()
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
		card.position = Vector2(clampf(cx - card.size.x / 2.0, 8, vp.x - card.size.x - 8), maxf(command_bar.top() - card.size.y, TOP_H))
		_place_notes()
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
		var rt := _rich("[b]%s[/b]  %s" % [n.title.replace("[", "[lb]"), Icons.rich(Widgets.lore(n.text.replace("[", "[lb]").replace("\n", " · ")), 15)])
		rt.custom_minimum_size = Vector2(NOTIF_W - 92, 0)   # known width: right height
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


# --- Online game: orders (_act), undo, sending to the host ---------------------------------

func _my_turn() -> bool:
	if game.over or _halted() or game.cur_pid() != acting_house:
		return false
	var c: String = house_control.get(acting_house, "player")
	return (c == "player" and acting_house == player_house) or (c == "mj" and _is_lead())


## Player's order: applied here (solo or host), otherwise sent to the host.
## On the client, returns true if the order seems allowed: the host decides.
func _act(method: String, args: Array = []):
	var why := _refusal(method, args)
	if why != "":   # refused: we say why (error sound and banner), nothing is played or sent
		sfx.play("error")
		_snack(why, "warn")
		return false
	if net.role == "client":
		net_sync.send(method, args)
		return true
	if method == "close_orders":
		game.close_orders()
		if _undo_open_move and game.move_order.is_empty() and not undo_stack.is_empty():
			undo_stack.pop_back()   # move order closed without moving anything: the Action is given back
		_undo_open_move = false
		return true
	var snap := _undo_snap(method)
	CrashReport.note("tour %d %s %s %s" % [game.turn, acting_house, method, JSON.stringify(args)])
	var ok = game.callv(method, [acting_house] + args)
	if learning and ok:
		learn_seen[method] = true
	if snap and not ok:
		undo_stack.pop_back()
		_undo_open_move = false
	return ok


## Why an order would be refused ("": allowed), from the engine's *_reason(). Each
## screen knows it before playing or sending the order: the player reads the reason instead of a
## click with no effect.
func _refusal(method: String, a: Array) -> String:
	if game == null:
		return ""
	if not _my_turn() and method != "close_orders":
		return "Ce n'est pas votre tour : %s joue." % _player_label(game.cur_pid())
	match method:
		"recruit":
			return game.recruit_reason(acting_house, a[0], a[1])
		"resupply":
			return game.resupply_reason(acting_house, a[0], a[1] if a.size() > 1 else [])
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
		"rename_hero":
			return game.rename_hero_reason(acting_house, a[0], a[1])
	return ""


## Solo: keeps the state before a dice-free action so it can be undone (Ctrl+Z).
## A battle or a duel (dice rolls) empties the stack. True if a state was kept.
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
		_undo_open_move = false   # the state from before the move order is already kept
		return false
	undo_stack.append({"s": game.to_state(), "what": UNDO_WHAT[method]})
	if undo_stack.size() > UNDO_MAX:
		undo_stack.pop_front()
	return true


func _can_undo() -> bool:
	return net.role == "" and not undo_stack.is_empty() and not game.over and _my_turn() and not ai_running


## Ctrl+Z: goes back to the state before the last undoable action.
func _undo() -> void:
	if mode == "move":
		_cancel_mode()   # gives the Action back if nothing moved (and removes its kept state)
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
	_snack("Annulé : %s" % what, "info")
	_refresh()


func _is_lead() -> bool:
	return net.role == "" or lead_peer == net.my_id()


## Is message p for me? Game master: all; lead: also those of the houses they play.
func _popup_mine(p: Dictionary) -> bool:
	return is_mj or Game.popup_for(p, player_house if player_house != "" else acting_house) or (_is_lead() and _to_mj(p))


func _to_mj(p: Dictionary) -> bool:
	return p.get("to", []).any(func(f): return house_control.get(f, "") == "mj")








## Houses that can be taken in a resumed game ([]: new game).
func _resume_houses() -> Array:
	if net.role == "client":
		return net.resume.get("houses", [])
	return _save_houses(resume_data) if not resume_data.is_empty() else []


## Setting for the houses without a player in a save (game master, inactive).
func _save_seats(d: Dictionary) -> Dictionary:
	var out := {}
	var c: Dictionary = d.get("ctrl", {})
	for pid in c:
		if c[pid] in ["mj", "idle"]:
			out[pid] = c[pid]
	return out


## Houses played by players in a save; all of them if none.
func _save_houses(d: Dictionary) -> Array:
	var c: Dictionary = d.get("ctrl", {})
	var hs: Array = c.keys().filter(func(k): return c[k] == "player")
	return hs if not hs.is_empty() else Array(d.state.order).duplicate()


# --- Lobby: host, join, resume, caringie:// link ---------------------------------------------

## Incompatible versions (net.gd). Whoever has the oldest game updates:
## to the other's version at least, never to an older one.
func _on_version_refused(upgrade: String, v: String) -> void:
	match upgrade:
		"me":
			updater.want(v, "Il faut au moins la %s pour jouer avec cette partie." % v)
		"both":
			updater.check_latest("Installez tous deux la dernière version pour jouer ensemble.")
	if game == null:
		lobby_card.fill()




func _net_host() -> void:
	net_msg = net.host(lobby_card.ui.port.text.to_int())
	net_sync._pick_sent = {}
	setup.pick_ready = false
	setup.check()


func _net_join() -> void:
	reconnect.stop()
	var rc := ConfigFile.new()
	if rc.load(reconnect.file) == OK and rc.get_value("last", "key", "") != "" and Net.parse_link(lobby_card.ui.addr.text) == rc.get_value("last", "addr", ""):
		reconnect.reconnect()   # same game: we take our place back instead of joining as a newcomer
		return
	net_msg = net.join(lobby_card.ui.addr.text)
	net_sync._pick_sent = {}
	setup.pick_ready = false
	setup.check()


## caringie://join/… link received at launch (see _register_link).
func _join_link(arg: String) -> void:
	if lobby_card.ui.is_empty():
		return
	lobby_card.ui.addr.text = arg   # as is: the decoded code (plain address) is not displayed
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


## Windows: associates caringie:// links with this game, for the current user
## (HKCU, no administrator rights). Redone only if the command changes.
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
	var reg := "Windows Registry Editor Version 5.00\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s]\r\n@=\"URL:Tir-Miedrollion\"\r\n\"URL Protocol\"=\"\"\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s\\shell\\open\\command]\r\n@=\"%s\"\r\n" % [Net.SCHEME, Net.SCHEME, esc]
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


# --- Host: state sent to the clients, orders received, players gone ----------------------------
















func _halted() -> bool:
	return paused or not waiting.is_empty()


## Lead: stop waiting for the player of pid; c: "ai", "idle" or "mj" (the lead plays it).
## If they come back later, they get their house back.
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


## Top banner during a wait: everyone sees it; the lead chooses there.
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
	if dice_table:
		dice_table.close(false)   # host gone during the turn-order draw
	setup.build()
	if can_back and playing:
		reconnect.start(AutoReconnect.AUTO_TRIES)
	elif can_back and reconnect.tries_left > 0:
		reconnect.retry()   # attempt failed: the next one
	else:
		reconnect.tries_left = 0
