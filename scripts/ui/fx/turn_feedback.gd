class_name TurnFeedback
extends RefCounted
## Visual and sound feedback of what changed in the game: marching figures, bursts,
## floating resource numbers, the camera following other houses, turn voices, banners
## and the breathing end-of-turn button.

## Voice (assets/sounds) at the start of a house's turn: one at random, or none; never
## the same twice in a row, at most one every VOICE_GAP house turns (all houses
## together). Draw derived from the game id and the turn rank:
## online, every screen hears the same voice at the same moment, with no network message.
const VOICE_FILES := [
	"res://assets/sounds/voix_1.wav", "res://assets/sounds/voix_2.wav", "res://assets/sounds/voix_3.wav",
	"res://assets/sounds/abattez_citadelle.wav",
]
const VOICE_GAP := 2
const FOLLOW_ZOOM := 2.4   # the camera follows another house's action (follow) at least this close

## The main screen.
var main: Main

var seen := {}           # last state seen by update: positions, owners, resources
var followed := false    # follow moved the camera since the caller last cleared it
var cue_top = null       # most recent journal entry already handled by log_cues
var voices: Array = []   # VOICE_FILES, loaded on first use
var voice_n := -1        # last house turn already handled
var glow: Tween          # the end-of-turn button breathing (turn_glow)
var turn_banner: PanelContainer


func _init(m: Main) -> void:
	main = m


## Compares the game with what was shown at the last refresh: marching figures,
## bursts for conquests and losses, floating resource numbers.
## Works for everything that changes the game (its orders, the computer, the online host).
func update() -> void:
	var P: Dictionary = main.game.players[main.acting_house]
	var now := {"u": {}, "h": {}, "own": [], "r": P.r, "pr": P.pr, "me": main.acting_house, "cur": "" if main.game.over else main.game.cur_pid()}
	for u in main.game.units:
		now.u[u.id] = [u.prov, u.fac, u.type]
	for h in main.game.heroes:
		now.h[h.id] = h.prov
	for p in main.game.provinces:
		now.own.append(p.owner)
	var old := seen
	seen = now
	if old.is_empty() or old.me != main.acting_house or main.turns.ai_fast or main.map == null or old.own.size() != now.own.size():
		return
	var others: bool = old.get("cur", "") != main.acting_house
	var quiet: bool = others and main.settings.ai_pause <= 0.0
	main.map.travel_k = pace_k() if others else 1.0
	main.map.anim = main.settings.anim and not quiet
	var moves := 0
	var spots := {}   # provinces where something happened
	for id in now.u:
		if not old.u.has(id):
			spots[now.u[id][0]] = true
		elif old.u[id][0] != now.u[id][0]:
			spots[old.u[id][0]] = true
			spots[now.u[id][0]] = true
			if moves < 16:
				main.map.travel(old.u[id][0], now.u[id][0], Look.unit_tex(now.u[id][1], now.u[id][2]), Look.col(now.u[id][1]), false, main.game.ctrl(now.u[id][1]))
				moves += 1
	for id in now.h:
		if old.h.has(id) and old.h[id] != now.h[id]:
			var h: Dictionary = main.game.hero(id)
			main.map.travel(old.h[id], now.h[id], Look.hero_tex(h), Look.col(h.fac), true)
			spots[old.h[id]] = true
			spots[now.h[id]] = true
			moves += 1
	main.map.chosen = {}
	if moves > 0 and not quiet:
		main.sfx.play("march")
	var lost: Array = old.u.keys().filter(func(id): return not now.u.has(id))
	for id in lost:
		spots[old.u[id][0]] = true
	for id in lost.slice(0, 8):
		main.map.burst(old.u[id][0], UITheme.DANGER)
	var taken := false
	for i in now.own.size():
		if old.own[i] != now.own[i]:
			main.map.burst(i, Look.col(now.own[i]) if now.own[i] != "" else UITheme.GOLD, true)
			spots[i] = true
			taken = true
	main.map.anim = main.settings.anim
	if others and not quiet:
		follow(spots)
	if taken and not quiet:
		main.sfx.play("conquest")
	stat_delta("r", now.r - old.r, " R")
	stat_delta("pr", now.pr - old.pr, " Prestige")


## Another house acted (computer, other player): the camera glides to where it happened.
func follow(spots: Dictionary) -> void:
	if spots.is_empty() or not main.settings.follow_others:
		return
	main.sync_view_offset()
	main.map.follow(spots.keys(), FOLLOW_ZOOM, pace_glide())
	followed = true


## Pace of the other houses (settings.ai_pause, « Lent » … « Instantané »): camera glide (s), march speed factor.
func pace_glide() -> float:
	return clampf(main.settings.ai_pause, 0.35, 1.0)


## March speed factor for the other houses' turns.
func pace_k() -> float:
	return clampf(main.settings.ai_pause / 0.7, 0.5, 1.5)


## New combats in the journal (the same on every screen: the host sends it to all): sound
## and burst on the map for everyone, not only the houses involved.
func log_cues() -> void:
	var top = main.game.logs[0] if not main.game.logs.is_empty() else null
	var old = cue_top
	cue_top = top
	if old == null or top == null or old == top or main.turns.ai_fast or main.map == null or (main.turns.ai_running and main.settings.ai_pause <= 0.0):
		return
	var fresh := []
	for l in main.game.logs:
		if l == old:
			break
		fresh.append(l)
		if fresh.size() > 40:
			return   # journal sent back in full (resume): nothing to replay
	var loud := false
	for l in fresh:
		if l.k in ["battle", "duel"] and l.p >= 0:
			main.map.burst(l.p, UITheme.DANGER, l.k == "battle")
			loud = true
	if loud:
		main.sfx.play("battle")


## A resource changed: its figure pulses and the difference floats under the top bar.
func stat_delta(key: String, d: int, suffix: String) -> void:
	if d == 0 or not main.top_bar.stat_vals.has(key):
		return
	var l: Label = main.top_bar.stat_vals[key][0]
	if l.size.x < 2.0:
		return   # top bar not laid out yet (first frames)
	var col := UITheme.SUCCESS if d > 0 else UITheme.DANGER
	# under the top bar, drifting down: rising would cover the figure it reports
	var at := Vector2(l.get_global_position().x + l.size.x / 2.0, main.TOP_H + 18.0)   # before the pulse (scale)
	at.x = maxf(at.x, main.map_safe().position.x + 48.0)   # over the map, not on a pinned column's title bar
	main.fx.pulse(l, 1.3, col)
	var rk := "R" if key == "r" else "Prestige"
	main.fx.float_text(at, "%+d%s" % [d, suffix], col, UITheme.FS_H3, Icons.tex(Icons.RES[rk][0], 20, Icons.res_col(rk)), 26.0)
	if key == "r":
		main.sfx.play("coin", 1.0 if d < 0 else 1.12)


## Voice drawn for house turn n (-1: none), replaying the draw from turn 0 so every screen agrees.
func voice_at(n: int) -> int:
	var last := -1
	var last_n := -VOICE_GAP
	var v := -1
	for i in n + 1:
		v = -1
		if i - last_n >= VOICE_GAP:
			var r := RandomNumberGenerator.new()
			r.seed = hash("%s/%d" % [main.game_id, i])
			var opts := [-1]
			for k in VOICE_FILES.size():
				if k != last:
					opts.append(k)
			v = opts[r.randi_range(0, opts.size() - 1)]
			if v >= 0:
				last = v
				last_n = i
	return v


## Plays the voice of the current house turn, once.
func maybe_voice() -> void:
	if main.game == null or main.game.over or not main.settings.voices:
		return
	var n: int = (main.game.turn - 1) * main.game.order.size() + main.game.cur
	if n <= voice_n:
		return
	voice_n = n
	var v := voice_at(n)
	if v < 0:
		return
	if voices.is_empty():
		for f in VOICE_FILES:
			voices.append(load(f))
	main.sfx.play_voice(voices[v])


## « À vous de jouer »: in the top bar only (sound + pulse of the house name and
## the status line), with no banner covering the map.
func turn_cue() -> void:
	main.sfx.play("turn")
	main.fx.pulse(main.top_bar.house_lbl, 1.25, main.faction_color(main.acting_house))
	main.fx.pulse(main.top_bar.whose_lbl, 1.4, UITheme.SUCCESS)


## Large banner at the top centre: victory, defeat…
func banner(text: String, sub: String, col: Color, sound := "turn") -> void:
	if is_instance_valid(turn_banner):
		turn_banner.queue_free()
	var pc := PanelContainer.new()
	var sb := UITheme.box(Color(UITheme.BG, 0.94), 10, Vector4(36, 12, 36, 14), col, 2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 18
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	var t := Widgets.nowrap(Widgets.label(text, "TitleLabel", col))
	t.add_theme_font_size_override("font_size", UITheme.FS_H1 + 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var s := Widgets.nowrap(Widgets.label(sub, "MutedLabel", UITheme.TEXT))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	main.overlay_root.add_child(pc)
	main.overlay_root.move_child(pc, 0)   # under the menu, the tutorial and the short banner
	pc.reset_size()
	var vp := main.get_viewport_rect().size
	pc.position = Vector2(roundf((vp.x - pc.size.x) / 2.0), main.TOP_H + 40.0)
	turn_banner = pc
	main.sfx.play(sound)
	if not main.settings.anim:
		main.get_tree().create_timer(1.6).timeout.connect(func(): if is_instance_valid(pc): pc.queue_free())
		return
	var y := pc.position.y
	pc.modulate.a = 0.0
	pc.position.y = y - 24.0
	var tw := pc.create_tween()
	tw.set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "modulate:a", 1.0, 0.25)
	tw.tween_property(pc, "position:y", y, 0.35)
	tw.chain().tween_interval(1.3)
	tw.chain().tween_property(pc, "modulate:a", 0.0, 0.4)
	tw.chain().tween_callback(pc.queue_free)


## The end-of-turn button breathes when nothing is left to play.
func turn_glow(on: bool) -> void:
	if on and main.settings.anim:
		if glow and glow.is_valid():
			return
		glow = main.turn_btn.create_tween().set_loops()
		glow.tween_property(main.turn_btn, "self_modulate", Color(1.25, 1.18, 1.0), 0.7).set_trans(Tween.TRANS_SINE)
		glow.tween_property(main.turn_btn, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)
	else:
		if glow and glow.is_valid():
			glow.kill()
		glow = null
		if is_instance_valid(main.turn_btn):
			main.turn_btn.self_modulate = Color.WHITE
