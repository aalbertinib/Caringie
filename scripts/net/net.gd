class_name Net
extends Node
## Networked game (ENet). The host runs the only game (game.gd): the
## other players send it their orders and receive the full state after
## each change. No rules here: main.gd applies, game.gd decides.
## Internet access: the link carries several addresses, tried in order by the
## player (same network first, then public IPv4 opened by UPnP, IPv6, address written
## by the host); lastly the relay (relay.gd, address caringie/net/relay), reached
## outbound by both sides: it works behind any router or CGNAT.
signal lobby_changed
signal status_changed
signal started(cfg: Dictionary)
signal state_received(s: Dictionary)
signal act_received(peer: int, method: String, args: Array)
signal peer_lost(peer: int, entry: Dictionary)
signal save_received(file_name: String, data: PackedByteArray)
signal chat_changed
signal peer_back(peer: int, entry: Dictionary)
signal key_received(key: String, game_id: String)
signal closed(reason: String)
## Incompatible versions. upgrade: "me" (this game is the older one), "them" (the other),
## "both" (same number, different protocols); v: the other's version.
signal version_refused(upgrade: String, v: String)

const PORT := 24680
const MAX_CLIENTS := 4   # 5 playable houses, including the host's
const DIRECT_WAIT := 4.0   # client: seconds for a direct try before the next one
const RELAY_WAIT := 10.0   # client: seconds for the try through the relay

var role := ""           # "" (solo), "host", "client"
var lobby := {}          # peer id -> choices: {"mj", "house", "heroes", "set", "genders"}
var resume := {}         # resumed game: {"houses": saved human houses, "turn"} ({}: new game)
var in_game := false
## Houses no player has taken: "ai" (the computer), "mj" (the lead: the game
## master, or the host if there is none) or "idle" (it skips its turns). Chosen by the lead.
var seats := {}
const SEATS := ["ai", "mj", "idle"]
## Houses reserved by the lead: no player can take them (house -> true).
## Free and not reserved: any player in the lobby can take it.
var locked := {}
## Style of each computer house (house -> AI.PROFILES key; missing: at random). Chosen by the lead.
var ai_styles := {}
var chat: Array = []     # lobby: {"who": name ("": lobby message), "text"}
var status := ""         # status line for the setup screen
var code := ""           # host: "address,address,~LOBBY@relay/token" to give to the others
var last_addr := ""      # client: address joined (to reconnect)
var refused := false     # client: the host refused the last connection (no automatic retry)
## Return mid-game: the host gives each player a secret key at launch.
var keys := {}           # host: key -> lobby card of this player (house, game master, name)
var rejoin_key := ""     # client: key sent on connection to take one's seat back
const REJOIN_WAIT := 10.0  # host: seconds given to a stranger to introduce themselves
## Safeguards against a malicious peer: request rate, sizes received.
const RATE_BURST := 60.0   # host: requests from a client in a row before being cut off…
const RATE_PER_S := 20.0   # … refilled at this rate
const MAX_STATE := 16 << 20  # client: bytes of a decompressed state or of a save
const MAX_LIST := 64       # host: items of a list received from a client
var _rate := {}            # host: peer id -> {"t": tokens, "at": ms}
## Invite token: drawn by the host, in the code and the link (address:port/token).
## Without it, a connection does not enter the lobby and sees nothing of the game.
var token := ""            # host: the game's own; client: the one from the followed link
var _known := {}           # host: peers that gave the right token
const TEST_TOKEN := "nettest"  # fixed token of the network tests (--nettest-*)
var _thread: Thread
var _upnp: UPNP
var _upnp_port := 0
## Version handshake: before any RPC, during the authentication of
## SceneMultiplayer (send_auth, raw bytes: independent of the RPC table).
## Its format NEVER changes: it is what lets two versions talk to each other.
## Client -> host: JSON {"caringie": "hello", "v": version, "p": protocol}.
## Host -> client: JSON {"caringie": "welcome" | "refuse", "v", "p"}.
const AUTH_TIMEOUT := 10.0
const MAX_AUTH := 512
var _proto := ""           # Version.protocol(), computed once
## Host: what it takes to make the link. _upnp_state: "wait", "ok", "cgnat" (the router answers but
## its address is not public), "fail"; _relay_state: "" (no relay), "wait", "ok", "fail".
var _port := PORT
var _manual := ""
var _public := ""
var _upnp_state := ""
var _relay_state := ""
var _relay_at := ""
var _relay_room := ""
var _relay_wish := ""
## Client: link addresses still to try; each try has its number (old ones are cancelled).
var _tries: Array = []
var _try_total := 0
var _try_gen := 0
var _tried_relay := false
var _relay_why := ""


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_conn_failed)
	multiplayer.server_disconnected.connect(func(): _fail.call_deferred("L'hôte a quitté la partie."))


func _exit_tree() -> void:
	leave()


func is_online() -> bool:
	return role != ""


func my_id() -> int:
	return multiplayer.get_unique_id() if role != "" else 1


# --- Open, join, leave ----------------------------------------------

## Opens a game; "" if done, otherwise the reason for the failure.
func host(port: int, resume_info := {}, fixed_token := "") -> String:
	leave()
	var peer := Relay.HostPeer.new()
	if peer.start(port, MAX_CLIENTS) != OK:
		return "Impossible d'ouvrir le port %d (déjà utilisé ?)." % port
	_lock_down()
	multiplayer.multiplayer_peer = peer
	role = "host"
	token = fixed_token if fixed_token != "" else Crypto.new().generate_random_bytes(8).hex_encode()
	lobby = {1: {}}
	resume = resume_info
	seats = Dictionary(resume_info.get("seats", {})).duplicate()
	ai_styles = {}
	code = ""
	_port = port
	_upnp_state = "wait"
	_relay_wish = _arg("--relay-room=")
	peer.relay_changed.connect(_on_relay)
	_relay_connect()
	_set_status("Partie ouverte sur le port %d. Recherche de la box (UPnP)…" % port)
	_thread = Thread.new()
	_thread.start(_upnp_open.bind(port))
	lobby_changed.emit()
	return ""


## Relay address: --relay=host:port, otherwise the one written by the host (RELAY_FILE), otherwise
## caringie/net/relay (written at release, empty by default). "": no relay.
const RELAY_FILE := "user://relay.cfg"


static func relay_host_port() -> String:
	var a := _arg("--relay=")
	if a != "":
		return a
	if not _testing():
		var r := saved_relay()
		if r != "":
			return r
	return str(ProjectSettings.get_setting("caringie/net/relay", "")).strip_edges()


static func _testing() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(x: String): return x.begins_with("--nettest") or x == "--autotest" or x.begins_with("--shot"))


## The relay written by the host in the lobby; "": none.
static func saved_relay() -> String:
	var c := ConfigFile.new()
	if c.load(RELAY_FILE) != OK:
		return ""
	return str(c.get_value("relay", "addr", "")).strip_edges()


## Host: chooses (or removes, with "") the relay, keeps it for the next games and
## connects to it right away. "" if done, otherwise the reason.
func set_relay(addr: String) -> String:
	addr = addr.strip_edges()
	if addr != "" and Relay.Wire.parse_addr(addr, Relay.DEFAULT_PORT).is_empty():
		return "Adresse de relais invalide : attendu « adresse » ou « adresse:port »."
	if not _testing():
		var c := ConfigFile.new()
		c.set_value("relay", "addr", addr)
		c.save(RELAY_FILE)
	var peer := multiplayer.multiplayer_peer as Relay.HostPeer
	if role == "host" and peer != null:
		_relay_room = ""   # cleared first: _on_relay does not restart the old relay
		if peer.link != null:
			peer._relay_lost("replaced")
		_relay_wish = _arg("--relay-room=")
		_relay_connect()
		_rebuild_code()
		_refresh_status()
	return ""


static func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


## Host: takes a seat on the relay (if there is one); the link gains it when it arrives.
func _relay_connect() -> void:
	var peer := multiplayer.multiplayer_peer as Relay.HostPeer
	var ra := relay_host_port()
	if peer == null or ra == "":
		_relay_state = ""
		return
	var hp := Relay.Wire.parse_addr(ra, Relay.DEFAULT_PORT)
	if hp.is_empty() or not peer.use_relay(hp[0], hp[1], _relay_wish):
		_relay_state = "fail"
		return
	_relay_state = "wait"
	_relay_at = Relay.Wire.join_addr(hp[0], hp[1])
	get_tree().create_timer(RELAY_WAIT).timeout.connect(func():
		if role == "host" and _relay_state == "wait" and multiplayer.multiplayer_peer == peer:
			peer._relay_lost("timeout"))


func _on_relay(room: String, _why: String) -> void:
	if role != "host":
		return
	var had := _relay_room
	if room != "":
		_relay_state = "ok"
		_relay_room = room
		_relay_wish = room   # after a drop, the same lobby: the link already given stays good
	else:
		_relay_state = "fail"
		var peer := multiplayer.multiplayer_peer as Relay.HostPeer
		if had != "" and peer != null:   # relay lost along the way: new try, same lobby
			get_tree().create_timer(5.0).timeout.connect(func():
				if role == "host" and multiplayer.multiplayer_peer == peer and _relay_state == "fail":
					_relay_connect()
					_refresh_status())
	_rebuild_code()
	_refresh_status()


## Invite link: caringie://join/<encoded code>. The "address:port/token" code is
## scrambled in it (bytes mixed with a fixed key, then URL base64): the IP address is not
## readable in the shared link. It is not encryption: the token remains the
## only protection (without it, nobody gets in). A plain code is still accepted.
const SCHEME := "caringie"
const _MIX := "Almyr-trone-vacant"


## Link to share: a web page (docs/join/, on GitHub Pages) that opens the game. Discord
## and other messengers make only http(s) links clickable, not caringie://.
## The code follows "#": it is never sent to the page's server. Without a known repo
## (game launched from the editor), the direct caringie:// link.
func link() -> String:
	if code == "":
		return ""
	var page := join_page()
	return (page + "#" + encode_code(code)) if page != "" else app_link()


## Link the installed game receives (registered by main.gd, _register_link).
func app_link() -> String:
	return "%s://join/%s" % [SCHEME, encode_code(code)] if code != "" else ""


## https://<account>.github.io/<repo>/ from caringie/update/repo ("": unknown).
static func join_page() -> String:
	var repo := str(ProjectSettings.get_setting("caringie/update/repo", "")).strip_edges()
	var parts := repo.split("/")
	if parts.size() != 2 or parts[0] == "" or parts[1] == "":
		return ""
	return "https://%s.github.io/%s/" % [parts[0].to_lower(), parts[1]]


## Host: the code "address,address,…,~LOBBY@relay/token", rebuilt at each new
## address. The player tries them in the order that suits them (_order).
func _rebuild_code() -> void:
	if role != "host" or _upnp_state == "wait":
		return
	var c := []
	if _manual != "":
		c.append(_manual)
	if _public != "":
		c.append(Relay.Wire.join_addr(_public, _port))
	var v6 := global_v6()
	if not v6.is_empty():
		c.append(Relay.Wire.join_addr(v6[0], _port))
	for a in local_addresses().slice(0, 2):
		c.append(Relay.Wire.join_addr(a, _port))
	if c.is_empty():
		c.append("127.0.0.1:%d" % _port)
	if _relay_state == "ok":
		if "--relay-only" in OS.get_cmdline_user_args():   # tests: the relay alone
			c.clear()
		c.append("~%s@%s" % [_relay_room, _relay_at])
	code = "%s/%s" % [",".join(c), token]
	lobby_changed.emit()


## Host: one more address, put at the head of the link (public IP with a port opened by
## hand, Tailscale, ZeroTier, domain name…).
func set_public_addr(addr: String) -> String:
	if role != "host":
		return "Hébergez d'abord une partie."
	if addr.strip_edges() == "":
		return "Saisissez d'abord une adresse."
	var hp := Relay.Wire.parse_addr(addr, _port)
	if hp.is_empty():
		return "Adresse invalide : attendu « adresse » ou « adresse:port »."
	_manual = Relay.Wire.join_addr(hp[0], hp[1])
	_rebuild_code()
	return ""


static func _mix(b: PackedByteArray) -> PackedByteArray:
	var k := _MIX.to_utf8_buffer()
	var out := b.duplicate()
	for i in out.size():
		out[i] = out[i] ^ k[i % k.size()] ^ ((i * 37 + 11) & 0xff)
	return out


## "address,address,…/token" -> short text for the link. Form 2 (the shortest):
## each address in a few bytes (_enc2); forms 1 and 0, older, are still read:
## 1 = an IPv4 and a hexadecimal token, 0 = the code as is.
static func encode_code(raw: String) -> String:
	if raw == "":
		return ""
	var e2 := _enc2(raw)
	if not e2.is_empty():
		return Marshalls.raw_to_base64(_mix(e2)).replace("+", "-").replace("/", "_").replace("=", "")
	var b := PackedByteArray()
	var addr := raw.get_slice("/", 0)
	var tk := raw.substr(addr.length() + 1)
	var host_part := addr.substr(0, addr.rfind(":")) if addr.count(":") == 1 else ""
	var port := addr.substr(addr.rfind(":") + 1).to_int() if addr.count(":") == 1 else 0
	var parts := host_part.split(".")
	var v4 := parts.size() == 4 and Array(parts).all(func(x): return x.is_valid_int() and x.to_int() >= 0 and x.to_int() <= 255)
	if v4 and port > 0 and port <= 65535 and tk.length() % 2 == 0 and tk.is_valid_hex_number() and tk.length() <= 64:
		b.append(1)
		for x in parts:
			b.append(x.to_int())
		b.append(port >> 8)
		b.append(port & 0xff)
		b.append_array(tk.hex_decode())
	else:
		b.append(0)
		b.append_array(raw.to_utf8_buffer())
	return Marshalls.raw_to_base64(_mix(b)).replace("+", "-").replace("/", "_").replace("=", "")


## Inverse of encode_code; "" if the text does not come from it.
static func decode_code(s: String) -> String:
	s = s.strip_edges().replace("-", "+").replace("_", "/")
	if s == "" or s.length() > 900 or s.length() % 4 == 1:   # % 4 == 1: never base64
		return ""
	for c in s:
		if not (c >= "0" and c <= "9" or c >= "a" and c <= "z" or c >= "A" and c <= "Z" or c == "+" or c == "/"):
			return ""
	while s.length() % 4 != 0:
		s += "="
	var b := _mix(Marshalls.base64_to_raw(s))
	if b.is_empty():
		return ""
	if b[0] == 2:
		return _dec2(b)
	if b[0] == 1 and b.size() >= 8:
		return "%d.%d.%d.%d:%d/%s" % [b[1], b[2], b[3], b[4], (b[5] << 8) | b[6], b.slice(7).hex_encode()]
	if b[0] == 0:
		var t := b.slice(1).get_string_from_utf8()
		return t if t.contains("/") else ""
	return ""


# --- Form 2 of the code: bytes ----------------------------------------------------
# [2] then a card per address, then [0 or 1] and the token. Card: one byte of kind
# (upper 4 bits) and flags (lower 4), then its data. Flag 8: port written
# (2 bytes); without it, the default port (PORT, or Relay.DEFAULT_PORT for a relay).
#   0x1_ IPv4 (4 bytes) · 0x5_ 192.168.x.y (2 bytes) · 0x2_ IPv6 (16 bytes)
#   0x4_ name (length, UTF-8) · 0x3_ relay: 10-letter room packed into 7 bytes
#        (flag 1: room written in full, length then letters), flag 2: relay
#        address (a card); without it, this published game's relay (caringie/net/relay).
# End: 0 + hexadecimal token as bytes, or 1 + token as is.

## Card of a direct address; [] if it cannot be written that way.
static func _host_rec(h: String, port: int, def_port: int) -> PackedByteArray:
	var b := PackedByteArray()
	var pf := 0 if port == def_port else 8
	var o := _octets(h)
	var v6 := _v6_bytes(h)
	if not o.is_empty() and o[0] == 192 and o[1] == 168:
		b.append(0x50 | pf)
		b.append_array([o[2], o[3]])
	elif not o.is_empty():
		b.append(0x10 | pf)
		b.append_array(o)
	elif v6.size() == 16:
		b.append(0x20 | pf)
		b.append_array(v6)
	else:
		var u := h.to_utf8_buffer()
		if u.is_empty() or u.size() > 255:
			return PackedByteArray()
		b.append(0x40 | pf)
		b.append(u.size())
		b.append_array(u)
	if pf:
		b.append_array([port >> 8, port & 0xff])
	return b


## This published game's relay, normalized ("host:port"); "": none.
static func _default_relay() -> String:
	var r := str(ProjectSettings.get_setting("caringie/net/relay", "")).strip_edges()
	var hp := Relay.Wire.parse_addr(r, Relay.DEFAULT_PORT) if r != "" else []
	return Relay.Wire.join_addr(hp[0], hp[1]) if not hp.is_empty() else ""


static func _enc2(raw: String) -> PackedByteArray:
	var slash := raw.rfind("/")
	if slash < 0:
		return PackedByteArray()
	var tk := raw.substr(slash + 1)
	var b := PackedByteArray([2])
	for a in raw.substr(0, slash).split(",", false):
		a = a.strip_edges()
		if a.begins_with("~"):
			var at := a.find("@")
			var relay_target := Relay.Wire.parse_addr(a.substr(at + 1), Relay.DEFAULT_PORT) if at > 0 else []
			var room := a.substr(1, at - 1) if at > 0 else ""
			if relay_target.is_empty() or not Relay.Wire.room_ok(room):
				return PackedByteArray()
			var packed := _room_pack(room)
			var dflt := _default_relay() != "" and Relay.Wire.join_addr(relay_target[0], relay_target[1]) == _default_relay()
			b.append(0x30 | (0 if not packed.is_empty() else 1) | (0 if dflt else 2))
			if not packed.is_empty():
				b.append_array(packed)
			else:
				b.append(room.length())
				b.append_array(room.to_ascii_buffer())
			if not dflt:
				var rr := _host_rec(relay_target[0], relay_target[1], Relay.DEFAULT_PORT)
				if rr.is_empty():
					return PackedByteArray()
				b.append_array(rr)
			continue
		var hp := Relay.Wire.parse_addr(a, PORT)
		if hp.is_empty():
			return PackedByteArray()
		var r := _host_rec(hp[0], hp[1], PORT)
		if r.is_empty():
			return PackedByteArray()
		b.append_array(r)
	if tk.length() % 2 == 0 and tk.length() > 0 and tk.length() <= 64 and tk.is_valid_hex_number() and tk == tk.to_lower():
		b.append(0)
		b.append_array(tk.hex_decode())
	elif _token_ok(tk):
		b.append(1)
		b.append_array(tk.to_ascii_buffer())
	else:
		return PackedByteArray()
	return b


## Inverse of _enc2 (without the form byte read); "" if the bytes do not come from it.
static func _dec2(b: PackedByteArray) -> String:
	var i := 1
	var out := []
	while i < b.size():
		var tag := b[i]
		i += 1
		if tag <= 1:   # end: the token
			var rest := b.slice(i)
			var tk := rest.hex_encode() if tag == 0 else rest.get_string_from_ascii()
			return "%s/%s" % [",".join(out), tk] if _token_ok(tk) else ""
		if tag >> 4 == 3:
			var room := ""
			if tag & 1:
				if i >= b.size() or i + 1 + b[i] > b.size():
					return ""
				room = b.slice(i + 1, i + 1 + b[i]).get_string_from_ascii()
				i += 1 + b[i]
			else:
				if i + 7 > b.size():
					return ""
				room = _room_unpack(b.slice(i, i + 7))
				i += 7
			var at := _default_relay()
			if tag & 2:
				var r := _host_read(b, i, Relay.DEFAULT_PORT)
				if r.is_empty():
					return ""
				at = r[0]
				i = r[1]
			if at == "" or not Relay.Wire.room_ok(room):
				return ""
			out.append("~%s@%s" % [room, at])
			continue
		var h := _host_read(b, i - 1, PORT)
		if h.is_empty():
			return ""
		out.append(h[0])
		i = h[1]
	return ""


## Reads an address card at index i: ["host:port", next index]; [] if damaged.
static func _host_read(b: PackedByteArray, i: int, def_port: int) -> Array:
	if i >= b.size():
		return []
	var tag := b[i]
	i += 1
	var h := ""
	match tag >> 4:
		1:
			if i + 4 > b.size():
				return []
			h = "%d.%d.%d.%d" % [b[i], b[i + 1], b[i + 2], b[i + 3]]
			i += 4
		5:
			if i + 2 > b.size():
				return []
			h = "192.168.%d.%d" % [b[i], b[i + 1]]
			i += 2
		2:
			if i + 16 > b.size():
				return []
			var g := []
			for k in 8:
				g.append("%x" % ((b[i + 2 * k] << 8) | b[i + 2 * k + 1]))
			h = ":".join(g)
			i += 16
		4:
			if i >= b.size() or i + 1 + b[i] > b.size():
				return []
			h = b.slice(i + 1, i + 1 + b[i]).get_string_from_utf8()
			i += 1 + b[i]
		_:
			return []
	var port := def_port
	if tag & 8:
		if i + 2 > b.size():
			return []
		port = (b[i] << 8) | b[i + 1]
		i += 2
	if h == "" or port <= 0:
		return []
	return [Relay.Wire.join_addr(h, port), i]


## IPv6 in 16 bytes; [] if it is not one (no "%" zone, no embedded IPv4).
static func _v6_bytes(s: String) -> PackedByteArray:
	if not s.contains(":") or s.contains("%") or s.contains(".") or s.count("::") > 1:
		return PackedByteArray()
	var head: Array = Array(s.get_slice("::", 0).split(":", false)) if s.contains("::") else Array(s.split(":"))
	var tail: Array = Array(s.substr(s.find("::") + 2).split(":", false)) if s.contains("::") else []
	var fill := 8 - head.size() - tail.size()
	if (s.contains("::") and fill < 1) or (not s.contains("::") and head.size() != 8):
		return PackedByteArray()
	var groups := head + (Array(range(fill)).map(func(_x): return "0") if s.contains("::") else []) + tail
	var out := PackedByteArray()
	for g in groups:
		if g == "" or g.length() > 4 or not g.is_valid_hex_number():
			return PackedByteArray()
		var n: int = String(g).hex_to_int()
		out.append_array([n >> 8, n & 0xff])
	return out


## Relay room (10 letters of Relay.ROOM_CHARS) in 7 bytes; [] otherwise.
static func _room_pack(room: String) -> PackedByteArray:
	var al: String = Relay.ROOM_CHARS
	if room.length() != 10:
		return PackedByteArray()
	var n := 0
	for c in room:
		var k := al.find(c)
		if k < 0:
			return PackedByteArray()
		n = n * al.length() + k
	var out := PackedByteArray()
	for k in 7:
		out.append((n >> (8 * (6 - k))) & 0xff)
	return out


static func _room_unpack(b: PackedByteArray) -> String:
	var al: String = Relay.ROOM_CHARS
	var n := 0
	for x in b:
		n = (n << 8) | x
	var s := ""
	for k in 10:
		s = al[n % al.length()] + s
		n /= al.length()
	return s


## Well-formed token: 1 to 64 ASCII letters or digits.
static func _token_ok(t: String) -> bool:
	if t.is_empty() or t.length() > 64:
		return false
	for c in t:
		if not (c >= "0" and c <= "9" or c >= "a" and c <= "z" or c >= "A" and c <= "Z"):
			return false
	return true


## Code contained in an invite link (address:port/token), whether encoded
## (encode_code) or plain; a bare code passes as is.
static func parse_link(t: String) -> String:
	t = t.strip_edges().trim_prefix("\"").trim_suffix("\"").trim_prefix("<").trim_suffix(">")   # <link>: Discord without a preview
	var pre := SCHEME + "://join/"
	if t.to_lower().begins_with(pre):
		t = t.substr(pre.length())
	elif t.to_lower().begins_with("http") and t.contains("#"):
		t = t.substr(t.find("#") + 1)   # invite page link: the code follows "#"
	t = t.trim_suffix("/").uri_decode()
	if not t.contains("/") and not t.contains(":"):
		var d := decode_code(t)
		if d != "":
			return d
	return t


## Is this link's host still online? Tries its addresses one after the other;
## a connection that succeeds (or a relay that still knows the room) is closed
## right away, before any introduction: the host forgets it without noting anything. Changes nothing here.
const PROBE_WAIT := 2.5   # seconds per direct address (the relay: RELAY_WAIT)
func probe(addr: String) -> bool:
	addr = parse_link(addr)
	var slash := addr.rfind("/")
	var cands := _order(Array((addr.substr(0, slash) if slash >= 0 else addr).split(",", false)))
	for c in cands:
		var peer: MultiplayerPeer
		var wait := PROBE_WAIT
		if str(c).begins_with("~"):
			var at := str(c).find("@")
			var room := str(c).substr(1, at - 1) if at > 0 else ""
			var hp := Relay.Wire.parse_addr(str(c).substr(at + 1), Relay.DEFAULT_PORT) if at > 0 else []
			var rp := Relay.ClientPeer.new()
			if hp.is_empty() or not Relay.Wire.room_ok(room) or not rp.start(hp[0], hp[1], room):
				continue
			peer = rp
			wait = RELAY_WAIT
		else:
			var hp := Relay.Wire.parse_addr(str(c), PORT)
			var ep := ENetMultiplayerPeer.new()
			if hp.is_empty() or ep.create_client(hp[0], hp[1]) != OK:
				continue
			peer = ep
		var t0 := Time.get_ticks_msec()
		var up := false
		while Time.get_ticks_msec() - t0 < wait * 1000.0 and is_inside_tree():
			peer.poll()
			var st := peer.get_connection_status()
			if st == MultiplayerPeer.CONNECTION_CONNECTED:
				up = true
				break
			if st == MultiplayerPeer.CONNECTION_DISCONNECTED:
				break
			await get_tree().process_frame
		peer.close()
		if up:
			return true
	return false


## Reconnect to a game in progress with the key received at launch.
func rejoin(addr: String, key: String) -> String:
	var err := join(addr)
	if err == "":
		rejoin_key = key
		_set_status("Reconnexion à l'hôte…")
	return err


## addr: invite link or code "address,address,…/token" (default port if absent).
## The addresses are tried one after the other (_try_next) until one answers.
func join(addr: String) -> String:
	leave()
	refused = false
	addr = parse_link(addr)
	last_addr = addr
	var slash := addr.rfind("/")
	var tk := addr.substr(slash + 1) if slash >= 0 else ""
	if not _token_ok(tk):
		return "Code incomplet : il manque le jeton de l'hôte (adresse:port/jeton). Demandez-lui son lien."
	_tries = _order(Array(addr.substr(0, slash).split(",", false)))
	if _tries.is_empty():
		return "Lien abîmé : aucune adresse lisible. Demandez à l'hôte de vous le renvoyer."
	_try_total = _tries.size()
	_lock_down()
	role = "client"
	token = tk
	lobby = {}
	_try_next()
	return ""


## Order of the tries: addresses of my local network, then public ones (IPv4, IPv6, names), then
## the relay; private addresses of another network, unreachable from here, dead last.
func _order(cands: Array) -> Array:
	var mine := local_addresses()
	var near := []
	var far := []
	var relay := []
	var other := []
	for x in cands:
		var c := str(x).strip_edges()
		if c.begins_with("~"):
			relay.append(c)
			continue
		var hp := Relay.Wire.parse_addr(c, PORT)
		if hp.is_empty():
			continue
		var h: String = hp[0]
		if h == "127.0.0.1" or h == "::1" or h == "localhost":
			near.append(c)
		elif is_private_v4(h):
			var pre := h.substr(0, h.rfind(".") + 1)
			if mine.any(func(m: String): return m.begins_with(pre)):
				near.append(c)
			else:
				other.append(c)
		else:
			far.append(c)
	if "--relay-only" in OS.get_cmdline_user_args() and not relay.is_empty():   # tests
		return relay
	return near + far + relay + other


## Client: tries the next address of the link.
func _try_next() -> void:
	_try_gen += 1
	var gen := _try_gen
	if _tries.is_empty():
		_fail.call_deferred(_no_answer())
		return
	var c: String = _tries.pop_front()
	var n := _try_total - _tries.size()
	var peer: MultiplayerPeer
	var wait := DIRECT_WAIT
	if c.begins_with("~"):
		var at := c.find("@")
		var room := c.substr(1, at - 1) if at > 0 else ""
		var hp := Relay.Wire.parse_addr(c.substr(at + 1), Relay.DEFAULT_PORT) if at > 0 else []
		var rp := Relay.ClientPeer.new()
		if hp.is_empty() or not Relay.Wire.room_ok(room) or not rp.start(hp[0], hp[1], room):
			_try_next()
			return
		peer = rp
		wait = RELAY_WAIT
		_tried_relay = true
	else:
		var hp := Relay.Wire.parse_addr(c, PORT)
		var ep := ENetMultiplayerPeer.new()
		if hp.is_empty() or ep.create_client(hp[0], hp[1]) != OK:
			_try_next()
			return
		peer = ep
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = peer   # before the state: main.gd reacts to it by talking to the peer
	_set_status("Connexion à l'hôte par le relais…" if peer is Relay.ClientPeer else "Connexion à l'hôte (adresse %d sur %d)…" % [n, _try_total])
	get_tree().create_timer(wait).timeout.connect(func():
		if gen == _try_gen and role == "client" and multiplayer.multiplayer_peer == peer \
				and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			_next_or_fail())


func _next_or_fail() -> void:
	var rp := multiplayer.multiplayer_peer as Relay.ClientPeer
	if rp != null and rp.why != "":
		_relay_why = rp.why
	_try_next()


func _on_conn_failed() -> void:
	var gen := _try_gen
	(func():
		if gen == _try_gen and role == "client":
			_next_or_fail()).call_deferred()


## Client: why no address of the link answered.
func _no_answer() -> String:
	match _relay_why:
		"room":
			return "Le relais ne connaît pas cette partie : elle est fermée, ou l'hôte l'a rouverte. Demandez-lui son lien actuel."
		"version":
			return "Le relais n'a pas la même version que votre jeu : mettez le jeu à jour."
		"full":
			return "Le relais est plein pour le moment : réessayez dans un instant."
	if _tried_relay:
		return "Connexion impossible : l'hôte ne répond ni en direct ni par le relais. Vérifiez que sa partie est toujours ouverte."
	return "Connexion impossible : l'hôte ne répond pas. S'il n'est pas sur votre réseau, sa box doit laisser passer le port UDP ; sinon, passez par Tailscale ou ZeroTier."


func leave() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if _upnp != null:
		_upnp.delete_port_mapping(_upnp_port, "UDP")
		_upnp = null
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = ""
	_try_gen += 1
	_tries = []
	_tried_relay = false
	_relay_why = ""
	_manual = ""
	_public = ""
	_upnp_state = ""
	_relay_state = ""
	_relay_room = ""
	lobby = {}
	resume = {}
	seats = {}
	ai_styles = {}
	locked = {}
	keys = {}
	_rate = {}
	_known = {}
	token = ""
	rejoin_key = ""
	chat = []
	in_game = false
	code = ""
	status = ""


## Clients talk only to the host: no relay between clients, never decoded objects.
## Nobody is connected (no RPC) before showing a compatible version.
func _lock_down() -> void:
	var sm := multiplayer as SceneMultiplayer
	if sm != null:
		sm.server_relay = false
		sm.allow_object_decoding = false
		sm.auth_timeout = AUTH_TIMEOUT
		sm.auth_callback = _on_auth
		if not sm.peer_authenticating.is_connected(_on_authenticating):
			sm.peer_authenticating.connect(_on_authenticating)
			sm.peer_authentication_failed.connect(_on_auth_failed)


func my_version() -> Dictionary:
	if _proto == "":
		_proto = Version.protocol()
	return {"v": Version.current(), "p": _proto}


func _auth_send(id: int, kind: String) -> void:
	var m := my_version()
	m["caringie"] = kind
	(multiplayer as SceneMultiplayer).send_auth(id, JSON.stringify(m).to_utf8_buffer())


## Peer being authenticated: the client introduces itself, the host waits.
func _on_authenticating(id: int) -> void:
	if role == "client" and id == 1:
		_try_gen += 1   # an address answered: no further tries
		_tries = []
		_auth_send(1, "hello")


## Authentication message received (host: the introduction; client: the reply).
func _on_auth(id: int, data: PackedByteArray) -> void:
	var sm := multiplayer as SceneMultiplayer
	var m = JSON.parse_string(data.get_string_from_utf8()) if data.size() <= MAX_AUTH else null
	if not m is Dictionary or not Version.valid(str(m.get("v", ""))):
		if role == "host":
			multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var theirs := {"v": str(m.v), "p": str(m.get("p", ""))}
	var meet := Version.meet(my_version(), theirs)
	if role == "host" and m.get("caringie") == "hello":
		_auth_send(id, "welcome" if meet.ok else "refuse")
		if meet.ok:
			sm.complete_auth(id)
		else:
			var line := _refused_line(meet.upgrade, theirs.v)
			if chat.is_empty() or chat.back().text != line:   # repeated tries: a single line
				_add_chat(0, line)
			version_refused.emit(meet.upgrade, theirs.v)
			_kick(id, 1.0)
	elif role == "client" and id == 1:
		if m.get("caringie") == "welcome" and meet.ok:
			sm.complete_auth(1)
			return
		refused = true
		version_refused.emit(meet.upgrade, theirs.v)
		_fail.call_deferred(_refuse_reason(meet.upgrade, theirs.v))


func _on_auth_failed(id: int) -> void:
	if role == "client" and id == 1 and not refused:
		_fail.call_deferred("L'hôte n'a pas répondu à la vérification des versions (il a peut-être un jeu trop ancien).")


## Client: why the host and it do not play together.
func _refuse_reason(upgrade: String, host_v: String) -> String:
	match upgrade:
		"me":
			return "Votre jeu (%s) est plus ancien que celui de l'hôte (%s) et n'est pas compatible : mettez-le à jour." % [Version.current(), host_v]
		"them":
			return "L'hôte a un jeu plus ancien (%s) que le vôtre (%s) et incompatible : il doit le mettre à jour." % [host_v, Version.current()]
	return "Votre jeu et celui de l'hôte portent le même numéro (%s) mais ne sont pas compatibles (versions de développement) : installez tous les deux la dernière version." % host_v


## Host: lobby line when a player is refused for their version.
func _refused_line(upgrade: String, v: String) -> String:
	match upgrade:
		"me":
			return "Un joueur avec un jeu plus récent (%s) n'a pas pu entrer : mettez votre jeu à jour." % v
		"them":
			return "Un joueur avec un jeu plus ancien (%s) n'a pas pu entrer : il doit le mettre à jour." % v
	return "Un joueur avec un jeu incompatible (%s) n'a pas pu entrer." % v


## Host: true if this client sends too many requests; it is then cut off.
func _flood(id: int) -> bool:
	var now := Time.get_ticks_msec()
	var b: Dictionary = _rate.get(id, {"t": RATE_BURST, "at": now})
	b.t = minf(RATE_BURST, b.t + (now - b.at) * RATE_PER_S / 1000.0) - 1.0
	b.at = now
	_rate[id] = b
	if b.t >= 0.0:
		return false
	_kick(id)
	return true


## Host: cuts off a peer, after letting any reason go out first (_s_refuse).
func _kick(id: int, delay := 0.0) -> void:
	var cut := func():
		if role == "host" and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id)
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(cut)
	else:
		cut.call()


## Host: refuses a peer and cuts it off, even if it ignores the refusal.
func _refuse(id: int, reason: String) -> void:
	_s_refuse.rpc_id(id, reason)
	_kick(id, 1.0)


func _fail(reason: String) -> void:
	var was := role
	leave()
	if was != "":
		closed.emit(reason)


func _set_status(t: String) -> void:
	status = t
	status_changed.emit()


## In a separate thread: discover() blocks for a few seconds.
func _upnp_open(port: int) -> void:
	var u := UPNP.new()
	var ok := false
	var ext := ""
	if u.discover(2000, 2) == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null and u.get_gateway().is_valid_gateway():
		ok = u.add_port_mapping(port, port, "Caringie", "UDP") == UPNP.UPNP_RESULT_SUCCESS
		ext = u.query_external_address()
	_upnp_done.call_deferred(u if ok else null, port, ext)


func _upnp_done(u: UPNP, port: int, ext: String) -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if role != "host":
		if u != null:
			u.delete_port_mapping(port, "UDP")
		return
	if u != null:
		_upnp = u
		_upnp_port = port
	if u != null and is_public_v4(ext):
		_public = ext
		_upnp_state = "ok"
	else:
		_upnp_state = "cgnat" if u != null and ext != "" else "fail"
	_rebuild_code()
	_refresh_status()


## Host: the status line says whether the link works over the Internet, and if not what to do.
func _refresh_status() -> void:
	if role != "host" or _upnp_state == "wait":
		return
	var t := ""
	if _upnp_state == "ok":
		t = "Box configurée automatiquement (UPnP) : le lien fonctionne par Internet."
	elif _relay_state == "ok":
		t = "Votre box n'a pas pu être configurée (UPnP), mais le lien passe aussi par le relais : il fonctionne par Internet."
	elif _relay_state == "wait":
		t = "Votre box n'a pas pu être configurée (UPnP). Connexion au relais…"
	else:
		var why := "Votre fournisseur d'accès partage votre adresse (CGNAT) : personne ne peut vous joindre directement par Internet." if _upnp_state == "cgnat" \
			else "Votre box n'a pas pu être configurée automatiquement (UPnP)."
		if _relay_state == "fail":
			why += " Le relais ne répond pas."
		var manual := "" if _upnp_state == "cgnat" else " Ou ouvrez le port UDP %d de votre box vers ce PC et saisissez votre adresse IP publique." % _port
		t = "%s\n• Même réseau (même Wi-Fi) : le lien fonctionne tel quel.\n• Sinon : utilisez Tailscale ou ZeroTier et saisissez votre adresse Tailscale / ZeroTier dans « Autre adresse pour le lien ».%s" % [why, manual]
	_set_status(t + "\nCopiez le lien d'invitation et envoyez-le aux autres joueurs.")


static func local_addresses() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


## Public IPv6 addresses of this PC (2000::/3: neither link-local nor private).
static func global_v6() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.contains(":") and not a.contains("%") and (a.begins_with("2") or a.begins_with("3")))


static func _octets(a: String) -> Array:
	var p := a.split(".")
	if p.size() != 4 or not Array(p).all(func(x: String): return x.is_valid_int() and x.to_int() >= 0 and x.to_int() <= 255):
		return []
	return Array(p).map(func(x: String): return x.to_int())


## Private networks 10/8, 172.16/12, 192.168/16.
static func is_private_v4(a: String) -> bool:
	var o := _octets(a)
	return not o.is_empty() and (o[0] == 10 or o[0] == 172 and o[1] >= 16 and o[1] < 32 or o[0] == 192 and o[1] == 168)


## Reachable from the Internet: neither private, nor shared by the provider (100.64/10, CGNAT),
## nor local, nor multicast.
static func is_public_v4(a: String) -> bool:
	var o := _octets(a)
	return not o.is_empty() and not is_private_v4(a) and not (o[0] == 0 or o[0] == 127 or o[0] >= 224
		or o[0] == 100 and o[1] >= 64 and o[1] < 128 or o[0] == 169 and o[1] == 254)


# --- Lobby --------------------------------------------------------------------

## Host: a stranger enters the lobby only with the token (_c_hello); otherwise,
## or if they do not take their seat back mid-game, they are cut off.
func _on_peer_connected(id: int) -> void:
	if role != "host":
		return
	get_tree().create_timer(REJOIN_WAIT).timeout.connect(func():
		if role == "host" and not lobby.has(id) and multiplayer.get_peers().has(id):
			if in_game and _known.has(id):  # right link, but no seat to take back
				_refuse(id, "La partie a déjà commencé : seuls ses joueurs peuvent y revenir.")
			else:
				multiplayer.multiplayer_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	_rate.erase(id)
	_known.erase(id)
	if role != "host" or not lobby.has(id):
		return
	var entry: Dictionary = lobby[id]
	var who := name_of(id)
	lobby.erase(id)
	if in_game:
		peer_lost.emit(id, entry)
	else:
		_add_chat(0, "%s quitte le salon." % who)
		_push_lobby()


func _on_connected() -> void:
	_c_hello.rpc_id(1, token)
	if rejoin_key != "":
		_c_rejoin.rpc_id(1, rejoin_key)
		return
	_set_status("Connecté. Choisissez votre maison ; l'hôte lancera la partie.")


## This player's choices (house, heroes, colours): kept by the host, shown to all.
## Returns false if the choice could not be sent (client not yet connected).
func set_pick(pick: Dictionary) -> bool:
	if role == "host":
		lobby[1] = _clean(pick)
		_push_lobby()
		return true
	# the host is a peer only once versions are checked (relay: connected before that)
	if role == "client" and rejoin_key == "" and multiplayer.get_peers().has(1):
		_c_pick.rpc_id(1, pick)
		return true
	return false


static func _clean(p: Dictionary) -> Dictionary:
	var nm := str(p.get("name", "")).strip_edges().left(20)
	var is_ready: bool = p.get("ready", false) == true
	var house := str(p.get("house", ""))
	var s := str(p.get("set", ""))
	var heroes: Array = []
	var hl = p.get("heroes", [])
	for t in (hl if hl is Array and hl.size() <= MAX_LIST else []):
		if GameData.HERO_TYPES.has(str(t)) and not heroes.has(str(t)) and heroes.size() < 2:
			heroes.append(str(t))
	var genders := {}
	var gd = p.get("genders", {})
	if gd is Dictionary:
		for k in GameData.HERO_TYPES:
			genders[k] = "f" if str(gd.get(k, "m")) == "f" else "m"
	return {"mj": p.get("mj", false) == true, "name": nm, "ready": is_ready, "house": house if house in GameData.PLAYERS else "", "heroes": heroes,
		"set": s if Look.SETS.has(s) else "", "genders": genders}


func _push_lobby() -> void:
	lobby_changed.emit()
	if role == "host":
		_s_lobby.rpc(lobby, resume, seats, locked, ai_styles)


## Houses and colours already taken by the other players.
func taken(key: String) -> Array:
	var out := []
	for id in lobby:
		if id != my_id() and lobby[id].get(key, "") != "":
			out.append(lobby[id][key])
	return out


## What prevents the host from starting the game ([]: ready).
func problems() -> Array:
	var out := []
	var houses := []
	var sets := []
	var mjs := 0
	var names := {}
	for id in lobby:
		var p: Dictionary = lobby[id]
		var who := name_of(id)
		# every player has a name, and no two players have exactly the same
		var nm: String = p.get("name", "")
		if nm == "":
			out.append("%s n'a pas de nom" % who)
		elif names.has(nm):
			out.append("deux joueurs s'appellent « %s »" % nm)
		names[nm] = true
		if id != 1 and not p.get("ready", false):
			out.append("%s n'est pas prêt" % who)
		if p.get("mj", false):
			mjs += 1
			if p.get("house", "") == "":
				continue  # game master without a house
		var need_heroes := resume.is_empty()
		if p.get("house", "") == "" or (need_heroes and p.get("heroes", []).size() != 2):
			out.append("%s n'a pas fini ses choix" % who)
			continue
		if not resume.is_empty() and not p.house in resume.houses:
			out.append("%s n'était pas jouée dans la partie sauvegardée" % GameData.FACTIONS[p.house].n)
		if p.house in houses:
			out.append("deux joueurs ont pris %s" % GameData.FACTIONS[p.house].n)
		if is_locked(p.house):
			out.append("%s est réservée" % GameData.FACTIONS[p.house].n)
		houses.append(p.house)
		if p.set != "" and resume.is_empty():
			if p.set in sets:
				out.append("deux joueurs ont pris les mêmes couleurs")
			sets.append(p.set)
	if mjs > 1:
		out.append("un seul maître du jeu")
	return out


## Displayed name of a lobby player: the one they gave, otherwise Hôte / Joueur n.
func name_of(id: int) -> String:
	var n: String = lobby.get(id, {}).get("name", "")
	if n != "":
		return n
	if id == 1:
		return "Hôte"
	return "Joueur %d" % (lobby.keys().find(id) + 1)


## Lobby chat message (host: broadcast to all).
func say(text: String) -> void:
	text = text.strip_edges().left(300)
	if text == "" or in_game:
		return
	if role == "host":
		_add_chat(1, text)
	elif role == "client":
		_c_chat.rpc_id(1, text)


## id 0: message from the lobby itself (arrivals, departures).
func _add_chat(id: int, text: String) -> void:
	var e := {"who": name_of(id) if id != 0 else "", "text": text}
	chat.append(e)
	if chat.size() > 100:
		chat.pop_front()
	chat_changed.emit()
	_s_chat.rpc(e)


## Who decides the free houses and plays those set to "mj": the game master, otherwise the host.
func lead_peer() -> int:
	var m := mj_peer()
	return m if m != 0 else 1


func i_lead() -> bool:
	return role != "" and lead_peer() == my_id()


func seat(pid: String) -> String:
	return seats.get(pid, "ai")


## Lead: who plays a free house. The host applies and broadcasts.
func set_seat(pid: String, v: String) -> void:
	if not pid in GameData.PLAYERS or not v in SEATS or in_game:
		return
	if role == "host" and lead_peer() == 1:
		seats[pid] = v
		_push_lobby()
	elif role == "client" and i_lead():
		_c_seat.rpc_id(1, pid, v)


func ai_style(pid: String) -> String:
	return str(ai_styles.get(pid, ""))


## Lead: the style of a computer house ("" = at random; pid "*" = every house).
## The host applies and broadcasts.
func set_ai_style(pid: String, v: String) -> void:
	if not (pid == "*" or pid in GameData.PLAYERS) or not (v == "" or AI.PROFILES.has(v)) or in_game:
		return
	if role == "host" and lead_peer() == 1:
		_apply_ai_style(pid, v)
	elif role == "client" and i_lead():
		_c_ai_style.rpc_id(1, pid, v)


func _apply_ai_style(pid: String, v: String) -> void:
	for f in (GameData.PLAYERS if pid == "*" else [pid]):
		if v == "":
			ai_styles.erase(f)
		else:
			ai_styles[f] = v
	_push_lobby()


func is_locked(pid: String) -> bool:
	return locked.get(pid, false) == true


## Lead: reserves a free house (nobody can take it) or reopens it.
## Refused if a player already holds it.
func set_lock(pid: String, on: bool) -> void:
	if not pid in GameData.PLAYERS or in_game or peer_of(pid) != 0:
		return
	if role == "host" and lead_peer() == 1:
		_apply_lock(pid, on)
	elif role == "client" and i_lead():
		_c_lock.rpc_id(1, pid, on)


func _apply_lock(pid: String, on: bool) -> void:
	if on:
		locked[pid] = true
	else:
		locked.erase(pid)
	_push_lobby()


## Host: removes a player from the lobby (before launch).
func exclude(id: int) -> void:
	if role != "host" or in_game or id == 1 or not lobby.has(id):
		return
	_add_chat(0, "%s a été exclu du salon." % name_of(id))
	lobby.erase(id)
	_known.erase(id)
	_push_lobby()
	_refuse(id, "L'hôte vous a fait sortir du salon.")


func mj_peer() -> int:
	for id in lobby:
		if lobby[id].get("mj", false):
			return id
	return 0


func pid_of(peer: int) -> String:
	return lobby.get(peer, {}).get("house", "")


func peer_of(pid: String) -> int:
	for id in lobby:
		if lobby[id].get("house", "") == pid:
			return id
	return 0


# --- Game -------------------------------------------------------------------

func start(cfg: Dictionary) -> void:
	in_game = true
	keys = {}
	var crypto := Crypto.new()
	for id in lobby:
		if id != 1:
			var k := crypto.generate_random_bytes(16).hex_encode()
			lobby[id]["key"] = k
			keys[k] = lobby[id].duplicate()
			_s_key.rpc_id(id, k, str(cfg.get("id", "")))
	_s_start.rpc(cfg)


## Host: sends the game back to a player who returned (same shape as the launch).
func send_rejoin(peer: int, cfg: Dictionary) -> void:
	_s_start.rpc_id(peer, cfg)


func send_state(peer: int, s: Dictionary) -> void:
	var raw := var_to_bytes(s)
	_s_state.rpc_id(peer, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())


func send_act(method: String, args: Array) -> void:
	_c_act.rpc_id(1, method, args)


## Host: a copy of the save to each player, so that everyone can resume the game.
func send_save(file_name: String, data: PackedByteArray) -> void:
	_s_save.rpc(file_name, data)


## First message of every client: the link's token. Right: it enters the lobby
## (mid-game, it can then take its seat back with its key). Wrong: cut off.
@rpc("any_peer", "call_remote", "reliable")
func _c_hello(tk: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id) or _known.has(id):
		return
	if tk.length() != token.length() or tk != token:
		_refuse(id, "Ce code n'ouvre pas cette partie : demandez à l'hôte son lien actuel.")
		return
	_known[id] = true
	if in_game:
		return
	lobby[id] = {}
	_push_lobby()
	_s_chat_log.rpc_id(id, chat)


@rpc("any_peer", "call_remote", "reliable")
func _c_pick(pick: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id):
		return
	if in_game and not lobby.has(id) and _known.has(id):
		_refuse(id, "La partie a déjà commencé.")
		return
	if role == "host" and not in_game and lobby.has(id):
		var first: bool = lobby[id].is_empty()
		lobby[id] = _clean(pick)
		_push_lobby()
		if first:  # announced at the first choice received, to have its name
			_add_chat(0, "%s rejoint le salon." % name_of(id))


## A player comes back with their key. Outside a game (the host relaunched a lobby): they enter
## it like the others. If their seat is still held by an old connection, it yields.
@rpc("any_peer", "call_remote", "reliable")
func _c_rejoin(key: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id) or not _known.has(id):
		return
	if not in_game:
		_s_rejoin_lobby.rpc_id(id)
		return
	if lobby.has(id):
		return  # already in their seat: a single key per connection
	if not keys.has(key):
		_refuse(id, "Cette partie ne vous reconnaît pas : elle a peut-être été relancée.")
		return
	var entry: Dictionary = keys[key]
	for old in lobby.keys():
		if old != 1 and lobby[old].get("key", "") == key:
			lobby.erase(old)  # before the disconnection: it does not count as a departure
			multiplayer.multiplayer_peer.disconnect_peer(old)
	var e := entry.duplicate()
	e["key"] = key
	lobby[id] = e
	peer_back.emit(id, e)


@rpc("authority", "call_remote", "reliable")
func _s_rejoin_lobby() -> void:
	rejoin_key = ""
	_set_status("La partie n'est plus en cours : l'hôte a ouvert un nouveau salon. Choisissez votre maison.")


@rpc("authority", "call_remote", "reliable")
func _s_key(key: String, game_id: String) -> void:
	key_received.emit(key, game_id)


@rpc("any_peer", "call_remote", "reliable")
func _c_seat(pid: String, v: String) -> void:
	if role == "host" and not _flood(multiplayer.get_remote_sender_id()) and not in_game and multiplayer.get_remote_sender_id() == mj_peer() and pid in GameData.PLAYERS and v in SEATS:
		seats[pid] = v
		_push_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _c_ai_style(pid: String, v: String) -> void:
	if role == "host" and not _flood(multiplayer.get_remote_sender_id()) and not in_game and multiplayer.get_remote_sender_id() == mj_peer() and (pid == "*" or pid in GameData.PLAYERS) and (v == "" or AI.PROFILES.has(v)):
		_apply_ai_style(pid, v)


@rpc("any_peer", "call_remote", "reliable")
func _c_lock(pid: String, on: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "host" and not _flood(id) and not in_game and id == mj_peer() and pid in GameData.PLAYERS and peer_of(pid) == 0:
		_apply_lock(pid, on)


@rpc("any_peer", "call_remote", "reliable")
func _c_chat(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "host" and not _flood(id) and not in_game and lobby.has(id):
		text = text.left(300).strip_edges()
		if text != "":
			_add_chat(id, text)


## Client: chat line received, reduced to two short texts.
static func _chat_line(e) -> Dictionary:
	if not e is Dictionary:
		return {}
	return {"who": str(e.get("who", "")).left(40), "text": str(e.get("text", "")).left(400)}


@rpc("authority", "call_remote", "reliable")
func _s_chat(e: Dictionary) -> void:
	var l := _chat_line(e)
	if l.is_empty():
		return
	chat.append(l)
	if chat.size() > 100:
		chat.pop_front()
	chat_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _s_chat_log(entries: Array) -> void:
	chat = []
	for e in entries.slice(-100):
		var l := _chat_line(e)
		if not l.is_empty():
			chat.append(l)
	chat_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _c_act(method: String, args: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id) or not in_game or not lobby.has(id):
		return
	if method.length() > 32 or args.size() > 8:
		return
	for a in args:
		if a is Array and a.size() > MAX_LIST:
			return
	act_received.emit(id, method, args)


@rpc("authority", "call_remote", "reliable")
func _s_lobby(l: Dictionary, r: Dictionary, st: Dictionary, lk: Dictionary, ai: Dictionary) -> void:
	lobby = l
	resume = r
	seats = st
	locked = lk
	ai_styles = ai
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _s_save(file_name: String, data: PackedByteArray) -> void:
	if file_name.is_valid_filename() and file_name.ends_with(".save") and file_name.length() <= 80 and data.size() <= MAX_STATE:
		save_received.emit(file_name, data)


@rpc("authority", "call_remote", "reliable")
func _s_start(cfg: Dictionary) -> void:
	in_game = true
	started.emit(cfg)


@rpc("authority", "call_remote", "reliable")
func _s_state(data: PackedByteArray, size: int) -> void:
	if size <= 0 or size > MAX_STATE or data.size() > MAX_STATE:
		return  # announced size absurd: no giant allocation
	var raw := data.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return
	var s = bytes_to_var(raw)  # without objects: bytes_to_var never decodes them
	if s is Dictionary:
		state_received.emit(s)


@rpc("authority", "call_remote", "reliable")
func _s_refuse(reason: String) -> void:
	refused = true
	_fail.call_deferred(reason)
