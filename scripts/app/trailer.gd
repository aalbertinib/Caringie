class_name Trailer
extends Node
## Vidéos de présentation, enregistrées par le Movie Maker de Godot (images à pas fixe :
## le rendu ne dépend pas de la vitesse de la machine) :
##   godot --path . --write-movie build/video/rec-bande.avi --fixed-fps 30 -- --trailer=bande
##   godot --path . --write-movie build/video/rec-demo.avi --fixed-fps 30 -- --trailer=demo
## « bande » : bande-annonce (plans courts, carte sans interface, quelques plans de l'interface) ;
## « demo » : présentation légendée d'un tour de jeu. Musique et montage final :
## tools/trailer/make_videos.sh. Affichage seulement : pilote main.gd comme --shot ;
## rien n'est lu ni écrit dans user://.
##
## Les maisons jouent par l'IA, qui tire ses hasards de game.rng : un tour peut être joué
## hors champ, repris (état et rng remis), puis rejoué devant la caméra déjà en place.
const SEED := 4242
const HOUSE := "ceste"

var m: Main   # écran principal piloté
var layer: CanvasLayer
var snap: TextureRect      # image figée du plan précédent (fondu enchaîné)
var veil: ColorRect
var card_box: Control
var title_lbl: Label
var sub_lbl: Label
var small_lbl: Label
var lt_box: VBoxContainer  # légende du bas
var lt_lbl: Label
var _lt_tw: Tween
var _drift_tw: Tween
var _ui_on := true


func _init(main: Main) -> void:
	m = main
	name = "Trailer"


func run(kind: String) -> void:
	seed(SEED)
	m.layout_io = false
	m.settings.anim = true
	m.settings.voices = true
	m.settings.first_steps = false
	m.settings.tutorial_ask = false
	m.settings.confirm_end = false
	m.settings.follow_sel = true
	m.settings.toast = 4.0
	m._set_cfg("scale_mode", "fit")   # canevas 1600×900 agrandi à la taille de la vidéo
	_build_overlay()
	await _frames(2)
	if kind == "demo":
		await _demo()
	else:
		await _bande()
	print("trailer %s : fini à %.2f s" % [kind, _now()])
	get_tree().quit()


# --- Bande-annonce ------------------------------------------------------------

func _bande() -> void:
	veil.color.a = 1.0   # la mise en place reste cachée ; coupée au montage (TRIM)
	m.setup.pick_house = HOUSE
	m.setup.pick_heroes = {"str": true, "cha": true}
	m.setup.house_btns[HOUSE].button_pressed = true
	m.settings.ai_pause = 0.0
	m.ai_fast = true
	m._start_game()
	await _until(func(): return m.game != null and m.game.is_human_turn() and not m.ai_running)
	m.game.humans[m.acting_house] = false   # toutes les maisons jouées par l'ordinateur
	_fast_turns(4)
	_ui(false)
	await _frames(2)
	print("TRIM %.3f" % _now())
	veil.color.a = 0.0

	# 1 · ouverture : une bataille, en gros plan, sans interface
	await _film(["battle"], 2.8, 3.4, "Le trône d'Almyr est vacant.")
	# 2 · une marche, une conquête
	await _film(["conquest"], 2.3, 3.0, "Cinq maisons le réclament.")
	await _film(["battle", "conquest"], 2.6, 2.4)
	# 3 · l'interface : ordres et portée d'un déplacement
	_fast_turns(1)
	_to_me()
	_cut()
	_ui(true)
	await _move_preview(3.4, "Recrutez. Marchez. Conquérez.")
	# 4 · bataille : choix des compagnies
	_cut()
	await _battle_pick(3.0, "Une bataille, un D10.")
	# 5 · la carte entière, qui dérive
	_fast_turns(3)
	_cut()
	_ui(false)
	_at_point(Vector2(MapData.SIZE) / 2.0, 1.3)
	_drift(1.12, Vector2(-60, 20), 4.2)
	_lower("Douze capitales à prendre.", 3.4)
	await _wait(4.0)
	# 6 · héros, Influence
	_cut()
	_ui(true)
	m._show_hero(_my_hero())
	_lower("Des héros : duels, quêtes, Éther.", 2.6)
	await _wait(3.0)
	_cut()
	m._open_pop("inf")
	_lower("Ralliez les maisons neutres.", 2.6)
	await _wait(3.0)
	m._close_pop()
	m._cancel_mode()
	# 7 · montée : plans courts, coupés net
	_fast_turns(3)
	_ui(false)
	for z in [3.0, 2.2, 2.7, 3.3]:
		await _film(["battle", "conquest"], z, 1.5, "", false)
	# 8 · statistiques
	_cut()
	_ui(true)
	m._open_pop("stats")
	_lower("Seul contre l'ordinateur, ou en ligne.", 2.4)
	await _wait(2.8)
	m._close_pop()
	# 9 · apogée : une dernière conquête, puis la victoire
	_ui(false)
	await _film(["conquest"], 3.2, 2.0, "", false)
	_cut()
	_ui(true)
	m.popup_dlg.hide()
	m.game._win(m.acting_house, "%s monte sur le trône d'Almyr." % m.game.fname(m.acting_house))
	m._refresh()
	await _wait(3.2)
	# 10 · titre, court, sur la carte
	_cut(0.5)
	m._close_pop()
	_ui(false)
	_at_point(Vector2(MapData.SIZE) / 2.0, 1.35)
	_drift(1.06, Vector2(30, 0), 5.0)
	_title("Caringie", "le trône vacant d'Almyr", "Stratégie au tour par tour · seul ou en ligne · prototype")
	await _fade(card_box, 1.0, 0.6)
	await _wait(4.2)
	print("FIN %.3f" % _now())


# --- Présentation -------------------------------------------------------------

func _demo() -> void:
	m.settings.ai_pause = 0.6
	print("TRIM 0.000")
	_chapter("Caringie · présentation du jeu")
	await _wait(1.2)
	_lower("Choisissez votre maison : cinq maisons jouables.", 3.6)
	for pid in ["pertuisane", "contus", "framee", HOUSE]:
		m.setup.house_btns[pid].button_pressed = true
		await _wait(0.9)
	await _wait(0.6)
	_lower("Puis deux héros, de profils différents.", 3.0)
	await _wait(0.8)
	m.hero_cbs["str"].button_pressed = true
	await _wait(0.8)
	m.hero_cbs["cha"].button_pressed = true
	await _wait(1.8)
	# dés de l'ordre du tour
	_cut()
	m.dice_test = true
	m.settings.dice = "auto"
	m._start_game()
	_chapter("L'ordre du tour")
	_lower("Chaque maison lance un dé : la plus haute commence.", 4.0)
	await _until(func(): return m.dice_table.is_open())
	await _until(func(): return m.dice_table._done)
	await _wait(2.0)
	m.dice_table.close(true)
	_lower("Les maisons sans joueur sont jouées par l'ordinateur.", 3.0)
	await _until(func(): return m.game != null and m.game.is_human_turn() and not m.ai_running)
	m.popup_dlg.hide()
	m.game.popups.clear()
	m._refresh()
	# la carte, sans interface
	_cut()
	_ui(false)
	_chapter("La carte d'Almyr")
	_at_point(Vector2(MapData.SIZE) / 2.0, 1.3)
	_drift(1.15, Vector2(40, -20), 5.0)
	_lower("Douze régions, douze capitales. La vôtre porte vos couleurs.", 4.4)
	await _wait(5.0)
	var cap: int = m._my_capital()
	_cut()
	_at(cap, 2.6)
	_drift(1.05, Vector2(-20, 0), 3.5)
	_lower("Vos compagnies et vos héros, dans votre capitale.", 3.2)
	await _wait(3.5)
	# l'interface
	_cut()
	_ui(true)
	_chapter("Votre tour")
	m._select_prov(cap, true)
	_lower("Cliquez une province : ses troupes, vos ordres.", 3.6)
	await _wait(4.0)
	var rec := ""
	for t in ["dhuir", "arch", "levee"]:
		if m.game.recruit_reason(m.acting_house, cap, t) == "":
			rec = t
			break
	_lower("Recrutez avec vos Richesses : chaque ordre coûte une Action.", 3.6)
	await _wait(1.0)
	if rec != "":
		m._act("recruit", [cap, rec])
	await _wait(3.0)
	var dest := await _move_preview(3.4, "La carte montre jusqu'où vos compagnies marchent.")
	if dest >= 0:
		m._on_province(dest)
		_lower("Une province libre est conquise en y entrant.", 3.0)
		await _wait(3.2)
	m._cancel_mode()
	_cut()
	_chapter("Batailles")
	await _battle_pick(5.0, "Choisissez vos compagnies ; le défenseur engage les siennes.")
	_cut()
	_ui(false)
	var bp := _next(["battle"])
	if bp >= 0:
		_lower("D10 + Attaque − Défense : repli, statu quo ou déroute.", 4.0)
		await _film_at(bp, 2.8, 3.6)
	_cut()
	_ui(true)
	_chapter("Héros")
	m._show_hero(_my_hero())
	_lower("Vos héros gagnent de l'Influence, se battent en duel, partent en quête.", 4.6)
	await _wait(5.0)
	_cut()
	_chapter("Influence")
	m._open_pop("inf")
	_lower("Palier 5 : une maison neutre s'allie. Palier 10 : elle vous rejoint.", 4.6)
	await _wait(5.0)
	m._close_pop()
	_cut()
	m.rules_win.open("Bataille")
	_lower("Toutes les règles sont dans le jeu, avec une recherche.", 3.6)
	await _wait(4.0)
	m._close_pop()
	m._cancel_mode()
	m.sel_units.clear()
	# fin du tour : les autres maisons jouent, la caméra les suit
	_cut()
	_ui(false)
	_chapter("Les autres maisons jouent")
	m.game.humans[m.acting_house] = false
	m.game.end_turn()
	_sync()
	for i in 4:
		await _film(["battle", "conquest", "move"], [2.2, 2.6, 2.0, 2.8][i], 2.4, "", false, 6)
	# plus tard
	_fast_turns(6)
	_cut()
	_ui(true)
	_chapter("Quelques tours plus tard")
	m._open_pop("stats")
	_lower("Richesses, Prestige, territoire, batailles : tour par tour.", 4.4)
	await _wait(5.0)
	m._close_pop()
	_cut()
	_ui(false)
	_at_point(Vector2(MapData.SIZE) / 2.0, 1.3)
	_drift(1.1, Vector2(0, 30), 6.0)
	_chapter("Victoire")
	_lower("Tenez 7 capitales sur 12 : victoire immédiate.", 3.0)
	await _wait(3.0)
	_lower("Sinon, au tour 20, le plus haut Prestige monte sur le trône.", 3.2)
	await _wait(3.4)
	_cut()
	_ui(true)
	m.popup_dlg.hide()
	m.game._win(m.acting_house, "%s monte sur le trône d'Almyr." % m.game.fname(m.acting_house))
	m._refresh()
	_lower("Seul contre l'ordinateur, ou en ligne avec un lien d'invitation.", 3.6)
	await _wait(4.0)
	_cut(0.5)
	m._close_pop()
	_ui(false)
	_at_point(Vector2(MapData.SIZE) / 2.0, 1.35)
	_drift(1.05, Vector2(30, 0), 5.0)
	_title("Caringie", "le trône vacant d'Almyr", "Stratégie au tour par tour · seul ou en ligne · prototype")
	await _fade(card_box, 1.0, 0.6)
	await _wait(4.0)
	print("FIN %.3f" % _now())


# --- Plans --------------------------------------------------------------------

## Cherche (hors champ) le prochain tour de maison où se passe l'un de `kinds`, coupe
## sur la province, puis le rejoue à l'écran.
func _film(kinds: Array, z: float, hold: float, label := "", soft := true, limit := 80) -> void:
	var p := _next(kinds, limit)
	if p < 0:
		return
	_cut(0.3 if soft else 0.0)
	if label != "":
		_lower(label, hold - 0.4)
	await _film_at(p, z, hold)


func _film_at(p: int, z: float, hold: float) -> void:
	_at(p, z, Vector2(randf_range(-60, 60), randf_range(-30, 30)))
	_drift(1.07, Vector2(randf_range(-50, 50), randf_range(-25, 25)), hold + 0.2)
	await _wait(0.45)
	_play_house()
	await _wait(hold - 0.45)


## Joue la maison courante à l'écran (marches, éclats, secousses de main.gd).
func _play_house() -> void:
	var game = m.game
	var pid: String = game.cur_pid()
	var before: Dictionary = m._snapshot()
	AI.play_turn(game, pid)
	var touched: Dictionary = m._touched(before)
	game.end_turn()
	game.popups = game.popups.filter(func(p): return not m.MODAL_KINDS.has(p.kind))
	m.map.flash = {}
	for p in touched:
		m.map.flash[p] = Look.col(pid)
	m._refresh()


## Joue hors champ jusqu'au tour de maison où l'un de `kinds` arrive ; remet l'état au
## début de ce tour (rng compris) et rend la province, ou -1.
func _next(kinds: Array, limit := 80) -> int:
	var game = m.game
	for i in limit:
		if game.over:
			break
		var s: Dictionary = game.to_state()
		var r: int = game.rng.state
		var top = game.logs[0] if not game.logs.is_empty() else null
		AI.play_turn(game, game.cur_pid())
		var hit := -1
		for l in game.logs:
			if top != null and l == top:
				break
			if l.k in kinds and l.p >= 0:
				hit = l.p
		if hit >= 0:
			game.load_state(s)
			game.rng.state = r
			_sync()
			return hit
		game.end_turn()
	_sync()
	return -1


## Hors champ, jusqu'au tour de votre maison (ses ordres deviennent possibles).
func _to_me() -> void:
	var game = m.game
	var guard := 0
	while not game.over and game.cur_pid() != m.acting_house and guard < 20:
		guard += 1
		AI.play_turn(game, game.cur_pid())
		game.end_turn()
	_sync()


## Tours de table joués hors champ.
func _fast_turns(n: int) -> void:
	var game = m.game
	var stop: int = game.turn + n
	var guard := 0
	while not game.over and game.turn < stop and guard < 400:
		guard += 1
		AI.play_turn(game, game.cur_pid())
		game.end_turn()
	_sync()


## L'affichage remis à l'état présent sans rien rejouer (ni marche ni éclat).
func _sync() -> void:
	m.game.popups.clear()
	m.popup_dlg.hide()
	m.map.flash = {}
	m.ai_fast = true
	m._refresh()
	m.ai_fast = false
	m._refresh()


## Aperçu d'un déplacement depuis une province à moi : portée et chemin ; rend une
## province libre atteignable (ou -1), le mode déplacement laissé ouvert.
func _move_preview(hold: float, label: String) -> int:
	var game = m.game
	var from := -1
	for u in game.units:
		if game.ctrl(u.fac) == m.acting_house and game.move_reason(m.acting_house, [u.id], -1) == "":
			from = u.prov
			break
	if from < 0:
		return -1
	m._select_prov(from, true)
	m.sel_units.clear()
	for u in game.units_in(from):
		if game.ctrl(u.fac) == m.acting_house and m.sel_units.size() < 2 and game.move_reason(m.acting_house, [u.id], -1) == "":
			m.sel_units[u.id] = true
	m._begin_move()
	m.map._compute_paths()
	var far := -1
	for p in m.map._dist:
		if far < 0 or m.map._dist[p] > m.map._dist[far]:
			far = p
	m.map.hover = far
	m.map.queue_redraw()
	_lower(label, hold - 0.4)
	await _wait(hold)
	for p in m.map.reach.keys():
		if p != from and game.provinces[p].owner != m.acting_house and game.units_in(p).is_empty():
			m.map.hover = p
			m.map.queue_redraw()
			return p
	return -1


## Fenêtre de bataille (choix des compagnies) sur une province à moi, contre une
## compagnie d'essai retirée ensuite.
func _battle_pick(hold: float, label: String) -> void:
	var game = m.game
	var bp := -1
	for p in game.provinces:
		if game.units_in(p.id).filter(func(u): return game.ctrl(u.fac) == m.acting_house).size() >= 2:
			bp = p.id
			break
	if bp < 0:
		return
	var foe := ""
	for f in game.order:
		if f != m.acting_house:
			foe = f
			break
	var tmp: Dictionary = game._spawn("garde", foe, bp)
	m._select_prov(bp, true)
	m._attack(foe)
	_lower(label, hold - 0.4)
	await _wait(hold)
	for c in m.overlay_root.get_children() + m.get_children():
		if c is ConfirmationDialog and c.title.begins_with("Bataille"):
			c.queue_free()
	game.units.erase(tmp)
	m._cancel_mode()
	_sync()


func _my_hero() -> int:
	for h in m.game.heroes:
		if h.fac == m.acting_house:
			return h.id
	return -1


# --- Caméra -------------------------------------------------------------------

## Interface du jeu montrée ou masquée (la carte seule reste).
func _ui(on: bool) -> void:
	_ui_on = on
	for c in m.get_children():
		if c != m.map and c is CanvasItem:
			c.visible = on
	m.overlay.visible = on
	m.map.set_banner("")
	if not on:
		m.sel_prov = -1
		m.map.hover = -1
		m.map.queue_redraw()


func _at(p: int, z: float, off := Vector2.ZERO) -> void:
	_at_point(m.game.provinces[p].pos + off, z)


func _at_point(c: Vector2, z: float) -> void:
	var map = m.map
	map._stop_tween()
	if _drift_tw:
		_drift_tw.kill()
	map.zoom = z
	map.center = c
	map._layout()


## Lente dérive de la caméra pendant un plan (zoom × dz, centre + dc).
func _drift(dz: float, dc: Vector2, dur: float) -> void:
	var map = m.map
	if _drift_tw:
		_drift_tw.kill()
	var z0: float = map.zoom
	var c0: Vector2 = map.center
	_drift_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_drift_tw.tween_method(func(t: float):
		map.zoom = z0 * pow(dz, t)
		map.center = c0 + dc * t
		map._layout(), 0.0, 1.0, dur)


## Coupe : dur = 0, coupe franche ; sinon fondu enchaîné depuis l'image présente.
func _cut(dur := 0.0) -> void:
	if dur <= 0.0:
		return
	var img := get_viewport().get_texture().get_image()
	snap.texture = ImageTexture.create_from_image(img)
	snap.modulate.a = 1.0
	snap.visible = true
	var tw := create_tween()
	tw.tween_property(snap, "modulate:a", 0.0, dur)
	tw.tween_callback(func(): snap.visible = false)


# --- Textes ---------------------------------------------------------------------

func _build_overlay() -> void:
	layer = CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = m.get_window().theme
	layer.add_child(root)
	snap = TextureRect.new()
	snap.set_anchors_preset(Control.PRESET_FULL_RECT)
	snap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	snap.stretch_mode = TextureRect.STRETCH_SCALE
	snap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	snap.visible = false
	root.add_child(snap)
	veil = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.02, 0.02, 0.035, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veil)
	# titre de fin
	card_box = Control.new()
	card_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.modulate.a = 0.0
	root.add_child(card_box)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.02, 0.035, 0.6)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	cc.add_child(v)
	title_lbl = _text(UITheme.serif_bold, 104, UITheme.GOLD_HI, 10)
	sub_lbl = _text(UITheme.serif, 40, Color(0.95, 0.93, 0.88), 6)
	small_lbl = _text(UITheme.serif, 24, Color(0.85, 0.83, 0.78), 5)
	for l in [title_lbl, sub_lbl, small_lbl]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	# légende du bas : texte sur un filet d'or, sans cadre
	lt_box = VBoxContainer.new()
	lt_box.add_theme_constant_override("separation", 4)
	lt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lt_box.modulate.a = 0.0
	root.add_child(lt_box)
	lt_lbl = _text(UITheme.serif_bold, 36, Color(0.97, 0.95, 0.9), 9)
	lt_box.add_child(lt_lbl)
	var rule := ColorRect.new()
	rule.color = UITheme.GOLD
	rule.custom_minimum_size = Vector2(0, 3)
	lt_box.add_child(rule)


func _text(font: Font, fs: int, col: Color, outline: int) -> Label:
	var l := Label.new()
	if font:
		# chiffres alignés : en chiffres elzéviriens, « D10 » se lit « Dio »
		var fv := FontVariation.new()
		fv.base_font = font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
		l.add_theme_font_override("font", fv)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Légende courte en bas à gauche : glisse, reste `hold` s, s'efface.
func _lower(text: String, hold: float) -> void:
	if _lt_tw:
		_lt_tw.kill()
	lt_lbl.text = text
	lt_box.reset_size()
	var vp := lt_box.get_viewport_rect().size
	var y := vp.y - lt_box.size.y - (150.0 if _ui_on else 70.0)
	var x := 64.0 if not _ui_on else roundf((vp.x - lt_box.size.x) / 2.0)
	lt_box.position = Vector2(x - 24.0, y)
	lt_box.modulate.a = 0.0
	_lt_tw = create_tween().set_parallel(true)
	_lt_tw.tween_property(lt_box, "modulate:a", 1.0, 0.3)
	_lt_tw.tween_property(lt_box, "position:x", x, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lt_tw.chain().tween_interval(maxf(hold, 0.6))
	_lt_tw.chain().tween_property(lt_box, "modulate:a", 0.0, 0.3)


## Nom de la partie montrée, petit, en haut à gauche, le temps d'une séquence.
func _chapter(text: String) -> void:
	print("trailer %6.1f s · %s" % [_now(), text])


func _title(t: String, s: String, small: String) -> void:
	title_lbl.text = t
	sub_lbl.text = s
	small_lbl.text = small
	card_box.modulate.a = 0.0


func _fade(n: CanvasItem, to: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(n, "modulate:a", to, dur)
	await tw.finished


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, limit := 60.0) -> void:
	var t := 0.0
	while not cond.call() and t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()
	if t >= limit:
		push_warning("trailer : attente trop longue")


## Temps de la vidéo (Movie Maker : 30 images par seconde fixes).
func _now() -> float:
	return Engine.get_frames_drawn() / 30.0
