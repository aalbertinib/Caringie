---
paths:
  - "scripts/net/net.gd"
  - "scripts/net/relay.gd"
  - "scripts/net/relay_server.gd"
  - "scripts/net/version.gd"
  - "scripts/app/updater.gd"
  - "scripts/core/game.gd"
  - "tools/relay/**"
---

# Caringie — online play, protocol, self-update

- **Host-authoritative.** Clients send orders; the host runs `game.gd` and sends the whole state back (`Game.to_state` / `load_state`).
- **Bump `NET_PROTOCOL`** (`scripts/net/version.gd`) on every breaking change the RPC fingerprint misses: the format of `Game.to_state` or of the sent save, the names or arguments of actions passed through `_c_act`, the content of the lobby cards, the start config or the server messages. The RPCs of `net.gd` (names, arguments, modes) and the Godot version count by themselves. Note the reason in that line's comment, as for 2–4.
- Two games play together only when their protocols are equal; the older side must upgrade, never the reverse.
- The relay server and the game must share `RELAY_PROTOCOL` (`scripts/net/relay.gd`); bump it when the relay wire format changes.
- Invite codes list several addresses (`a:p,[v6]:p,~ROOM@relay:p/token`); the joiner tries them in order (`net.gd` `_order`, `_try_next`). Plain codes are still accepted.
- `updater.gd` runs in exported builds only and never downgrades.

## Verify

| Check | Command |
|---|---|
| Host + player + game master | `godot --headless --path . -- --nettest-host=3`, then in two more shells `-- --nettest-join=127.0.0.1:24680` and `-- --nettest-mj=127.0.0.1:24680` (`--nettest-port=N` in every shell when 24680 is taken) |
| Leave and rejoin | `-- --nettest-rejoin=127.0.0.1:24680` (host `--nettest-host=2,decide`: the bot takes the house after 4 s) |
| Through the relay | `godot --headless --path . --script res://scripts/net/relay_server.gd -- --port=24711`; host `-- --nettest-host=3 --relay=127.0.0.1:24711 --relay-room=NETTEST`; join `-- --nettest-join=~NETTEST@127.0.0.1:24711` (prefix `127.0.0.1:1,` to test the fallback) |
| Resume the newest save | `-- --nettest-resume` |
| Self-update (exported build; `override.cfg` next to the exe with an older `config/version` and `[caringie] update/repo`) | `Caringie.exe --headless -- --updatetest`; exit 2 = no newer public release |
