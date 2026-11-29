extends SceneTree
## Mesures de performance hors interface : tour d'IA, état réseau, boucles de dessin de la carte.
## godot --headless --path . --script res://tools/bench.gd

const Game = preload("res://scripts/game.gd")
const AI = preload("res://scripts/ai.gd")


func _us(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func _init() -> void:
	for s in [11, 22, 33]:
		var t = Game.new()
		t.setup({}, s)
		var ai_ms := 0.0
		var turns := 0
		var worst := 0.0
		while not t.over and turns < 200:
			var t0 := Time.get_ticks_usec()
			AI.play_turn(t, t.cur_pid())
			t.end_turn()
			var d := _us(t0)
			ai_ms += d
			worst = maxf(worst, d)
			turns += 1
			if turns % 25 == 0 or t.over:
				_state_stats(t, turns)
		print("seed %d : %d tours de maison, IA %.2f ms en moyenne, pire %.2f ms" % [s, turns, ai_ms / turns, worst])
		_draw_stats(t)
	quit()


func _state_stats(t, turns: int) -> void:
	var t0 := Time.get_ticks_usec()
	var st: Dictionary = t.to_state()
	var d_state := _us(t0)
	t0 = Time.get_ticks_usec()
	var raw := var_to_bytes(st)
	var d_bytes := _us(t0)
	t0 = Time.get_ticks_usec()
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var d_z := _us(t0)
	var logs_b := var_to_bytes(t.logs).size()
	# envoi réseau à un client déjà servi (main._net_push) : propriétaires seuls, 3 entrées nouvelles
	var c := st.duplicate()
	c.erase("logs")
	c["logs_add"] = t.logs.slice(0, 3)
	c.erase("provinces")
	c.erase("regions")
	c["owners"] = t.provinces.map(func(p): return p.owner)
	var zd := var_to_bytes(c).compress(FileAccess.COMPRESSION_ZSTD).size()
	print("  après %3d : état %6d o (dont journal %6d o, %d entrées), zstd %5d o, envoi avec 3 entrées nouvelles %5d o | to_state %.2f ms, var_to_bytes %.2f ms, zstd %.2f ms" % [
		turns, raw.size(), logs_b, t.logs.size(), z.size(), zd, d_state, d_bytes, d_z])


## Ce que map_view._draw et _draw_marks font à chaque dessin (hors appels de dessin).
func _draw_stats(t) -> void:
	var pid: String = t.order[0]
	var n := 50
	var t0 := Time.get_ticks_usec()
	for i in n:
		for p in t.provinces:
			for u in t.units_in(p.id):
				if t.ctrl(u.fac) == pid:
					t.move_reason(pid, [u.id], -1)
			t.heroes_in(p.id)
	var d_marks := _us(t0) / n
	t0 = Time.get_ticks_usec()
	for i in n:
		for p in t.provinces:
			if p.owner != "":
				t.hostile_in(p.id, t.ctrl(p.owner))
	var d_hostile := _us(t0) / n
	print("  carte : %d provinces, %d compagnies, %d héros | marques %.2f ms/dessin, hachures %.2f ms/dessin" % [
		t.provinces.size(), t.units.size(), t.heroes.size(), d_marks, d_hostile])
