class_name PopupManager extends RefCounted
## Centralized manager for all popup dialogs and confirmations in Caringie.
## Handles end-turn dialogs, quit dialogs, and general confirmation prompts.

const DIALOG_MIN_WIDTH := 540.0
const SCIM_COLOR := Color(0, 0, 0, 0.45)

signal dialog_confirmed(result: String)
signal dialog_canceled(result: String)
signal popup_shown(key: String)
signal popup_closed(key: String)

var end_dialog: ConfirmationDialog = null
var quit_dialog: ConfirmationDialog = null
var end_message: Label = null
var end_check: CheckBox = null
var confirm_end := true
var _end_ask := true

func _init(game_ref: Game, theme: UIThema, parent: Control) -> void:
	game_ref = game_ref
	_create_dialogs(parent)

## Create both dialog windows.
func _create_dialogs(parent: Control) -> void:
	# End-turn dialog
	end_dialog = ConfirmationDialog.new()
	end_dialog.title = "Fin du tour"
	end_dialog.ok_button_text = "Terminer le tour"
	end_dialog.cancel_button_text = "Continuer à jouer"
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9.0)
	end_message = Widgets.label("")
	end_message.custom_minimum_size = Vector2(420, 0)
	vbox.add_child(end_message)
	
	end_check = CheckBox.new()
	end_check.text = "Ne plus demander pendant cette partie"
	vbox.add_child(end_check)
	
	end_dialog.add_child(vbox)
	
	# Store preference
	end_dialog.confirmed.connect(func():
		if end_check.button_pressed:
			confirm_end = false
		dialog_confirmed.emit("end_turn")
	)
	end_dialog.canceled.connect(func():
		dialog_canceled.emit("end_turn")
	)
	
	parent.add_child(end_dialog)
	
	# Quit dialog - similar structure
	quit_dialog = ConfirmationDialog.new()
	quit_dialog.min_size = Vector2i(540, 0)
	parent.add_child(quit_dialog)

## Show the end-turn confirmation dialog.
func show_end_turn_confirmation(current_action: String, message: String) -> Callable:
	"""Return a callable that can be connected to dialog buttons."""
	end_message.text = message
	if current_action == "":
		end_check.button_pressed = true
	
	return Callable(end_dialog, "present_center")

## Update end-turn dialog text.
func update_end_message(text: String) -> void:
	if end_message:
		end_message.text = text

## Check if confirmation is requested.
func get_confirm_enabled() -> bool:
	return confirm_end and _end_ask

## Set whether to ask for confirmation next time.
func set_confirm_enabled(enabled: bool) -> void:
	confirm_end = enabled
	if end_check:
		end_check.button_pressed = not enabled
