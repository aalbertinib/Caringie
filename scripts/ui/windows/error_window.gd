class_name ErrorWindow
extends RefCounted
## Window opened when a script or engine error is logged (CrashReport.watch): what went wrong,
## where, the call stack, and buttons to copy it or export a report for the developer.

var main: Main
var dlg: AcceptDialog
var _text: TextEdit
var _head: Label
var _muted := false   # « Ne plus afficher » for this session


func _init(m: Main) -> void:
	main = m


func build() -> void:
	dlg = AcceptDialog.new()
	dlg.title = "Erreur du jeu"
	dlg.ok_button_text = "Fermer"
	dlg.get_ok_button().theme_type_variation = "FlatButton"
	dlg.min_size = Vector2i(640, 0)
	dlg.exclusive = false   # may open over another dialog (crash notice, quit)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	_head = Widgets.label("", "BodyLabel")
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_head.custom_minimum_size.x = 600
	v.add_child(_head)
	_text = TextEdit.new()
	_text.editable = false
	_text.custom_minimum_size = Vector2(600, 220)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(_text)
	dlg.add_child(v)
	dlg.add_button("Copier", false, "copy")
	dlg.add_button("Exporter un rapport", false, "export").theme_type_variation = "PrimaryButton"
	dlg.add_button("Ne plus afficher", false, "mute").theme_type_variation = "FlatButton"
	dlg.custom_action.connect(_on_action)
	main.overlay_root.add_child(dlg)


## Main polls this; opens once per new batch of errors.
func check() -> void:
	var w := CrashReport.watch
	if w == null or not w.fresh():
		return
	CrashReport.note("erreur (%d au total)" % w.count())
	if _muted or DisplayServer.get_name() == "headless":
		return
	if dlg == null:
		build()
	var n := w.count()
	_head.text = "Une erreur s'est produite (%d depuis le lancement). Vous pouvez continuer, mais la partie peut se comporter bizarrement. « Exporter un rapport » prépare un fichier à envoyer au développeur." % n
	_text.text = details()
	if not dlg.visible:
		dlg.popup_centered(Vector2i(640, 0))


func details() -> String:
	var r := CrashReport.watch.recent()
	r.reverse()   # newest first
	return "Version %s · %s %s\n\n%s" % [Version.current(), OS.get_name(), OS.get_version_alias(), "\n\n".join(r)]


func _on_action(what: StringName) -> void:
	match what:
		"copy":
			main.copy_text(details(), "Erreur copiée.")
		"export":
			var zip := CrashReport.export_now()
			if zip == "":
				main.snack("Rapport impossible à écrire.", "warn")
				return
			main.snack("Rapport prêt : %s" % zip.get_file(), "ok")
			CrashReport.open_folder(zip)
		"mute":
			_muted = true
			dlg.hide()
