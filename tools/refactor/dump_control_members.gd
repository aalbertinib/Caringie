extends SceneTree
func _init():
	var names := {}
	for m in ClassDB.class_get_method_list("Control"): names[m.name] = 1
	for p in ClassDB.class_get_property_list("Control"): names[p.name] = 1
	for s in ClassDB.class_get_signal_list("Control"): names[s.name] = 1
	for c in ClassDB.class_get_integer_constant_list("Control"): names[c] = 1
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("\n".join(names.keys()))
	quit()
