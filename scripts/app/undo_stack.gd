class_name UndoStack
extends RefCounted
## Solo undo (Ctrl+Z): the game state kept before each dice-free order, at most
## UNDO_MAX of them; a battle or a duel (dice) clears the stack.

## Dice-free actions that can be undone (solo) -> what the button shows.
const UNDO_WHAT := {"start_move": "déplacement", "move_units": "déplacement", "recruit": "recrutement",
	"resupply": "ravitaillement", "influence": "Influence", "levy": "levée", "curie_dhuir": "Dhuir de la Curie",
	"hero_move": "déplacement du héros", "do_quest": "quête", "ether": "Éther"}
const UNDO_MAX := 30

## The main screen.
var main: Main

var stack: Array = []   # solo: [{s: Game.to_state(), what}] before each undoable action
var open_move := false # the last kept state is the one from before the move order in progress


func _init(m: Main) -> void:
	main = m


## Solo: keeps the state before a dice-free action so it can be undone (Ctrl+Z).
## A battle or a duel (dice rolls) empties the stack. True if a state was kept.
func snap(method: String) -> bool:
	if main.net.role != "":
		return false
	if method in ["battle", "duel"]:
		stack.clear()
		open_move = false
		return false
	if not UNDO_WHAT.has(method):
		return false
	if method == "start_move":
		if not main.game.move_order.is_empty():
			return false
		open_move = true
	elif method == "move_units" and open_move:
		open_move = false   # the state from before the move order is already kept
		return false
	stack.append({"s": main.game.to_state(), "what": UNDO_WHAT[method]})
	if stack.size() > UNDO_MAX:
		stack.pop_front()
	return true


## Undo possible now: solo, something kept, your turn, the computer not playing.
func can_undo() -> bool:
	return main.net.role == "" and not stack.is_empty() and not main.game.over and main.my_turn() and not main.turns.ai_running


## Ctrl+Z: goes back to the state before the last undoable action.
func undo_last() -> void:
	if main.mode == "move":
		main.orders.cancel_mode()   # gives the Action back if nothing moved (and removes its kept state)
	if not can_undo():
		main.refresh()
		return
	main.mode = ""
	open_move = false
	var what: String = stack.back().what
	main.game.load_state(stack.pop_back().s)
	for id in main.sel_units.keys():
		if main.game.unit(id).is_empty():
			main.sel_units.erase(id)
	main.sfx.play("undo")
	main.snack("Annulé : %s" % what, "info")
	main.refresh()


## Forgets every kept state (end of the player's turn).
func clear() -> void:
	stack.clear()
	open_move = false


## The order just snapped was refused: its kept state goes.
func drop_last() -> void:
	if not stack.is_empty():
		stack.pop_back()
	open_move = false


## Move order closed: if nothing moved, its kept state goes (the Action is given back).
func on_orders_closed() -> void:
	if open_move and main.game.move_order.is_empty() and not stack.is_empty():
		stack.pop_back()
	open_move = false
