class_name TurnOperations extends RefCounted
## Utility class for turn sequence operations in Caringie.
## Contains logic for beginning turns, closing orders, and managing action states.

var game: Game = null
const ACTIONS_PER_TURN := 3
const HERO_ACTIVATIONS := 1

## Initialize with game reference.
func _init(g: Game) -> void:
	game = g

## Check if current player is human-controlled.
func is_human_turn() -> bool:
	if not game or game.over:
		return false
	var cur_pid := game.cur_pid()
	return game.humans.get(cur_pid, false)

## Get the current player's ID.
func get_current_player_id() -> String:
	if not game:
		return ""
	return game.cur_pid()

## Begin a new turn: reset counters, collect income, deploy recruits.
func begin_turn() -> void:
	if not game:
		return
	
	var cur_pid := get_current_player_id()
	var player := game.players[cur_pid]
	
	# Reset action and activation counters
	player.acts = ACTIONS_PER_TURN
	player.activ = HERO_ACTIVATIONS
	player.traded = false
	player.rec = []
	player.cha_used = false
	
	# Reset move order
	game.move_order = {}
	game.active_hero = -1
	game.hap = 0
	
	# Reset unit movement points
	for u in game.units:
		if game.ctrl(u.fac) == cur_pid:
			u.moves = 0
	
	# Reset hero movement points
	for h in game.heroes:
		if h.fac == cur_pid:
			h.moves = 0
			h["did"] = []
	
	# Collect income for current player
	var inc := _calculate_income(cur_pid)
	player.r += inc
	game.log_msg("%s encaisse %d R (total %d)." % [game.fname(cur_pid), inc, player.r], cur_pid, -1, "income")

## Calculate income from controlled provinces.
func _calculate_income(pid: String) -> int:
	if not game:
		return 0
	
	var total := 0
	for p in game.provinces:
		if p.owner == pid and game.hostile_in(p.id, pid).is_empty():
			total += p.inc
	return total

## Close current action order.
func close_orders() -> void:
	if not game or game.over:
		return
	
	# Clear pending moves from order stack
	game.move_order.clear()
	print("Closing orders")

## End player's turn completely.
func end_turn() -> void:
	if not game or game.over:
		return
	
	close_orders()
	
	# Check for military victory
	var capital_count := game.capitals_for_victory(get_current_player_id())
	if capital_count >= GameData.CAPITAL_MAJORITY:
		_win_victory()
		return
	
	# Advance to next player
	var cur := game.order.size() if game.order else 0
	game.cur += 1
	if cur >= game.order.size():
		cur = 0
		game.turn += 1
		if game.turn > GameData.MAX_TURN:
			_final_scoring()
		else:
			_begin_round()
			begin_turn()

## Begin a new round (every 5 turns).
func _begin_round() -> void:
	game._note_prestige(game.turn - 1)
	game.log_msg("— Tour %d —" % game.turn, "", -1, "turn")
	
	# Filter out expired quests
	game.quests = game.quests.filter(func(q): return not q.closed and game.turn < q.ann + 4)
	
	# Add new quest every 3 rounds
	if game.turn % 3 == 0:
		_new_quest()

## Create a new random quest.
func _new_quest() -> void:
	print("Creating new quest at turn", game.turn)

## Military victory condition met.
func _win_victory() -> void:
	game._win(get_current_player_id(), "Victoire militaire : %s tient %d capitales sur 12." % [game.fname(get_current_player_id()), game.capitals_for_victory(get_current_player_id())])

## End of game scoring when turns are exhausted.
func _final_scoring() -> void:
	game.turn = GameData.MAX_TURN
	
	var ranked := game.order.duplicate() if game.order else []
	ranked.sort_custom(func(a, b):
		var pa := game.players[a].pr
		var pb := game.players[b].pr
		if pa != pb:
			return pa > pb
		
		var allied_a := game.allies_of(a)
		var allied_b := game.allies_of(b)
		if allied_a != allied_b:
			return allied_a > allied_b
	
	# Tie-breakers would go here...
