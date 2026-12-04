class_name Tutorial extends WindowComponent
## Tutoriel intégré : guide les nouveaux joueurs à travers l'interface.
signal tutorial_step_completed

var steps: Array[Dictionary] = []  # étapes du tutoriel
var current_step: int = -1          # étape active (-1 = inactif)
var active: bool = false            # est-ce que le tutoriel est actif ?


func _create_structure() -> void:
	"""Build the tutorial UI container."""
	pass  # Le tutoriel s'affiche comme overlay dans main.gd


## Configure les étapes du tutoriel.
func set_steps(steps_array: Array) -> void:
	steps = steps_array
	current_step = -1


## Affiche le tutoriel avec la première étape.
func start() -> void:
	if not active:
		active = true
		build_ui()
		open()
		if not steps.is_empty():
			show_step(0)


## Cache le tutoriel et nettoie les ressources.
func stop(completed: bool = false) -> void:
	close()
	steps.clear()
	current_step = -1
	if completed:
		print("Tutorial finished with completion.")
	else:
		print("Tutorial stopped by user.")


## Affiche l'étape `n`.
func show_step(n: int) -> void:
	if n < 0 or n >= steps.size():
		return
	current_step = n
	tutorial_step_completed.emit()


## Retourne le contenu de l'étape donnée. Override pour chaque composant étape.
static func get_step_content(step_idx: int) -> Dictionary:
	"""Retourne un dictionnaire d'une étape du tutoriel."""
	return {
		"title": "Étape 0",
		"content": "Contenu de l'étape",
		"action": "next",  # "next", "previous", "finish"
	}


## Nettoie pour une nouvelle partie.
func reset() -> void:
	steps.clear()
	current_step = -1
