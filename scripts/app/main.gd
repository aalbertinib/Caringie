class_name Main
extends Control
## Composition root of the game: one node for the whole screen. It owns the state
## (game, the selection, who plays which house, settings), builds the title, setup
## and game screens, and holds one component per concern; each component is a
## RefCounted made with X.new(self) that reaches the rest through `main`.
##
## Game screen ("full map"): the map fills the window; over it the top bar, the side
## columns (Sélection, Héros, Journal; PanelLayout), centre windows (WindowManager) and
## the bottom bar (CommandBar). Colours and sizes: scripts/ui/theme/ui_theme.gd.
##
## Rules of the road for components:
## - every game order goes through act(method, args) (solo, host or sent to the host);
## - a node kept across an await or a timer is checked (== null / is_instance_valid)
##   before use: build_game_ui and the screen builders free the old screen's nodes;
## - a coroutine that outlives its game compares `game` with the one it started on.


# --- Layout constants ------------------------------------------------------------------------

const TOP_H := 56.0       # height of the top bar, fixed along the top edge
const DOCK_H := 66.0      # height reserved for the bottom bar (margin included): the selection opens above it
## Smallest canvas the interface is drawn for: « Taille de l'interface » does not
## enlarge it past that (at 100 %, the canvas is at least 1600×900).
const MIN_CANVAS := Vector2(1280, 720)
## Smallest window (pixels): below that, the text becomes too small to read.
const MIN_WINDOW := Vector2i(1280, 720)
const SETUP_W := 1460.0   # canvas width below which the setup frames stack
const CTX_H := 410.0
const JOURNAL_W := 410.0
const JOURNAL_H := 300.0
const ORD_H := 270.0
const RAIL_W := 320.0     # wanted width of the selection column…
const RAIL_FRAC := 0.22   # … at most 22 % of the view, so « Sélection » fits beside its buttons at 1280 (measured: map covered below 25 % at 100 % and 150 %)
const END_BANNER_S := 2.2   # banner shown before the results window (_banner: 0.35 + 1.3 + 0.4 s)


# --- Game state ------------------------------------------------------------------------------

var game: Game
var game_id := ""         # name of the save file
var resume_data := {}     # save to resume ({}: new game)
var pending_load := {}   # {d, how}: game to resume after leaving the current one
var acting_house := ""
var player_house := ""            # the player's house ("": game master without a house)
var house_control := {}            # house -> "ai", "player" or "mj": who plays it
var learning := false        # learning game: map cut to the player's domain, other houses idle, not saved
var learn_camp := -1         # province of the Routiers to chase


# --- Selection and map mode ------------------------------------------------------------------

var map
var sel_prov := -1
var sel_units := {}
var mode := ""          # "", "move", "hero_move"
var mode_hero := -1


# --- Online state (the net node itself: net) -------------------------------------------------

var net                   # Node (scripts/net/net.gd): online game, keeps its links from one screen to the next
var net_msg := ""         # last disconnection reason, shown at setup
var player_name := ""     # name shown in the lobby
var is_mj := false
var lead_peer := 1        # lead: plays the houses set to "mj" (the game master, otherwise the host)
var last_cur := ""       # house whose turn it was at the last refresh
var seat_names := {}      # house -> name of its player (at launch); "": no name given
var mj_name := ""         # name of the game master ("": none)
var paused := false       # game master: game paused
var waiting := {}         # house -> name of its disconnected player: game suspended while the lead waits
var away := {}            # host: houses taken over by the computer when their player left


# --- Player settings -------------------------------------------------------------------------

## Player settings (SettingsController.SETTINGS_FILE); default values here.
var settings := {"fullscreen": false, "scale": 1.0, "opacity": 0.96, "portrait": 64,
	"ai_pause": 0.7, "toast": 9.0, "confirm_end": true, "emblems": true, "map_cb": false, "first_steps": true,
	"scale_mode": "native", "text": "net", "tip_delay": 0.5, "sound_volume": 0.7, "mute": false, "music_volume": 0.5, "mute_music": false,
	"anim": true, "follow_others": true, "palette": "parchemin", "follow_sel": true, "tutorial_ask": true, "tutorial_done": false, "dice": "manual", "voices": true, "layout": "pinned", "col_w": 280, "beta": false, "map_mode": ""}.merged(MapView.LOOK_DEFAULT)
var settings_io := true        # read and write SETTINGS_FILE (not during the tests)
var end_ask := true       # ask for confirmation if Actions remain


# --- Permanent nodes (kept from one screen to the next) --------------------------------------

var overlay: CanvasLayer
var overlay_root: Control       # layer root, carries the theme
var sfx
var fx
var snackbar
var menu
var saves_menu   # Control (scripts/ui/windows/saves_menu.gd)
var tutorial
var dice_table                # game-start dice table (scripts/ui/windows/dice_table.gd). Build/open/close/fill/save_state/load_state.
var quit_dlg: ConfirmationDialog
var quit_action := ""     # "main", "quit" or "load" (see _pending_load): what quit_dlg confirms
var updater               # Node (scripts/app/updater.gd): versions published on GitHub


# --- Game screen nodes (rebuilt by build_game_ui) --------------------------------------------

var hud_layer: Control             # everything H hides at once
var center_host: Control                 # parent of the central windows: the map view, between the pinned columns
var stats_box: VBoxContainer    # central « stats » window (scripts/ui/windows/stats_view.gd)
var turn_btn: Button
var turn_badge: Label          # badge « reste N Actions » (N Actions left) on the end-of-turn button
var undo_btn: Button
var end_row: HBoxContainer     # its last row: notifications bell, end of turn
var popup_dlg: AcceptDialog
var popup_rt: RichTextLabel   # popup_dlg text, lore in italics
var away_panel: PanelContainer   # « game suspended » banner (lead's choice)
var away_box: VBoxContainer
var menu_btn: Button   # top bar: opens the Escape menu (the tutorial shows it)
var _recap_flash_on := false   # the map tints the provinces of the recap


# --- Components (RefCounted, each holds main): windows ---------------------------------------

## « Paramètres » and « Licences » windows (scripts/ui/windows/settings_window.gd).
var settings_win := SettingsWindow.new(self)
## « Raccourcis » window (scripts/ui/windows/keybinds_window.gd).
var keys_win := KeybindsWindow.new(self)
## Rules window (scripts/ui/windows/rules_window.gd).
var rules_win := RulesWindow.new(self)
var err_win := ErrorWindow.new(self)   # error details, copy, report (CrashReport.watch)
var setup := SetupScreen.new(self)              # scripts/ui/windows/setup_screen.gd
var title := TitleMenu.new(self)                # scripts/ui/windows/title_menu.gd: the screen at launch
var lobby_card := LobbyCard.new(self)           # scripts/ui/windows/lobby_card.gd
var journal_panel := JournalPanel.new(self)     # scripts/ui/windows/journal_panel.gd
var mj_panel := GameMasterPanel.new(self)       # scripts/ui/windows/game_master_panel.gd
var todo_menu := TodoMenu.new(self)             # scripts/ui/windows/todo_menu.gd
var influence_win := InfluenceWindow.new(self)  # scripts/ui/windows/influence_window.gd
var end_screen := EndScreen.new(self)           # scripts/ui/windows/end_screen.gd
var info_win := GameInfoWindow.new(self)        # scripts/ui/windows/game_info_window.gd
var sel_card := SelectionCard.new(self)         # scripts/ui/windows/selection_card.gd


# --- Components: bars, panels and screen services --------------------------------------------

var top_bar := TopBar.new(self)                 # scripts/ui/components/top_bar.gd
var hero_bar := HeroBar.new(self)               # scripts/ui/components/hero_bar.gd
var command_bar := CommandBar.new(self)   # bottom bar: hero medallions and the orders of the selection
var players_table := PlayersTable.new(self)     # scripts/ui/components/players_table.gd
## Pinned columns, tab column, icon rail (scripts/ui/components/panel_layout.gd).
var panel_layout := PanelLayout.new(self)
var windows := WindowManager.new(self)          # panels, centre windows, bottom bar, interface.cfg
var notifs := Notifications.new(self)           # popups, toasts, the bell list
var hints := RuleHints.new(self)                # rule terms on hover, rich-text builders
var feedback := TurnFeedback.new(self)          # marches, bursts, voices, banners


# --- Components: game flow, input, online ----------------------------------------------------

var prefs := SettingsController.new(self)       # settings.cfg: load, save, apply
var turns := TurnFlow.new(self)                 # end of turn, the computer's turns
var orders := MapOrders.new(self)               # province clicks, marches, attacks
var shortcuts := InputRouter.new(self)          # keys, Escape, right click, Escape menu
var undo := UndoStack.new(self)                 # solo Ctrl+Z
var dice := DiceFlow.new(self)                  # game-start turn-order dice
var learn := LearningGame.new(self)             # learning game and its tutorial steps
var save_store := SaveStore.new(self)           # scripts/app/save_store.gd
var online := OnlineSession.new(self)           # hosting, joining, seats, players gone
var net_sync := NetSync.new(self)               # host order checks, state sync
var reconnect := AutoReconnect.new(self)        # scripts/net/auto_reconnect.gd
## Test and capture modes (--autotest, --shot…), see scripts/dev/dev_modes.gd.
var dev := DevModes.new(self)


# --- Lifecycle: launch, overlay, quitting ----------------------------------------------------

## Launch: theme and window, settings, permanent layer and nodes (net, updater),
## then the title screen, or the test / capture mode named on the command line.
func _ready() -> void:
	var targs := OS.get_cmdline_user_args()
	UITheme.use_palette(prefs.peek_palette(targs))
	get_window().theme = UITheme.build()
	settings_io = not DevModes.is_dev_run(targs)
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
	w.size_changed.connect(prefs.fit_scale)
	get_viewport().size_changed.connect(stack_setup)
	_build_overlay()
	prefs.load_file()
	net = Net.new()
	net.name = "Net"
	add_child(net)
	net.lobby_changed.connect(func(): if game == null and not lobby_card.ui.is_empty(): setup.check())
	net.status_changed.connect(func(): if game == null and not lobby_card.ui.is_empty(): setup.check())
	net.started.connect(net_sync.on_started)
	net.state_received.connect(net_sync.on_state)
	net.act_received.connect(net_sync.on_act)
	net.peer_lost.connect(net_sync.on_peer_lost)
	net.closed.connect(online.on_net_closed)
	net.save_received.connect(save_store.on_save_received)
	net.peer_back.connect(net_sync.on_peer_back)
	net.key_received.connect(reconnect.on_key_received)
	net.chat_changed.connect(lobby_card.fill_chat)
	net.version_refused.connect(online.on_version_refused)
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
		online.join_link(link[0].substr(7))
		online.register_link()
		return
	if "--autotest" in args:
		dev.game_tests.autotest()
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
	dev.run(args)   # every test and capture mode named on the command line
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
			dev.net_tests.nettest("resume" if arg == "--nettest-resume" else "host", arg.get_slice("=", 1) if arg.contains("=") else "2")
		elif arg.begins_with("--nettest-join=") or arg.begins_with("--nettest-mj=") or arg.begins_with("--nettest-rejoin="):
			test = true
			dev.net_tests.nettest(arg.get_slice("=", 0).trim_prefix("--nettest-"), arg.get_slice("=", 1))
	# no capture mode (--shot, --shot-sizes, --shot-panels…): neither a registered link nor an
	# automatic return to an online game left by another test
	if not test and not DevModes.is_ui_run(args):
		online.register_link()
		reconnect.try_at_launch()


## Permanent CanvasLayer over every screen: sounds, effects, short banner,
## Escape menu, saved-games window, tutorial and dice table.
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
	fx.denied.connect(func(_b, r): snack(r, "warn"))
	tutorial = Tutorial.new()
	tutorial.fx = fx
	tutorial.sfx = sfx
	overlay_root.add_child(tutorial)
	tutorial.busy = learn.tutorial_busy
	tutorial.safe = func(): return map_safe() if game != null and map != null else get_viewport_rect()
	tutorial.finished.connect(learn.on_tutorial_end)
	tutorial.step_changed.connect(learn.on_tutorial_step)
	dice_table = DiceTable.new()
	dice_table.fx = fx
	dice_table.sfx = sfx
	dice_table.roll_requested.connect(dice.on_roll)
	dice_table.skip_requested.connect(dice.finish)
	overlay_root.add_child(dice_table)
	snackbar = Snackbar.new()
	overlay_root.add_child(snackbar)
	menu = PauseMenu.new()
	menu.fx = fx
	overlay_root.add_child(menu)
	menu.chosen.connect(shortcuts.on_menu)
	saves_menu = SavesMenu.new()
	saves_menu.fx = fx
	overlay_root.add_child(saves_menu)
	saves_menu.load_solo.connect(func(d): save_store.load_from_menu(d, "solo"))
	saves_menu.load_host.connect(func(d): save_store.load_from_menu(d, "host"))
	saves_menu.delete_files.connect(save_store.delete_files)
	quit_dlg = ConfirmationDialog.new()
	quit_dlg.min_size = Vector2i(460, 0)
	Widgets.dialog_buttons(quit_dlg, "DangerButton")
	quit_dlg.confirmed.connect(do_quit)
	overlay_root.add_child(quit_dlg)


## Quitting the game: the crash marker is cleared (a clean exit).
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


## Online, your turn and no input for IDLE_NUDGE seconds: pendulum sound and the
## taskbar entry flashes, again every IDLE_REPEAT seconds (the others are waiting).
const IDLE_NUDGE := 90.0
const IDLE_REPEAT := 45.0
var _idle_since := 0.0
var _idle_timer: Timer   # kept across screens (_clear)
## Every 5 s (online, your turn, no input for IDLE_NUDGE s): pendulum sound and a taskbar flash.
func _idle_check() -> void:
	if game == null or game.over or not net.is_online() or not my_turn() or turns.ai_running or online.halted():
		_idle_since = Time.get_ticks_msec() / 1000.0
		return
	var idle := Time.get_ticks_msec() / 1000.0 - _idle_since
	if idle >= IDLE_NUDGE and fmod(idle - IDLE_NUDGE, IDLE_REPEAT) < 5.0:   # timer ticks every 5 s
		sfx.play("clock")
		DisplayServer.window_request_attention()


## Save name of a new game: date, time and a random suffix.
func new_game_id() -> String:
	return "%s_%06x" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("T", "-"), randi() & 0xffffff]


## Main menu or quit: asks for confirmation (except at setup).
func ask_quit(what: String) -> void:
	quit_action = what
	if what != "load":
		pending_load = {}
	if game == null:
		do_quit()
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


## Carries out quit_action once confirmed: saves the game, then quits, goes back to the
## menu or resumes pending_load.
func do_quit() -> void:
	if game != null and net.role != "client" and not game.over and game_id != "" and settings_io:
		save_store.save_game()
	if quit_action == "quit":
		get_tree().quit()
		return
	tutorial.stop(false, true)
	dice_table.close(false)
	reconnect.stop()
	net.leave()
	if quit_action == "load" and not pending_load.is_empty():
		setup.build()
		var pl := pending_load
		pending_load = {}
		save_store.resume(pl.d, pl.how)
	else:
		title.build()


# --- Engine input callbacks (the work is in InputRouter and MapOrders) -----------------------

## Before the interface: idle clock, shortcut capture, right click closing the topmost
## thing, mouse-button shortcuts, middle click pinning the tooltip under the mouse.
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
	if mb.button_index == MOUSE_BUTTON_RIGHT and not shortcuts.owns_right_click(get_viewport().gui_get_hovered_control()) and shortcuts.close_top():
		get_viewport().set_input_as_handled()
		return
	# shortcut bound to a mouse button other than left / right (wheel, middle, 4, 5)
	if mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and shortcuts.run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()
		return
	if mb.button_index != MOUSE_BUTTON_MIDDLE:
		return
	var c := get_viewport().gui_get_hovered_control()
	while c != null and c.tooltip_text == "":
		c = c.get_parent() as Control
	if c != null:
		shortcuts.pin_tip(c.tooltip_text, mb.position)
		get_viewport().set_input_as_handled()


## Keyboard shortcuts the interface did not take (Escape first).
func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE:   # menu, or close whatever is open (see shortcuts.escape)
		shortcuts.escape()
		get_viewport().set_input_as_handled()
		return
	if keys_win.capturing != "":
		return   # Escape alone cancels the capture (handled in _input)
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return   # typing: no shortcut
	if shortcuts.run_action(Keybinds.find(k)):
		get_viewport().set_input_as_handled()


## Shortcuts bound to a mouse button: left and right click only where
## the interface did not take them (the other buttons in _input, before it).
func _unhandled_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or keys_win.capturing != "" or mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if shortcuts.run_action(Keybinds.find(mb)):
		get_viewport().set_input_as_handled()


## Window resized: columns and top-bar scores laid out again.
func _on_view_resized() -> void:
	if game != null:
		panel_layout.apply.call_deferred()
		top_bar._fit_scores.call_deferred()


# --- Starting a game (new or resumed) and building its screen --------------------------------

## Solo or host: sets the game up (new or resumed) with the lobby's choices.
## Client: the same button says "I'm ready".
func start_game() -> void:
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
		learning = learn.next_game and net.role == "" and claimed.size() == 1
		learn.seen = {}
		learn_camp = -1
		if learning:
			learn_camp = game.setup_learning(hh, claimed.keys()[0])
		else:
			game.setup(hh, 0, true)   # turn order: die by die, at the dice table (_show_dice)
		AI.assign(game, net.ai_styles if net.role == "host" else setup.ai_styles)
		for h in game.heroes:
			if claimed.has(h.fac):
				Look.genders[h.id] = picks[claimed[h.fac]].genders.get(h.type, "m")
		game_id = "" if learning else new_game_id()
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
	last_cur = ""
	resume_data = {}
	if net.role == "host":
		net_sync._last_sent = PackedByteArray()
		net_sync._acks = {}
		net_sync._logs_sent = {}
		away = {}
		waiting = {}
		net.start({"state": game.to_state(), "sets": Look.sets, "genders": Look.genders, "ctrl": house_control, "id": game_id, "lead": lead_peer, "fresh": fresh})
	learn.next_game = false
	build_game_ui()
	prefs.play_music()
	sel_prov = my_capital()
	refresh()
	if map and learning:
		map.follow.call_deferred(map.scope.keys(), 1.6, 0.6)
	elif map:
		map.focus.call_deferred(sel_prov, 1.4)
	var guided := learning
	learn.next_game = false
	if guided:
		tutorial.reset()
	dice.done_peers = {}
	var shown: bool = fresh and not game.start_rolls.is_empty() and (settings_io or dice.test)   # as _show_dice
	if not fresh:
		dice.finish()   # game resumed mid-draw: the remaining dice drawn from here
	var started := game   # every await below can outlive this game (left, or another one started)
	if fresh and (not await dice.show() or game != started):
		return
	if net.role == "host" and shown:
		await dice.wait_all()
		if game != started:
			return
	await turns.run_ai()
	if game != started:
		return
	refresh()
	while is_inside_tree() and is_instance_valid(popup_dlg) and popup_dlg.visible:  # turn-order draw read first
		await get_tree().process_frame
	if game == started and game != null and not game.over:
		if guided:
			learn.start_tutorial()
		elif game.turn <= 1:
			learn.offer()


## Builds the game screen from scratch (old screen freed): map, top bar, columns,
## centre windows, bottom bar, toasts, dialogs; then restores the saved layout.
func build_game_ui() -> void:
	clear_children(self)
	if tutorial:
		tutorial.stop(false, true)
	journal_panel.selected = null
	sel_card.kind = "prov"
	windows.open_key = ""
	windows.ctx_hidden = false
	windows.hidden_by_center.clear()
	sel_card.recap = []
	sel_card.recap_since = null
	windows.center_windows = {}
	windows.dock_btns = {}
	hero_bar._shown_count = -1
	map = MapView.new()
	map.game = game
	map.scope = learn.scope() if learning else {}
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.banner_y = TOP_H + 4
	map.province_clicked.connect(orders.on_province)
	map.hovered.connect(orders.on_map_hover)
	map.cancel_requested.connect(orders.cancel)
	map.home_requested.connect(go_capital)
	map.mode_changed.connect(func(m): prefs.set_value("map_mode", m))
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
	windows.build_scrim(center_host)
	_build_end()
	notifs.toasts = VBoxContainer.new()
	notifs.toasts.alignment = BoxContainer.ALIGNMENT_END
	notifs.toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notifs.toasts.custom_minimum_size = Vector2(JOURNAL_W, 0)
	hud.add_child(notifs.toasts)
	hud.move_child(notifs.toasts, 0)   # drawn first: rules, windows and panels go over them
	notifs.toasts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	notifs.toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	notifs.toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	notifs.place_toasts()
	notifs.toasts.minimum_size_changed.connect(notifs.place, CONNECT_DEFERRED)   # short messages follow the toasts' top
	influence_win.box = windows.build_center_window(center_host, "inf", "Influence")
	info_win.box = windows.build_center_window(center_host, "info", "Partie")
	stats_box = windows.build_center_window(center_host, "stats", "Statistiques", Vector2(1120, 780))
	Widgets.scroll_fade(stats_box.get_parent(), windows.center_windows.stats, UITheme.SURFACE)   # long page: show there is more below
	if notifs.is_open():   # list from a previous game
		notifs.list_menu.queue_free()
	notifs.list_menu = null
	notifs.entries = []
	notifs.seen = 0
	end_screen.box = windows.build_center_window(center_host, "end", "Fin de partie", Vector2(1120, 720))
	away_panel = Widgets.float_panel(hud)
	away_panel.custom_minimum_size = Vector2(560, 0)
	away_box = VBoxContainer.new()
	away_panel.add_child(away_box)
	away_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(TOP_H) + 8)
	away_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	away_panel.visible = false
	mj_panel.box = windows.build_center_window(center_host, "mj", "Maître du jeu") if is_mj else null
	windows.center_windows["rules"] = rules_win.build(center_host, TOP_H / 2.0)
	windows.center_windows["rules"].changed.connect(windows.on_panel_changed)
	windows.center_windows["settings"] = settings_win.build(center_host, TOP_H / 2.0)
	windows.center_windows["settings"].visible = false
	windows.center_windows["settings"].changed.connect(windows.on_panel_changed)
	windows.center_windows["keys"] = keys_win.build(center_host, TOP_H / 2.0)
	windows.center_windows["keys"].changed.connect(windows.on_panel_changed)
	windows.center_windows["licences"] = settings_win.build_licences(center_host, TOP_H / 2.0)
	windows.center_windows["licences"].changed.connect(windows.on_panel_changed)
	for p in windows.panels():
		p.top_min = TOP_H
		windows.pop_on_show(p)
	for p in [sel_card.panel, hero_bar.panel, journal_panel.panel]:
		p.max_frac.x = 0.4   # side panels: the map stays visible
		p.changed.connect(sync_view_offset.call_deferred)
	sel_card.panel.max_frac.x = RAIL_FRAC
	for p in windows.panels():
		p.bottom_min = DOCK_H   # until the bar is built: then PanelLayout.apply, its real height
	windows.build_dock(hud)
	windows.load_layout()
	panel_layout.build(hud_layer)
	_build_dialogs()
	feedback.seen = {}
	feedback.cue_top = null
	map.anim = settings.anim
	sync_view_offset.call_deferred()


## « Fin du tour » and undo, put in the bottom bar by windows.build_dock.
func _build_end() -> void:
	undo_btn = Widgets.btn("", undo.undo_last, "", "Revient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z")
	undo_btn.focus_mode = Control.FOCUS_NONE
	undo_btn.visible = false
	# « Fin du tour → » (_fill_end)
	turn_btn = Widgets.btn("Fin du tour", turns.on_turn_button, "", "Fin du tour", "PrimaryIconButton")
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


## Modal popup for events and the end of the game, with its veil over the map.
func _build_dialogs() -> void:
	popup_dlg = AcceptDialog.new()
	popup_dlg.min_size = Vector2i(540, 0)
	popup_rt = Widgets.lore_rich("")
	popup_rt.custom_minimum_size = Vector2(508, 0)   # known width: right height from the first layout
	popup_dlg.add_child(popup_rt)
	popup_dlg.confirmed.connect(notifs.next_popup)
	popup_dlg.canceled.connect(notifs.next_popup)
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


## Rules, settings, shortcuts and licences windows: built with the title and setup screens.
func build_menu_windows() -> void:
	rules_win.build(self)
	settings_win.build(self)
	keys_win.build(self)
	settings_win.build_licences(self)
	windows.pop_on_show(settings_win.licences_panel)
	windows.pop_on_show(rules_win.panel)
	windows.pop_on_show(settings_win.panel)
	windows.pop_on_show(keys_win.panel)


## Setup: frames side by side, or one under the other if the canvas is too narrow.
func stack_setup() -> void:
	if setup.columns != null and is_instance_valid(setup.columns):
		setup.columns.vertical = get_viewport_rect().size.x < SETUP_W


# --- Selection: province, hero, capital ------------------------------------------------------

## Capital to recentre on: the starting one if held, otherwise the first held.
func my_capital() -> int:
	var capital: int = game.capital_of(acting_house)
	if capital >= 0 and game.provinces[capital].owner == acting_house:
		return capital
	var caps: Array = game.owned_capitals(acting_house)
	return caps[0] if not caps.is_empty() else capital


## Selects your capital and centres the map on it.
func go_capital() -> void:
	if game == null:
		return
	var c := my_capital()
	if c >= 0:
		select_province(c, true)


## Chooses a province: selection card on it, map centred if focus.
## Ticked companies standing in the chosen province (ticks elsewhere count only for a march).
func sel_here() -> Array:
	return sel_units.keys().filter(func(id): return game.unit(id).get("prov", -1) == sel_prov)


## Selects province p (-1: none); focus: also centres the map on it.
func select_province(p: int, focus: bool) -> void:
	orders.cancel_mode()
	sel_prov = p
	sel_card.kind = "prov"
	if windows.open_key != "":
		windows.close_center()
	sel_card.panel.set_open(true)
	sync_view_offset()
	if focus:
		map.focus(p, map.SEL_ZOOM if settings.follow_sel else 0.0)
	elif settings.follow_sel:
		map.ensure_visible(p, Rect2(map_safe().position - Vector2(panel_layout.left, 0), map_safe().size))   # in the map's own coordinates
	sfx.play("select")
	refresh()


## Opens the sheet of hero hid in the selection card.
func show_hero(hid: int) -> void:
	var h: Dictionary = game.hero(hid)
	if h.is_empty():
		return
	if mode == "move":
		orders.cancel_mode()
	sel_card.kind = "hero"
	sel_card.hero_id = hid
	sel_prov = h.prov
	if windows.open_key != "":
		windows.close_center()
	sel_card.panel.set_open(true)
	sync_view_offset()
	map.focus(h.prov, map.SEL_ZOOM if settings.follow_sel else 0.0)
	sfx.play("select")
	refresh()


## Recentres the map on the selection (province, or the hero's), selection zoom.
func focus_sel() -> void:
	if game == null:
		return
	var p := sel_prov
	if sel_card.kind == "hero":
		var h: Dictionary = game.hero(sel_card.hero_id)
		if not h.is_empty():
			p = h.prov
	if p < 0:
		return
	sync_view_offset()
	map.focus(p, MapView.SEL_ZOOM)
	map.ripple(game.provinces[p].pos, UITheme.GOLD_HI)


## Tutorial frame on the orders: the column scrolls to them, then their visible
## part; the whole column if they are out of view.
func ord_rect() -> Rect2:
	var r := rect_of(command_bar.hub)
	for c in [command_bar.orders_l, command_bar.orders_r]:
		if rect_of(c).has_area():
			r = rect_of(c) if not r.has_area() else r.merge(rect_of(c))
	return r if r.has_area() else rect_of(windows.dock_pc)


# --- Refresh: everything shown follows the game ----------------------------------------------

## Refills everything shown from the game: who acts, top bar, cards, map, bottom bar,
## end of turn, popups and feedback. Called after every change, whatever made it.
func refresh() -> void:
	if game == null:
		return
	if not game.over and game.cur_pid() != last_cur:
		last_cur = game.cur_pid()
		undo.clear()   # one can only undo within one's own turn
		if house_control.get(last_cur, "") == "mj" and online.is_lead():
			acting_house = last_cur
		elif player_house != "":
			acting_house = player_house
		if last_cur == acting_house and sel_card.recap_since != null and not turns.ai_running:
			sel_card.build_recap()
		if my_turn() and not turns.ai_running:
			feedback.turn_cue()
		feedback.maybe_voice()
	feedback.update()
	feedback.log_cues()
	if sel_card.kind == "recap" and sel_card.panel.visible and not turns.ai_running:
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
	fill_end()
	if todo_menu.menu and is_instance_valid(todo_menu.menu):
		todo_menu.open()   # « Actions possibles » menu open: updated (closed if it is no longer your turn)
	for id in sel_units.keys():   # ticks on companies gone or no longer yours (battle, other turns)
		if game.unit(id).is_empty() or game.ctrl(game.unit(id).fac) != acting_house:
			sel_units.erase(id)
	map.selected = sel_prov
	map.ready_pid = acting_house if my_turn() and not turns.ai_running else ""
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
		orders.banner_base = "Déplacement de %s%s · clic droit / Échap : annuler" % [Game.nb(sel_units.size(), "compagnie"), (" · cet ordre peut encore en bouger %d" % left) if left > 0 and left < 3 else ""]
		orders.move_banner()
	elif mode == "hero_move":
		var h: Dictionary = game.hero(mode_hero)
		map.reach = game.hero_reach(h)
		map.reach_col = UITheme.GOLD
		map.reach_starts = [h.prov]
		map.reach_fac = ""
		orders.banner_base = "%s se déplace%s · clic droit / Échap : annuler" % [h.name, sel_card.hero_tag(mode_hero, 1)]
		orders.move_banner()
	elif mode == "mj_place":
		map.set_banner("MJ : cliquez sur la province où placer %s · Échap : annuler" % ("la compagnie" if mj_panel.placing.get("kind") == "unit" else "le héros"), true)
	elif online.halted():
		map.set_banner("Partie en pause (maître du jeu)" if paused else "Partie suspendue : en attente de %s" % ", ".join(waiting.values()))
	elif turns.ai_running:
		map.set_banner("Maison %s joue…   (Échap : accélérer)" % game.fname(game.cur_pid()))
	else:
		map.set_banner("")
	map.queue_redraw()
	sel_card.fill()
	if windows.open_key == "inf":
		influence_win.fill()
	elif windows.open_key == "info":
		info_win.fill()
	elif windows.open_key == "stats":
		StatsView.fill(self, stats_box, game, acting_house)
	elif windows.open_key == "end":
		end_screen.fill()
	elif windows.open_key == "mj":
		mj_panel.fill()
	journal_panel.fill()
	online.fill_away()
	notifs.show_popups()
	windows.queue_fit()


## End-of-turn button: its text, badge and whether it can be pressed now.
func fill_end() -> void:
	turn_btn.icon = null
	turn_btn.disabled = not game.over and (turns.ai_running or not my_turn())
	var P: Dictionary = game.players[acting_house]
	var left := []
	if not game.over and my_turn() and not turns.ai_running:
		if P.acts > 0:
			left.append("%d Action%s" % [P.acts, "s" if P.acts > 1 else ""])
		if P.activ > 0 and game.heroes.any(func(h): return h.fac == acting_house):
			left.append("%d activation" % P.activ)
	# what is left is already counted in the top bar and on the badge: the button only says what it does
	turn_btn.text = "Nouvelle partie" if game.over else "Fin du tour"
	if turn_btn.disabled:   # greyed out: who is playing right now, in place of « Fin du tour »
		var cur: String = game.cur_pid()
		var who := player_label(cur)
		turn_btn.text = "Partie suspendue" if online.halted() else "%s joue…" % (who if who.length() <= 28 else game.fname(cur))
		turn_btn.icon = Icons.tex("hourglass", 22, Color.WHITE)
		turn_btn.tooltip_text = "Pas votre tour : %s joue%s.\nLe bouton s'allume quand c'est à vous." % [who, " (ordinateur)" if house_control.get(cur, "ai") == "ai" else ""]
		turn_btn.add_theme_color_override("font_disabled_color", Color.WHITE)
	else:
		turn_btn.remove_theme_color_override("font_disabled_color")
	feedback.turn_glow(not game.over and my_turn() and not turns.ai_running and left.is_empty())
	var poss: Array = todo_menu.possible() if not left.is_empty() else []
	# badge: orders still possible, idle heroes left out (a hero with nothing to do kept it from ever reaching 0)
	var n_todo: int = todo_menu.items().filter(func(it): return it[2] != "heroes").size() if not left.is_empty() else 0
	turn_badge.text = str(n_todo)
	turn_badge.visible = n_todo > 0 and my_turn() and not turns.ai_running and not game.over
	_fit_turn_btn()
	var head := "Nouvelle partie" if game.over else ("Fin du tour · l'ordinateur joue…" if turns.ai_running else "Fin du tour")
	if not turn_btn.disabled:   # greyed out: the « who is playing » tooltip set above stays
		turn_btn.tooltip_text = head + Keybinds.hint("end_turn") + ("\nReste : " + " · ".join(left) if not left.is_empty() else "") + ("\nLa pastille %d : ordres encore possibles ce tour (héros sans ordre utile non comptés)." % n_todo if turn_badge.visible else "") + "".join(poss.map(func(it): return "\n• " + it[0]))
	notifs.place_toasts.call_deferred()
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)
	undo_btn.visible = undo.can_undo() and mode != "move"   # during a march the bar's « Annuler » does it
	if undo_btn.visible:
		undo_btn.text = ""
		undo_btn.tooltip_text = "Annuler : %s\nRevient à l'état d'avant la dernière action (en solo, pendant votre tour, tant qu'aucun dé n'a été lancé) · Ctrl+Z" % undo.stack.back().what


## « Fin du tour » as wide as its text, plus the count of orders left on its right.
func _fit_turn_btn() -> void:
	turn_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if turn_badge.visible else HORIZONTAL_ALIGNMENT_CENTER
	turn_btn.custom_minimum_size.x = 0.0
	if turn_badge.visible:
		turn_btn.custom_minimum_size.x = turn_btn.get_minimum_size().x + turn_badge.get_combined_minimum_size().x + UITheme.SP_2
	turn_badge.reset_size()


# --- Orders: the one gateway to the engine (solo, host or sent to the host) ------------------

## True when this screen may give orders now (its house, or the lead playing a "mj" house).
func my_turn() -> bool:
	if game.over or online.halted() or game.cur_pid() != acting_house:
		return false
	var c: String = house_control.get(acting_house, "player")
	return (c == "player" and acting_house == player_house) or (c == "mj" and online.is_lead())


## Player's order: applied here (solo or host), otherwise sent to the host.
## On the client, returns true if the order seems allowed: the host decides.
func act(method: String, args: Array = []):
	var why := refusal(method, args)
	if why != "":   # refused: we say why (error sound and banner), nothing is played or sent
		sfx.play("error")
		snack(why, "warn")
		return false
	if net.role == "client":
		net_sync.send(method, args)
		return true
	if method == "close_orders":
		game.close_orders()
		undo.on_orders_closed()
		return true
	var snap := undo.snap(method)
	CrashReport.note("tour %d %s %s %s" % [game.turn, acting_house, method, JSON.stringify(args)])
	var ok = game.callv(method, [acting_house] + args)
	if learning and ok:
		learn.seen[method] = true
	if snap and not ok:
		undo.drop_last()
	return ok


## Why an order would be refused ("": allowed), from the engine's *_reason(). Each
## screen knows it before playing or sending the order: the player reads the reason instead of a
## click with no effect.
func refusal(method: String, a: Array) -> String:
	if game == null:
		return ""
	if not my_turn() and method != "close_orders":
		return "Ce n'est pas votre tour : %s joue." % player_label(game.cur_pid())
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


# --- Players and seats: names shown for houses -----------------------------------------------

## Players (other than this screen) who have not finished their turn yet in this round:
## the house playing and those after it, when a human holds them. Offline: none.
func still_to_play() -> Array:
	var out := []
	if game == null or game.over or not net.is_online():
		return out
	for i in range(game.cur, game.order.size()):
		var pid: String = game.order[i]
		if pid != acting_house and pid != player_house and house_control.get(pid, "ai") in ["player", "mj"]:
			out.append(pid)
	return out


## « Bérénice (Contus) »: a house's player, otherwise the house alone.
func player_label(pid: String) -> String:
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


## Name of a house's player ("": no named human player).
func seat_name(pid: String) -> String:
	for id in net.lobby:
		if net.lobby[id].get("house", "") == pid:
			return net.name_of(id)
	var nm: String = seat_names.get(pid, "")
	if nm == "" and pid == player_house and not net.is_online():
		nm = player_name.strip_edges()
	return nm


## Who plays the house, in plain words: [text, icon, colour].
func seat_who(pid: String) -> Array:
	if waiting.has(pid):
		return ["%s · déconnecté" % waiting[pid], "warn", UITheme.DANGER]
	match house_control.get(pid, "ai"):
		"player":
			var nm := seat_name(pid)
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
func owner_who(f: String) -> String:
	var who: Array
	var pre := "Jouée par"
	if game.kind(f) == "neutral":
		var a: String = game.allies.get(f, "")
		if a == "":
			return "%s [color=%s]Maison neutre : personne ne la joue[/color]" % [Icons.img("dot", 16, UITheme.MUTED), hex(UITheme.MUTED)]
		who = seat_who(a)
		pre = "Alliée de [color=%s]%s[/color], jouée par" % [hex(faction_color(a)), game.fname(a)]
	else:
		who = seat_who(f)
	return "%s %s [color=%s][b]%s[/b][/color]" % [Icons.img(who[1], 16, who[2]), pre, hex(who[2]), who[0]]


# --- Screen helpers: banners, map area, small UI bricks (the rest: Widgets) ------------------

## Short message as a closable notification card (see scripts/ui/components/snackbar.gd).
func snack(text: String, kind := "info") -> void:
	if snackbar == null:
		return
	if game != null:
		notifs.place_toasts()
	notifs.snack_spot()
	snackbar.show_msg(text, kind)
	if kind == "ok" or kind == "copy":
		sfx.play("copy" if kind == "copy" else "confirm")


## Copy to the clipboard, with visible and audible feedback.
func copy_text(text: String, what: String) -> void:
	if text == "":
		snack("Rien à copier pour l'instant.", "warn")
		return
	DisplayServer.clipboard_set(text)
	snack(what, "copy")


## Area of the map the panels do not cover: the chosen province is centred in it
## (map.view_offset) and a click brings it back inside if it leaves.
func map_safe() -> Rect2:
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
	return Rect2(l, TOP_H, r - l, vp.y - TOP_H - windows.dock_height())


## Tells the map where its free area is (between columns and bars), so it centres there.
func sync_view_offset() -> void:
	if map == null:
		return
	var s := map_safe()
	var vp := get_viewport_rect().size
	map.view_offset = s.get_center() - Vector2((panel_layout.left + vp.x - panel_layout.right) / 2.0, vp.y / 2.0)
	# overscroll only as far as floating panels and bars hide the map (pinned columns hide nothing)
	var mr: Rect2 = map.get_global_rect()
	var cov := Vector2(maxf(s.position.x - mr.position.x, mr.end.x - s.end.x), maxf(s.position.y - mr.position.y, mr.end.y - s.end.y))
	map.pan_pad = (cov / (mr.size / 2.0).max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2(map.PAN_PAD, map.PAN_PAD))
	map._layout()


## Global rectangle of a control shown on screen; empty if it is gone or hidden.
func rect_of(c) -> Rect2:
	return c.get_global_rect() if c is Control and is_instance_valid(c) and c.is_visible_in_tree() else Rect2()


## Frees the children of n, except the nodes kept across screens (net, overlay, updater, idle timer).
func clear_children(n: Node) -> void:
	for c in n.get_children():
		if c == net or c == overlay or c == updater or c == _idle_timer:
			continue
		n.remove_child(c)
		c.queue_free()


## A wrapping row of buttons.
func flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	return f


## A vertical scrolling list added to parent; returns the list.
func scroll(parent: Node) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


## Colour as BBCode hex ("#rrggbb").
func hex(c: Color) -> String:
	return "#" + c.to_html(false)


## Colour of a house, readable on the panels.
func faction_color(f: String) -> Color:
	return UITheme.fac_text(Look.col(f))


## Icon button (bottom bar, setup): name, description and shortcut on hover.
## key « @id »: the keys of action id (scripts/app/keybinds.gd), followed on every change.
func icon_btn(icon: String, label: String, desc: String, key := "") -> Button:
	var b := Button.new()
	b.icon = Icons.tex(icon, 22, Color.WHITE)   # white: tinted by icon_*_color
	if key.begins_with("@"):
		b.set_meta("kb", [label, desc, key.substr(1)])
		keys_win.tip_btns.append(b)
		key = Keybinds.text(key.substr(1), " ou ")
	b.tooltip_text = Widgets.wrap_tip("%s\n%s%s" % [label, desc, ("\nRaccourci : " + key) if key != "" else ""], 52)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 40)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = "IconButton"
	return b


## Button or checkbox whose text wraps: it does not force the width of the
## selection column (bounded to RAIL_FRAC of the view).
func wrap_btn(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Order button: full width, icon on the left; greyed out with its reason (_btn).
func order_button(t: String, icon: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := Widgets.btn(t, cb, reason, tip, variation)
	var col := UITheme.GOLD_INK if variation == "PrimaryButton" else (UITheme.DANGER_TEXT if variation == "DangerButton" else UITheme.GOLD_HI)
	b.icon = Icons.tex(icon, 20, col if reason == "" else UITheme.DISABLED)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("h_separation", 10)
	return b
