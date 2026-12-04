class_name ProtocolUtility extends RefCounted
## Utility pour la gestion du protocole réseau : versioning, actions autorisées, rate limiting.
# 
# Contrats:
#   - action_allowed(method) -> bool : true si la méthode RPC est valide
#   - current_version() -> Dictionary : {version, rpc_methods}
#   - validate_auth(msg) -> Error : OK ou ERR_INVALID_DATA
#

const CARINGIE := "caringie"         # clé de mainshaking (authentification)
const MAX_ACTION_LENGTH := 32        # max longueur d'une méthode RPC pour éviter DoS
const MAX_STATE_SIZE := 16 << 20     # max taille des données d'état (16 Mo)
const MAX_LIST_LENGTH := 64          # max éléments dans un tableau reçu du client

# Méthodes RPC autorisées (actions reçues de clients)
const ACTIONS := [
	"add_unit",        # ajout d'une unité dans l'armée
	"build",           # construction à un endroit
	"end_turn",        # fin de tour par le joueur principal
	"move",            # déplacement d'une unité dans l'armée
	"order",           # instruction tactique depuis un héros
	"place_unit",      # placement initial (tour 1)
	"remove_unit",     # retrait d'une unité
	"reinforce",       # renfort depuis les réserves
	"scout",           # mission de reconnaissance
	"set_hero",        # sélection du héros
	"swap_units",      # échange de positions dans l'armée
]

# Messages handshake
const HELLO_MSG := {
	"caringie": "hello",
	"v": "",
	"p": ""  # payload
}

const WELCOME_MSG := {
	"caringie": "welcome",
	"v": "",
	"p": ""
}

# Limites de taux pour éviter les abus
const RATE_BURST := 60.0            # reqs avant coupure (taux soutenu)
const RATE_PER_S := 20.0            # tokens rechargés par seconde


static func action_allowed(method: String) -> bool:
	"""Vérifie si une méthode RPC est autorisée."""
	return method.length() <= MAX_ACTION_LENGTH and method in ACTIONS


static func current_version() -> Dictionary:
	"""Retourne la version actuelle du protocole."""
	return {
		"version": 1,
		"rpc_methods": ACTIONS.duplicate(),
		"author": "caringie",
		"description": "Protocol for Caringie game client-server communication"
	}


static func validate_auth(msg: Dictionary) -> Error:
	"""Vérifie un message d'authentification."""
	if msg.get("caringie", "") != CARINGIE:
		return ERR_INVALID_DATA
	if not msg.has("v") or msg.get("v", "") == "":
		return ERR_INVALID_DATA
	if not msg.has("p") or msg.get("p", "") == "":
		return ERR_INVALID_DATA
	return OK


static func validate_state_size(size: int) -> Error:
	"""Vérifie la taille de l'état reçu."""
	if size > MAX_STATE_SIZE:
		return ERR_INVALID_DATA   # Godot has no ERR_DATA_TOO_LARGE
	return OK


static func validate_list_length(list: Array) -> Error:
	"""Vérifie la longueur d'un tableau reçu."""
	if list.size() > MAX_LIST_LENGTH:
		return ERR_INVALID_DATA   # Godot has no ERR_DATA_TOO_LARGE
	return OK
