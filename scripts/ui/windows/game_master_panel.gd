class_name GameMasterPanel
extends RefCounted
## Game master panel (online, a seat without a house): Resources, Prestige,
## Influence, adding and removing companies and heroes, pause. Each change
## is an mj_* call on Game, sent to the host who applies it (send / apply).

## The main screen.
var main: Main
var box: VBoxContainer
var placing := {}        # GM: {"kind": "unit"/"hero", "id"} waiting for a province
var faction := ""   # GM: faction of the added companies ("": that of the province)


func _init(m: Main) -> void:
	main = m


func dock() -> Array:
	return [["mj", "crown", "Maître du jeu", "Maisons, retouches de la partie, pause.", "@p_mj"]] if main.is_mj else []


## GM command: applied here if this is the host, otherwise sent to the host.
func send(method: String, args: Array = []) -> void:
	if main.net.role == "client":
		main.net_sync.send(method, args)
		return
	await apply(method, args)
	main.refresh()


## Host: applies a GM command. Rule tweaks go through game.mj_edit().
func apply(method: String, args: Array) -> void:
	match method:
		"mj_edit":
			if args.size() == 2 and args[0] is String and args[1] is Array:
				main.game.mj_edit(args[0], args[1])
		"mj_pause":
			if args.size() == 1 and args[0] is bool and args[0] != main.paused:
				main.paused = args[0]
				main.game.log_msg("MJ : partie en pause." if main.paused else "MJ : la partie reprend.", "", -1, "mj")
				if not main.online.halted() and not main.turns.ai_running:
					await main.turns.run_ai()
		"mj_end_turn":
			if not main.turns.ai_running and not main.game.over:
				main.game.log_msg("MJ : fin du tour de %s imposée." % main.game.fname(main.game.cur_pid()), main.game.cur_pid(), -1, "mj")
				main.game.end_turn()
				await main.turns.run_ai()
		"mj_control":
			if args.size() != 2 or not args[0] is String or not args[1] is String:
				return
			var pid: String = args[0]
			var c: String = args[1]
			if not pid in main.game.order or not c in ["ai", "player", "mj", "idle"] or main.house_control.get(pid, "") == c:
				return
			if c == "player" and main.net.peer_of(pid) == 0:
				return
			main.house_control[pid] = c
			main.game.humans[pid] = c in ["player", "mj"]
			var who: String = {"ai": "l'ordinateur", "player": "son joueur", "mj": "le maître du jeu", "idle": "personne (elle passe ses tours)"}[c]
			main.game.log_msg("MJ : %s est désormais jouée par %s." % [main.game.fname(pid), who], pid, -1, "mj")
			if c in ["ai", "idle"] and main.game.cur_pid() == pid and not main.turns.ai_running and not main.online.halted():
				await main.turns.run_ai()


func fill() -> void:
	if box == null:
		return
	main.clear_children(box)
	Widgets.section(box, "Partie")
	box.add_child(Widgets.label("Tour %d · %s joue%s" % [main.game.turn, main.game.fname(main.game.cur_pid()), " · en pause" if main.paused else ""], "BodyLabel"))
	var row := main.flow()
	row.add_child(Widgets.btn("Reprendre" if main.paused else "Pause", func(): send("mj_pause", [not main.paused]), "", "En pause, personne ne joue, ni l'ordinateur.", "PrimaryButton"))
	row.add_child(Widgets.btn("Finir le tour de %s" % main.game.fname(main.game.cur_pid()), func(): send("mj_end_turn"), "L'ordinateur joue en ce moment." if main.turns.ai_running else "", "La maison perd ce qui lui reste ce tour."))
	for t in GameData.EVENTS:
		if not main.game.fired.has(t):
			row.add_child(Widgets.btn("Déclencher : %s" % GameData.EVENTS[t][0], func(): send("mj_edit", ["event", [t]]), "", "Prévu au tour %d ; il n'aura pas lieu une seconde fois." % t))
	box.add_child(row)

	Widgets.section(box, "Maisons")
	box.add_child(Widgets.label("Clic sur un nom : voir la partie comme cette maison. IA / Joueur / MJ : qui la joue.", "MutedLabel"))
	for pid in main.game.order:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_1)
		var nb := Widgets.btn(("▶ " if pid == main.acting_house else "") + main.game.fname(pid) + (" (vous)" if pid == main.player_house else ""), func(): main.acting_house = pid; main.refresh(), "", "Voir la partie comme cette maison", "FlatButton")
		nb.add_theme_color_override("font_color", main.faction_color(pid))
		nb.custom_minimum_size = Vector2(140, 0)
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.add_child(nb)
		for c in [["ai", "IA"], ["player", "Joueur"], ["mj", "MJ"], ["idle", "Inactive"]]:
			var why := "Aucun joueur connecté n'a pris cette maison." if c[0] == "player" and main.net.peer_of(pid) == 0 else ""
			var cb := Widgets.btn(c[1], func(): send("mj_control", [pid, c[0]]), why, "", "ChipButton")
			cb.toggle_mode = true
			cb.set_pressed_no_signal(main.house_control.get(pid, "") == c[0])
			r.add_child(cb)
		var P: Dictionary = main.game.players[pid]
		r.add_child(Widgets.nowrap(Widgets.label("   %d R" % P.r)))
		for d in [-5, 5]:
			r.add_child(Widgets.btn("%+d" % d, func(): send("mj_edit", ["res", [pid, "r", d]])))
		r.add_child(Widgets.nowrap(Widgets.label("   %d Prestige" % P.pr)))
		for d in [-1, 1]:
			r.add_child(Widgets.btn("%+d" % d, func(): send("mj_edit", ["res", [pid, "pr", d]])))
		box.add_child(r)

	Widgets.section(box, "Province choisie")
	if main.sel_prov < 0:
		box.add_child(Widgets.label("Cliquez sur une province de la carte.", "MutedLabel"))
		return
	var pr: Dictionary = main.game.provinces[main.sel_prov]
	var facs: Array = GameData.FACTIONS.keys()
	box.add_child(Widgets.label("%s · à %s" % [pr.name, main.game.fname(pr.owner)], "BodyLabel", main.faction_color(pr.owner)))
	var orow := HBoxContainer.new()
	orow.add_child(Widgets.nowrap(Widgets.label("Donner à", "MutedLabel")))
	var ob := OptionButton.new()
	for f in facs:
		ob.add_item(GameData.FACTIONS[f].n)
	ob.select(facs.find(pr.owner))
	ob.item_selected.connect(func(i): send("mj_edit", ["owner", [main.sel_prov, facs[i]]]))
	orow.add_child(ob)
	box.add_child(orow)
	var arow := main.flow()
	arow.add_child(Widgets.nowrap(Widgets.label("Ajouter pour", "MutedLabel")))
	var fb := OptionButton.new()
	for f in facs:
		fb.add_item(GameData.FACTIONS[f].n)
	var fac: String = faction if faction != "" else pr.owner
	fb.select(facs.find(fac))
	fb.item_selected.connect(func(i): faction = facs[i])
	arow.add_child(fb)
	for t in GameData.UNITS:
		arow.add_child(Widgets.btn(GameData.UNITS[t].s, func(): send("mj_edit", ["add_unit", [t, faction if faction != "" else pr.owner, main.sel_prov]]), "", GameData.UNITS[t].n))
	box.add_child(arow)
	for u in main.game.units_in(main.sel_prov):
		var ur := HBoxContainer.new()
		var ul := Widgets.label("%s · %s%s" % [GameData.UNITS[u.type].s, main.game.fname(u.fac), " · désorganisée" if u.dis else ""], "BodyLabel", main.faction_color(u.fac))
		ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ur.add_child(ul)
		ur.add_child(Widgets.btn("Placer ailleurs", func(): start_placing("unit", u.id)))
		ur.add_child(Widgets.btn("Retirer", func(): send("mj_edit", ["del_unit", [u.id]]), "", "", "DangerButton"))
		box.add_child(ur)
	for h in main.game.heroes_in(main.sel_prov):
		var hr := HBoxContainer.new()
		var hl := Widgets.label("%s · %d/%d PV" % [h.name, h.pv, main.game.max_pv(h)], "BodyLabel", main.faction_color(h.fac))
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hr.add_child(hl)
		for d in [-1, 1]:
			hr.add_child(Widgets.btn("%+d PV" % d, func(): send("mj_edit", ["hero_pv", [h.id, d]])))
		hr.add_child(Widgets.btn("Placer ailleurs", func(): start_placing("hero", h.id)))
		box.add_child(hr)


## The next click on the map chooses where to put the company or the hero.
func start_placing(kind: String, id: int) -> void:
	placing = {"kind": kind, "id": id}
	main.windows.close_center()
	main.mode = "mj_place"
	main.refresh()
