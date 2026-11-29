extends Node
## Partie en réseau (ENet). L'hôte fait tourner la seule partie (game.gd) : les
## autres joueurs lui envoient leurs ordres et reçoivent l'état complet après
## chaque changement. Aucune règle ici : main.gd applique, game.gd décide.
## Accès par Internet : l'hôte tente d'ouvrir le port sur sa box (UPnP) ; sinon
## redirection manuelle du port UDP, ou réseau privé (Tailscale, ZeroTier…).

const D = preload("res://scripts/data.gd")
const Look = preload("res://scripts/look.gd")
const Version = preload("res://scripts/version.gd")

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
## Versions incompatibles. upgrade : "me" (ce jeu est le plus ancien), "them" (l'autre),
## "both" (même numéro, protocoles différents) ; v : la version de l'autre.
signal version_refused(upgrade: String, v: String)

const PORT := 24680
const MAX_CLIENTS := 4   # 5 maisons jouables, dont celle de l'hôte

var role := ""           # "" (seul), "host", "client"
var lobby := {}          # id de pair -> choix : {"mj", "house", "heroes", "set", "genders"}
var resume := {}         # partie reprise : {"houses": maisons humaines sauvegardées, "turn"} ({} : nouvelle)
var in_game := false
## Maisons qu'aucun joueur n'a prises : "ai" (l'ordinateur), "mj" (le meneur : le maître
## du jeu, ou l'hôte s'il n'y en a pas) ou "idle" (elle passe ses tours). Choisi par le meneur.
var seats := {}
const SEATS := ["ai", "mj", "idle"]
## Maisons réservées par le meneur : aucun joueur ne peut les prendre (maison -> true).
## Libre et non réservée : n'importe quel joueur du salon peut la prendre.
var locked := {}
var chat: Array = []     # salon : {"who": nom ("" : message du salon), "text"}
var status := ""         # ligne d'état pour l'écran de mise en place
var code := ""           # adresse à donner aux autres (hôte)
var last_addr := ""      # client : adresse jointe (pour se reconnecter)
var refused := false     # client : l'hôte a refusé la dernière connexion (pas de nouvel essai automatique)
## Retour en cours de partie : l'hôte donne à chaque joueur une clé secrète au lancement.
var keys := {}           # hôte : clé -> fiche du salon de ce joueur (maison, MJ, nom)
var rejoin_key := ""     # client : clé envoyée à la connexion pour reprendre sa place
const REJOIN_WAIT := 10.0  # hôte : secondes laissées à un inconnu pour se présenter
## Garde-fous contre un pair malveillant : débit des demandes, tailles reçues.
const RATE_BURST := 60.0   # hôte : demandes d'un client d'affilée avant d'être coupé…
const RATE_PER_S := 20.0   # … rechargées à ce rythme
const MAX_STATE := 16 << 20  # client : octets d'un état décompressé ou d'une sauvegarde
const MAX_LIST := 64       # hôte : éléments d'une liste reçue d'un client
var _rate := {}            # hôte : id de pair -> {"t": jetons, "at": ms}
## Jeton d'invitation : tiré par l'hôte, dans le code et le lien (adresse:port/jeton).
## Sans lui, une connexion n'entre pas dans le salon et ne voit rien de la partie.
var token := ""            # hôte : celui de la partie ; client : celui du lien suivi
var _known := {}           # hôte : pairs qui ont donné le bon jeton
const TEST_TOKEN := "nettest"  # jeton fixe des tests réseau (--nettest-*)
var _thread: Thread
var _upnp: UPNP
var _upnp_port := 0
## Poignée de main des versions : avant toute RPC, pendant l'authentification de
## SceneMultiplayer (send_auth, octets bruts : indépendante de la table des RPC).
## Son format ne change JAMAIS : c'est lui qui permet à deux versions de se parler.
## Client -> hôte : JSON {"caringie": "hello", "v": version, "p": protocole}.
## Hôte -> client : JSON {"caringie": "welcome" | "refuse", "v", "p"}.
const AUTH_TIMEOUT := 10.0
const MAX_AUTH := 512
var _proto := ""           # Version.protocol(), calculé une fois


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail.call_deferred("Connexion impossible : vérifie l'adresse, et que l'hôte a ouvert son port."))
	multiplayer.server_disconnected.connect(func(): _fail.call_deferred("L'hôte a quitté la partie."))


func _exit_tree() -> void:
	leave()


func is_online() -> bool:
	return role != ""


func my_id() -> int:
	return multiplayer.get_unique_id() if role != "" else 1


# --- Ouvrir, rejoindre, quitter ----------------------------------------------

## Ouvre une partie ; "" si c'est fait, sinon la raison de l'échec.
func host(port: int, resume_info := {}, fixed_token := "") -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_CLIENTS) != OK:
		return "Impossible d'ouvrir le port %d (déjà utilisé ?)." % port
	_lock_down()
	multiplayer.multiplayer_peer = peer
	role = "host"
	token = fixed_token if fixed_token != "" else Crypto.new().generate_random_bytes(8).hex_encode()
	lobby = {1: {}}
	resume = resume_info
	seats = Dictionary(resume_info.get("seats", {})).duplicate()
	code = ""
	_set_status("Partie ouverte sur le port %d. Recherche de la box (UPnP)…" % port)
	_thread = Thread.new()
	_thread.start(_upnp_open.bind(port))
	lobby_changed.emit()
	return ""


## Lien d'invitation : caringie://join/<code codé>. Le code « adresse:port/jeton » y
## est brouillé (octets mêlés à une clé fixe, puis base64 d'URL) : l'adresse IP ne se lit
## pas en clair dans le lien partagé. Ce n'est pas un chiffrement : le jeton reste la
## seule protection (sans lui, personne n'entre). Un code en clair reste accepté.
const SCHEME := "caringie"
const _MIX := "Almyr-trone-vacant"


func link() -> String:
	return "%s://join/%s" % [SCHEME, encode_code(code)] if code != "" else ""


## Code à donner : adresse:port/jeton.
func _set_code(addr: String) -> void:
	code = "%s/%s" % [addr, token]


## Hôte : l'adresse mise dans le lien (adresse publique, réseau privé…) ; "" : rien à changer.
func set_public_addr(addr: String) -> String:
	addr = addr.strip_edges()
	if role != "host" or addr == "":
		return "Héberge d'abord une partie."
	if addr.count(":") == 0:
		addr += ":%d" % _port_of_code()
	var h := addr.substr(0, addr.rfind(":"))
	var p := addr.substr(addr.rfind(":") + 1).to_int()
	if h == "" or p <= 0 or p > 65535 or h.contains("/"):
		return "Adresse invalide : attendu « adresse » ou « adresse:port »."
	_set_code(addr)
	lobby_changed.emit()
	return ""


func _port_of_code() -> int:
	var a := code.get_slice("/", 0)
	return a.substr(a.rfind(":") + 1).to_int() if a.contains(":") else PORT


static func _mix(b: PackedByteArray) -> PackedByteArray:
	var k := _MIX.to_utf8_buffer()
	var out := b.duplicate()
	for i in out.size():
		out[i] = out[i] ^ k[i % k.size()] ^ ((i * 37 + 11) & 0xff)
	return out


## « adresse:port/jeton » -> texte court pour le lien. Forme 1 : IPv4, port, jeton
## hexadécimal (15 octets) ; forme 0 : le code tel quel (nom d'hôte, IPv6, autre jeton).
static func encode_code(raw: String) -> String:
	if raw == "":
		return ""
	var b := PackedByteArray()
	var addr := raw.get_slice("/", 0)
	var tk := raw.substr(addr.length() + 1)
	var host := addr.substr(0, addr.rfind(":")) if addr.count(":") == 1 else ""
	var port := addr.substr(addr.rfind(":") + 1).to_int() if addr.count(":") == 1 else 0
	var parts := host.split(".")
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


## Inverse de encode_code ; "" si le texte n'en vient pas.
static func decode_code(s: String) -> String:
	s = s.strip_edges().replace("-", "+").replace("_", "/")
	if s == "" or s.length() > 400 or s.length() % 4 == 1:   # % 4 == 1 : jamais du base64
		return ""
	for c in s:
		if not (c >= "0" and c <= "9" or c >= "a" and c <= "z" or c >= "A" and c <= "Z" or c == "+" or c == "/"):
			return ""
	while s.length() % 4 != 0:
		s += "="
	var b := _mix(Marshalls.base64_to_raw(s))
	if b.is_empty():
		return ""
	if b[0] == 1 and b.size() >= 8:
		return "%d.%d.%d.%d:%d/%s" % [b[1], b[2], b[3], b[4], (b[5] << 8) | b[6], b.slice(7).hex_encode()]
	if b[0] == 0:
		var t := b.slice(1).get_string_from_utf8()
		return t if t.contains("/") else ""
	return ""


## Jeton bien formé : 1 à 64 lettres ou chiffres ASCII.
static func _token_ok(t: String) -> bool:
	if t.is_empty() or t.length() > 64:
		return false
	for c in t:
		if not (c >= "0" and c <= "9" or c >= "a" and c <= "z" or c >= "A" and c <= "Z"):
			return false
	return true


## Code contenu dans un lien d'invitation (adresse:port/jeton), qu'il soit codé
## (encode_code) ou en clair ; un code nu passe tel quel.
static func parse_link(t: String) -> String:
	t = t.strip_edges().trim_prefix("\"").trim_suffix("\"")
	var pre := SCHEME + "://join/"
	if t.to_lower().begins_with(pre):
		t = t.substr(pre.length())
	t = t.trim_suffix("/").uri_decode()
	if not t.contains("/") and not t.contains(":"):
		var d := decode_code(t)
		if d != "":
			return d
	return t


## Se reconnecter à une partie en cours avec la clé reçue au lancement.
func rejoin(addr: String, key: String) -> String:
	var err := join(addr)
	if err == "":
		rejoin_key = key
		_set_status("Reconnexion à l'hôte…")
	return err


## addr : lien d'invitation ou code "adresse:port/jeton" (port par défaut si absent).
func join(addr: String) -> String:
	leave()
	refused = false
	addr = parse_link(addr)
	last_addr = addr
	var tk := ""
	var slash := addr.find("/")
	if slash >= 0:
		tk = addr.substr(slash + 1)
		addr = addr.substr(0, slash)
	if not _token_ok(tk):
		return "Code incomplet : il manque le jeton de l'hôte (adresse:port/jeton). Demande-lui son lien."
	var h := addr
	var port := PORT
	var i := addr.rfind(":")
	if i > 0 and addr.count(":") == 1:
		h = addr.substr(0, i)
		port = addr.substr(i + 1).to_int()
	if h == "" or port <= 0 or port > 65535:
		return "Adresse invalide : attendu « adresse:port »."
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(h, port) != OK:
		return "Impossible de joindre l'hôte (adresse du lien invalide ?)."
	_lock_down()
	multiplayer.multiplayer_peer = peer
	role = "client"
	token = tk
	lobby = {}
	_set_status("Connexion à l'hôte…")
	return ""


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
	lobby = {}
	resume = {}
	seats = {}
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


## Les clients ne parlent qu'à l'hôte : pas de relais entre clients, jamais d'objets décodés.
## Personne n'est connecté (aucune RPC) avant d'avoir montré une version compatible.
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


## Pair en cours d'authentification : le client se présente, l'hôte attend.
func _on_authenticating(id: int) -> void:
	if role == "client" and id == 1:
		_auth_send(1, "hello")


## Message d'authentification reçu (hôte : la présentation ; client : la réponse).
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
			if chat.is_empty() or chat.back().text != line:   # des essais répétés : une seule ligne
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


## Client : pourquoi l'hôte et lui ne jouent pas ensemble.
func _refuse_reason(upgrade: String, host_v: String) -> String:
	match upgrade:
		"me":
			return "Ton jeu (%s) est plus ancien que celui de l'hôte (%s) et n'est pas compatible : mets-le à jour." % [Version.current(), host_v]
		"them":
			return "L'hôte a un jeu plus ancien (%s) que le tien (%s), pas compatible : il doit le mettre à jour." % [host_v, Version.current()]
	return "Ton jeu et celui de l'hôte portent le même numéro (%s) mais ne sont pas compatibles (versions de développement) : installez tous deux la dernière version." % host_v


## Hôte : ligne du salon quand un joueur est refusé pour sa version.
func _refused_line(upgrade: String, v: String) -> String:
	match upgrade:
		"me":
			return "Un joueur avec un jeu plus récent (%s) n'a pas pu entrer : mets ton jeu à jour." % v
		"them":
			return "Un joueur avec un jeu plus ancien (%s) n'a pas pu entrer : il doit le mettre à jour." % v
	return "Un joueur avec un jeu incompatible (%s) n'a pas pu entrer." % v


## Hôte : vrai si ce client envoie trop de demandes ; il est alors coupé.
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


## Hôte : coupe un pair, après avoir laissé partir le motif éventuel (_s_refuse).
func _kick(id: int, delay := 0.0) -> void:
	var cut := func():
		if role == "host" and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id)
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(cut)
	else:
		cut.call()


## Hôte : refuse un pair et le coupe, même s'il ignore le refus.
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


## Dans un fil à part : discover() bloque quelques secondes.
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
	var lan := local_addresses()
	if u != null and ext != "":
		_upnp = u
		_upnp_port = port
		_set_code("%s:%d" % [ext, port])
		_set_status("Box ouverte automatiquement. Copie le lien d'invitation et donne-le aux autres joueurs.")
	else:
		_set_code("%s:%d" % [lan[0] if not lan.is_empty() else "127.0.0.1", port])
		_set_status("Ouverture automatique impossible (UPnP). Même réseau local : le lien suffit. Par Internet : redirige le port UDP %d de ta box vers ce PC et mets ton adresse publique dans « Adresse du lien », ou utilisez un réseau privé (Tailscale, ZeroTier) et son adresse." % port)


static func local_addresses() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String):
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


# --- Salon --------------------------------------------------------------------

## Hôte : un inconnu n'entre dans le salon qu'avec le jeton (_c_hello) ; sinon,
## ou s'il ne reprend pas sa place en cours de partie, il est coupé.
func _on_peer_connected(id: int) -> void:
	if role != "host":
		return
	get_tree().create_timer(REJOIN_WAIT).timeout.connect(func():
		if role == "host" and not lobby.has(id) and multiplayer.get_peers().has(id):
			if in_game and _known.has(id):  # bon lien, mais pas de place à reprendre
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
	_set_status("Connecté. Choisis ta maison ; l'hôte lance la partie.")


## Choix de ce joueur (maison, héros, couleurs) : gardé par l'hôte, montré à tous.
## Renvoie faux si le choix n'a pas pu partir (client pas encore connecté).
func set_pick(pick: Dictionary) -> bool:
	if role == "host":
		lobby[1] = _clean(pick)
		_push_lobby()
		return true
	if role == "client" and rejoin_key == "" and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_c_pick.rpc_id(1, pick)
		return true
	return false


static func _clean(p: Dictionary) -> Dictionary:
	var nm := str(p.get("name", "")).strip_edges().left(20)
	var ready: bool = p.get("ready", false) == true
	var house := str(p.get("house", ""))
	var s := str(p.get("set", ""))
	var heroes: Array = []
	var hl = p.get("heroes", [])
	for t in (hl if hl is Array and hl.size() <= MAX_LIST else []):
		if D.HERO_TYPES.has(str(t)) and not heroes.has(str(t)) and heroes.size() < 2:
			heroes.append(str(t))
	var genders := {}
	var gd = p.get("genders", {})
	if gd is Dictionary:
		for k in D.HERO_TYPES:
			genders[k] = "f" if str(gd.get(k, "m")) == "f" else "m"
	return {"mj": p.get("mj", false) == true, "name": nm, "ready": ready, "house": house if house in D.PLAYERS else "", "heroes": heroes,
		"set": s if Look.SETS.has(s) else "", "genders": genders}


func _push_lobby() -> void:
	lobby_changed.emit()
	if role == "host":
		_s_lobby.rpc(lobby, resume, seats, locked)


## Maisons et couleurs déjà prises par les autres joueurs.
func taken(key: String) -> Array:
	var out := []
	for id in lobby:
		if id != my_id() and lobby[id].get(key, "") != "":
			out.append(lobby[id][key])
	return out


## Ce qui empêche l'hôte de lancer la partie ([] : prêt).
func problems() -> Array:
	var out := []
	var houses := []
	var sets := []
	var mjs := 0
	var names := {}
	for id in lobby:
		var p: Dictionary = lobby[id]
		var who := name_of(id)
		# chaque joueur a un nom, et deux joueurs n'ont pas exactement le même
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
				continue  # maître du jeu sans maison
		var need_heroes := resume.is_empty()
		if p.get("house", "") == "" or (need_heroes and p.get("heroes", []).size() != 2):
			out.append("%s n'a pas fini ses choix" % who)
			continue
		if not resume.is_empty() and not p.house in resume.houses:
			out.append("%s n'était pas jouée dans la partie sauvegardée" % D.FACTIONS[p.house].n)
		if p.house in houses:
			out.append("deux joueurs ont pris %s" % D.FACTIONS[p.house].n)
		if is_locked(p.house):
			out.append("%s est réservée" % D.FACTIONS[p.house].n)
		houses.append(p.house)
		if p.set != "" and resume.is_empty():
			if p.set in sets:
				out.append("deux joueurs ont pris les mêmes couleurs")
			sets.append(p.set)
	if mjs > 1:
		out.append("un seul maître du jeu")
	return out


## Nom affiché d'un joueur du salon : celui qu'il a donné, sinon Hôte / Joueur n.
func name_of(id: int) -> String:
	var n: String = lobby.get(id, {}).get("name", "")
	if n != "":
		return n
	if id == 1:
		return "Hôte"
	return "Joueur %d" % (lobby.keys().find(id) + 1)


## Message de discussion du salon (hôte : diffusé à tous).
func say(text: String) -> void:
	text = text.strip_edges().left(300)
	if text == "" or in_game:
		return
	if role == "host":
		_add_chat(1, text)
	elif role == "client":
		_c_chat.rpc_id(1, text)


## id 0 : message du salon lui-même (arrivées, départs).
func _add_chat(id: int, text: String) -> void:
	var e := {"who": name_of(id) if id != 0 else "", "text": text}
	chat.append(e)
	if chat.size() > 100:
		chat.pop_front()
	chat_changed.emit()
	_s_chat.rpc(e)


## Qui décide des maisons libres et joue celles à "mj" : le maître du jeu, sinon l'hôte.
func lead_peer() -> int:
	var m := mj_peer()
	return m if m != 0 else 1


func i_lead() -> bool:
	return role != "" and lead_peer() == my_id()


func seat(pid: String) -> String:
	return seats.get(pid, "ai")


## Meneur : qui joue une maison libre. L'hôte applique et diffuse.
func set_seat(pid: String, v: String) -> void:
	if not pid in D.PLAYERS or not v in SEATS or in_game:
		return
	if role == "host" and lead_peer() == 1:
		seats[pid] = v
		_push_lobby()
	elif role == "client" and i_lead():
		_c_seat.rpc_id(1, pid, v)


func is_locked(pid: String) -> bool:
	return locked.get(pid, false) == true


## Meneur : réserve une maison libre (personne ne peut la prendre) ou la rouvre.
## Refusé si un joueur la tient déjà.
func set_lock(pid: String, on: bool) -> void:
	if not pid in D.PLAYERS or in_game or peer_of(pid) != 0:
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


## Hôte : fait sortir un joueur du salon (avant le lancement).
func exclude(id: int) -> void:
	if role != "host" or in_game or id == 1 or not lobby.has(id):
		return
	_add_chat(0, "%s a été exclu du salon." % name_of(id))
	lobby.erase(id)
	_known.erase(id)
	_push_lobby()
	_refuse(id, "L'hôte t'a fait sortir du salon.")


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


# --- Partie -------------------------------------------------------------------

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


## Hôte : renvoie la partie à un joueur revenu (même forme que le lancement).
func send_rejoin(peer: int, cfg: Dictionary) -> void:
	_s_start.rpc_id(peer, cfg)


func send_state(peer: int, s: Dictionary) -> void:
	var raw := var_to_bytes(s)
	_s_state.rpc_id(peer, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())


func send_act(method: String, args: Array) -> void:
	_c_act.rpc_id(1, method, args)


## Hôte : copie de la sauvegarde à chaque joueur, pour que chacun puisse reprendre la partie.
func send_save(file_name: String, data: PackedByteArray) -> void:
	_s_save.rpc(file_name, data)


## Premier message de tout client : le jeton du lien. Bon : il entre dans le salon
## (en cours de partie, il peut ensuite reprendre sa place avec sa clé). Mauvais : coupé.
@rpc("any_peer", "call_remote", "reliable")
func _c_hello(tk: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id) or _known.has(id):
		return
	if tk.length() != token.length() or tk != token:
		_refuse(id, "Ce code n'ouvre pas cette partie : demande à l'hôte son lien actuel.")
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
		if first:  # annoncé au premier choix reçu, pour avoir son nom
			_add_chat(0, "%s rejoint le salon." % name_of(id))


## Un joueur revient avec sa clé. Hors partie (l'hôte a relancé un salon) : il y entre
## comme les autres. Si sa place est encore tenue par une ancienne connexion, elle cède.
@rpc("any_peer", "call_remote", "reliable")
func _c_rejoin(key: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != "host" or _flood(id) or not _known.has(id):
		return
	if not in_game:
		_s_rejoin_lobby.rpc_id(id)
		return
	if lobby.has(id):
		return  # déjà à sa place : une seule clé par connexion
	if not keys.has(key):
		_refuse(id, "Cette partie ne te reconnaît pas : elle a peut-être été relancée.")
		return
	var entry: Dictionary = keys[key]
	for old in lobby.keys():
		if old != 1 and lobby[old].get("key", "") == key:
			lobby.erase(old)  # avant la déconnexion : elle ne compte pas comme un départ
			multiplayer.multiplayer_peer.disconnect_peer(old)
	var e := entry.duplicate()
	e["key"] = key
	lobby[id] = e
	peer_back.emit(id, e)


@rpc("authority", "call_remote", "reliable")
func _s_rejoin_lobby() -> void:
	rejoin_key = ""
	_set_status("La partie n'est plus en cours : l'hôte a ouvert un nouveau salon. Choisis ta maison.")


@rpc("authority", "call_remote", "reliable")
func _s_key(key: String, game_id: String) -> void:
	key_received.emit(key, game_id)


@rpc("any_peer", "call_remote", "reliable")
func _c_seat(pid: String, v: String) -> void:
	if role == "host" and not _flood(multiplayer.get_remote_sender_id()) and not in_game and multiplayer.get_remote_sender_id() == mj_peer() and pid in D.PLAYERS and v in SEATS:
		seats[pid] = v
		_push_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _c_lock(pid: String, on: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "host" and not _flood(id) and not in_game and id == mj_peer() and pid in D.PLAYERS and peer_of(pid) == 0:
		_apply_lock(pid, on)


@rpc("any_peer", "call_remote", "reliable")
func _c_chat(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "host" and not _flood(id) and not in_game and lobby.has(id):
		text = text.left(300).strip_edges()
		if text != "":
			_add_chat(id, text)


## Client : ligne de discussion reçue, réduite à deux textes courts.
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
func _s_lobby(l: Dictionary, r: Dictionary, st: Dictionary, lk: Dictionary) -> void:
	lobby = l
	resume = r
	seats = st
	locked = lk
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
		return  # taille annoncée absurde : pas d'allocation géante
	var raw := data.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return
	var s = bytes_to_var(raw)  # sans objets : bytes_to_var ne les décode jamais
	if s is Dictionary:
		state_received.emit(s)


@rpc("authority", "call_remote", "reliable")
func _s_refuse(reason: String) -> void:
	refused = true
	_fail.call_deferred(reason)
