class_name AutoReconnect
extends RefCounted
## Rejoining an online game after a drop: the return key the host sends is kept in the
## `file` file; after a drop mid-game, a series of spaced-out tries; at game launch, one try
## if the game is recent.

## Automatic return: after a drop mid-game, AUTO_TRIES tries spaced AUTO_DELAY s apart;
## at game launch, one try if the game is less than AUTO_MAX_AGE s old.
const AUTO_TRIES := 12
const AUTO_DELAY := 5.0
const AUTO_MAX_AGE := 6 * 3600

## The main screen.
var main: Main
## Client: what it takes to return to the current game (one file per role under --nettest-*:
## several test clients on one machine share user:// and would take each other's keys)
var file := "user://reconnect.cfg"
var tries_left := 0   # automatic reconnection tries left (0: none in progress)
var _gen := 0         # number of the series of tries (a timer from a cancelled series does nothing)


func _init(m: Main) -> void:
	main = m


## Rejoin the current game (key received at launch, see on_key_received).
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


## Drop mid-game: try to get back to one's seat alone (same house, same
## state: the host sends the whole game again). Stopped by a host refusal, « Oublier »,
## « Quitter le salon », or after AUTO_TRIES tries.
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


## At game launch: if an online game was not finished, one try to go back to it
## (if it fails, « Reconnecter » is still offered).
func try_at_launch() -> void:
	var rc := ConfigFile.new()
	if rc.load(file) != OK or rc.get_value("last", "key", "") == "":
		return
	var age: int = int(Time.get_unix_time_from_system()) - int(rc.get_value("last", "at", 0))
	if age > AUTO_MAX_AGE or rc.get_value("last", "asked", false):
		return   # too old, or already offered once (the « Reconnecter » button stays)
	# never reconnect unprompted: ask, once per game (the last one joined, file), and only
	# if its host still answers
	if not await main.net.probe(str(rc.get_value("last", "addr", ""))):
		return   # host gone: nothing to offer; we will ask again if it comes back by then
	if not main.is_inside_tree() or main.game != null or main.net.is_online() or not FileAccess.file_exists(file):
		return   # meanwhile: a game started, a lobby joined, or the link forgotten
	rc.set_value("last", "asked", true)   # offered: not a second time at the next launch
	rc.save(file)
	var d := ConfirmationDialog.new()
	d.title = "Partie en ligne en cours"
	d.ok_button_text = "Me reconnecter"
	d.cancel_button_text = "Pas maintenant"
	Widgets.dialog_buttons(d)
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


## « 5 min », « 2 h 10 »: elapsed time, short.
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


## Failed try during a series: the next one, in AUTO_DELAY s.
func retry() -> void:
	_step(_gen, AUTO_DELAY)
