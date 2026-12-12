class_name DiceFlow
extends RefCounted
## Game-start dice: drives the turn-order draw on the dice table (DiceTable).
## Host and solo roll the computer's dice; a client asks the host.

## Host: seconds to wait for every player to close their dice table (wait_all).
const DICE_WAIT := 45.0

## The main screen.
var main: Main

var done_peers := {}   # host: peer -> dice table closed
var test := false      # --tutotest: the dice table also plays during the test


func _init(m: Main) -> void:
	main = m


## New game: the dice table replays the turn-order draw (Game.start_rolls).
## False if the game was left in the meantime: the caller stops there.
func show() -> bool:
	if main.game == null or main.game.start_rolls.is_empty() or (not main.settings_io and not test):
		finish()
		return true
	var seats: Array = GameData.PLAYERS.filter(func(p): return main.game.order.has(p))
	var mine := main.player_house if main.house_control.get(main.player_house, "") == "player" else ""
	var online: bool = main.net.is_online()
	# same table everywhere: each player rolls their die on their screen, the others see it roll
	main.dice_table.open(seats, source, mine, online or main.settings.dice == "manual", main.game.fname, online)
	if main.net.role != "client":
		drive()   # the computer rolls its dice; not awaited: the table lives its own life
	var done: bool = await main.dice_table.closed
	return done and main.game != null


## What the dice table reads every frame (the state of g, replaced online at each push).
func source() -> Dictionary:
	if main.game == null:
		return {"rounds": [], "wait": false, "order": []}
	return {"rounds": main.game.start_rolls, "wait": main.game.dice_wait, "order": main.game.order}


## Order still to draw without a table (no display, resumed game): all the dice from here.
func finish() -> void:
	if main.game != null and main.game.dice_wait and main.net.role != "client":
		main.game.order_roll_all()
		main.net_sync.push(true)


## A die rolled by its player, on their screen (nobody else, no time limit):
## a house played by a player, online, or their own in « Je lance mes dés » mode.
func is_clicker(pid: String) -> bool:
	if main.house_control.get(pid, "") != "player":
		return false
	return main.net.is_online() or (pid == main.player_house and main.settings.dice == "manual")


## Host (or solo), table open: the dice of houses without a player roll as soon as they are thrown.
func drive() -> void:
	while main.game != null and main.game.dice_wait and main.dice_table.is_open():
		var rolled := false
		for pid in main.game.order_dice_group():
			if main.game.order_roll_reason(pid) == "" and not is_clicker(pid):
				main.game.order_roll(pid)
				rolled = true
		if rolled:
			main.net_sync.push()
		await main.get_tree().process_frame


## This screen's player rolls their die: drawn here (host, solo), otherwise requested from the host.
func on_roll(pid: String) -> void:
	if main.net.role == "client":
		main.net.send_act("dice", [pid])
		return
	if main.game != null and main.game.order_roll_reason(pid) == "":
		main.game.order_roll(pid)
		main.net_sync.push()


## Host, after the dice table: the game (the computer) only starts once every
## player has closed their table, or after DICE_WAIT seconds. The tutorial waits too.
func wait_all() -> void:
	var t0 := Time.get_ticks_msec()
	var told := false
	while main.game != null and main.is_inside_tree() and (Time.get_ticks_msec() - t0) < DICE_WAIT * 1000.0:
		var left: Array = main.net.lobby.keys().filter(func(id): return id != 1 and not done_peers.has(id))
		if left.is_empty():
			return
		if not told:
			told = true
			main.snack("En attente des autres joueurs : ils regardent encore la table des dés (%s)." % ", ".join(left.map(main.net.name_of)), "info")
		await main.get_tree().process_frame
