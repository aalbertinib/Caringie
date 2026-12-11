class_name Updater
extends Node
## Updates from the versions published on GitHub (repo: caringie/update/repo in
## project.godot). Only in an exported game: never from the editor.
## It never downgrades: a version is offered only if it is newer.
## Install: downloads the archive for this system, checks its digest (sha256 given by
## GitHub), replaces the game files next to the executable, then relaunches the game.
## Protected folder (Program Files…) or unknown system: opens the release page.
signal changed

const API := "https://api.github.com/repos/%s/releases/%s"
const LIST := "https://api.github.com/repos/%s/releases?per_page=30"
const RECHECK_S := 30 * 60   # new check as long as the game stays open…
const RETRY_S := 90          # … or much sooner after a failure (network, GitHub limit, archives not there yet)
const UA := "Caringie-updater"
const DIR := "user://update/"
const CLEANUP := DIR + "cleanup.txt"   # old files (.old) to delete at the next launch
const MAX_ZIP := 512 << 20

## Offered version: {"v", "zip" (archive URL), "digest", "page", "why"}; {}: none.
var offer := {}
var state := ""      # "", "checking", "downloading", "installing", "error"
var message := ""    # last error or step, for the setup screen
var _busy := false
var _timer: Timer
var _why_auto := ""   # reason for the last hand-started check (kept for the following ones)
var beta := false     # setting « beta »: pre-releases (RC) offered too


func _ready() -> void:
	_cleanup()
	_linux_entry()
	_timer = Timer.new()   # main.gd starts the first check; the following ones come from here
	_timer.one_shot = true
	_timer.timeout.connect(func(): check_latest(_why_auto))
	add_child(_timer)


func repo() -> String:
	return str(ProjectSettings.get_setting("caringie/update/repo", ""))


## True in a game exported for Windows, Linux or macOS, with a repo set.
func enabled() -> bool:
	return OS.has_feature("template") and repo() != "" and _os_suffix() != ""


static func _os_suffix() -> String:
	match OS.get_name():
		"Windows":
			return "windows"
		"Linux":
			return "linux"
		"macOS":
			return "macos"
	return ""


## Is the most recent published version (not a draft; a pre-release only on the beta channel) newer
## than this game? Fills offer if so. We read the list of releases and keep the
## highest by version number, not the one GitHub marks "Latest" (a mark that may stay
## on an older one); among them, the highest that already has this system's verified
## archive (right after a release, the archives arrive a minute later).
## Restarts by itself every RECHECK_S seconds, or RETRY_S after a failure.
func check_latest(why := "") -> void:
	if not enabled():
		return
	if why != "":
		_why_auto = why
	if _busy:   # a check in progress: the next one will come from the timer
		_schedule(RETRY_S)
		return
	_busy = true
	state = "checking"
	changed.emit()
	var r: Variant = await _get_json(LIST % repo())
	_busy = false
	state = ""
	if not r is Array:
		changed.emit()
		_schedule(RETRY_S)
		return
	var best := pick(r, Version.current(), _os_suffix(), _base(), beta_on())
	if not best.is_empty() and (offer.is_empty() or Version.compare(str(best.v), str(offer.v)) >= 0):
		best["why"] = why if why != "" else str(offer.get("why", ""))
		offer = best
		message = ""
	changed.emit()
	# archive not yet published for the highest: we come back for it soon
	_schedule(RETRY_S if (not best.is_empty() and best.zip == "") or best.get("newer_pending", false) else RECHECK_S)


## Beta channel: the setting, or this game is itself a pre-release (a tester gets the next RC).
func beta_on() -> bool:
	return beta or str(Version.parse(Version.current())[3]) != ""


## Channel switched: forget the offer and look again.
func set_beta(on: bool) -> void:
	beta = on
	offer = {}
	message = ""
	changed.emit()
	check_latest()


func _schedule(s: float) -> void:
	if _timer and is_inside_tree():
		_timer.start(s)


## Pick from GitHub's list: the highest published version, newer than
## current, that has its archive for this system (suffix) with a sha256 digest and an
## address of this repo (base); failing that, the highest without an archive (page only).
## {}: nothing newer. "newer_pending": a higher one is still waiting for its archive.
static func pick(releases: Array, current: String, suffix: String, base: String, pre := false) -> Dictionary:
	var with_zip := {}
	var any := {}
	for r in releases:
		if not r is Dictionary or r.get("draft", false) or (r.get("prerelease", false) and not pre):
			continue
		var tag := str(r.get("tag_name", ""))
		if not Version.valid(tag):
			continue
		var v := tag.strip_edges().trim_prefix("v").trim_prefix("V")
		if Version.compare(v, current) <= 0:
			continue
		var e := _entry(r, v, suffix, base)
		if any.is_empty() or Version.compare(v, str(any.v)) > 0:
			any = e
		if e.zip != "" and (with_zip.is_empty() or Version.compare(v, str(with_zip.v)) > 0):
			with_zip = e
	if with_zip.is_empty():
		return any
	if not any.is_empty() and Version.compare(str(any.v), str(with_zip.v)) > 0:
		with_zip["newer_pending"] = true
	return with_zip


## {"v", "zip", "digest", "page"} of a version in the list or of a tag.
static func _entry(r: Dictionary, v: String, suffix: String, base: String) -> Dictionary:
	var zip := ""
	var digest := ""
	var assets = r.get("assets", [])
	for a in (assets if assets is Array else []):
		if a is Dictionary and str(a.get("name", "")).ends_with("-%s.zip" % suffix):
			var url := str(a.get("browser_download_url", ""))
			var dg := str(a.get("digest", "")) if a.get("digest") != null else ""
			# only an archive from this repo, with its digest: otherwise manual install
			if url.to_lower().begins_with((base + "releases/download/").to_lower()) and _digest_ok(dg):
				zip = url
				digest = dg
	var page := str(r.get("html_url", ""))
	return {"v": v, "zip": zip, "digest": digest, "page": page if page.to_lower().begins_with(base.to_lower()) else ""}


## A specific version (the host's); failing that the latest, if it is at least as
## recent. Never older than this game.
func want(v: String, why: String) -> void:
	if not Version.valid(v) or Version.compare(v, Version.current()) <= 0:
		return
	while _busy and is_inside_tree():   # the launch check is in progress: wait for it, do not abandon it
		await get_tree().process_frame
	if not offer.is_empty() and Version.compare(str(offer.v), v) >= 0:
		return   # already offered (or newer)
	for tag in ["tags/v" + v.trim_prefix("v"), "tags/" + v.trim_prefix("v")]:
		if await _find(tag, why):
			return
	await check_latest(why)   # the highest published is necessarily at least as recent, if it exists


## Look for a specific version (tags/…); true if it is kept in offer.
func _find(which: String, why: String, at_least := "") -> bool:
	if not enabled() or _busy:
		return false
	_busy = true
	state = "checking"
	changed.emit()
	var r: Variant = await _get_json(API % [repo(), which])
	_busy = false
	state = ""
	if not r is Dictionary or r.get("draft", false):
		changed.emit()
		return false
	var v := str(r.get("tag_name", "")).strip_edges().trim_prefix("v").trim_prefix("V")
	if not Version.valid(v) or Version.compare(v, Version.current()) <= 0 \
			or (at_least != "" and Version.compare(v, at_least) < 0):
		changed.emit()
		return false
	if not offer.is_empty() and Version.compare(str(offer.v), v) > 0:
		changed.emit()
		return true   # a newer version is already offered
	offer = _entry(r, v, _os_suffix(), _base())
	offer["why"] = why
	message = ""
	changed.emit()
	return true


## Address of the repo's pages and archives: nothing else is downloaded or opened.
func _base() -> String:
	return "https://github.com/%s/" % repo()


## "sha256:" and 64 hexadecimal digits (digest given by GitHub for each file).
static func _digest_ok(d: String) -> bool:
	return d.begins_with("sha256:") and d.length() == 71 and d.substr(7).is_valid_hex_number()


func _get_json(url: String) -> Variant:
	var h := HTTPRequest.new()
	h.timeout = 15.0
	add_child(h)
	if h.request(url, ["User-Agent: " + UA, "Accept: application/vnd.github+json"]) != OK:
		h.queue_free()
		return null
	var res: Array = await h.request_completed
	h.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		return null
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())


## Downloads and installs offer, then relaunches the game. On failure: message, and the
## release page opens for a manual install.
func install() -> void:
	if offer.is_empty() or _busy:
		return
	if offer.zip == "" and enabled():
		# offered right after its release: its archives arrive about a minute
		# later. We re-read the version before giving up.
		await _find("tags/v" + str(offer.v), str(offer.get("why", "")))
		if offer.zip == "":
			await _find("tags/" + str(offer.v), str(offer.get("why", "")))
	if offer.zip == "" or not enabled():
		_busy = false
		state = "error"
		message = "L'archive de la version %s pour ce système n'est pas encore en ligne (elle arrive environ une minute après la publication). Réessayez dans un instant." % offer.v
		_schedule(RETRY_S)
		changed.emit()
		return
	var root := _install_root()
	if root == "" or not _writable(root):
		_by_hand("Le dossier du jeu est protégé en écriture : installez la nouvelle version manuellement.")
		return
	_busy = true
	state = "downloading"
	message = "Téléchargement de la version %s…" % offer.v
	changed.emit()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var file := ProjectSettings.globalize_path(DIR + "caringie-%s.zip" % offer.v)
	var h := HTTPRequest.new()
	h.download_file = file
	h.body_size_limit = MAX_ZIP
	h.timeout = 600.0
	add_child(h)
	var res: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0]
	if h.request(offer.zip, ["User-Agent: " + UA]) == OK:
		res = await h.request_completed
	h.queue_free()
	_busy = false
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		_by_hand("Téléchargement impossible (code %d)." % res[1])
		return
	if not _digest_ok(offer.digest) or FileAccess.get_sha256(file) != offer.digest.substr(7).to_lower():
		DirAccess.remove_absolute(file)
		_by_hand("L'archive téléchargée est abîmée (empreinte différente) : rien n'a été changé.")
		return
	state = "installing"
	message = "Installation de la version %s…" % offer.v
	changed.emit()
	var fail := _unpack(file, root)
	DirAccess.remove_absolute(file)
	if fail != "":
		_by_hand(fail)
		return
	_refresh_icons(root)
	message = "Version %s installée : le jeu redémarre." % offer.v
	changed.emit()
	await get_tree().create_timer(0.8).timeout
	if OS.get_name() == "macOS":
		OS.create_process("open", ["-n", root])
	else:
		OS.create_process(OS.get_executable_path(), [])
	get_tree().quit()


func _by_hand(why: String) -> void:
	_busy = false
	state = "error"
	message = why
	changed.emit()
	if not offer.is_empty() and offer.page.to_lower().begins_with(_base().to_lower()):
		OS.shell_open(offer.page)


## What the archive replaces: the executable's folder (Windows, Linux), the .app bundle (macOS).
static func _install_root() -> String:
	var exe := OS.get_executable_path()
	if OS.get_name() == "macOS":
		var app := exe.get_base_dir().get_base_dir().get_base_dir()   # …/Caringie.app/Contents/MacOS/Caringie
		return app if app.ends_with(".app") else ""
	return exe.get_base_dir()


static func _writable(root: String) -> bool:
	var probe := root.path_join(".caringie-write-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


## Replaces the files of root with those of the archive; "" if done. Each file
## is written alongside then renamed (a running executable can be renamed, not
## overwritten); old one becomes .old, deleted at next launch. Any failure rolls back.
func _unpack(zip_path: String, root: String) -> String:
	var z := ZIPReader.new()
	if z.open(zip_path) != OK:
		return "Archive illisible."
	var plan := []   # [path in the archive, destination]
	for f in z.get_files():
		if f.ends_with("/"):
			continue
		var rel := f
		if OS.get_name() == "macOS":
			var cut := f.find(".app/")
			if cut < 0:
				continue
			rel = f.substr(cut + 5)
		if rel == "" or rel.begins_with("/") or rel.contains("..") or rel.contains(":") or rel.contains("\\"):
			z.close()
			return "Archive suspecte (chemin %s) : rien n'a été changé." % f
		plan.append([f, root.path_join(rel)])
	if plan.is_empty():
		z.close()
		return "Archive vide pour ce système."
	var done := []   # [destination, old file moved aside or ""]
	var fail := ""
	for p in plan:
		var dest: String = p[1]
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var tmp := dest + ".new"
		var w := FileAccess.open(tmp, FileAccess.WRITE)
		if w == null:
			fail = "Écriture impossible : %s." % dest.get_file()
			break
		w.store_buffer(z.read_file(p[0]))
		w.close()
		var old := ""
		var perm := 0
		if FileAccess.file_exists(dest):
			perm = FileAccess.get_unix_permissions(dest)
			old = dest + ".old"
			if FileAccess.file_exists(old):
				DirAccess.remove_absolute(old)
			if DirAccess.rename_absolute(dest, old) != OK:
				DirAccess.remove_absolute(tmp)
				fail = "Fichier verrouillé : %s." % dest.get_file()
				break
		if DirAccess.rename_absolute(tmp, dest) != OK:
			if old != "":
				DirAccess.rename_absolute(old, dest)
			fail = "Remplacement impossible : %s." % dest.get_file()
			break
		if OS.get_name() != "Windows":
			var x: bool = dest.contains("/Contents/MacOS/") or dest.get_extension() in ["x86_64", "sh", "arm64"]
			FileAccess.set_unix_permissions(dest, perm if perm != 0 else (0x1ED if x else 0x1A4))   # 755, 644
		done.append([dest, old])
	z.close()
	if fail != "":
		for d in done:   # roll back
			if d[1] != "":
				DirAccess.remove_absolute(d[0])
				DirAccess.rename_absolute(d[1], d[0])
			else:
				DirAccess.remove_absolute(d[0])
		return fail + " Rien n'a été changé."
	var olds := done.filter(func(d): return d[1] != "").map(func(d): return d[1])
	var c := FileAccess.open(CLEANUP, FileAccess.WRITE)
	if c != null:
		c.store_string("\n".join(olds))
		c.close()
	return ""


## Same path, new icon: shell caches keep the old one until told.
static func _refresh_icons(root: String) -> void:
	match OS.get_name():
		"Windows":
			OS.create_process("ie4uinit.exe", ["-show"])
		"macOS":
			OS.create_process("touch", [root])


## Exported Linux build: menu entry + icon, pointing at this executable (rewritten each launch).
static func _linux_entry() -> void:
	if OS.get_name() != "Linux" or not OS.has_feature("template"):
		return
	var data := OS.get_environment("XDG_DATA_HOME")
	if data == "":
		data = OS.get_environment("HOME").path_join(".local/share")
	var exe := OS.get_executable_path()
	if not data.begins_with("/") or exe.contains("\"") or exe.contains("\\") or exe.contains("$") or exe.contains("`"):
		return
	var tex := load("res://icon.png") as Texture2D
	var icon := data.path_join("icons/caringie.png")
	DirAccess.make_dir_recursive_absolute(icon.get_base_dir())
	if tex == null or tex.get_image().save_png(icon) != OK:
		return
	var apps := data.path_join("applications")
	DirAccess.make_dir_recursive_absolute(apps)
	var f := FileAccess.open(apps.path_join("caringie.desktop"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string("[Desktop Entry]\nType=Application\nName=%s\nExec=\"%s\"\nIcon=%s\nTerminal=false\nCategories=Game;StrategyGame;\n" % [
		ProjectSettings.get_setting("application/config/name"), exe, icon])
	f.close()


## Deletes the old files left by the last update.
func _cleanup() -> void:
	if not FileAccess.file_exists(CLEANUP):
		return
	for p in FileAccess.get_file_as_string(CLEANUP).split("\n", false):
		if p.ends_with(".old") and FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(CLEANUP)
