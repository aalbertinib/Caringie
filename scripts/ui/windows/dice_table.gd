class_name DiceTable extends WindowComponent
## Tableau du dé pour le journal : affichage des dés et résultats.
signal dice_rolled(results: Array[Dictionary])

var _rolls := []           # liste des derniers lancers de dé
const MAX_ROLLS := 6       # maximum d'historique dans la table

func _create_structure() -> VBoxContainer:
	"""Conteneur avec les jets de dés et historique."""
	var vbox := VBoxContainer.new()
	
	var title := Label.new()
	title.text = "Dés"
	vbox.add_child(title)
	
	var content := ScrollContainer.new()
	var hscroll := HScrollContainer.new()
	var vscroll := VScrollContainer.new()
	hscroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	vscroll.get_node_or_null("HBoxContainer").add_sibling(hscroll.content)
	vscroll.content = HBoxContainer.new(margin_left=4)  # première ligne de dé
	hscroll.content.add_child(vscroll)
	
	var d_container := vscroll.content as HBoxContainer
	d_container.sort_children(Vector2.UP, false)
	vscroll.get_node_or_null("HScrollBar").set_min_size(Vector2(0, 10))
	
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_child(hscroll)
	vbox.add_child(content)
	
	# Bouton lancer dé
	var btn_roll := Button.new()
	btn_roll.text = "Lancer"
	vbox.add_child(HSeparator.new())
	vbox.add_child(btn_roll)
	
	return vbox


## Lance un dé et affiche le résultat.
func roll_die() -> int:
	var dice := RandomNumberGenerator.new()
	var result := dice.randi_range(1, 6)
	_rolls.append({"value": result, "time": Time.get_unix_time_from_system()})
	
	if _rolls.size() > MAX_ROLLS:
		_rolls.pop_front()
	
	dice_rolled.emit(_rolls.duplicate())
	return result


func fill(roll_results: Array[Dictionary] = []) -> void:
	"""Remplit le tableau avec les résultats de dé."""
	var vbox := get_node_or_null("VBoxContainer")
	if vbox == null:
		return
	
	var hscroll := vbox.get_node_or_null("ScrollContainer/HBoxContainer")
	if hscroll == null:
		return
	
	hscroll.clear()
	
	for roll in _rolls:
		var result := roll["value"]
		var die := Panel.new()
		# Afficher un chiffre ou icône pour le résultat de dé (implémentation à compléter)
		die.add_theme_constant_override("cornerRadiusTopLeft", 6)
		hscroll.get_node_or_null("VBoxContainer").add_child(die)


func save_state() -> Dictionary:
	"""Sauvegarde l'état du composant."""
	return {"rolls": _rolls}


func load_state(d: Dictionary) -> void:
	"""Restaure l'état depuis un dictionnaire."""
	_rolls = d.get("rolls", [])


## Nettoie les ressources et prépare le pour une nouvelle partie.
func reset() -> void:
	_rolls.clear()


# --- Debug/Testing ---

static func mock_roll(seed: int = 42) -> int:
	"""Lance un dé avec une graine fixe (pour les tests)."""
	var rng := RandomNumberGenerator.new()
	rng.seed srand(seed)
	return rng.randi_range(1, 6)
