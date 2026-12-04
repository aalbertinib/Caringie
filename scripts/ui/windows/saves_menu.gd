class_name SaveMenu extends WindowComponent
## Menu de chargement et sauvegarde : standalone (ouvert depuis n'importe quel endroit).
signal save_selected(file_name: String)
signal load_requested(file_name: String)

var _files := []          # liste des fichiers sauvegardés
var _dir: DirAccess       # accès au dossier des sauvegardes
var auto_reload := true   # rechargement automatique du listing


func _ready() -> void:
	_refresh_list.call_deferred()


func _create_structure() -> VBoxContainer:
	"""Conteneur avec une liste de fichiers et boutons d'action."""
	var vbox := VBoxContainer.new()
	vbox.theme_override_colors = {"body": {}}  # garde la thématique
	
	# Titre
	var title := Label.new()
	title.text = "Sauvegardes"
	vbox.add_child(title)
	
	# Liste scrollable
	var scroll := ScrollContainer.new()
	var list := VBoxContainer.new(margin_top=4, margin_bottom=4)
	scroll.content = list
	scroll.set_min_size(Vector2i(0, 200))
	vbox.add_child(scroll)
	
	# Boutons
	var h := HBoxContainer.new()
	h.add_spacer(true)
	
	var btn_load := Button.new()
	btn_load.text = "Charger"
	var btn_save := Button.new()
	btn_save.text = "Sauvegarder"
	var btn_refresh := Button.new()
	btn_refresh.text = "Actualiser"
	
	var v := VBoxContainer.new()
	v.add_child(btn_load)
	v.add_child(btn_refresh)
	v.add_child(btn_save)
	h.add_child(v)
	h.add_spacer(true)
	
	var btn_new := Button.new()
	btn_new.text = "Nouvelle partie"
	var btn_quit := Button.new()
	btn_quit.text = "Quitter"
	
	var v2 := VBoxContainer.new()
	v2.add_child(btn_new)
	v2.add_child(btn_quit)
	h.add_child(v2)
	
	# Quitter le salon
	var btn_leave := Button.new()
	btn_leave.text = "Revenir au menu"
	btn_leave.button_down.connect(func(): close())
	h.add_child(btn_leave)
	
	vbox.add_child(h)
	return vbox


func _refresh_list() -> void:
	"""Actualise la liste des sauvegardes."""
	if _dir == null:
		_dir = DirAccess.open("user://saves/")
		if _dir == null:
			return
		if not _dir.dir_list_deep():
			_files.clear()
			return
	
	_files.clear()
	_dir.list_dir_begin()
	var file_name := _dir.get_next()
	while file_name != "":
		if file_name.ends_with(".save"):
			_files.append(file_name)
		file_name = _dir.get_next()
	
	# Affichage (à implémenter dans fill)
	build_content()


func build_content() -> void:
	"""Construit l'affichage de la liste des fichiers."""
	var vbox := get_node_or_null("VBoxContainer")
	if vbox == null or _files.is_empty():
		return
	
	var list := vbox.get_node_or_null("ScrollContainer/VBoxContainer")
	if list == null:
		return
	
	list.clear()
	for f in _files:
		var label := Label.new()
		label.text = "[ " + str(f.ljust(30, " ")) + "]"
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.add_theme_font_size_override("font_size", 14)
		list.add_child(label)


func fill() -> void:
	"""Affiche les sauvegardes du dossier."""
	build_content()


## Charge un fichier depuis un chemin ou une donnée brute.
func load(file_name: String, data: PackedByteArray = PackedByteArray()) -> String:
	if file_name == "":
		return ""
	var err := _dir.change_dir("saves/")
	if err != OK:
		return "Impossible de changer le répertoire des sauvegardes."
	err = _dir.open(file_name)
	if err != OK:
		return "Impossible d'ouvrir le fichier de sauvegarde : " + file_name
	
	var stream := FileAccess.open(file_name, FileAccess.READ)
	var raw := stream.get_buffer(stream.get_available_bytes()) if stream != null else data
	
	stream.close()
	
	# Décompression ZSTD (si utilisé)
	var compressed_size := raw.size()
	var decompressed := raw.decompress(compressed_size, FileAccess.COMPRESSION_ZSTD)
	
	var state := bytes_to_var(decompressed) if decompressed.size() > 0 else {}
	if state is Dictionary:
		game.load_state(state)
		return file_name
	
	return "Impossible de restaurer l'état du jeu."


func save(file_name: String) -> String:
	if file_name == "":
		return ""
	var err := _dir.change_dir("saves/")
	if err != OK:
		return "Impossible de changer le répertoire des sauvegardes."
	
	var stream := FileAccess.open(file_name + ".save", FileAccess.WRITE)
	if stream == null:
		return "Impossible d'ouvrir le fichier de sauvegarde."
	
	stream.store_bytes(var_to_bytes(game.to_state()).compress(FileAccess.COMPRESSION_ZSTD))
	stream.flush()
	stream.close()
	
	# Mise à jour de la liste
	_refresh_list.call_deferred()
	return file_name


func new_game() -> void:
	"""Commence une nouvelle partie."""
	pass  # main.gd lance la partie depuis ce menu


func quit_game() -> void:
	"""Quitte la partie sans sauvegarde."""
	pass  # Déclenche l'écran de fin


func leave_lobby() -> void:
	"""Revenir au salon principal."""
	close()
