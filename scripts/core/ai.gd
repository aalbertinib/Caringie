class_name AI
extends RefCounted
## IA simple pour les maisons non jouées : attaque si favorable, recrute,
## marche vers la capitale la plus accessible, achète de l'Influence.
static func play_turn(game: Game, pid: String) -> void:
	var P: Dictionary = game.players[pid]
	var guard := 0
	while P.acts > 0 and not game.over and guard < 10:
		guard += 1
		if _try_battle(game, pid):
			continue
		if _try_recruit(game, pid):
			continue
		if P.r >= 8 and _try_influence(game, pid):
			continue
		if _try_move(game, pid):
			continue
		if _try_influence(game, pid):
			continue
		if _try_resupply(game, pid):
			continue
		break
	if not game.over:
		_hero_turn(game, pid)
	game.close_orders()


static func _try_battle(game, pid: String) -> bool:
	var seen := {}
	for u in game.own_units(pid):
		if seen.has(u.prov):
			continue
		seen[u.prov] = true
		for t in game.battle_targets(pid, u.prov):
			var mine: Array = game.units_in(u.prov).filter(func(x): return game.ctrl(x.fac) == pid)
			var theirs: Array = game.units_in(u.prov).filter(func(x): return game.ctrl(x.fac) == t)
			var edge: int = game.strength(mine, "a") + game.hero_bonus(pid, u.prov).b - game.strength(theirs, "d") - game.hero_bonus(t, u.prov).b
			if edge >= 0 and game.battle_reason(pid, u.prov, t) == "":
				game.battle(pid, u.prov, [], t)
				return true
	return false


static func _try_recruit(game, pid: String) -> bool:
	var P: Dictionary = game.players[pid]
	if game.own_units(pid).size() >= 12 or P.r < 3:
		return false
	var prefs := ["varh", "garde", "arch", "dhuir", "levee"] if game.rng.randf() < 0.6 else ["dhuir", "arch", "garde", "levee"]
	for c in game.owned_capitals(pid):
		for t in prefs:
			if game.recruit_reason(pid, c, t) == "":
				return game.recruit(pid, c, t)
	return false


static func _target_capital(game, pid: String, from: int) -> int:
	var dist: Dictionary = game.dist_map(from)
	var best := -1
	var best_score := 1e9
	for p in game.provinces:
		if not p.capital or p.owner == pid or game.ctrl(p.owner) == pid or not dist.has(p.id):
			continue
		var def: int = game.strength(game.hostile_in(p.id, pid), "d")
		var score: float = dist[p.id] * 2.0 + def
		if score < best_score:
			best_score = score
			best = p.id
	return best


static func _try_move(game, pid: String) -> bool:
	var stacks := {}
	for u in game.own_units(pid):
		if game.unit_range(u) > 0:
			stacks[u.prov] = stacks.get(u.prov, []) + [u]
	var provs := stacks.keys()
	provs.sort_custom(func(a, b): return stacks[a].size() > stacks[b].size())
	for p in provs:
		if not game.battle_targets(pid, p).is_empty():
			continue  # on reste pour se battre
		var movable: Array = stacks[p]
		if game.provinces[p].capital and game.provinces[p].owner == pid:
			var here: int = game.units_in(p).filter(func(x): return game.ctrl(x.fac) == pid).size()
			if here <= 1:
				continue
			movable = movable.slice(0, mini(movable.size(), here - 1))  # laisse une garnison
		movable = movable.slice(0, 3)
		if movable.is_empty():
			continue
		var target := _target_capital(game, pid, p)
		if target < 0:
			continue
		var to_t: Dictionary = game.dist_map(target)
		var ids := movable.map(func(x): return x.id)
		var reach: Dictionary = game.unit_reach(pid, ids)
		var atk: int = game.strength(movable, "a")
		var best := -1
		var best_d: int = to_t.get(p, 99)
		for d in reach:
			var hostile: Array = game.hostile_in(d, pid)
			if not hostile.is_empty() and atk + 1 < game.strength(hostile, "d"):
				continue
			if to_t.get(d, 99) < best_d:
				best_d = to_t[d]
				best = d
		if best >= 0 and game.move_units(pid, ids, best):
			game.close_orders()
			return true
	return false


static func _try_influence(game, pid: String) -> bool:
	var P: Dictionary = game.players[pid]
	if P.r < 4:
		return false
	var best := ""
	var best_n := -1
	for f in game.alive:
		if game.allies[f] != "" and game.allies[f] != pid:
			continue
		if game.influence_reason(pid, f) == "" and P.inf[f] > best_n:
			best_n = P.inf[f]
			best = f
	if best == "":
		return false
	return game.influence(pid, best)


static func _try_resupply(game, pid: String) -> bool:
	for u in game.own_units(pid):
		if u.dis and game.resupply_reason(pid, u.prov) == "":
			return game.resupply(pid, u.prov)
	return false


static func _hero_turn(game, pid: String) -> void:
	var mine: Array = game.heroes.filter(func(hero): return hero.fac == pid)
	if mine.is_empty():
		return
	for h in mine:
		if h.type == "cha":
			for o in game.duel_targets(h):
				if game.comb(h) >= game.comb(o) and game.duel_reason(pid, h.id, o.id, true) == "":
					game.duel(pid, h.id, o.id, true)
					break
	var h: Dictionary = mine[game.rng.randi_range(0, mine.size() - 1)]
	if not game.activate(pid, h.id):
		return
	var goal := -1
	for q in game.quests:
		if q.kind == "prov" and not q.closed and q.req == h.type and not q.done.has(pid):
			goal = q.prov
	if goal < 0 and game.ether_prov >= 0 and game.turn >= 10 and not game.players[pid].ether_used:
		goal = game.ether_prov
	if goal < 0:
		var army: Array = game.own_units(pid)
		goal = army[0].prov if not army.is_empty() else h.prov
	var steps := 0
	while game.hap > 0 and steps < 4 and game.heroes.has(h):
		steps += 1
		if game.quest_reason(pid, h.id) == "":
			game.do_quest(pid, h.id, "cb" if game.rng.randf() < 0.5 else "pv")
			break
		if game.ether_reason(pid, h.id) == "":
			game.ether(pid, h.id, "r")
			continue
		var foes: Array = game.duel_targets(h)
		if not foes.is_empty() and game.comb(h) > game.comb(foes[0]) and h.pv > 1:
			game.duel(pid, h.id, foes[0].id, false)
			continue
		if h.prov == goal or not game.quest_here(h).is_empty():
			if game.quest_here(h).is_empty():
				break
			continue
		var to_goal: Dictionary = game.dist_map(goal)
		var best := -1
		var best_d: int = to_goal.get(h.prov, 99)
		for d in game.hero_reach(h):
			if to_goal.get(d, 99) < best_d:
				best_d = to_goal[d]
				best = d
		if best < 0 or not game.hero_move(pid, h.id, best):
			break
