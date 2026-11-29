extends Node
## Mises à jour depuis les versions publiées sur GitHub (dépôt : caringie/update/repo dans
## project.godot). Seulement dans un jeu exporté : jamais depuis l'éditeur.
## On ne redescend jamais : une version n'est proposée que si elle est plus récente.
## Installer : télécharge l'archive de ce système, vérifie son empreinte (sha256 donnée par
## GitHub), remplace les fichiers du jeu à côté de l'exécutable puis relance le jeu.
## Dossier protégé (Program Files…) ou système inconnu : ouvre la page de la version.

const Version = preload("res://scripts/version.gd")

signal changed

const API := "https://api.github.com/repos/%s/releases/%s"
const LIST := "https://api.github.com/repos/%s/releases?per_page=30"
const RECHECK_S := 30 * 60   # nouvelle recherche tant que le jeu reste ouvert…
const RETRY_S := 90          # … ou bien plus tôt après un échec (réseau, limite de GitHub, archives pas encore là)
const UA := "Caringie-updater"
const DIR := "user://update/"
const CLEANUP := DIR + "cleanup.txt"   # anciens fichiers (.old) à effacer au lancement suivant
const MAX_ZIP := 512 << 20

## Version proposée : {"v", "zip" (adresse de l'archive), "digest", "page", "why"} ; {} : aucune.
var offer := {}
var state := ""      # "", "checking", "downloading", "installing", "error"
var message := ""    # dernière erreur ou étape, pour l'écran de mise en place
var _busy := false
var _timer: Timer
var _why_auto := ""   # raison de la dernière recherche lancée à la main (gardée pour les suivantes)


func _ready() -> void:
	_cleanup()
	_timer = Timer.new()   # main.gd lance la première recherche ; les suivantes viennent d'ici
	_timer.one_shot = true
	_timer.timeout.connect(func(): check_latest(_why_auto))
	add_child(_timer)


func repo() -> String:
	return str(ProjectSettings.get_setting("caringie/update/repo", ""))


## Vrai dans un jeu exporté pour Windows, Linux ou macOS, avec un dépôt renseigné.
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


## La plus récente des versions publiées (pas une ébauche ni une pré-version) est-elle plus
## récente que ce jeu ? Remplit offer si oui. On lit la liste des versions et on garde la plus
## haute au sens des numéros, pas celle que GitHub marque « Latest » (marque qui peut rester
## sur une plus ancienne) ; parmi elles, la plus haute qui a déjà l'archive vérifiée de ce
## système (juste après une publication, les archives arrivent une minute plus tard).
## Recommence seule toutes les RECHECK_S secondes, ou RETRY_S après un échec.
func check_latest(why := "") -> void:
	if not enabled():
		return
	if why != "":
		_why_auto = why
	if _busy:   # une recherche en cours : la suivante viendra du minuteur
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
	var best := pick(r, Version.current(), _os_suffix(), _base())
	if not best.is_empty() and (offer.is_empty() or Version.compare(str(best.v), str(offer.v)) >= 0):
		best["why"] = why if why != "" else str(offer.get("why", ""))
		offer = best
		message = ""
	changed.emit()
	# archive pas encore publiée pour la plus haute : on revient la chercher bientôt
	_schedule(RETRY_S if (not best.is_empty() and best.zip == "") or best.get("newer_pending", false) else RECHECK_S)


func _schedule(s: float) -> void:
	if _timer and is_inside_tree():
		_timer.start(s)


## Choix dans la liste de GitHub : la version publiée la plus haute, plus récente que
## current, qui a son archive pour ce système (suffix) avec une empreinte sha256 et une
## adresse de ce dépôt (base) ; à défaut, la plus haute sans archive (page seulement).
## {} : rien de plus récent. "newer_pending" : une plus haute attend encore son archive.
static func pick(releases: Array, current: String, suffix: String, base: String) -> Dictionary:
	var with_zip := {}
	var any := {}
	for r in releases:
		if not r is Dictionary or r.get("draft", false) or r.get("prerelease", false):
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


## {"v", "zip", "digest", "page"} d'une version de la liste ou d'une étiquette.
static func _entry(r: Dictionary, v: String, suffix: String, base: String) -> Dictionary:
	var zip := ""
	var digest := ""
	var assets = r.get("assets", [])
	for a in (assets if assets is Array else []):
		if a is Dictionary and str(a.get("name", "")).ends_with("-%s.zip" % suffix):
			var url := str(a.get("browser_download_url", ""))
			var dg := str(a.get("digest", "")) if a.get("digest") != null else ""
			# seulement une archive de ce dépôt, avec son empreinte : sinon installation à la main
			if url.to_lower().begins_with((base + "releases/download/").to_lower()) and _digest_ok(dg):
				zip = url
				digest = dg
	var page := str(r.get("html_url", ""))
	return {"v": v, "zip": zip, "digest": digest, "page": page if page.to_lower().begins_with(base.to_lower()) else ""}


## Une version précise (celle de l'hôte) ; à défaut la dernière, si elle est au moins aussi
## récente. Jamais plus ancienne que ce jeu.
func want(v: String, why: String) -> void:
	if not Version.valid(v) or Version.compare(v, Version.current()) <= 0:
		return
	while _busy and is_inside_tree():   # la recherche du lancement en cours : l'attendre, pas l'abandonner
		await get_tree().process_frame
	if not offer.is_empty() and Version.compare(str(offer.v), v) >= 0:
		return   # déjà proposée (ou plus récente)
	for tag in ["tags/v" + v.trim_prefix("v"), "tags/" + v.trim_prefix("v")]:
		if await _find(tag, why):
			return
	await check_latest(why)   # la plus haute publiée est forcément au moins aussi récente, si elle existe


## Cherche une version précise (tags/…) ; vrai si elle est retenue dans offer.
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
		return true   # une version plus récente est déjà proposée
	offer = _entry(r, v, _os_suffix(), _base())
	offer["why"] = why
	message = ""
	changed.emit()
	return true


## Adresse des pages et archives du dépôt : rien d'autre n'est téléchargé ni ouvert.
func _base() -> String:
	return "https://github.com/%s/" % repo()


## "sha256:" et 64 chiffres hexadécimaux (empreinte donnée par GitHub pour chaque fichier).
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


## Télécharge et installe offer, puis relance le jeu. En cas d'échec : message, et la page
## de la version s'ouvre pour l'installer à la main.
func install() -> void:
	if offer.is_empty() or _busy:
		return
	if offer.zip == "" and enabled():
		# proposée juste après sa publication : ses archives arrivent environ une minute plus
		# tard. On relit la version avant de renoncer.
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


## Ce que l'archive remplace : le dossier de l'exécutable (Windows, Linux), le paquet .app (macOS).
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


## Remplace les fichiers de root par ceux de l'archive ; "" si c'est fait. Chaque fichier
## est écrit à côté puis renommé (un exécutable en cours d'usage se renomme, il ne s'écrase
## pas) ; l'ancien devient .old, effacé au prochain lancement. Au moindre échec, tout revient.
func _unpack(zip_path: String, root: String) -> String:
	var z := ZIPReader.new()
	if z.open(zip_path) != OK:
		return "Archive illisible."
	var plan := []   # [chemin dans l'archive, destination]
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
	var done := []   # [destination, ancien fichier déplacé ou ""]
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
		for d in done:   # retour en arrière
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


## Efface les anciens fichiers laissés par la dernière mise à jour.
func _cleanup() -> void:
	if not FileAccess.file_exists(CLEANUP):
		return
	for p in FileAccess.get_file_as_string(CLEANUP).split("\n", false):
		if p.ends_with(".old") and FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(CLEANUP)
