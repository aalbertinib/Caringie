extends SceneTree
## Écrit les mentions de licence à joindre aux archives publiées : Godot (MIT),
## ses composants tiers, et la police Alegreya (SIL OFL). Lancé par le workflow
## de publication :
##   godot --headless --path . --script res://scripts/licenses.gd -- --out=CHEMIN
## Sans --out, le texte part sur la sortie standard.


func _init() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var t := PackedStringArray()
	t.append("Caringie — mentions de licence des composants tiers")
	t.append("=".repeat(52))
	t.append("")
	t.append("Police Alegreya : SIL Open Font License 1.1, texte complet dans Alegreya-OFL.txt.")
	t.append("")
	t.append("Moteur Godot %s" % Engine.get_version_info().string)
	t.append("-".repeat(52))
	t.append(Engine.get_license_text())
	t.append("")
	t.append("Composants tiers inclus dans Godot")
	t.append("-".repeat(52))
	for c in Engine.get_copyright_info():
		for part in c.parts:
			t.append("%s : %s — %s" % [c.name, ", ".join(part.copyright), part.license])
	t.append("")
	t.append("Textes des licences")
	t.append("-".repeat(52))
	var lic := Engine.get_license_info()
	for k in lic:
		t.append("")
		t.append("[%s]" % k)
		t.append(lic[k])
	var text := "\n".join(t) + "\n"
	if out == "":
		print(text)
	else:
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null:
			printerr("licenses.gd : impossible d'écrire %s" % out)
			quit(1)
			return
		f.store_string(text)
	quit(0)
