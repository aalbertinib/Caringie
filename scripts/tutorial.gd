extends Control
## Tutoriel pas à pas, par-dessus une vraie partie : l'écran s'assombrit sauf
## autour de l'élément montré (cadre doré qui pulse), une fiche explique et
## propose Précédent / Suivant / Quitter. Une étape peut attendre un geste du
## joueur (wait) : elle passe d'elle-même quand il est fait. Les étapes viennent
## de main.gd (set_steps). La souris traverse le voile : on joue pendant le tutoriel.

const UI = preload("res://scripts/ui_theme.gd")
const Icons = preload("res://scripts/icons.gd")

signal finished(completed: bool)
signal step_changed(i: int)

var fx                       # Node (scripts/fx.gd)
var sfx                      # Node (scripts/sfx.gd)
var steps: Array = []        # [{t, b, target: Callable -> Rect2, wait: Callable -> bool, todo, enter: Callable}]
var idx := -1
var _hole := Rect2()
var _t := 0.0
var _done_at := -1.0         # étape à geste : moment où le geste a été fait
var _auto := true            # étape atteinte en avançant : le geste fait passe seul à la suivante
var _card: PanelContainer
var _title: Label
var _body: Label
var _todo: Label
var _prog: Label
var _prev: Button
var _next: Button
const CARD_W := 400.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # dans l'arbre : sans les marges, la taille resterait nulle
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_card = PanelContainer.new()
	restyle()
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	var v := VBoxContainer.new()
	_card.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_prog = Label.new()
	_prog.theme_type_variation = "SectionLabel"
	_prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_prog)
	var x := Button.new()
	x.icon = Icons.tex("close", 16, UI.MUTED)
	x.theme_type_variation = "FlatButton"
	x.tooltip_text = "Quitter le tutoriel (vous pourrez le relancer depuis le menu Échap ou les Paramètres)"
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func(): stop(false))
	top.add_child(x)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", UI.FS_H2)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_body = Label.new()
	_body.theme_type_variation = "BodyLabel"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_body)
	_todo = Label.new()
	_todo.theme_type_variation = "BodyLabel"
	_todo.add_theme_color_override("font_color", UI.GOLD_HI)
	_todo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_todo)
	var row := HBoxContainer.new()
	v.add_child(row)
	_prev = Button.new()
	_prev.text = "Précédent"
	_prev.icon = Icons.tex("prev", 16)
	_prev.focus_mode = Control.FOCUS_NONE
	_prev.pressed.connect(func(): go(idx - 1))
	row.add_child(_prev)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_next = Button.new()
	_next.theme_type_variation = "PrimaryButton"
	_next.focus_mode = Control.FOCUS_NONE
	_next.pressed.connect(func(): go(idx + 1))
	row.add_child(_next)
	# textes à retour : largeur connue dès le premier calcul, puis la fiche suit son contenu
	var text_w := CARD_W - 36.0   # marges gauche + droite de restyle()
	for l in [_title, _body, _todo]:
		l.custom_minimum_size.x = text_w
	UI.keep_fitted(_card, _place_card)


## Fond de la bulle, d'après la palette en cours (rappelé après un changement de thème).
func restyle() -> void:
	var sb := UI.box(Color(UI.SURFACE, 0.99), UI.R_CARD, Vector4(18, 14, 18, 14), UI.GOLD, 2)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 16
	_card.add_theme_stylebox_override("panel", sb)


func set_steps(s: Array) -> void:
	steps = s


func running() -> bool:
	return visible and idx >= 0


func start(at := 0) -> void:
	if steps.is_empty():
		return
	visible = true
	move_to_front()
	go(clampi(at, 0, steps.size() - 1))


## silent : arrêt le temps de reconstruire l'interface (thème), sans signal de fin.
func stop(completed: bool, silent := false) -> void:
	if not visible:
		return
	visible = false
	idx = -1
	if not silent:
		finished.emit(completed)


func go(i: int) -> void:
	if i >= steps.size():
		if sfx:
			sfx.play("victory")
		stop(true)
		return
	_auto = i > idx   # Précédent : une étape déjà faite attend « Suivant »
	idx = clampi(i, 0, steps.size() - 1)
	_done_at = -1.0
	var s: Dictionary = steps[idx]
	if s.has("enter"):
		s.enter.call()
	_prog.text = "TUTORIEL · ÉTAPE %d / %d" % [idx + 1, steps.size()]
	_title.text = s.t
	_body.text = s.b
	_todo.text = ("→ " + s.todo) if s.has("todo") else ""
	_todo.visible = s.has("todo")
	_todo.remove_theme_color_override("font_color")
	_todo.add_theme_color_override("font_color", UI.GOLD_HI)
	_prev.disabled = idx == 0
	_next.text = "Terminer" if idx == steps.size() - 1 else ("Passer" if s.has("wait") else "Suivant")
	_next.icon = Icons.tex("check" if idx == steps.size() - 1 else "next", 16, UI.GOLD_INK)
	if sfx:
		sfx.play("page")
	_update_hole()
	_card.reset_size()
	_place_card()
	if fx:
		fx.pop_in(_card, 0.96, 0.18)
	step_changed.emit(idx)


func _target() -> Rect2:
	if idx < 0 or idx >= steps.size():
		return Rect2()
	var s: Dictionary = steps[idx]
	if not s.has("target"):
		return Rect2()
	var r = s.target.call()
	return r if r is Rect2 else Rect2()


func _update_hole() -> void:
	var r := _target()
	_hole = r.grow(8.0) if r.has_area() else Rect2()


func _process(delta: float) -> void:
	if not running():
		return
	_t += delta
	var before := _hole
	_update_hole()
	if before != _hole:
		_place_card()
	var s: Dictionary = steps[idx]
	if s.has("wait") and _done_at < 0.0 and s.wait.call():
		_done_at = _t
		_todo.text = "✓ Bien joué !"
		_todo.add_theme_color_override("font_color", UI.SUCCESS)
		_next.text = "Terminer" if idx == steps.size() - 1 else "Suivant"
		if sfx and _auto:
			sfx.play("confirm")
	if _auto and _done_at >= 0.0 and _t - _done_at > 1.1:
		go(idx + 1)
	queue_redraw()


func _place_card() -> void:
	var vp := size
	var cs := _card.get_combined_minimum_size()
	cs.x = maxf(cs.x, CARD_W)
	var pos := (vp - cs) / 2.0
	if _hole.has_area():
		var h := _hole
		var gap := 18.0
		if h.end.x + gap + cs.x < vp.x - 10.0:
			pos = Vector2(h.end.x + gap, h.get_center().y - cs.y / 2.0)
		elif h.position.x - gap - cs.x > 10.0:
			pos = Vector2(h.position.x - gap - cs.x, h.get_center().y - cs.y / 2.0)
		elif h.end.y + gap + cs.y < vp.y - 10.0:
			pos = Vector2(h.get_center().x - cs.x / 2.0, h.end.y + gap)
		elif h.position.y - gap - cs.y > 10.0:
			pos = Vector2(h.get_center().x - cs.x / 2.0, h.position.y - gap - cs.y)
	pos.x = clampf(pos.x, 10.0, maxf(10.0, vp.x - cs.x - 10.0))
	pos.y = clampf(pos.y, 10.0, maxf(10.0, vp.y - cs.y - 10.0))
	_card.position = pos.round()


func _draw() -> void:
	if not running():
		return
	var dim := Color(0, 0, 0, 0.5)
	var vp := Rect2(Vector2.ZERO, size)
	if not _hole.has_area():
		draw_rect(vp, Color(0, 0, 0, 0.35))
		return
	var h := _hole.intersection(vp)
	draw_rect(Rect2(0, 0, vp.size.x, h.position.y), dim)
	draw_rect(Rect2(0, h.end.y, vp.size.x, vp.size.y - h.end.y), dim)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dim)
	draw_rect(Rect2(h.end.x, h.position.y, vp.size.x - h.end.x, h.size.y), dim)
	var a := 0.55 + 0.45 * sin(_t * 4.0)
	draw_rect(h.grow(2.0 + 2.0 * a), Color(UI.GOLD_HI, 0.35 * a), false, 6.0)
	draw_rect(h, Color(UI.GOLD, 0.9), false, 2.5)
