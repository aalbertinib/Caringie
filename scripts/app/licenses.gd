class_name Licenses
extends RefCounted
## Licence notices shown in the « Licences » window (Escape menu): the Alegreya font
## (SIL OFL 1.1, full text taken from assets/fonts/OFL.txt, exported with the game by the
## export presets' include_filter), then the Godot engine (MIT) and its third-party
## components, supplied by the engine itself. Display only.

const OFL := "res://assets/fonts/OFL.txt"


static func text() -> String:
	var t := PackedStringArray()
	t.append("Tir-Miedrollion : Rivalries utilise la police Alegreya et le moteur Godot. Leurs licences demandent que ces textes accompagnent le jeu.")
	t.append("")
	t.append("POLICE ALEGREYA — SIL Open Font License 1.1")
	t.append("")
	var ofl := FileAccess.get_file_as_string(OFL)
	t.append(ofl.strip_edges() if ofl != "" else "SIL Open Font License 1.1 : https://openfontlicense.org")
	t.append("")
	t.append("MOTEUR GODOT %s — licence MIT" % Engine.get_version_info().string)
	t.append("")
	t.append(Engine.get_license_text().strip_edges())
	t.append("")
	t.append("COMPOSANTS TIERS DE GODOT")
	t.append("")
	for c in Engine.get_copyright_info():
		for part in c.parts:
			t.append("%s : %s — %s" % [c.name, ", ".join(part.copyright), part.license])
	var lic := Engine.get_license_info()
	for k in lic:
		t.append("")
		t.append("[%s]" % k)
		t.append(str(lic[k]).strip_edges())
	return "\n".join(t) + "\n"
