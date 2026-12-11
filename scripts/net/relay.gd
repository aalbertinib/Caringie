class_name Relay
extends RefCounted
## Online relay. When the direct connection to the host fails (closed router, CGNAT, firewall),
## the host and the players all connect outbound to a relay server that forwards the packets of
## a lobby. The relay decides nothing: the invite token and the version are still checked by
## the host (net.gd). Nothing is encrypted, no more than with a direct connection.
##
## Wire (ENet, 2 channels: 0 reliable and ordered, 1 unreliable):
##   byte 0 = 0: control, JSON (UTF-8) after it;
##   byte 0 = 1: data; bytes 1-4: peer (recipient towards the relay, source from the
##   relay; the host is 1), byte 5: game channel, byte 6: mode, then the payload.
## Control, player -> relay: {"op": "host", "rp", "room"?} | {"op": "join", "rp", "room", "id"}
##   | {"op": "kick", "id"} (host);
## relay -> player: {"op": "room", "room"} | {"op": "joined", "id"} | {"op": "in", "id"}
##   | {"op": "out", "id"} | {"op": "error", "why"}.
## HostPeer and ClientPeer are MultiplayerPeers: SceneMultiplayer sees no difference.

const RELAY_PROTOCOL := 1
const DEFAULT_PORT := 24681
const KIND_CTRL := 0
const KIND_DATA := 1
const MAX_PACKET := 24 << 20   # a compressed state (net.gd: MAX_STATE uncompressed) fits in it
const MAX_CTRL := 1024
const ROOM_CHARS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"


## Wire functions, also called by the inner classes (Relay.Wire.parse_addr…).
class Wire:
	## "host:port", "[ipv6]:port", "host" or a bare IPv6 -> [host, port]; [] if invalid.
	static func parse_addr(addr: String, def_port: int) -> Array:
		addr = addr.strip_edges()
		var h := addr
		var p := def_port
		if addr.begins_with("["):
			var e := addr.find("]")
			if e < 0:
				return []
			h = addr.substr(1, e - 1)
			var rest := addr.substr(e + 1)
			if rest.begins_with(":"):
				p = rest.substr(1).to_int() if rest.substr(1).is_valid_int() else 0
			elif rest != "":
				return []
		elif addr.count(":") == 1:
			h = addr.get_slice(":", 0)
			var ps := addr.get_slice(":", 1)
			p = ps.to_int() if ps.is_valid_int() else 0
		if h == "" or h.contains("/") or h.contains(",") or h.contains("@") or p <= 0 or p > 65535:
			return []
		return [h, p]


	## [host, port] -> text (brackets around an IPv6).
	static func join_addr(h: String, p: int) -> String:
		return ("[%s]:%d" if h.contains(":") else "%s:%d") % [h, p]


	static func room_ok(r: String) -> bool:
		if r.length() < 4 or r.length() > 16:
			return false
		for c in r:
			if not (c >= "0" and c <= "9" or c >= "A" and c <= "Z" or c >= "a" and c <= "z"):
				return false
		return true


	static func new_room() -> String:
		var b := Crypto.new().generate_random_bytes(10)
		var s := ""
		for x in b:
			s += ROOM_CHARS[x % ROOM_CHARS.length()]
		return s


	static func ctrl_packet(d: Dictionary) -> PackedByteArray:
		var b := PackedByteArray([KIND_CTRL])
		b.append_array(JSON.stringify(d).to_utf8_buffer())
		return b


	static func data_packet(peer_id: int, channel: int, mode: int, payload: PackedByteArray) -> PackedByteArray:
		var b := PackedByteArray()
		b.resize(7)
		b[0] = KIND_DATA
		b.encode_u32(1, peer_id)
		b[5] = channel & 0xff
		b[6] = mode & 0xff
		b.append_array(payload)
		return b


	## Received packet -> ["ctrl", Dictionary] | ["data", peer, channel, mode, payload] | [].
	static func read(b: PackedByteArray) -> Array:
		if b.is_empty():
			return []
		if b[0] == KIND_CTRL:
			if b.size() > MAX_CTRL:
				return []
			var d = JSON.parse_string(b.slice(1).get_string_from_utf8())
			return ["ctrl", d] if d is Dictionary else []
		if b[0] == KIND_DATA and b.size() >= 7 and b.size() <= MAX_PACKET:
			var mode := int(b[6])
			if mode > MultiplayerPeer.TRANSFER_MODE_RELIABLE:
				return []
			return ["data", b.decode_u32(1), int(b[5]), mode, b.slice(7)]
		return []


	## Send according to the game mode: reliable on channel 0, the rest on channel 1.
	static func send(p: ENetPacketPeer, pkt: PackedByteArray, mode: int) -> void:
		if mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE:
			p.send(0, pkt, ENetPacketPeer.FLAG_RELIABLE)
		else:
			p.send(1, pkt, ENetPacketPeer.FLAG_UNSEQUENCED if mode == MultiplayerPeer.TRANSFER_MODE_UNRELIABLE else 0)


# --- Player side: the link to the relay ------------------------------------

class Link extends RefCounted:
	var conn: ENetConnection
	var peer: ENetPacketPeer
	var up := false

	func open(h: String, p: int) -> bool:
		conn = ENetConnection.new()
		if conn.create_host(1, 2) != OK:
			conn = null
			return false
		peer = conn.connect_to_host(h, p, 2)
		if peer == null:
			close()
			return false
		return true

	## Events since the last call: ["up"], ["down"], ["ctrl", d], ["data", peer, channel, mode, payload].
	func poll() -> Array:
		var out := []
		while conn != null:
			var ev: Array = conn.service()
			var t: int = ev[0]
			if t == ENetConnection.EVENT_NONE:
				break
			if t == ENetConnection.EVENT_CONNECT:
				up = true
				out.append(["up"])
			elif t == ENetConnection.EVENT_DISCONNECT or t == ENetConnection.EVENT_ERROR:
				out.append(["down"])
				_drop()
			elif t == ENetConnection.EVENT_RECEIVE:
				var m := Wire.read((ev[1] as ENetPacketPeer).get_packet())
				if not m.is_empty():
					out.append(m)
		return out

	func ctrl(d: Dictionary) -> void:
		if up:
			peer.send(0, Wire.ctrl_packet(d), ENetPacketPeer.FLAG_RELIABLE)

	func data(id: int, channel: int, mode: int, payload: PackedByteArray) -> void:
		if up:
			Wire.send(peer, Wire.data_packet(id, channel, mode, payload), mode)

	func close() -> void:
		if conn != null and peer != null and up:
			peer.peer_disconnect()
			conn.flush()
		_drop()

	func _drop() -> void:
		up = false
		if conn != null:
			conn.destroy()
		conn = null
		peer = null


## Player: talks to the host (peer 1) through the relay.
class ClientPeer extends MultiplayerPeerExtension:
	var link := Link.new()
	var room := ""
	var my := 0
	var status := MultiplayerPeer.CONNECTION_DISCONNECTED
	var why := ""            # refusal from the relay ("room": unknown lobby, "full", "version"…)
	var inbox: Array = []    # [payload, channel, mode]
	var t_ch := 0
	var t_mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var refuse := false

	func start(h: String, p: int, room_code: String) -> bool:
		room = room_code
		my = 2 + randi() % 0x7ffffff0
		if not link.open(h, p):
			return false
		status = MultiplayerPeer.CONNECTION_CONNECTING
		return true

	func _poll() -> void:
		for e in link.poll():
			match e[0]:
				"up":
					link.ctrl({"op": "join", "rp": RELAY_PROTOCOL, "room": room, "id": my})
				"down":
					_drop()
				"ctrl":
					var d: Dictionary = e[1]
					if str(d.get("op", "")) == "joined" and status == MultiplayerPeer.CONNECTION_CONNECTING:
						status = MultiplayerPeer.CONNECTION_CONNECTED
						peer_connected.emit(1)
					elif str(d.get("op", "")) == "error":
						why = str(d.get("why", ""))
						link.close()
						_drop()
				"data":
					if status == MultiplayerPeer.CONNECTION_CONNECTED and e[1] == 1:
						inbox.append([e[4], e[2], e[3]])

	func _drop() -> void:
		var was := status
		status = MultiplayerPeer.CONNECTION_DISCONNECTED
		inbox.clear()
		if was == MultiplayerPeer.CONNECTION_CONNECTED:
			peer_disconnected.emit(1)

	func _get_available_packet_count() -> int:
		return inbox.size()

	func _get_packet_script() -> PackedByteArray:
		return inbox.pop_front()[0] if not inbox.is_empty() else PackedByteArray()

	func _get_packet_peer() -> int:
		return 1

	func _get_packet_channel() -> int:
		return inbox[0][1] if not inbox.is_empty() else 0

	func _get_packet_mode() -> MultiplayerPeer.TransferMode:
		return inbox[0][2] if not inbox.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE

	func _put_packet_script(buf: PackedByteArray) -> Error:
		if status != MultiplayerPeer.CONNECTION_CONNECTED:
			return ERR_UNCONFIGURED
		link.data(1, t_ch, t_mode, buf)
		return OK

	func _get_max_packet_size() -> int:
		return MAX_PACKET

	func _set_transfer_channel(c: int) -> void:
		t_ch = c

	func _get_transfer_channel() -> int:
		return t_ch

	func _set_transfer_mode(m: MultiplayerPeer.TransferMode) -> void:
		t_mode = m

	func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
		return t_mode

	func _set_target_peer(_p: int) -> void:
		pass   # a player talks only to the host

	func _is_server() -> bool:
		return false

	func _is_server_relay_supported() -> bool:
		return false

	func _get_unique_id() -> int:
		return my

	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return status

	func _set_refuse_new_connections(b: bool) -> void:
		refuse = b

	func _is_refusing_new_connections() -> bool:
		return refuse

	func _disconnect_peer(p: int, force: bool) -> void:
		if p == 1:
			_close()
			if not force:
				peer_disconnected.emit.call_deferred(1)

	func _close() -> void:
		link.close()
		status = MultiplayerPeer.CONNECTION_DISCONNECTED
		inbox.clear()


## Host: a direct ENet server (as before) and, in addition, a seat on the relay.
## The two kinds of players are mixed under a single MultiplayerPeer.
class HostPeer extends MultiplayerPeerExtension:
	signal relay_changed(room: String, why: String)   # room "": no relay (any more)
	var direct: ENetMultiplayerPeer
	var link: Link
	var max_clients := 4
	var direct_ids := {}
	var relay_ids := {}
	var room := ""
	var want_room := ""
	var inbox: Array = []    # [payload, peer, channel, mode]
	var target := 0
	var t_ch := 0
	var t_mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var refuse := false
	var open := false

	func start(port: int, max_c: int) -> Error:
		max_clients = max_c
		direct = ENetMultiplayerPeer.new()
		var err := direct.create_server(port, max_c)
		if err != OK:
			direct = null
			return err
		direct.peer_connected.connect(func(id: int):
			direct_ids[id] = true
			peer_connected.emit(id))
		direct.peer_disconnected.connect(func(id: int):
			if direct_ids.erase(id):
				peer_disconnected.emit(id))
		open = true
		return OK

	func use_relay(h: String, p: int, wish := "") -> bool:
		link = Link.new()
		want_room = wish
		if not link.open(h, p):
			link = null
			return false
		return true

	func _poll() -> void:
		if direct != null:
			direct.poll()
			while direct != null and direct.get_available_packet_count() > 0:
				var from := direct.get_packet_peer()
				var ch := direct.get_packet_channel()
				var mode := direct.get_packet_mode()
				inbox.append([direct.get_packet(), from, ch, mode])
		if link == null:
			return
		for e in link.poll():
			if link == null:
				break   # relay lost by an earlier event of this batch
			match e[0]:
				"up":
					link.ctrl({"op": "host", "rp": RELAY_PROTOCOL, "room": want_room})
				"down":
					_relay_lost("down")
				"ctrl":
					_ctrl(e[1])
				"data":
					if relay_ids.has(e[1]):
						inbox.append([e[4], e[1], e[2], e[3]])

	func _ctrl(d: Dictionary) -> void:
		var id := int(d.get("id", 0))
		match str(d.get("op", "")):
			"room":
				room = str(d.get("room", ""))
				relay_changed.emit(room, "")
			"in":
				if id <= 1 or relay_ids.has(id) or direct_ids.has(id) or refuse or relay_ids.size() + direct_ids.size() >= max_clients:
					link.ctrl({"op": "kick", "id": id})
				else:
					relay_ids[id] = true
					peer_connected.emit(id)
			"out":
				if relay_ids.erase(id):
					peer_disconnected.emit(id)
			"error":
				_relay_lost(str(d.get("why", "")))

	func _relay_lost(why: String) -> void:
		for id in relay_ids.keys():
			peer_disconnected.emit(id)
		relay_ids.clear()
		room = ""
		if link != null:
			link.close()
		link = null
		relay_changed.emit("", why)

	func _get_available_packet_count() -> int:
		return inbox.size()

	func _get_packet_script() -> PackedByteArray:
		return inbox.pop_front()[0] if not inbox.is_empty() else PackedByteArray()

	func _get_packet_peer() -> int:
		return inbox[0][1] if not inbox.is_empty() else 0

	func _get_packet_channel() -> int:
		return inbox[0][2] if not inbox.is_empty() else 0

	func _get_packet_mode() -> MultiplayerPeer.TransferMode:
		return inbox[0][3] if not inbox.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE

	func _put_packet_script(buf: PackedByteArray) -> Error:
		if not open:
			return ERR_UNCONFIGURED
		if target > 0:
			if relay_ids.has(target):
				link.data(target, t_ch, t_mode, buf)
				return OK
			if direct_ids.has(target):
				return _direct_put(target, buf)
			return ERR_INVALID_PARAMETER
		# 0: everyone; -n: everyone except n
		for id in relay_ids:
			if id != -target:
				link.data(id, t_ch, t_mode, buf)
		if not direct_ids.is_empty() and not (direct_ids.size() == 1 and direct_ids.has(-target)):
			return _direct_put(target if direct_ids.has(-target) else 0, buf)
		return OK

	func _direct_put(to: int, buf: PackedByteArray) -> Error:
		direct.transfer_channel = t_ch
		direct.transfer_mode = t_mode
		direct.set_target_peer(to)
		return direct.put_packet(buf)

	func _get_max_packet_size() -> int:
		return MAX_PACKET

	func _set_transfer_channel(c: int) -> void:
		t_ch = c

	func _get_transfer_channel() -> int:
		return t_ch

	func _set_transfer_mode(m: MultiplayerPeer.TransferMode) -> void:
		t_mode = m

	func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
		return t_mode

	func _set_target_peer(p: int) -> void:
		target = p

	func _is_server() -> bool:
		return true

	func _is_server_relay_supported() -> bool:
		return false

	func _get_unique_id() -> int:
		return 1

	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return MultiplayerPeer.CONNECTION_CONNECTED if open else MultiplayerPeer.CONNECTION_DISCONNECTED

	func _set_refuse_new_connections(b: bool) -> void:
		refuse = b
		if direct != null:
			direct.refuse_new_connections = b

	func _is_refusing_new_connections() -> bool:
		return refuse

	func _disconnect_peer(p: int, force: bool) -> void:
		if relay_ids.has(p):
			relay_ids.erase(p)
			link.ctrl({"op": "kick", "id": p})
			if not force:
				peer_disconnected.emit.call_deferred(p)
		elif direct != null and direct_ids.has(p):
			direct.disconnect_peer(p, force)
			if force:
				direct_ids.erase(p)

	func _close() -> void:
		if link != null:
			link.close()
		link = null
		if direct != null:
			direct.close()
		direct = null
		direct_ids.clear()
		relay_ids.clear()
		inbox.clear()
		open = false


# --- The relay server (scripts/net/relay_server.gd runs it) ----------------

class Server extends RefCounted:
	const MAX_PEERS := 2048
	const MAX_ROOMS := 512
	const MAX_IN_ROOM := 8
	const BYTES_BURST := 64 << 20   # per peer: bytes in a row…
	const BYTES_PER_S := 8 << 20    # … refilled at this rate
	const PKTS_BURST := 600.0
	const PKTS_PER_S := 300.0
	var conn: ENetConnection
	var rooms := {}   # room -> {"host": ENetPacketPeer, "clients": {id: ENetPacketPeer}}
	var who := {}     # ENetPacketPeer -> {"room", "id", "b", "n", "at"}

	func start(port: int) -> Error:
		conn = ENetConnection.new()
		return conn.create_host_bound("*", port, MAX_PEERS, 2)

	func step() -> void:
		while true:
			var ev: Array = conn.service()
			var t: int = ev[0]
			var p: ENetPacketPeer = ev[1]
			if t == ENetConnection.EVENT_NONE or t == ENetConnection.EVENT_ERROR:
				break
			if t == ENetConnection.EVENT_CONNECT:
				who[p] = {"room": "", "id": 0, "b": float(BYTES_BURST), "n": PKTS_BURST, "at": Time.get_ticks_msec()}
			elif t == ENetConnection.EVENT_DISCONNECT:
				_gone(p)
			elif t == ENetConnection.EVENT_RECEIVE:
				var pkt := p.get_packet()
				if who.has(p) and _rate_ok(p, pkt.size()):
					_recv(p, pkt)
				elif who.has(p):
					_gone(p)
					p.peer_disconnect_now()

	func _rate_ok(p: ENetPacketPeer, size: int) -> bool:
		var w: Dictionary = who[p]
		var now := Time.get_ticks_msec()
		var dt := (now - int(w.at)) / 1000.0
		w.at = now
		w.b = minf(BYTES_BURST, w.b + dt * BYTES_PER_S) - size
		w.n = minf(PKTS_BURST, w.n + dt * PKTS_PER_S) - 1.0
		return w.b >= 0.0 and w.n >= 0.0

	func _recv(p: ENetPacketPeer, pkt: PackedByteArray) -> void:
		var m := Wire.read(pkt)
		if m.is_empty():
			return
		var w: Dictionary = who[p]
		if m[0] == "ctrl":
			var d: Dictionary = m[1]
			var op := str(d.get("op", ""))
			if w.room == "" and (op == "host" or op == "join") and int(d.get("rp", 0)) != RELAY_PROTOCOL:
				_err(p, "version")
			elif w.room == "" and op == "host":
				_host(p, str(d.get("room", "")))
			elif w.room == "" and op == "join":
				_join(p, str(d.get("room", "")), int(d.get("id", 0)))
			elif op == "kick" and w.id == 1 and rooms.has(w.room):
				var c: ENetPacketPeer = rooms[w.room].clients.get(int(d.get("id", 0)))
				if c != null:
					c.peer_disconnect_later()
			return
		if w.room == "" or not rooms.has(w.room):
			return
		var r: Dictionary = rooms[w.room]
		if w.id == 1:
			var c: ENetPacketPeer = r.clients.get(int(m[1]))
			if c != null:
				Wire.send(c, Wire.data_packet(1, m[2], m[3], m[4]), m[3])
		else:
			Wire.send(r.host, Wire.data_packet(w.id, m[2], m[3], m[4]), m[3])

	func _host(p: ENetPacketPeer, wish: String) -> void:
		if rooms.size() >= MAX_ROOMS:
			_err(p, "full")
			return
		var code := wish if Wire.room_ok(wish) and not rooms.has(wish) else Wire.new_room()
		while rooms.has(code):
			code = Wire.new_room()
		rooms[code] = {"host": p, "clients": {}}
		who[p].room = code
		who[p].id = 1
		p.send(0, Wire.ctrl_packet({"op": "room", "room": code}), ENetPacketPeer.FLAG_RELIABLE)
		print("relais : salon ouvert (%d salon(s), %d connexion(s))" % [rooms.size(), who.size()])

	func _join(p: ENetPacketPeer, code: String, id: int) -> void:
		if not rooms.has(code):
			_err(p, "room")
			return
		var r: Dictionary = rooms[code]
		if id <= 1 or r.clients.has(id):
			_err(p, "id")
			return
		if r.clients.size() >= MAX_IN_ROOM:
			_err(p, "full")
			return
		r.clients[id] = p
		who[p].room = code
		who[p].id = id
		p.send(0, Wire.ctrl_packet({"op": "joined", "id": id}), ENetPacketPeer.FLAG_RELIABLE)
		(r.host as ENetPacketPeer).send(0, Wire.ctrl_packet({"op": "in", "id": id}), ENetPacketPeer.FLAG_RELIABLE)

	func _err(p: ENetPacketPeer, why: String) -> void:
		p.send(0, Wire.ctrl_packet({"op": "error", "why": why}), ENetPacketPeer.FLAG_RELIABLE)
		p.peer_disconnect_later()

	func _gone(p: ENetPacketPeer) -> void:
		if not who.has(p):
			return
		var w: Dictionary = who[p]
		who.erase(p)
		if w.room == "" or not rooms.has(w.room):
			return
		var r: Dictionary = rooms[w.room]
		if w.id == 1:
			for c in r.clients.values():
				(c as ENetPacketPeer).peer_disconnect_later()
			rooms.erase(w.room)
			print("relais : salon fermé (%d salon(s), %d connexion(s))" % [rooms.size(), who.size()])
		elif r.clients.get(w.id) == p:
			r.clients.erase(w.id)
			(r.host as ENetPacketPeer).send(0, Wire.ctrl_packet({"op": "out", "id": w.id}), ENetPacketPeer.FLAG_RELIABLE)
