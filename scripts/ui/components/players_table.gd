class_name PlayersTable
extends RefCounted
## Players table, under the top bar: one chip per house in turn order
## (emblem, who plays it, Prestige, Resources), the house to play highlighted.

## The main screen.
var main: Main
var bar: HBoxContainer


func _init(m: Main) -> void:
	main = m


func build(parent: Control) -> void:
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", UITheme.SP_1)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.offset_top = main.TOP_H + 2.0


## One chip per house: its name, who plays it, whose turn it is (gold border, ▶), already played
## this turn (faded), disconnected player (in red). Click: its capital on the map.
func fill() -> void:
	if not is_instance_valid(bar) or main.game == null:
		return
	main._clear(bar)
	var cur: String = "" if main.game.over else main.game.cur_pid()
	for i in main.game.order.size():
		var pid: String = main.game.order[i]
		var now := pid == cur
		var done := not main.game.over and i < main.game.cur
		var who := main._seat_who(pid)
		var chip := PanelContainer.new()
		var sb := UITheme.box(Color(UITheme.SURFACE, 0.94), UITheme.R_CTRL, Vector4(10, 4, 10, 4), UITheme.GOLD_HI if now else UITheme.BORDER, 2 if now else 1)
		sb.border_width_left = 4
		sb.border_color = Look.col(pid) if not now else UITheme.GOLD_HI
		chip.add_theme_stylebox_override("panel", sb)
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.modulate.a = 0.62 if done else 1.0
		var Q: Dictionary = main.game.players[pid]
		chip.tooltip_text = "Ordre du tour : %d sur %d\n%s · %s\nPrestige %d · %d R · %s\n%s\nClic : sa capitale sur la carte" % [
			i + 1, main.game.order.size(), main.game.fname(pid), who[0], Q.pr, Q.r, Game.nb(main.game.owned_capitals(pid).size(), "capitale"),
			"Joue en ce moment" if now else ("A joué ce tour" if done else "Joue plus tard ce tour")]
		chip.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				var cap: int = main.game.capital_of(pid)
				if cap >= 0:
					main._select_prov(cap, true))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(v)
		var top := Widgets.nowrap(Widgets.label("%d %s%s" % [i + 1, "▶ " if now else "· ", main.game.fname(pid)], "BodyLabel", UITheme.GOLD_HI if now else main._fc(pid)))   # rank in turn order
		top.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITheme.SP_1)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		var ic := TextureRect.new()
		ic.texture = Icons.tex(who[1], 14, who[2])
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var nm: String = who[0]
		var wl := Widgets.nowrap(Widgets.label(nm if nm.length() <= 18 else nm.left(17) + "…", "MutedLabel", who[2]))
		wl.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(wl)
		bar.add_child(chip)
	# like the alerts: not during an order (map banner) nor under a centre window
	# solo: the top bar's Prestige figures and « Maison X joue… » say it already
	bar.visible = (main.net.in_game or main.is_mj) and main.mode == "" and main.open_center_window == "" and not (is_instance_valid(main.away_panel) and main.away_panel.visible)
	bar.reset_size()
	bar.offset_left = -bar.size.x / 2.0
	bar.offset_right = bar.size.x / 2.0
	if main.map:
		main.map.banner_y = bottom() - 2.0


## Top of what is placed under the players table (alerts, map banner).
func bottom() -> float:
	if is_instance_valid(bar) and bar.visible and main.hud_layer.visible:
		return main.TOP_H + 2.0 + bar.size.y + UITheme.SP_1
	return main.TOP_H + 2.0
