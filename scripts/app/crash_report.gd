class_name CrashReport
extends RefCounted
## Crash reports. A marker file exists while the game runs (begin / finish); found at the next
## launch, the last session ended without quitting (engine crash, killed, frozen and closed by
## force, power loss): its log goes into a zip in « Rapports de plantage » next to the game
## (exported build; user://crash_reports/ when that folder is not writable, or from the editor). export_now() packs the
## current session the same way. Godot keeps each session's log (debug/file_logging, rotated at
## launch: the previous one becomes logs/godot<date>.log).

const MARK := "user://logs/running.cfg"
const DIR := "user://crash_reports/"
const NEAR_EXE := "Rapports de plantage"
const LOG := "user://logs/godot.log"
const KEEP := 10   # zips kept
const ACTS := 40   # last orders kept in the marker

static var watch: ErrorWatch
static var _acts: PackedStringArray = []
static var _started := ""


## Launch: returns the zip made for an unclean previous session ("" if none), then sets the marker.
static func begin() -> String:
	var zip := ""
	if FileAccess.file_exists(MARK):
		var cf := ConfigFile.new()
		cf.load(MARK)
		zip = _pack("crash", _previous_log(), cf)
	_started = Time.get_datetime_string_from_system(false, true)
	_acts.clear()
	_write_mark()
	watch = ErrorWatch.new()
	OS.add_logger(watch)
	return zip


## Clean exit (main._exit_tree).
static func finish() -> void:
	if _started == "":
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MARK))
	_started = ""


## A player order or a turn step, kept in the marker so a report shows what happened last.
static func note(text: String) -> void:
	if _started == "":
		return
	_acts.append("%s %s" % [Time.get_time_string_from_system(), text])
	if _acts.size() > ACTS:
		_acts = _acts.slice(_acts.size() - ACTS)
	_write_mark()


## Report of the running session (settings button, or after an error). Returns the zip path.
static func export_now() -> String:
	if _started != "":
		_write_mark()
	var cf := ConfigFile.new()
	cf.load(MARK)
	return _pack("rapport", LOG, cf)


static func open_folder(zip: String) -> void:
	OS.shell_show_in_file_manager(zip if zip != "" else out_dir())


## Where zips go: next to the executable (.app bundle on macOS) if writable, else the user folder.
static func out_dir() -> String:
	if OS.has_feature("template"):
		var root := Updater._install_root()
		if root != "":
			var d := root.path_join(NEAR_EXE)
			DirAccess.make_dir_recursive_absolute(d)
			if Updater._writable(d):
				return d
	DirAccess.make_dir_recursive_absolute(DIR)
	return ProjectSettings.globalize_path(DIR)


static func _write_mark() -> void:
	var cf := ConfigFile.new()
	cf.set_value("s", "version", Version.current())
	cf.set_value("s", "started", _started)
	cf.set_value("s", "acts", _acts)
	cf.set_value("s", "errors", watch.count() if watch else 0)
	DirAccess.make_dir_recursive_absolute(MARK.get_base_dir())
	cf.save(MARK)


## The log of the session before this one: newest rotated copy (names carry their date).
static func _previous_log() -> String:
	var dir := LOG.get_base_dir() + "/"
	var best := ""
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("godot") and f.ends_with(".log") and f != "godot.log" and f > best:
			best = f
	return dir + best if best != "" else ""


static func _pack(kind: String, log_path: String, mark: ConfigFile) -> String:
	var dir := out_dir()
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var zip := dir.path_join("%s_%s.zip" % [kind, stamp])
	var log_text := FileAccess.get_file_as_string(log_path) if log_path != "" else ""
	var z := ZIPPacker.new()
	if z.open(zip) != OK:
		return ""
	_add(z, "rapport.txt", _summary(kind, log_text, mark).to_utf8_buffer())
	if log_text != "":
		_add(z, log_path.get_file(), log_text.to_utf8_buffer())
	if watch and watch.count() > 0:
		_add(z, "erreurs.txt", "\n\n".join(watch.recent()).to_utf8_buffer())
	if kind == "rapport":
		var prev := _previous_log()
		if prev != "":
			_add(z, "precedent_" + prev.get_file(), FileAccess.get_file_as_bytes(prev))
	var save := _latest_save()
	if save != "":
		_add(z, save.get_file(), FileAccess.get_file_as_bytes(save))
	z.close()
	_trim(dir)
	return zip


static func _add(z: ZIPPacker, name: String, data: PackedByteArray) -> void:
	z.start_file(name)
	z.write_file(data)
	z.close_file()


static func _summary(kind: String, log_text: String, mark: ConfigFile) -> String:
	var gpu := RenderingServer.get_video_adapter_name()
	var drv := OS.get_video_adapter_driver_info()
	var lines := PackedStringArray([
		"Caringie — %s" % ("arrêt brutal de la session précédente" if kind == "crash" else "rapport demandé"),
		"Créé : %s" % Time.get_datetime_string_from_system(false, true),
		"Version du jeu (session) : %s" % mark.get_value("s", "version", "?"),
		"Version du jeu (maintenant) : %s" % Version.current(),
		"Session commencée : %s" % mark.get_value("s", "started", "?"),
		"Godot : %s" % Engine.get_version_info().string,
		"Système : %s %s" % [OS.get_name(), OS.get_version_alias()],
		"Carte graphique : %s %s" % [gpu, " ".join(drv)],
		"Langue : %s" % OS.get_locale(),
		"Erreurs relevées : %s" % mark.get_value("s", "errors", "?"),
	])
	if kind == "crash":
		lines.append("Plantage du moteur dans le journal : %s" % ("oui" if "Program crashed" in log_text else "non (jeu fermé de force, figé, ou coupure)"))
	lines.append("")
	lines.append("Derniers ordres :")
	lines.append_array(mark.get_value("s", "acts", PackedStringArray()))
	return "\n".join(lines) + "\n"


static func _latest_save() -> String:
	var dir := SaveStore.save_dir
	var best := ""
	var best_t := 0
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".save"):
			var t := FileAccess.get_modified_time(dir + f)
			if t > best_t:
				best_t = t
				best = dir + f
	return best


static func _trim(dir: String) -> void:
	var zips := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".zip"))
	zips.sort_custom(func(a, b): return a.substr(a.find("_")) > b.substr(b.find("_")))
	for f in zips.slice(KEEP):
		DirAccess.remove_absolute(dir.path_join(f))


## Script and engine errors (any thread): count and the last few, with their call stacks.
## main's ErrorWindow polls fresh().
class ErrorWatch extends Logger:
	const KEEP_ERRORS := 12
	var _m := Mutex.new()
	var _n := 0
	var _seen := 0
	var _recent: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var t := "[%s] %s\n   at: %s (%s:%d)" % [Time.get_time_string_from_system(), rationale if rationale != "" else code, function, file, line]
		for b in script_backtraces:
			if not b.is_empty():
				t += "\n" + b.format(3, 2)
		_m.lock()
		_n += 1
		_recent.append(t)
		if _recent.size() > KEEP_ERRORS:
			_recent.remove_at(0)
		_m.unlock()

	func recent() -> PackedStringArray:
		_m.lock()
		var r := _recent.duplicate()
		_m.unlock()
		return r

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func count() -> int:
		_m.lock()
		var n := _n
		_m.unlock()
		return n

	## True once per new batch of errors since the last call.
	func fresh() -> bool:
		var n := count()
		var out := n > _seen
		_seen = n
		return out
