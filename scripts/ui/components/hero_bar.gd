class_name HeroBar
extends RefCounted
## Portraits des héros du joueur (panneau à gauche) : un clic choisit le héros, son
## état (activé, en route, quête) en pastille ; la grille passe à la ligne et défile.

## L'écran principal.
var main: Main
var panel: HudPanel        # portraits des héros du joueur
var grid: HFlowContainer   # … leur grille (passe à la ligne, défile au-delà)
var _shown_count := -1     # héros montrés au dernier remplissage


func _init(m: Main) -> void:
	main = m


## Portraits des héros du joueur, en haut à gauche sous la barre du haut : une
## grille qui passe à la ligne selon la largeur du panneau et défile au-delà de
## sa hauteur (beaucoup de héros : agrandir le panneau ou choisir de petits portraits).
func build(parent: Control) -> void:
	panel = HudPanel.new()
	parent.add_child(panel)
	panel.build("heroes", "Vos héros", Vector2i(-1, -1), Vector2(10, main.TOP_H + 6), Vector2(216, 160), Vector2(150, 110))
	panel.changed.connect(main._on_panel_changed)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.body.add_child(sc)
	grid = HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(grid)


func fill() -> void:
	main._clear(grid)
	var mine: Array = main.game.heroes.filter(func(x): return x.fac == main.acting_house)
	if mine.size() != _shown_count:
		_shown_count = mine.size()
		fit()
	for h in mine:
		var act: bool = main.game.active_hero == h.id and main.game.hap > 0
		var shown: bool = main.sel_card.panel.visible and main.sel_card.kind == "hero" and main.sel_card.hero_id == h.id
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.94), 8, Vector4(4, 4, 4, 4), UITheme.GOLD if act or shown else UITheme.BORDER, 2 if act or shown else 1))
		grid.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		pc.add_child(v)
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.icon = Look.hero_tex(h)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(main.settings.portrait, main.settings.portrait)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s · Comb %d · PV %d/%d · à %s%s\nClic : sa fiche et ses actions." % [h.name, main.game.comb(h), h.pv, main.game.max_pv(h), main.game.provinces[h.prov].name, "\nACTIVÉ : %d action(s)" % main.game.hap if act else ""]
		b.pressed.connect(main._show_hero.bind(h.id))
		v.add_child(b)
		var pv := Widgets.nowrap(Widgets.label(("● %d act." % main.game.hap) if act else "PV %d/%d" % [h.pv, main.game.max_pv(h)], "MutedLabel", UITheme.GOLD_HI if act else Widgets.color_if(h.pv < main.game.max_pv(h), UITheme.DANGER)))
		pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_theme_font_size_override("font_size", 12)
		pv.custom_minimum_size = Vector2(main.settings.portrait, 0)
		v.add_child(pv)


## Le panneau des héros grandit pour montrer tous les portraits : d'abord en
## largeur (4 colonnes au plus), puis en hauteur, sans descendre sur la carte de
## la sélection quand elle est dessous ; au-delà, il défile. Il ne rapetisse pas tout seul.
func fit() -> void:
	var cell: float = main.settings.portrait + 8.0
	var vp := main.get_viewport_rect().size
	var want_cols := clampi(_shown_count, 1, 4)
	var want_w := want_cols * (cell + 6.0) + 32.0
	var ch: Vector2 = panel.chosen()
	if ch.x < want_w and want_w <= vp.x * 0.3:
		ch.x = want_w
	var cols := maxi(1, int((ch.x - 28.0 - 10.0 + 6.0) / (cell + 6.0)))
	var rows := ceili(maxf(1.0, _shown_count) / cols)
	var need := rows * (cell + 18.0) + (rows - 1) * 6.0 + 30.0 + 6.0 + 22.0
	var cap := vp.y * 0.5
	var hp: Vector2 = panel.position
	var cp: Vector2 = main.sel_card.panel.position
	if main.sel_card.panel.visible and cp.y > hp.y and cp.x < hp.x + ch.x and hp.x < cp.x + main.sel_card.panel.size.x:
		cap = minf(cap, maxf(cell + 18.0 + 58.0, cp.y - hp.y - 8.0))   # une rangée au moins
	if need > ch.y and ch.y < cap:
		ch.y = minf(need, cap)
	if ch != panel.chosen():
		panel.set_chosen(ch)
	panel.place()
