class_name SettingsController
extends RefCounted
## Player settings (main.settings): reading and writing settings.cfg and engine.cfg,
## applying them (window, scale, palette, text, sound, map look), mute toggles and music.

const SETTINGS_FILE := "user://settings.cfg"

## Settings that Godot only reads at launch (tooltip delay): file read by
## project.godot (application/config/project_settings_override).
const ENGINE_FILE := "user://engine.cfg"
const MUSIC_DIR := "res://assets/musics/"   # every track in it is the game's playlist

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

## The main screen.
var main: Main


func _init(m: Main) -> void:
	main = m


## Palette to set before building the theme: the settings one, or --palette=name
## (captures), otherwise parchment.
func peek_palette(targs: PackedStringArray) -> String:
	for a in targs:
		if a.begins_with("--palette="):
			return a.get_slice("=", 1)
	var cf := ConfigFile.new()
	if not ("--shot" in targs or "--shot-sizes" in targs or "--shot-panels" in targs) and cf.load(SETTINGS_FILE) == OK:
		main.settings.palette = str(cf.get_value("ui", "palette", "parchemin"))
	return main.settings.palette


## Changes the theme in game: new theme, then the current screen rebuilt
## (Settings reopened) so that every control takes the colours again.
func apply_palette() -> void:
	UITheme.use_palette(main.settings.palette)
	var th := UITheme.build()
	main.get_window().theme = th
	if main.overlay_root:
		main.overlay_root.theme = th
	main.menu.restyle()   # Escape menu and tutorial bubble: backgrounds set at their creation
	main.tutorial.restyle()
	var tuto_at: int = main.tutorial.idx if main.tutorial.running() else -1
	main.tutorial.stop(false, true)   # the interface is rebuilt: the tutorial resumes at the same step
	if main.game == null:
		if main.title.shown():
			main.title.build()
		else:
			main.setup.build()
		if main.settings_win.panel:
			main.settings_win.panel.set_open(true)
	else:
		main.build_game_ui()
		main.windows.set_panel("settings", true)
		if tuto_at >= 0:
			main.tutorial.set_steps(main.learn.steps())
			main.tutorial.start(tuto_at)
	main.sfx.play("confirm")


## Reads settings.cfg (and its shortcuts) into main.settings, then applies them.
func load_file() -> void:
	var cf := ConfigFile.new()
	if main.settings_io and cf.load(SETTINGS_FILE) == OK:
		for k in main.settings:
			var v = cf.get_value("ui", k, main.settings[k])
			if typeof(v) == typeof(main.settings[k]) or (v is float and main.settings[k] is int) or (v is int and main.settings[k] is float):
				main.settings[k] = type_convert(v, typeof(main.settings[k]))
		if not cf.has_section_key("ui", "sound_volume") and cf.has_section_key("ui", "volume"):
			main.settings.sound_volume = float(cf.get_value("ui", "volume", main.settings.sound_volume))   # setting from before the music
	var keys := {}   # shortcuts changed by the player: action -> [bindings]
	if main.settings_io and cf.has_section("keys"):
		for id in cf.get_section_keys("keys"):
			keys[id] = cf.get_value("keys", id, [])
	Keybinds.install(keys)
	apply()


## Writes main.settings and the changed shortcuts to settings.cfg (not during tests).
func save_file() -> void:
	if not main.settings_io:
		return
	var cf := ConfigFile.new()
	for k in main.settings:
		cf.set_value("ui", k, main.settings[k])
	var keys := Keybinds.changed()
	for id in keys:
		cf.set_value("keys", id, keys[id])
	cf.save(SETTINGS_FILE)


## Applies the display settings (window, panels, portraits).
func apply() -> void:
	var w := main.get_window()
	fit_scale()
	if DisplayServer.get_name() != "headless":
		var fs: bool = w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		if main.settings.fullscreen != fs:
			w.mode = Window.MODE_FULLSCREEN if main.settings.fullscreen else Window.MODE_WINDOWED
	HudPanel.opacity = main.settings.opacity
	Look.cb = main.settings.map_cb
	if main.map:
		if main.map.mode != main.settings.map_mode:
			main.map.set_mode(main.settings.map_mode)
		main.map.queue_redraw()
	HudPanel.animate = main.settings.anim and main.settings_io   # tests (--shot…): sizes set at once
	if UITheme.text_mode != main.settings.text:
		UITheme.apply_text(main.settings.text)
		var th := w.theme
		w.theme = null   # controls take their fonts again (text re-layout)
		w.theme = th
		if main.overlay_root:
			main.overlay_root.theme = null
			main.overlay_root.theme = th
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", main.settings.tip_delay)   # windows created afterwards
	if main.sfx:
		main.sfx.sound_volume = 0.0 if main.settings.mute else main.settings.sound_volume
		main.sfx.music_volume = 0.0 if main.settings.mute_music else main.settings.music_volume
	if main.fx:
		main.fx.anim = main.settings.anim
		main.snackbar.anim = main.settings.anim
		main.snackbar.hold = main.settings.toast
	if main.map:
		main.map.anim = main.settings.anim
		MapView.set_look(main.map.board_mat, main.settings)
	if main.game != null and main.sel_card.panel != null:
		for p in main.windows.panels():
			p.restyle()
		main.hero_bar._shown_count = -1   # the portrait size may have changed
		main.hero_bar.fill()
	elif main.settings_win.panel:
		main.settings_win.panel.restyle()
		if main.keys_win.panel:
			main.keys_win.panel.restyle()
		if main.settings_win.licences_panel:
			main.settings_win.licences_panel.restyle()
		if main.rules_win.panel:
			main.rules_win.panel.restyle()


## Applies « Taille de l'interface », reduced if needed so that the canvas stays
## at least MIN_CANVAS in this window. Called again on every size change.
## « Mise à l'échelle »: fit, the 1600×900 base canvas follows the window size;
## native, one canvas pixel is one screen pixel (× screen DPI / 96), the
## sharpest, and the interface size can go up to 300 % on a large screen.
func fit_scale() -> void:
	var w := main.get_window()
	var base := Vector2i(1600, 900)
	var k := 1.0
	if main.settings.scale_mode == "native" and DisplayServer.get_name() != "headless" and w.size.x > 0 and w.size.y > 0:
		base = w.size
		k = maxf(1.0, DisplayServer.screen_get_dpi(w.current_screen) / 96.0)
	if w.content_scale_size != base:
		w.content_scale_size = base
	var c1 := main.get_viewport_rect().size * w.content_scale_factor   # canvas at 100 %
	var cap := minf(c1.x / main.MIN_CANVAS.x, c1.y / main.MIN_CANVAS.y)
	var f := minf(main.settings.scale * k, maxf(cap, 0.5))
	if absf(w.content_scale_factor - f) > 0.005:
		w.content_scale_factor = f
	if main.settings_win.scale_note and is_instance_valid(main.settings_win.scale_note):
		main.settings_win.scale_note.visible = f < main.settings.scale * k - 0.005
		main.settings_win.scale_note.text = "Fenêtre trop petite pour %d %% : %d %% appliqués. Agrandissez-la (ou choisissez « Pixels de l'écran ») pour aller plus loin." % [roundi(main.settings.scale * k * 100), roundi(f * 100)]


## One setting changed by the player: kept, applied and saved, with its side effects.
func set_value(k: String, v) -> void:
	main.settings[k] = v
	if k == "palette":
		save_file()
		apply_palette.call_deferred()
		return
	if k == "sound_volume":
		main.settings.mute = false   # choosing a volume restores the sounds
	if k == "music_volume":
		main.settings.mute_music = false   # likewise for the music
	if k == "confirm_end":
		main.end_ask = v
	if k == "tip_delay":
		write_engine_cfg()
	if k == "beta" and main.updater:
		main.updater.set_beta(v)
	if k == "layout" and main.game != null and main.sel_card.panel != null:
		main.windows.reset_layout()   # each mode starts from its own places
	elif k == "col_w":
		main.panel_layout.apply()
	apply()
	save_file()
	if k == "sound_volume" and main.sfx:
		main.sfx.play("confirm")


## Sounds and music muted separately: bottom-bar buttons (and setup),
## M and Shift+M keys. Restoring gives back the chosen volume (70 % if it was 0).
func sounds_muted() -> bool:
	return main.settings.mute or main.settings.sound_volume <= 0.001


## Background music of a game (new, resumed or online); keeps going if it is already
## playing. Not in the videos (--trailer): their music is added at editing.
func play_music() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--trailer")):
		main.sfx.play_music(music_tracks())


## The tracks of MUSIC_DIR (list_directory also sees them in an exported game).
static func music_tracks() -> PackedStringArray:
	var out := PackedStringArray()
	for f in ResourceLoader.list_directory(MUSIC_DIR):
		if f.get_extension() in ["mp3", "ogg", "wav"]:
			out.append(MUSIC_DIR + f)
	return out


## Music off (muted, or volume at 0).
func music_muted() -> bool:
	return main.settings.mute_music or main.settings.music_volume <= 0.001


## M: sounds off or back on.
func toggle_mute() -> void:
	if sounds_muted():
		main.settings.mute = false
		if main.settings.sound_volume <= 0.001:
			main.settings.sound_volume = 0.7
	else:
		main.settings.mute = true
	apply()
	save_file()
	main.sfx.play("confirm")
	if is_instance_valid(main.snackbar):
		main.snack("Sons coupés (%s pour les rétablir)" % Keybinds.first_label("mute") if sounds_muted() else "Sons rétablis")


## Shift+M: music off or back on.
func toggle_music() -> void:
	if music_muted():
		main.settings.mute_music = false
		if main.settings.music_volume <= 0.001:
			main.settings.music_volume = 0.5
	else:
		main.settings.mute_music = true
	apply()
	save_file()
	main.sfx.play("confirm")
	if is_instance_valid(main.snackbar):
		main.snack("Musique coupée (%s pour la rétablir)" % Keybinds.first_label("mute_music") if music_muted() else "Musique rétablie")


## Writes the settings Godot reads only at launch (tooltip delay) to engine.cfg.
func write_engine_cfg() -> void:
	if not main.settings_io:
		return
	var cf := ConfigFile.new()
	cf.set_value("gui", "timers/tooltip_delay_sec", main.settings.tip_delay)
	cf.save(ENGINE_FILE)


## Restarts the game with the same arguments.
func restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	main.get_tree().quit()
