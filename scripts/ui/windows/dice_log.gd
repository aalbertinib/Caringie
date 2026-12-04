class_name DiceLog extends WindowComponent
## Journal des jets de dés : historique et affichage détaillé.
signal log_entry_added(entry: Dictionary)

var entries: Array[Dictionary] = []  # journal des entrées
var max_entries: int = 20             # maximum d'entrée conservée


func _create_structure() -> VBoxContainer:
	"""Conteneur pour l'historique du journal."""
	var vbox := VBoxContainer.new()
	var title := Label.new()
	title.text = "Journal"
	vbox.add_child(title)
	
	var content := ScrollContainer.new()
	var hscroll := HScrollContainer.new()
	hscroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	vscroll.content = HBoxContainer.new(margin_left=4)
	hscroll.content.add_child(vscroll)
	content.add_child(hscroll)
	
	return vbox


func add_entry(entry: Dictionary) -> void:
	"""Ajoute une entrée au journal."""
	if entries.size() >= max_entries:
		entries.pop_front()
	entries.append(entry)
	log_entry_added.emit(entry)


func fill(entries_array: Array[Dictionary] = []) -> void:
	"""Remplit le journal avec les entrées passées."""
	entries = entries_array.duplicate()
	for entry in entries:
		add_entry(entry)


func save_state() -> Dictionary:
	"""Sauvegarde l'état du composant."""
	return {"entries": entries}


func load_state(d: Dictionary) -> void:
	"""Restaure l'état depuis un dictionnaire."""
	entries = d.get("entries", [])
	for entry in entries:
		add_entry(entry)


func reset() -> void:
	"""Nettoie les ressources et prépare pour une nouvelle partie."""
	entries.clear()
