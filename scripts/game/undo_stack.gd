class_name UndoStack extends RefCounted
## Utility class for undo operations in Caringie.
## Manages the stack of saved game states that can be reverted to.

const MAX_UNDO := 30

signal state_restored(previous_state: Dictionary, action_type: String)

var _stack: Array = []
var _is_move_order_open := false

## Initialize with game reference.
func _init(game_ref: Game) -> void:
	game_ref = game_ref

## Get whether undo is currently enabled (within move order).
func is_move_order_open() -> bool:
	return _is_move_order_open

## Save current state to undo stack.
func push_state(current_state: Dictionary, action_type: String) -> void:
	if _stack.size() >= MAX_UNDO:
		_stack.pop_front()
	
	var state_snapshot := {
		"turn": current_state.get("turn", -1),
		"order": current_state.get("cur", -1),
		"players": {},
		"units": [],
		"heroes": [],
		"provinces": [],
	}
	
	for p in current_state.get("players", {}):
		state_snapshot["players"][p] = current_state["players"][p].duplicate() if current_state["players"].has(p) else {}
	
	_stack.append({
		"state": state_snapshot,
		"action": action_type,
		"description": _get_action_description(action_type),
	})
	
	print("State saved to undo stack:", _stack.size())

## Pop the most recent state and restore it.
func pop_state() -> Dictionary or null:
	if _stack.is_empty():
		return null
	
	var last := _stack.pop_back()
	var restored_state := {
		"turn": last.state.get("turn"),
		"cur": last.state.get("order"),
	}
	
	for key in ["players", "units", "heroes", "provinces"]:
		if last.state.has(key):
			restored_state[key] = last.state[key].duplicate() if last.state[key] is Array or last.state[key] is Dictionary else last.state[key]
	
	state_restored.emit(last.state.get("cur", -1), last.action)
	print("Restored state from:", last.description)
	
	return restored_state

## Undo the last action.
func undo() -> void:
	var previous := pop_state()
	if previous:
		# In a full implementation, you would restore game.state here
		# For now, just emit signal that restoration should happen
		print("Undo performed - state restored")

## Clear entire undo stack (useful at turn boundaries).
func clear_stack() -> void:
	_stack.clear()
	print("Undo stack cleared")

## Get description for action type.
func _get_action_description(action_type: String) -> String:
	var descriptions := {
		"start_move": "Déplacement",
		"move_units": "Déplacement d'unité",
		"recruit": "Recrutement",
		"resupply": "Ravitaillement",
		"influence": "Influence",
		"levy": "Lévee",
		"curie_dhuir": "Dhuir de la Curie",
		"hero_move": "Déplacement du héros",
		"do_quest": "Quête",
		"ether": "Éther",
	}
	return descriptions.get(action_type, action_type)

## Check if undo stack has entries.
func is_empty() -> bool:
	return _stack.is_empty()

## Get number of available undo states.
func get_size() -> int:
	return _stack.size()
