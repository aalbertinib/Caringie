class_name SaveStore
extends RefCounted
## Saved games: user://saves/<id>.save (zstd, store_var) written solo or by the
## host at each new turn, read for the saves window (SavesMenu) and the setup
## frame; resume and delete from that window.

## Saves folder, one file per game; test runs keep theirs apart.
static var save_dir := "user://saves/"   # test runs: user://test_saves/ (main.gd _ready)

## The main screen.
var main: Main
var saved_turn := -1   # last turn saved (-1: none): one save per turn


func _init(m: Main) -> void:
	main = m


func open_window() -> void:
	main.menu.close()
	main.saves_menu.open(_rows())
	main.sfx.play("open")


## Rows of the window: all the saves, with what prevents resuming them.
func _rows() -> Array:
	var out := []
	for d in list_all(true):
		if d.get("bad", false):
			out.append({"file": d.file, "title": "Fichier illisible · " + d.file,
				"sub": "modifié %s · abîmé ou d'un format inconnu : on ne peut que le supprimer" % main.lobby_card.save_when(d.at),
				"over": false, "bad": true, "current": false, "solo_reason": "", "host_reason": "", "d": d})
			continue
		var over: bool = d.state.get("over", false)
		var current: bool = main.game != null and d.id == main.game_id
		var solo := ""
		var host := ""
		if current:
			solo = "C'est la partie en cours."
			host = solo
		elif main.game == null and main.net.is_online():
			host = "Quittez d'abord le salon en ligne."
			if main.net.role == "client":
				solo = host
		var sub := main.lobby_card.save_when(d.at) + (" · terminée" if over else " · en cours")
		if current:
			sub += " · la partie que vous jouez"
		out.append({"file": d.file, "title": main.lobby_card.save_title(d), "sub": sub, "over": over, "bad": false, "current": current,
			"solo_reason": solo, "host_reason": host, "d": d, "details": main.lobby_card.save_details(d)})
	return out


## Resume from the window: mid-game, leave it first (saved).
func load_from_menu(d: Dictionary, how: String) -> void:
	main.saves_menu.close()
	if main.game == null:
		resume(d, how)
		return
	main._pending_load = {"d": d, "how": how}
	main._ask_quit("load")


func resume(d: Dictionary, how: String) -> void:
	if main.title.shown():   # from the title screen: resuming goes through the setup screen
		main.setup.build()
	if how == "host":
		main.online.resume_host(d)
	else:
		main.online.resume_solo(d)


## Delete saves (save_dir file names), then refresh the lists.
func delete_files(files: Array) -> void:
	var n := 0
	var fail := 0
	for file in files:
		if not (file is String and file.is_valid_filename() and file.ends_with(".save")):
			continue
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(save_dir + file)) == OK:
			n += 1
			if main.resume_data.get("file", "") == file:
				main.resume_data = {}
		else:
			fail += 1
	if fail > 0:
		main._snack("%d sauvegarde%s n'a pas pu être effacée." % [fail, "s" if fail > 1 else ""] if fail == 1 else "%d sauvegardes n'ont pas pu être effacées." % fail, "error")
	elif n > 0:
		main._snack("%d sauvegarde%s supprimée%s." % [n, "s" if n > 1 else "", "s" if n > 1 else ""], "ok")
	if main.saves_menu.is_open():
		main.saves_menu.refresh(_rows())
	main.title.fill_saves()
	if main.game == null and not main.lobby_card.ui.is_empty():
		main.lobby_card.fill_saves()
		main.setup.check()


## Solo or host: at each new turn.
func autosave() -> void:
	if main.net.role == "client" or main.game == null or main.game.over or main.game.turn == saved_turn or main.game_id == "":
		return
	var targs := OS.get_cmdline_user_args()
	if "--shot" in targs or "--shot-sizes" in targs:   # screenshots: no save in the player's list
		return
	saved_turn = main.game.turn
	save_game()


## Save the game; online, each player gets a copy.
func save_game() -> String:
	if main.game_id == "":
		return "La partie d'apprentissage ne s'enregistre pas."
	DirAccess.make_dir_recursive_absolute(save_dir)
	var st: Dictionary = main.game.to_state()
	st.popups = []
	var d := {"v": 1, "id": main.game_id, "at": Time.get_datetime_string_from_system(false, true), "turn": main.game.turn,
		"state": st, "seed": main.game.rng.seed, "rng": main.game.rng.state, "sets": Look.sets.duplicate(),
		"genders": Look.genders.duplicate(), "ctrl": main.house_control.duplicate(),
		"names": main.seat_names.duplicate(), "mj": main.mj_name, "online": main.net.role == "host" and main.net.in_game,
		"version": Version.current(), "sum": summary()}
	var file := main.game_id + ".save"
	var f := FileAccess.open_compressed(save_dir + file, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "Sauvegarde impossible (%s)." % error_string(FileAccess.get_open_error())
	f.store_var(d)
	f.close()
	if main.net.role == "host" and main.net.in_game:
		main.net.send_save(file, FileAccess.get_file_as_bytes(save_dir + file))
	return ""


## Summary kept in the save (the saves window shows it without reloading
## the game): per house, Prestige, Richesses, capitals and companies.
func summary() -> Dictionary:
	var out := {}
	for pid in main.game.order:
		var P: Dictionary = main.game.players[pid]
		out[pid] = {"pr": P.pr, "r": P.r, "caps": main.game.owned_capitals(pid).size(), "units": main.game.own_units(pid).size()}
	return out


## Client: only the save of the current game is accepted; a host cannot
## overwrite the other games of this player.
func on_save_received(file: String, data: PackedByteArray) -> void:
	if main.net.role != "client" or main.game_id == "" or file != main.game_id + ".save":
		return
	DirAccess.make_dir_recursive_absolute(save_dir)
	var f := FileAccess.open(save_dir + file, FileAccess.WRITE)
	if f != null:
		f.store_buffer(data)


## Local time offset (s): file dates are in UTC.
static func utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func read_file(file: String) -> Dictionary:
	var f := FileAccess.open_compressed(save_dir + file, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d = f.get_var()
	# everything the list and the saves window read unchecked; otherwise "illisible"
	if not (d is Dictionary and d.get("state") is Dictionary and d.has("id") and d.get("turn") is int
			and d.get("ctrl") is Dictionary and d.get("at") is String and d.state.get("order") is Array):
		return {}
	var known := func(fac): return fac is String and GameData.FACTIONS.has(fac)
	if not (Array(d.state.order).all(known) and d.ctrl.keys().all(known)):
		return {}
	return d


## Unfinished games, most recent first. every: also the finished ones, and the
## unreadable files ({file, bad, at}) so that they can be deleted.
func list_all(every := false) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(save_dir):
		return out
	for file in DirAccess.get_files_at(save_dir):
		if file.ends_with(".save"):
			var d := read_file(file)
			if d.is_empty():
				if every:
					var mt := FileAccess.get_modified_time(save_dir + file)
					out.append({"file": file, "bad": true, "at": Time.get_datetime_string_from_unix_time(mt + utc_offset())})
			elif every or not d.state.get("over", false):
				d["file"] = file
				out.append(d)
	out.sort_custom(func(a, b): return str(a.at) > str(b.at))
	return out
