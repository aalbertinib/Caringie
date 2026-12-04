class_name StatsView extends WindowComponent
## Vue des statistiques de fin de partie : nombre d'actions, provinces conquises, etc.
signal stats_displayed

var _stats := {}          # {house -> {"actions": N, "provinces": N, ...}}


func _create_structure() -> VBoxContainer:
	"""Conteneur avec graphiques et tableaux de stats."""
	var vbox := VBoxContainer.new()
	
	var title := Label.new()
	title.text = "Statistiques"
	vbox.add_child(title)
	
	var content := VBoxContainer.new()
	vbox.add_child(content)
	
	return vbox


func fill(stats_data: Dictionary) -> void:
	"""Affiche les statistiques avec les données passées."""
	_stats = stats_data
	
	var content := get_node_or_null("VBoxContainer")
	if content == null:
		return
	
	content.clear()
	
	for house in _stats:
		var s = _stats[house]
		var box := VBoxContainer.new()
		box.add_child(Label.new(text=GameData.FACTIONS[house].n))
		
		var label_actions := Label.new(margin_left=2)
		label_actions.text = "Actions : " + str(s.get("actions", 0))
		box.add_child(label_actions)
		
		var label_provinces := Label.new(margin_left=2)
		label_provinces.text = "Provinces conquises : " + str(s.get("provinces", 0))
		box.add_child(label_provinces)
		
		content.add_child(box)


func build_stats() -> void:
	"""Construit les composants de statistiques."""
	pass


func close() -> void:
	"""Ferme la fenêtre et nettoie."""
	_stats.clear()
	super().close()


# --- Stats collection helpers ---

func record_action(house: String) -> void:
	"""Enregistre une action du joueur."""
	if not _stats.has(house):
		_stats[house] = {}
	_stats[house]["actions"] += 1


func record_province(house: String, province: int) -> void:
	"""Enregistre la conquête d'une province."""
	if not _stats.has(house):
		_stats[house] = {}
	_stats[house]["provinces"] += 1
