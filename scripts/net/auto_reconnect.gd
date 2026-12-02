class_name AutoReconnect
extends RefCounted
## Retour dans une partie en ligne après une coupure : la clé de retour que l'hôte
## envoie est gardée dans le fichier `file` ; après une coupure en pleine partie, une série
## d'essais espacés ; au lancement du jeu, un essai si la partie est récente.

## Retour automatique : après une coupure en pleine partie, AUTO_TRIES essais espacés
## de AUTO_DELAY s ; au lancement du jeu, un essai si la partie date de moins de AUTO_MAX_AGE s.
const AUTO_TRIES := 12
const AUTO_DELAY := 5.0
const AUTO_MAX_AGE := 6 * 3600

## L'écran principal.
var main: Main
## Client : de quoi revenir dans la partie en cours (un fichier par rôle sous --nettest-* :
## plusieurs clients d'essai sur une machine partagent user:// et se prendraient leurs clés)
var file := "user://reconnect.cfg"
var tries_left := 0   # essais de reconnexion automatique restants (0 : aucun en cours)
var _gen := 0         # numéro de la série d'essais (un minuteur d'une série annulée ne fait rien)


func _init(m: Main) -> void:
	main = m


## Revenir dans la partie en cours (clé reçue au lancement, voir on_key_received).
func reconnect() -> void:
	var rc := ConfigFile.new()
	if rc.load(file) != OK:
		return
	main.net_msg = main.net.rejoin(rc.get_value("last", "addr", ""), rc.get_value("last", "key", ""))
	main.net_sync._pick_sent = {}
	main.setup.check()


func on_key_received(key: String, gid: String) -> void:
	var rc := ConfigFile.new()
	rc.set_value("last", "addr", main.net.last_addr)
	rc.set_value("last", "key", key)
	rc.set_value("last", "game", gid)
	rc.set_value("last", "at", int(Time.get_unix_time_from_system()))
	rc.save(file)


## Coupure en pleine partie : on retente seul de revenir à sa place (même maison, même
## état : l'hôte renvoie toute la partie). Arrêté par un refus de l'hôte, « Oublier »,
## « Quitter le salon », ou après AUTO_TRIES essais.
func start(tries: int) -> void:
	_gen += 1
	tries_left = tries
	_step(_gen, AUTO_DELAY)


func stop() -> void:
	_gen += 1
	tries_left = 0


func _step(gen: int, delay: float) -> void:
	if gen != _gen or tries_left <= 0 or not FileAccess.file_exists(file):
		tries_left = 0
		return
	var n := AUTO_TRIES - tries_left + 1
	main.net_msg = "Connexion perdue. Reconnexion automatique dans %d s (essai %d)… « Oublier » l'arrête." % [int(delay), n]
	if main.game == null:
		main.setup.check()
	await main.get_tree().create_timer(delay).timeout
	if gen != _gen or tries_left <= 0 or main.net.is_online():
		return
	tries_left -= 1
	reconnect()


## Au lancement du jeu : si une partie en ligne n'a pas été finie, un essai pour y
## retourner (s'il échoue, « Reconnecter » reste proposé).
func try_at_launch() -> void:
	var rc := ConfigFile.new()
	if rc.load(file) != OK or rc.get_value("last", "key", "") == "":
		return
	var age: int = int(Time.get_unix_time_from_system()) - int(rc.get_value("last", "at", 0))
	if age > AUTO_MAX_AGE or rc.get_value("last", "asked", false):
		return   # trop ancienne, ou déjà proposée une fois (le bouton « Reconnecter » reste)
	# jamais de reconnexion d'office : on demande, une seule fois par partie (la dernière
	# rejointe, file), et seulement si son hôte répond encore
	if not await main.net.probe(str(rc.get_value("last", "addr", ""))):
		return   # hôte parti : rien à proposer ; on redemandera s'il revient d'ici là
	if not main.is_inside_tree() or main.game != null or main.net.is_online() or not FileAccess.file_exists(file):
		return   # entre-temps : une partie lancée, un salon rejoint, ou le lien oublié
	rc.set_value("last", "asked", true)   # proposée : pas une deuxième fois au prochain lancement
	rc.save(file)
	var d := ConfirmationDialog.new()
	d.title = "Partie en ligne en cours"
	d.ok_button_text = "Me reconnecter"
	d.cancel_button_text = "Pas maintenant"
	var l := Widgets.label("Vous avez quitté une partie en ligne il y a %s ; son hôte est toujours en ligne. Reprendre votre place (même maison, même état de la partie) ?\n\nCette question ne revient pas ; le bouton « Reconnecter » reste dans le cadre « Jouer en ligne »." % _ago(age))
	l.custom_minimum_size = Vector2(440, 0)
	d.add_child(l)
	main.overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		stop()
		reconnect())
	d.canceled.connect(d.queue_free)
	d.popup_centered(Vector2i(500, 0))


## « 5 min », « 2 h 10 » : durée écoulée, courte.
func _ago(s: int) -> String:
	if s < 60:
		return "moins d'une minute"
	if s < 3600:
		@warning_ignore("integer_division")
		return "%d min" % (s / 60)
	@warning_ignore("integer_division")
	return "%d h %02d" % [s / 3600, (s % 3600) / 60]


func forget() -> void:
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


## Essai raté pendant une série : le suivant, dans AUTO_DELAY s.
func retry() -> void:
	_step(_gen, AUTO_DELAY)
