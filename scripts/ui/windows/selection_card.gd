class_name SelectionCard
extends RefCounted
## « Sélection » panel (top left): the chosen province (owner,
## companies, odds in combat) or the chosen hero, and below it the possible orders;
## at the start of your turn, the recap of what the other houses did.

## Recap: kinds of entries shown one by one (the others are only counted).
const RECAP_SHOW := ["battle", "conquest", "duel", "influence", "quest", "event", "end", "mj"]
const RECAP_SKIP := ["turn", "income", ""]
const RECAP_NOUN := {"battle": "bataille", "conquest": "conquête", "duel": "duel", "move": "déplacement",
	"recruit": "recrue", "influence": "Influence", "hero": "héros en route", "quest": "quête",
	"supply": "ravitaillement", "ether": "Éther", "event": "événement", "mj": "MJ", "end": "fin"}
const RECAP_INVARIABLE := ["influence", "hero", "ether", "mj"]   # no « s » when counted

## The main screen.
var main: Main
var panel: HudPanel           # chosen province or hero
var content_box: VBoxContainer
var foot_box: VBoxContainer   # foot of the selection card, outside the scrolling
var kind := "prov"         # "prov" or "hero"
var hero_id := -1
var orders_box: VBoxContainer
var after_box: VBoxContainer   # below the orders: heroes, recruits on the way, recap
## Most recent journal entry at the end of my turn: the recap starts from there.
var recap_since = null
var steps_fold := -1         # « Premiers pas »: -1 by turn (unfolded on the 1st only), 0 unfolded, 1 folded
var recap: Array = []   # journal entries of the other houses since my last turn


func _init(m: Main) -> void:
	main = m


## Command column, on the right: the selection (province or hero) and, below it, its
## orders (one big icon button per order, the reason for a refusal under the
## greyed buttons); tick and order in the same place. Width bounded (RAIL_FRAC): the
## map keeps most of the view, even at 150%. Foldable, closable.
func build(parent: Control) -> void:
	panel = HudPanel.new()
	parent.add_child(panel)
	panel.build("ctx", "Sélection", Vector2i(1, -1), Vector2(10, main.TOP_H + 6), Vector2(main.RAIL_W, main.CTX_H + main.ORD_H), Vector2(220, 180), UITheme.GOLD.darkened(0.2))
	panel.changed.connect(main.windows.on_panel_changed)
	# in the title bar: recentre the map on what is chosen
	var fb := main.icon_btn("target", "Centrer sur la carte", "Recentre la carte sur la province ou le héros choisi.", "@recenter")
	fb.custom_minimum_size = Vector2(32, 28)
	fb.pressed.connect(main.focus_sel)
	panel.extra.add_child(fb)
	var inner := main.scroll(panel.body)
	inner.get_parent().custom_minimum_size = Vector2(0, 60)
	inner.add_theme_constant_override("separation", UITheme.SP_2)
	content_box = VBoxContainer.new()
	inner.add_child(content_box)
	orders_box = VBoxContainer.new()
	inner.add_child(orders_box)
	after_box = VBoxContainer.new()
	inner.add_child(after_box)
	# foot: close the recap, outside the scrolling
	foot_box = VBoxContainer.new()
	panel.body.add_child(foot_box)
	panel.grow_fit = true
	panel.fit = func() -> float:
		return inner.get_combined_minimum_size().y + foot_box.get_combined_minimum_size().y + float(UITheme.SP_2)
	for c in [content_box, orders_box, after_box, foot_box]:
		c.minimum_size_changed.connect(main.windows.queue_fit)   # content changed: the panel takes its height again


func fill() -> void:
	main.clear_children(content_box)
	main.clear_children(foot_box)
	main.clear_children(orders_box)
	main.clear_children(after_box)
	_fill_sel()
	if orders_box.get_child_count() == 0 and kind != "recap":   # the recap is not a selection: no « choisissez » hint under it
		var why := "Ce n'est pas votre tour." if not main.my_turn() else "Choisissez une province où se trouvent vos compagnies, votre capitale ou un héros : ses ordres s'affichent dans la barre du bas."
		orders_box.add_child(Widgets.label(why, "MutedLabel"))


func _fill_sel() -> void:
	if kind == "recap":
		if not recap.is_empty() and main.my_turn():
			panel.title_lbl.text = "Résumé"   # « Depuis votre dernier tour » was cut to « Depuis votre de… »
			_fill_recap()
			return
		kind = "prov"
	if kind == "hero":
		var h: Dictionary = main.game.hero(hero_id)
		if not h.is_empty() and h.fac == main.acting_house:
			panel.title_lbl.text = "Fiche"   # not « Héros »: that is the list panel's title (and short for a narrow column)
			_fill_hero(h)
			return
		kind = "prov"
	panel.title_lbl.text = "Sélection"
	_fill_province()


## Why a company of yours cannot join the open march order ("" if it can), for the list.
func _march_used(u: Dictionary) -> String:
	if main.game.unit_range(u) <= 0:
		return "  ·  plus de déplacement ce tour"
	if not main.game.move_order.is_empty() and main.game.move_order.ids.has(u.id):
		return "  ·  a déjà marché dans cet ordre"
	return ""


## Rich line of a company (stat icons, in colour col); link: its name opens the rule.
func unit_line(u: Dictionary, col := UITheme.TEXT, link := false) -> String:
	var ut: Dictionary = GameData.UNITS[u.type]
	var s := "%s  ·  %s  %s" % [main.hints.bbh(ut.s, u.type) if link else ut.s, main.hints.stat_bb("att", str(ut.a), col), main.hints.stat_bb("def", str(ut.d), col)]
	if u.fac != main.acting_house and main.game.ctrl(u.fac) == main.acting_house:
		s += "  ·  allié %s" % main.game.fname(u.fac)
	if u.dis:
		s += "  ·  désorganisée"
	if main.game.ctrl(u.fac) == main.acting_house:
		s += "  ·  [hint=\"Déplacements faits ce tour, sur 2\"]%s\u00a0%d/2[/hint]" % [Icons.img("move", 14, col), u.moves]
	return s


func _fill_province() -> void:
	var box := content_box
	if main.sel_prov < 0:
		box.add_child(Widgets.label("Cliquez sur une province de la carte.", "MutedLabel"))
		return
	# automatic: unfolded on the 1st turn only, and never on a short screen, where it pushed the province off the column
	var folded: bool = steps_fold == 1 or (steps_fold == -1 and (main.game.turn > 1 or main.get_viewport_rect().size.y < 800.0))
	if main.settings.first_steps and not main.learning and main.game.turn <= 3 and main.my_turn() and folded:
		# folded (by the player, or automatically after the first turn): one line, the province first
		box.add_child(Widgets.btn("Premiers pas ›", func(): steps_fold = 0; main.refresh(), "", "Déplier les gestes de base", "FlatButton"))
	elif main.settings.first_steps and not main.learning and main.game.turn <= 3 and main.my_turn():
		var fpc := PanelContainer.new()
		fpc.theme_type_variation = "ParchmentCard"
		box.add_child(fpc)
		var fs := VBoxContainer.new()
		fpc.add_child(fs)
		var fh := HBoxContainer.new()
		fs.add_child(fh)
		var ft := Widgets.label("Premiers pas", "ParchmentHeading")
		ft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fh.add_child(ft)
		var fold := Widgets.btn("▴", func(): steps_fold = 1; main.refresh(), "", "Replier « Premiers pas » (une ligne les rouvre)", "ParchmentButton")   # arrow only: the column is narrow
		fold.focus_mode = Control.FOCUS_NONE
		fh.add_child(fold)
		fs.add_child(Widgets.label("1. %s : votre capitale. Recrutez depuis la barre du bas (la compagnie arrive au tour suivant).\n2. Cochez des compagnies, cliquez sur « Déplacer » dans la barre du bas, puis sur une province en vert. %s : la prochaine compagnie qui peut marcher.\n3. Le médaillon au centre de la barre du bas ouvre vos héros ; la première action d'un héros l'active.\n4. %s : fin du tour. %s annule une action sans dé. Échap : menu. Le tutoriel complet : « Partie d'apprentissage », au menu principal." % [Keybinds.first_label("home"), Keybinds.first_label("next_ready"), Keybinds.first_label("end_turn"), Keybinds.first_label("undo")], "ParchmentLabel"))
		var fr := HBoxContainer.new()
		fs.add_child(fr)
		fr.add_child(main.wrap_btn(Widgets.btn("Compris, ne plus montrer", func(): main.prefs.set_value("first_steps", false); main.refresh(), "", "", "ParchmentButton")))
	var p: Dictionary = main.game.provinces[main.sel_prov]
	var reg: Dictionary = main.game.regions[p.region]
	var head := Widgets.card(box, Look.col(p.owner))
	main.hints.faction_title(head, p.owner, p.name)   # the name alone: one line in the narrow column
	var st: String = main.game.status(main.sel_prov, main.acting_house)
	head.add_child(main.hints.rich(("[b]Capitale[/b]  ·  " if p.capital else "") + "Région %s  ·  [color=%s]%s[/color]  ·  %s  ·  %s" % [reg.name, main.hex(main.faction_color(p.owner)), main.game.fname(p.owner), main.hints.bbh(st, st), main.hints.bbh("rapporte", "r") + " " + Icons.res("R", "%d R" % p.inc)]))
	head.add_child(main.hints.rich(main.owner_who(p.owner)))
	for q in main.game.quests:
		if q.kind == "prov" and not q.closed and q.prov == main.sel_prov:
			head.add_child(Widgets.lore_rich(("%sQuête ici : il faut %s et 2 actions de héros." % [main.game.quest_head(q), main.game.quest_who(q.req)]).replace("[", "[lb]"), UITheme.FS_BODY, UITheme.GOLD_HI))
	if main.game.ether_prov == main.sel_prov and main.game.ether_open(main.acting_house):
		head.add_child(main.hints.rich("[color=%s]Émanation d'Éther : un héros sur place peut, pour 1 action, gagner[/color] %s [color=%s]ou[/color] %s." % [main.hex(UITheme.ETHER), Icons.res("R", "3 R"), main.hex(UITheme.ETHER), Icons.res("palier", "+2 paliers")]))

	# companies and heroes present
	var here: Array = main.game.units_in(main.sel_prov)
	if here.is_empty():
		Widgets.section(box, "Compagnies")
		box.add_child(Widgets.label("Aucune.", "MutedLabel"))
	var own_here: Array = here.filter(func(u): return main.game.ctrl(u.fac) == main.acting_house)
	var mine := not own_here.is_empty()
	# yours, then the allies you command, then every other faction on its own
	var groups := [["Vos compagnies", own_here.filter(func(u): return u.fac == main.acting_house)],
		["Compagnies alliées (sous vos ordres)", own_here.filter(func(u): return u.fac != main.acting_house)]]
	var others := {}
	for u in here:
		if main.game.ctrl(u.fac) != main.acting_house:
			if not others.has(u.fac):
				others[u.fac] = []
			others[u.fac].append(u)
	for f in others:
		groups.append([("Ennemis · " if main.game.players.has(f) or f == "routiers" else "") + main.game.fname(f), others[f]])
	for g in groups:
		if g[1].is_empty():
			continue
		Widgets.section(box, g[0])
		for u in g[1]:
			if main.game.ctrl(u.fac) != main.acting_house:
				box.add_child(main.hints.line_rich(unit_line(u, main.faction_color(u.fac), true), main.faction_color(u.fac)))
				continue
			var used := _march_used(u)
			var crow: Array = main.hints.check_row(unit_line(u) + used, UITheme.TEXT)
			var cb: CheckBox = crow[1]
			cb.tooltip_text = main.hints.tip(u.type) + ("\n\n" + main.hints.tip("dis") if u.dis else "")
			crow[2].tooltip_text = cb.tooltip_text   # the stat icons show their own term
			cb.button_pressed = main.sel_units.has(u.id)
			cb.disabled = not main.my_turn()
			if used != "":
				crow[0].modulate.a = 0.55   # cannot march in this order: greyed, still tickable for a battle or resupply
			cb.toggled.connect(func(on):
				if on: main.sel_units[u.id] = true
				else: main.sel_units.erase(u.id)
				main.refresh())  # while moving, the range follows the selection
			box.add_child(crow[0])
	var coming: Array = main.game.players.get(main.acting_house, {}).get("pending", []).filter(func(pd): return pd.cap == main.sel_prov)
	var rest := after_box   # what does not decide this turn's orders goes under them
	if not coming.is_empty():
		Widgets.section(rest, "Recrutées · arrivent au prochain tour")
		for pd in coming:
			var ut: Dictionary = GameData.UNITS[pd.type]
			var cl := main.hints.line_rich("%s  ·  %s  %s  ·  pas encore utilisable" % [main.hints.bbh(ut.s, pd.type), main.hints.stat_bb("att", str(ut.a), UITheme.TEXT), main.hints.stat_bb("def", str(ut.d), UITheme.TEXT)], UITheme.TEXT)
			cl.modulate.a = 0.5
			rest.add_child(cl)
	var away: Array = main.sel_units.keys().filter(func(id): return not main.sel_here().has(id))
	if not away.is_empty():
		var where := {}
		for id in away:
			where[main.game.provinces[main.game.unit(id).prov].name] = true
		box.add_child(Widgets.label("Aussi cochées pour marcher : %d à %s." % [away.size(), ", ".join(where.keys())], "MutedLabel"))
		box.add_child(Widgets.btn("Décocher celles d'ailleurs", func():
			for id in away:
				main.sel_units.erase(id)
			main.refresh(), "", "", "ChipButton"))
	if own_here.size() > 1 and main.my_turn():
		var all_on := own_here.all(func(u): return main.sel_units.has(u.id))
		box.add_child(Widgets.btn("Tout décocher" if all_on else "Tout cocher", func():
			for u in own_here:
				if all_on: main.sel_units.erase(u.id)
				else: main.sel_units[u.id] = true
			main.refresh(), "", "", "ChipButton"))
	var hs: Array = main.game.heroes_in(main.sel_prov)
	hs.sort_custom(func(a, b): return a.fac == main.acting_house and b.fac != main.acting_house)   # yours first
	if not hs.is_empty():
		Widgets.section(rest, "Héros")
		for h in hs:
			var hc: Color = main.faction_color(h.fac)
			var own: bool = h.fac == main.acting_house
			# yours: the name opens its sheet (underlined link)
			var nm: String = "[url=hero:%d][hint=\"Ouvrir sa fiche\"]%s[/hint][/url]" % [h.id, h.name] if own else h.name
			var hl := main.hints.line_rich("◆ %s  ·  %s  ·  %s  ·  %s" % [nm, main.game.fname(h.fac), main.hints.stat_bb("comb", str(main.game.comb(h)), hc), main.hints.stat_bb("pv", "%d/%d" % [h.pv, main.game.max_pv(h)], hc)], hc)
			hl.meta_underlined = own
			rest.add_child(hl)
	if not main.my_turn():
		return
	if not recap.is_empty():
		rest.add_child(Widgets.btn("Résumé des autres maisons (%d)" % recap.size(), func(): kind = "recap"; main.refresh(), "", "Ce que les autres maisons ont fait depuis votre dernier tour", "ChipButton"))

	# orders and recruitment: under the province, in the same column; the odds under each attack
	var foot := orders_box
	if mine:
		Widgets.section(foot, "Ordres")
		var head_n := foot.get_child_count()
		var ids := main.sel_units.keys()
		var ids_here: Array = main.sel_here()
		if not main.game.move_order.is_empty():
			var ml := Widgets.label("Marche en cours : %d/3 · encore %d sans Action" % [main.game.move_order.ids.size(), main.game.move_budget_left()], "MutedLabel")
			ml.tooltip_text = "Ordre de marche en cours : %d/3 compagnies déplacées ; encore %d sans nouvelle Action, depuis n'importe quelle province." % [main.game.move_order.ids.size(), main.game.move_budget_left()]
			ml.mouse_filter = Control.MOUSE_FILTER_STOP
			ml.mouse_default_cursor_shape = Control.CURSOR_HELP
			foot.add_child(ml)
		var row := []
		if main.mode == "move":
			row.append(main.order_button("Annuler le déplacement", "close", func(): main.orders.cancel_mode(); main.refresh(), "", "Échap ou clic droit"))
		else:
			var r: String = main.game.move_reason(main.acting_house, ids, -1)
			var left: int = main.game.move_budget_left()
			var txt := "Déplacer (%d%s)" % [ids.size(), " dont %d ailleurs" % (ids.size() - ids_here.size()) if ids.size() > ids_here.size() else ""] + (" · 1 action" if main.game.move_needs_new_order(ids) else " · ordre en cours, reste %d" % left)
			row.append(main.order_button(txt, "move", main.orders.begin_move, r, main.hints.tip("move"), "PrimaryButton" if r == "" else ""))
		var rt: Array = main.game.resupply_targets(main.acting_house, main.sel_prov, ids_here)
		if not rt.is_empty():
			row.append(main.order_button("Ravitailler %d %s(%d R)" % [rt.size(), ("cochées " if rt.size() > 1 else "cochée ") if not ids_here.is_empty() else "", 2 * rt.size()], "supply", func(): main.act("resupply", [main.sel_prov, ids_here]); main.refresh(), main.game.resupply_reason(main.acting_house, main.sel_prov, ids_here), main.hints.tip("supply")))
		Widgets.why(foot, row)   # the buttons are in the bottom bar: here, only why they are greyed
		_drop(row)
		if foot.get_child_count() == head_n:   # nothing refused, no march open: no empty heading
			foot.get_child(head_n - 1).free()
		if not main.game.battle_targets(main.acting_house, main.sel_prov).is_empty():
			Widgets.section(foot, "Bataille")
			foot.add_child(Widgets.label("Engagées : %s." % ("les %d cochées" % ids_here.size() if not ids_here.is_empty() else "toutes vos compagnies ici (aucune n'est cochée)"), "MutedLabel"))
		for t in main.game.battle_targets(main.acting_house, main.sel_prov):
			var od: Dictionary = main.game.battle_odds(main.acting_house, main.sel_prov, ids_here, t, -1)
			var hopeless: bool = od.win == 0   # still possible, but no longer the button that catches the eye
			var att := main.order_button("Attaquer %s  ·  %s" % [main.game.fname(t), "aucune chance de victoire" if hopeless else "%d %% de victoire" % (od.win * 10)], "attack", main.orders.attack.bind(t), main.game.battle_reason(main.acting_house, main.sel_prov, t), "Les compagnies cochées sont engagées (toutes si aucune ne l'est).\n\n" + odds_detail(od), "" if hopeless else "DangerButton")
			foot.add_child(Widgets.label("%s · %s" % [main.game.fname(t), "aucune chance de victoire" if hopeless else "%d %% de victoire" % (od.win * 10)], "BodyLabel"))
			Widgets.why(foot, [att])
			_drop([att])
			# split and calculation on hover
			foot.add_child(tip_bar(Widgets.outcome_bar(battle_parts(od)), _odds_text(od) + ".\n\n" + odds_detail(od)))
	if p.capital and p.owner == main.acting_house:
		Widgets.section(foot, "Recruter · arrive au prochain tour")
		var rr := []
		for t in GameData.RECRUITABLE:
			var ut: Dictionary = GameData.UNITS[t]
			rr.append(main.order_button("%s · %d R  (%d/%d en jeu)" % [ut.s, ut.c, main.game.count_type(main.acting_house, t), main.game.type_limit(main.acting_house, t)], "recruit", func(): main.act("recruit", [main.sel_prov, t]); main.refresh(), main.game.recruit_reason(main.acting_house, main.sel_prov, t), "En jeu : %d/%d\n\n%s" % [main.game.count_type(main.acting_house, t), main.game.type_limit(main.acting_house, t), main.hints.tip(t)]))
		foot.add_child(Widgets.label("« Recruter ▴ » dans la barre du bas.", "MutedLabel"))
		Widgets.why(foot, rr)
		_drop(rr)
		var pend: Array = main.game.players[main.acting_house].pending
		if not pend.is_empty():
			after_box.add_child(Widgets.label("En route : " + ", ".join(pend.map(func(x): return GameData.UNITS[x.type].s)), "MutedLabel"))


## Order buttons built only for their refusal reasons (Widgets.why): never shown.
func _drop(bs: Array) -> void:
	for b in bs:
		if is_instance_valid(b) and b.get_parent() == null:
			b.free()


## Start of my turn: the journal entries of the others since the end of the previous one.
func build_recap() -> void:
	recap = []
	for l in main.game.logs:
		if l == recap_since:
			break
		if l.k in RECAP_SKIP or l.f == main.acting_house:
			continue
		recap.push_front(l)
	recap_since = null
	if recap.size() > 80:
		recap = recap.slice(recap.size() - 80)
	if recap.is_empty():
		return
	kind = "recap"
	if main.windows.open_key == "":
		panel.set_open(true)
	else:
		main.windows.ctx_hidden = true


func recap_flash() -> Dictionary:
	var out := {}
	for l in recap:
		if l.p >= 0 and l.k in RECAP_SHOW:
			out[l.p] = Look.col(l.f) if l.f != "" else UITheme.GOLD
	return out


## Recap line: the map centres on the province, the recap stays open.
func recap_go(p: int) -> void:
	if p < 0:
		return
	main.map.focus(p)
	main.map.peek = p
	main.map.queue_redraw()


## « Depuis votre dernier tour » card: per house, what it did (counted), then
## the highlights (click: the province); in gold, what concerns you.
func _fill_recap() -> void:
	var box := content_box
	var mine_name: String = main.game.fname(main.acting_house)
	var houses: Array = main.game.order.filter(func(f): return f != main.acting_house) + [""]
	for f in houses:
		var ls: Array = recap.filter(func(l): return l.f == f)
		if ls.is_empty():
			continue
		var n := {}
		for l in ls:
			n[l.k] = n.get(l.k, 0) + 1
		var parts := []
		for k in n:
			parts.append("%d %s%s" % [n[k], RECAP_NOUN.get(k, k), "s" if n[k] > 1 and not k in RECAP_INVARIABLE else ""])
		var card := Widgets.card(box, Look.col(f) if f != "" else UITheme.GOLD)
		card.add_child(Widgets.label(main.game.fname(f) if f != "" else "Événements", "HeadingLabel", main.faction_color(f) if f != "" else UITheme.GOLD_HI))
		card.add_child(Widgets.label(" · ".join(parts), "MutedLabel"))
		# the same sentence repeated (3 Influence steps with the same neutral): one line, the latest, « ×3 »
		var groups := {}   # sentence without its figures in brackets -> [latest line, count]
		for l in ls:
			if not l.k in RECAP_SHOW and not mine_name in l.m:
				continue
			var key: String = l.m.get_slice(" (", 0)
			if groups.has(key):
				groups[key] = [l, groups[key][1] + 1]
			else:
				groups[key] = [l, 1]
		for key in groups:
			var l: Dictionary = groups[key][0]
			var times: int = groups[key][1]
			var b := Widgets.btn(l.m + ("  ×%d" % times if times > 1 else ""), recap_go.bind(int(l.p)), "", "Clic : centre la carte sur la province" if l.p >= 0 else "", "FlatButton")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
			if mine_name in l.m:
				b.add_theme_color_override("font_color", UITheme.GOLD_HI)
			card.add_child(b)
	foot_box.add_child(Widgets.btn("Fermer le résumé", func(): kind = "prov"; main.refresh(), "", "Le rouvrir : bouton en haut de la carte de la province", "ChipButton"))


## Odds read from game.battle_odds (rolls out of 10, so in steps of 10%).
func _odds_text(od: Dictionary) -> String:
	var n: Dictionary = od.n
	var s := "Attaque %d contre Défense %d · victoire %d %% · statu quo %d %% · repli %d %%" % [od.A, od.Df, od.win * 10, od.draw * 10, od.lose * 10]
	if n.get(2, 0) > 0:
		s += " (dont perte d'une compagnie %d %%)" % (n[2] * 10)
	if n.get(10, 0) > 0:
		s += " · l'ennemi perd une compagnie %d %%" % (n[10] * 10)
	if od.att_dis > 0 and od.lose > 0:
		s += " · en cas de repli, %s" % Game.nb(od.att_dis, "compagnie désorganisée détruite")
	if od.def_dis > 0 and od.win > 0:
		s += " · en cas de victoire, %s" % Game.nb(od.def_dis, "compagnie ennemie détruite")
	return s


## How the percentage of a battle is obtained: detailed forces, D10 rolls per outcome.
func odds_detail(od: Dictionary) -> String:
	var side := func(list: Array, hero: Array, total: int, what: String) -> String:
		var by := {}
		for u in list:
			by[u[0]] = by.get(u[0], 0) + 1
		var parts := []
		for t in by:
			parts.append("%s%s %d" % ["%d × " % by[t] if by[t] > 1 else "", GameData.UNITS[t].s, by[t] * GameData.UNITS[t][what]])
		if hero[2] > 0:
			parts.append("héros %s (%s) +%d" % [hero[0], GameData.HERO_TYPES[hero[1]].n, hero[2]])
		return "%d = %s" % [total, " + ".join(parts) if not parts.is_empty() else "aucune compagnie"]
	var span := func(rolls: Array) -> String:
		if rolls.is_empty():
			return "aucun jet"
		return ("jet %d" % rolls[0]) if rolls.size() == 1 else "jets %d à %d" % [rolls[0], rolls[-1]]
	var d: int = od.A - od.Df
	var r: Dictionary = od.get("rolls", {})
	var lines := [
		"Calcul : 1D10 + Attaque − Défense, lu sur la table des batailles (sous 2 : 2 ; au-dessus de 10 : 10).",
		"Attaque " + side.call(od.get("att", []), od.get("att_hero", ["", "", 0]), od.A, "a"),
		"Défense " + side.call(od.get("def", []), od.get("def_hero", ["", "", 0]), od.Df, "d"),
		"Écart %+d : le D10 (1 à 10) donne un résultat de %d à %d." % [d, 1 + d, 10 + d],
		"• Victoire (7 à 10) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("win", [])), od.win, od.win * 10],
		"• Statu quo (5 et 6) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("draw", [])), od.draw, od.draw * 10],
		"• Repli ou défaite (2 à 4) : %s, soit %d sur 10 = %d %%" % [span.call(r.get("lose", [])), od.lose, od.lose * 10],
		"Chaque face du D10 vaut 10 %."]
	return "\n".join(lines)


## How the percentage of a duel is obtained: the 36 pairs of D6.
func _duel_detail(hid: int, tid: int) -> String:
	var od: Dictionary = main.game.duel_odds(hid, tid)
	var cb := func(x: Dictionary) -> String:
		return "%s : Combativité %d (%s %d%s)" % [x.name, main.game.comb(x), GameData.HERO_TYPES[x.type].n, GameData.HERO_TYPES[x.type].c, (" + %d de quête" % x.cb) if x.cb > 0 else ""]
	var pc := func(x: int) -> String: return "%d sur 36 = %d %%" % [x, roundi(x * 100.0 / 36.0)]
	return "\n".join([
		"Calcul : chaque héros lance 1D6 + sa Combativité ; on compte les 36 paires de dés possibles.",
		cb.call(main.game.hero(hid)), cb.call(main.game.hero(tid)),
		"• Gagner (vous menez de 4 ou plus) : %s, dont de 7 ou plus (−2 PV et recul adverse) %s" % [pc.call(od.win1 + od.win2), pc.call(od.win2)],
		"• Écart de 0 à 3 (−1 PV chacun) : %s" % pc.call(od.both),
		"• Perdre (il mène de 4 ou plus) : %s, dont de 7 ou plus %s" % [pc.call(od.lose1 + od.lose2), pc.call(od.lose2)]])


## Outcome bar whose segments also carry the full calculation as their tooltip.
func tip_bar(bar: HBoxContainer, detail: String) -> HBoxContainer:
	for r in bar.get_children():
		r.tooltip_text += "\n\n" + detail
		r.mouse_default_cursor_shape = Control.CURSOR_HELP
	return bar


## Segments of the outcome bar of a battle (game.battle_odds).
func battle_parts(od: Dictionary) -> Array:
	return [[od.win, UITheme.SUCCESS, "Victoire"], [od.draw, UITheme.GOLD, "Statu quo"], [od.lose, UITheme.DANGER, "Repli ou défaite"]]


func _duel_text(hid: int, tid: int) -> String:
	var o: Dictionary = main.game.duel_odds(hid, tid)
	var pc := func(x: int) -> int: return roundi(x * 100.0 / 36.0)
	return "Gagner %d %% · les deux −1 PV %d %% · perdre %d %%" % [pc.call(o.win1 + o.win2), pc.call(o.both), pc.call(o.lose1 + o.lose2)]


## Price of a hero action, added to the button text.
func hero_tag(hid: int, need: int) -> String:
	match main.game.hero_cost(main.acting_house, hid):
		"action":
			return "  ·  %d action%s" % [need, "s" if need > 1 else ""]
		"free":
			return ""   # free activation: nothing to add to the button (Influence has its price in R)
	return "  ·  l'active (1 Action)"


## What the next hero action will cost: [short line, full sentence for its tooltip].
func _hero_cost_line(hid: int) -> Array:
	var P: Dictionary = main.game.players[main.acting_house]
	var other := ""
	if main.game.active_hero >= 0 and main.game.active_hero != hid and main.game.hap > 0:
		other = " Cela termine l'activation de %s." % main.game.hero(main.game.active_hero).name
	match main.game.hero_cost(main.acting_house, hid):
		"action":
			var t := "Activé : %d action%s de héros restante%s." % [main.game.hap, "s" if main.game.hap > 1 else "", "s" if main.game.hap > 1 else ""]
			return [t, t]
		"free":
			return ["Activation gratuite (%d restante)%s" % [P.activ, " · termine l'autre" if other != "" else ""], "Sa première action l'active (activation du tour, %d restante), puis 2 actions de suite.%s" % [P.activ, other]]
	var r: String = main.game.activate_reason(main.acting_house, hid)
	if r != "":
		return [r, r]
	return ["Activation : 1 Action d'Autorité%s" % (" · termine l'autre" if other != "" else ""), "Sa première action l'active contre 1 Action d'Autorité, puis 2 actions de suite.%s" % other]


var rename_btn: Button


## Sheet of a player's hero. No « Activer » step: its first action
## activates it by itself (game.gd), each button states its price.
func _fill_hero(h: Dictionary) -> void:
	var box := content_box
	var hid: int = h.id
	var act: bool = main.game.active_hero == hid and main.game.hap > 0
	var card := Widgets.card(box, UITheme.GOLD if act else Look.col(main.acting_house))
	var top := HBoxContainer.new()
	card.add_child(top)
	var nm := Widgets.label(h.name, "TitleLabel", UITheme.GOLD_HI if act else UITheme.TEXT)   # wraps: narrow column
	nm.add_theme_font_size_override("font_size", UITheme.FS_H2)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	if main.my_turn():   # optional: a name of your own (free, logged)
		var ed := LineEdit.new()
		ed.text = h.name
		ed.max_length = Game.HERO_NAME_MAX
		ed.select_all_on_focus = true
		ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ed.visible = false
		top.add_child(ed)
		var rn := Widgets.btn("Renommer", func(): nm.visible = false; ed.visible = true; ed.grab_focus(), "", "Donne un autre nom à ce héros (gratuit)", "FlatButton")
		rn.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		rn.size_flags_horizontal = Control.SIZE_SHRINK_END
		rename_btn = rn   # under the stat line: the name keeps the card's whole width
		ed.text_submitted.connect(func(t):
			if t.strip_edges() != h.name:
				main.act("rename_hero", [hid, t])
			main.refresh())
		ed.focus_exited.connect(func():
			if is_instance_valid(nm) and is_instance_valid(ed):
				nm.visible = true
				ed.visible = false)
	if act:
		card.add_child(Widgets.label("Activé · %s" % Game.nb(main.game.hap, "action"), "SectionLabel", UITheme.GOLD_HI))
	card.add_child(main.hints.rich("%s · %s · %s · %s · à %s" % [GameData.HERO_TYPES[h.type].tal, main.hints.stat_bb("comb", str(main.game.comb(h)), UITheme.MUTED, true), main.hints.stat_bb("pv", "%d/%d" % [h.pv, main.game.max_pv(h)], UITheme.MUTED, true), main.hints.bbh("bonus %d/3" % (h.cb + h.pb), "bonus"), main.game.provinces[h.prov].name]))
	if is_instance_valid(rename_btn):
		card.add_child(rename_btn)
		rename_btn = null
	if main.my_turn():
		var obox := orders_box
		Widgets.section(obox, "Actions du héros")
		var cl: Array = _hero_cost_line(hid)
		var cost_lbl := Widgets.label(cl[0], "MutedLabel", Widgets.color_if(act, UITheme.GOLD_HI))
		cost_lbl.tooltip_text = cl[1] + "\n\n1 activation de héros par tour, +1 contre une Action d'Autorité. Une activation donne 2 actions de héros à la suite ; toute autre action la termine."
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		cost_lbl.mouse_default_cursor_shape = Control.CURSOR_HELP
		obox.add_child(cost_lbl)
		var row := VBoxContainer.new()   # not shown: the actions are in the bottom bar, here only why they are greyed
		var tag := hero_tag(hid, 1)
		row.add_child(main.order_button("Se déplacer" + tag, "move", func(): main.mode = "hero_move"; main.mode_hero = hid; main.map.focus(h.prov, main.map.SEL_ZOOM); main.refresh(), main.game.hero_move_reason(main.acting_house, hid, -1), "1er déplacement : 3 provinces, puis 2. Choisissez la destination sur la carte."))
		if not main.game.quest_here(h).is_empty():
			var qr: String = main.game.quest_reason(main.acting_house, hid)
			var qtag := hero_tag(hid, 2)
			row.add_child(main.order_button("Quête +1 Comb" + qtag, "quest", func(): main.act("do_quest", [hid, "cb"]); main.refresh(), qr, "La quête prend les 2 actions d'une activation."))
			row.add_child(main.order_button("Quête +1 PV" + qtag, "quest", func(): main.act("do_quest", [hid, "pv"]); main.refresh(), qr, "La quête prend les 2 actions d'une activation."))
		else:
			row.add_child(main.order_button("Quête", "quest", func(): pass, main.game.quest_reason(main.acting_house, hid)))
		var at_cap := false
		for f in main.game.alive:
			if main.game.alive[f] and main.game.capital_of(f) == h.prov:
				at_cap = true
				row.add_child(main.order_button("Influence %s (%d R)%s" % [main.game.fname(f), main.game.infl_cost(main.acting_house, f), tag], "influence", func(): main.act("influence", [f, hid]); main.refresh(), main.game.influence_reason(main.acting_house, f, hid)))
		if not at_cap:
			# the nearest neutral capital: the engine's reason says where to go
			var dm: Dictionary = main.game.dist_map(h.prov)
			var near := ""
			for f in main.game.alive:
				if main.game.alive[f] and (near == "" or dm.get(main.game.capital_of(f), 99) < dm.get(main.game.capital_of(near), 99)):
					near = f
			if near != "":
				row.add_child(main.order_button("Influence", "influence", func(): pass, main.game.influence_reason(main.acting_house, near, hid)))
		if main.game.ether_open(main.acting_house) and main.game.ether_prov != h.prov:
			row.add_child(main.order_button("Éther", "ether", func(): pass, main.game.ether_reason(main.acting_house, hid)))
		if main.game.duel_targets(h).is_empty():
			row.add_child(main.order_button("Duel", "duel", func(): pass, main.game.duel_reason(main.acting_house, hid, -1, false)))
		if main.game.ether_prov == h.prov and main.game.ether_open(main.acting_house):
			row.add_child(main.order_button("Éther : 3 R" + tag, "ether", func(): main.act("ether", [hid, "r"]); main.refresh(), main.game.ether_reason(main.acting_house, hid)))
			for f in main.game.alive:   # the houses the engine accepts (ether_reason); Influence at maximum: not applicable
				if main.game.ether_reason(main.acting_house, hid, f) == "" and main.game.players[main.acting_house].inf[f] < 10:
					row.add_child(main.order_button("Éther : +2 %s%s" % [main.game.fname(f), tag], "ether", func(): main.act("ether", [hid, f]); main.refresh(), ""))
		for o in main.game.duel_targets(h):
			var dd: Dictionary = main.game.duel_odds(hid, o.id)
			var dstyle := "DangerButton" if dd.win1 + dd.win2 >= dd.lose1 + dd.lose2 else ""   # a duel more likely lost than won does not catch the eye
			row.add_child(main.order_button("Duel : %s (Combativité %d)%s" % [o.name, main.game.comb(o), tag], "duel", func(): main.act("duel", [hid, o.id, false]); main.refresh(), main.game.duel_reason(main.acting_house, hid, o.id, false), "Chacun lance 1D6 + Combativité. Écart de 0 à 3 : −1 PV chacun ; de 4 à 6 : −1 PV au perdant ; 7 ou plus : −2 PV au perdant, qui recule.\n\n" + _duel_detail(hid, o.id), dstyle))
			if h.type == "cha":
				row.add_child(main.order_button("Défi gratuit : %s" % o.name, "duel", func(): main.act("duel", [hid, o.id, true]); main.refresh(), main.game.duel_reason(main.acting_house, hid, o.id, true), "1 duel gratuit par tour, sans activation.", dstyle))
		if act:
			row.add_child(main.order_button("Terminer l'activation", "check", func(): main.act("close_orders"); main.mode = ""; main.refresh(), "", "Rend la main sans utiliser l'action qui reste", "FlatButton"))
		Widgets.why(obox, row.get_children())
		row.free()
		var many: bool = main.game.duel_targets(h).size() > 1
		for o in main.game.duel_targets(h):
			if many:
				box.add_child(Widgets.label("Contre %s" % o.name, "MutedLabel"))
			var dod: Dictionary = main.game.duel_odds(hid, o.id)
			box.add_child(tip_bar(Widgets.outcome_bar([[dod.win1 + dod.win2, UITheme.SUCCESS, "Gagner"], [dod.both, UITheme.GOLD, "Les deux −1 PV"], [dod.lose1 + dod.lose2, UITheme.DANGER, "Perdre"]]), "Contre %s : %s.\n\n%s" % [o.name, _duel_text(hid, o.id), _duel_detail(hid, o.id)]))
	box.add_child(main.wrap_btn(Widgets.btn("Voir la province (%s)" % main.game.provinces[h.prov].name, main.select_province.bind(h.prov, true), "", "", "ChipButton")))
