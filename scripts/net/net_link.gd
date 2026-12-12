class_name NetLink
extends RefCounted
## Invite codes and addresses, pure functions (no state): the code
## "address,address,~ROOM@relay/token" scrambled into a link (encode_code /
## decode_code, form 2 packs it into bytes), reading a pasted link back
## (parse_link), and this PC's local and public addresses.
## The byte layout is shared by every version: change it only with a new form.

const _MIX := "Almyr-trone-vacant"


## Scrambles (or unscrambles: it is its own inverse) bytes with the fixed _MIX key.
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
# (2 bytes); without it, the default port (Net.PORT, or Relay.DEFAULT_PORT for a relay).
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


## Form 2 of a code: raw "address,…/token" packed into bytes; [] if it cannot be.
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
		var hp := Relay.Wire.parse_addr(a, Net.PORT)
		if hp.is_empty():
			return PackedByteArray()
		var r := _host_rec(hp[0], hp[1], Net.PORT)
		if r.is_empty():
			return PackedByteArray()
		b.append_array(r)
	if tk.length() % 2 == 0 and tk.length() > 0 and tk.length() <= 64 and tk.is_valid_hex_number() and tk == tk.to_lower():
		b.append(0)
		b.append_array(tk.hex_decode())
	elif token_ok(tk):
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
			return "%s/%s" % [",".join(out), tk] if token_ok(tk) else ""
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
		var h := _host_read(b, i - 1, Net.PORT)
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


## A relay room name back from its 7 packed bytes.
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
static func token_ok(t: String) -> bool:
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
	var pre := Net.SCHEME + "://join/"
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


## This PC's IPv4 addresses on its networks (no loopback, no link-local).
static func local_addresses() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


## Public IPv6 addresses of this PC (2000::/3: neither link-local nor private).
static func global_v6() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.contains(":") and not a.contains("%") and (a.begins_with("2") or a.begins_with("3")))


## The 4 numbers of an IPv4 address; [] if it is not one.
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
