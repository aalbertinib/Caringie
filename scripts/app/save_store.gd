class_name SaveStore
extends RefCounted
## Parties sauvegardées : user://saves/<id>.save (zstd, store_var) écrites seul ou par
## l'hôte à chaque nouveau tour, lues pour la fenêtre des sauvegardes (SavesMenu) et
## le cadre de la mise en place ; reprise et suppression depuis cette fenêtre.

## Dossier des sauvegardes, un fichier par partie.
const SAVE_DIR := "user://saves/"

## L'écran principal.
var main: Main
var saved_turn := -1   # dernier tour enregistré (-1 : aucun) : une sauvegarde par tour


func _init(m: Main) -> void:
	main = m


func open_window() -> void:
	main.menu.close()
	main.saves_menu.open(_rows())
	main.sfx.play("open")


## Lignes de la fenêtre : toutes les sauvegardes, avec ce qui empêche de les reprendre.
func _rows() -> Array:
	var out := []
	for d in list_all(true):
		if d.get("bad", false):
			out.append({"file": d.file, "title": "Fichier illisible · " + d.file,
				"sub": "modifié %s · abîmé ou d'un format inconnu : on ne peut que le supprimer" % main.lobby_card.save_when(d.at),
				"over": false, "bad": true, "current": false, "solo_reason": "", "host_reason": "", "d": d})
			continue
		var over: bool = d.state.get("over", false)
		var current: bool = main.g != null and d.id == main.game_id
		var solo := ""
		var host := ""
		if current:
			solo = "C'est la partie en cours."
			host = solo
		elif main.g == null and main.net.is_online():
			host = "Quittez d'abord le salon en ligne."
			if main.net.role == "client":
				solo = host
		var sub := main.lobby_card.save_when(d.at) + (" · terminée" if over else " · en cours")
		if current:
			sub += " · la partie que vous jouez"
		out.append({"file": d.file, "title": main.lobby_card.save_title(d), "sub": sub, "over": over, "bad": false, "current": current,
			"solo_reason": solo, "host_reason": host, "d": d, "details": main.lobby_card.save_details(d)})
	return out


## Reprendre depuis la fenêtre : en pleine partie, on la quitte d'abord (enregistrée).
func load_from_menu(d: Dictionary, how: String) -> void:
	main.saves_menu.close()
	if main.g == null:
		resume(d, how)
		return
	main._pending_load = {"d": d, "how": how}
	main._ask_quit("load")


func resume(d: Dictionary, how: String) -> void:
	if how == "host":
		main._resume_host(d)
	else:
		main._resume_solo(d)


## Efface des sauvegardes (noms de fichier de SAVE_DIR), puis met les listes à jour.
func delete_files(files: Array) -> void:
	var n := 0
	var fail := 0
	for file in files:
		if not (file is String and file.is_valid_filename() and file.ends_with(".save")):
			continue
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_DIR + file)) == OK:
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
	if main.g == null:
		main.lobby_card.fill_saves()
		main._setup_check()


## Seul ou hôte : à chaque nouveau tour.
func autosave() -> void:
	if main.net.role == "client" or main.g == null or main.g.over or main.g.turn == saved_turn or main.game_id == "":
		return
	var targs := OS.get_cmdline_user_args()
	if "--shot" in targs or "--shot-sizes" in targs:   # captures d'écran : pas de sauvegarde dans la liste du joueur
		return
	saved_turn = main.g.turn
	save_game()


## Enregistre la partie ; en ligne, chaque joueur en reçoit une copie.
func save_game() -> String:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var st: Dictionary = main.g.to_state()
	st.popups = []
	var d := {"v": 1, "id": main.game_id, "at": Time.get_datetime_string_from_system(false, true), "turn": main.g.turn,
		"state": st, "seed": main.g.rng.seed, "rng": main.g.rng.state, "sets": Look.sets.duplicate(),
		"genders": Look.genders.duplicate(), "ctrl": main.ctrl.duplicate(),
		"names": main.seat_names.duplicate(), "mj": main.mj_name, "online": main.net.role == "host" and main.net.in_game,
		"version": Version.current(), "sum": summary()}
	var file := main.game_id + ".save"
	var f := FileAccess.open_compressed(SAVE_DIR + file, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "Sauvegarde impossible (%s)." % error_string(FileAccess.get_open_error())
	f.store_var(d)
	f.close()
	if main.net.role == "host" and main.net.in_game:
		main.net.send_save(file, FileAccess.get_file_as_bytes(SAVE_DIR + file))
	return ""


## Résumé gardé dans la sauvegarde (la fenêtre des sauvegardes le montre sans recharger
## la partie) : par maison, Prestige, Richesses, capitales et compagnies.
func summary() -> Dictionary:
	var out := {}
	for pid in main.g.order:
		var P: Dictionary = main.g.players[pid]
		out[pid] = {"pr": P.pr, "r": P.r, "caps": main.g.owned_capitals(pid).size(), "units": main.g.own_units(pid).size()}
	return out


## Client : seule la sauvegarde de la partie en cours est acceptée ; un hôte ne peut
## pas écraser les autres parties de ce joueur.
func on_save_received(file: String, data: PackedByteArray) -> void:
	if main.net.role != "client" or main.game_id == "" or file != main.game_id + ".save":
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_DIR + file, FileAccess.WRITE)
	if f != null:
		f.store_buffer(data)


## Décalage de l'heure locale (s) : les dates de fichier sont en UTC.
static func utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func read_file(file: String) -> Dictionary:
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
func list_all(every := false) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return out
	for file in DirAccess.get_files_at(SAVE_DIR):
		if file.ends_with(".save"):
			var d := read_file(file)
			if d.is_empty():
				if every:
					var mt := FileAccess.get_modified_time(SAVE_DIR + file)
					out.append({"file": file, "bad": true, "at": Time.get_datetime_string_from_unix_time(mt + utc_offset())})
			elif every or not d.state.get("over", false):
				d["file"] = file
				out.append(d)
	out.sort_custom(func(a, b): return str(a.at) > str(b.at))
	return out


# --- Hôte : état envoyé aux clients ----------------------------------------------
