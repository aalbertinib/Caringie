extends SceneTree
## Measures the cost of a main.gd _refresh() and of drawing the map, game in progress.
## godot --headless --path . --script res://tools/bench_ui.gd   (or without --headless)
func _init() -> void:
	_run.call_deferred()


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func _run() -> void:
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	m.windows.layout_io = false
	m.settings_io = false
	m.setup.house_btns["ceste"].button_pressed = true
	m.setup.pick_heroes = {"str": true, "cha": true}
	m.turns.ai_fast = true
	await m._start_game()
	for i in 12:
		AI.play_turn(m.game, m.acting_house)
		m.turns.ai_fast = true
		await m.turns.end_turn(true)
	m.popup_dlg.hide()
	m.game.popups.clear()
	await process_frame
	var n := 30
	var t0 := Time.get_ticks_usec()
	for i in n:
		m._refresh()
	print("_refresh : %.2f ms" % (_ms(t0) / n))
	for f in ["_fill_topbar", "_fill_hero_bar", "_fill_end", "_fill_ctx", "_fill_journal", "_fill_info", "_fill_inf", "_fill_away"]:
		if m.has_method(f):
			t0 = Time.get_ticks_usec()
			for i in n:
				m.call(f)
			print("  %s : %.2f ms" % [f, _ms(t0) / n])
	var frame := func(redraw: bool) -> float:
		var t := Time.get_ticks_usec()
		for i in n:
			if redraw:
				m.map.queue_redraw()
			await process_frame
		return _ms(t) / n
	var idle: float = await frame.call(false)
	var busy: float = await frame.call(true)
	print("image : %.2f ms au repos, %.2f ms avec map.queue_redraw()" % [idle, busy])
	var fps := func() -> int:
		var f0 := Engine.get_frames_drawn()
		await create_timer(2.0).timeout
		return (Engine.get_frames_drawn() - f0) / 2
	print("images dessinées/s : province choisie %d (sélection %d)" % [await fps.call(), m.map.selected])
	m.sel_prov = -1
	m.map.selected = -1
	m.map.reach = {}
	m.map._hi = {}
	m.feedback.turn_glow(false)
	print("images dessinées/s : rien de choisi %d" % await fps.call())
	print("noeuds : %d" % root.get_tree().get_node_count())
	quit()
