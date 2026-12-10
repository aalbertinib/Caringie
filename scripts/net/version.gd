class_name Version
extends RefCounted
## Game version and online compatibility.
## Version: application/config/version (project.godot). The published build overrides it with
## its tag (.github/workflows/release.yml): the tag "v1.2.3" gives "1.2.3".
## Protocol: two games play together online only if their protocols are equal.
## Otherwise the older one must update (never the reverse: no downgrading).

## Bump on every breaking change the RPC fingerprint does not see: format of
## Game.to_state or of the sent save, names or arguments of the actions passed through
## _c_act, content of the lobby cards, of the start config or of the server messages.
## The RPCs of net.gd (names, arguments, modes) and the Godot version count by themselves.
const NET_PROTOCOL := 7   # 7: start_rolls "dice" (second die), map adjacencies; 6: action "rename_hero" [hero, name]; 2: slimmed-down state (owners, logs_add), action "resync"; 3: multi-address link, relay; 4: turn-order dice rolled on click (action "dice" [house], dice_wait in the state); 5: "fallen" in the state, action "resupply" [province, ids], "battle" [.., hero], player names in the state


static func current() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if v != "" else "0.0.0"


## A well-formed tag or number: 1.2.3, v1.2.3, 1.2.3-rc1.
static var _re: RegEx   # compiled once (called on every handshake and every GitHub reply)
static func valid(v: String) -> bool:
	if _re == null:
		_re = RegEx.create_from_string("^[vV]?\\d{1,9}\\.\\d{1,9}\\.\\d{1,9}(-[0-9A-Za-z.]{1,40})?(\\+[0-9A-Za-z.]{1,40})?$")
	return v.length() <= 100 and _re.search(v.strip_edges()) != null


## [major, minor, patch, pre-release ("": final version)].
static func parse(v: String) -> Array:
	v = v.strip_edges().trim_prefix("v").trim_prefix("V")
	var plus := v.find("+")
	if plus >= 0:
		v = v.substr(0, plus)
	var pre := ""
	var dash := v.find("-")
	if dash >= 0:
		pre = v.substr(dash + 1)
		v = v.substr(0, dash)
	var n := v.split(".")
	return [n[0].to_int() if n.size() > 0 else 0, n[1].to_int() if n.size() > 1 else 0,
		n[2].to_int() if n.size() > 2 else 0, pre]


## -1 if a is older than b, 0 if equal, 1 if newer. A pre-release
## (1.2.0-rc1) comes before the final version (1.2.0).
static func compare(a: String, b: String) -> int:
	var x := parse(a)
	var y := parse(b)
	for i in 3:
		if x[i] != y[i]:
			return -1 if x[i] < y[i] else 1
	if x[3] == y[3]:
		return 0
	if x[3] == "":
		return 1
	if y[3] == "":
		return -1
	return _compare_pre(x[3], y[3])


## Pre-releases, like semver: dot-separated chunks, numbers compared as numbers
## (rc.2 < rc.10) and before words; on a tie, the shorter one first.
static func _compare_pre(a: String, b: String) -> int:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in mini(pa.size(), pb.size()):
		var na := pa[i].is_valid_int()
		var nb := pb[i].is_valid_int()
		if na and nb:
			if pa[i].to_int() != pb[i].to_int():
				return -1 if pa[i].to_int() < pb[i].to_int() else 1
		elif na != nb:
			return -1 if na else 1
		elif pa[i] != pb[i]:
			return -1 if pa[i] < pb[i] else 1
	return signi(pa.size() - pb.size())


## Fingerprint of what two games must share to play together: NET_PROTOCOL,
## the Godot version (major.minor) and the RPC table of net.gd. Godot numbers the RPCs
## in the order of their names: adding, removing or changing one shifts all the others,
## so any difference here is breaking.
static func protocol() -> String:
	var s: Script = Net
	var args := {}
	for m in s.get_script_method_list():
		args[m.name] = ",".join(m.args.map(func(a): return str(a.type)))
	var rpc: Dictionary = s.get_rpc_config()
	var names: Array = rpc.keys().map(func(k): return str(k))
	names.sort()
	var ev := Engine.get_version_info()
	var parts := ["godot %d.%d" % [ev.major, ev.minor]]
	for n in names:
		parts.append("%s(%s)%s" % [n, args.get(StringName(n), args.get(n, "")), JSON.stringify(rpc[StringName(n)], "", true)])
	return "%d-%s" % [NET_PROTOCOL, "|".join(parts).sha256_text().left(12)]


## What two games can do together. mine, theirs: {"v": version, "p": protocol}.
## {"ok": true if they play together, "upgrade": "" | "me" | "them" | "both"};
## "both": same number but different protocols (development versions).
static func meet(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	if str(mine.get("p", "")) == str(theirs.get("p", "?")):
		return {"ok": true, "upgrade": ""}
	var c := compare(str(mine.get("v", "0.0.0")), str(theirs.get("v", "0.0.0")))
	return {"ok": false, "upgrade": "me" if c < 0 else ("them" if c > 0 else "both")}
