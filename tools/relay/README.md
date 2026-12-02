# Caringie relay server (optional)

Online play works without it when the host's router opens the port (UPnP) or when everyone
is on the same network. The relay is for the other cases (router closed, carrier-grade NAT,
strict firewall): the host and the players all connect *out* to the relay, which forwards
the packets of each game. It decides nothing: the invite token and the version check stay
with the host. Traffic is not encrypted (direct play is not either).

## Run it

Any machine with a public IP and one open UDP port: a small VPS is enough (the relay only
forwards game messages; a game is a few MB per hour).

```sh
godot --headless --path /path/to/caringie --script res://scripts/net/relay_server.gd -- --port=24681
```

- `godot` is the Godot 4.7 binary for that OS (on Linux: `Godot_v4.7.x-stable_linux.x86_64`).
- The default port is 24681 (UDP). Open it in the server's firewall.
- It must be the same relay protocol as the players' game (`RELAY_PROTOCOL` in
  `scripts/net/relay.gd`): update the relay along with the game when that number changes.
- Limits per relay (in `relay.gd`, `Server`): 512 games, 8 players per game, rate limits per
  connection.

Keep it running with your service manager, for example systemd:

```ini
[Unit]
Description=Caringie relay
After=network-online.target

[Service]
ExecStart=/opt/godot/godot --headless --path /opt/caringie --script res://scripts/net/relay_server.gd -- --port=24681
Restart=always
User=caringie

[Install]
WantedBy=multi-user.target
```

## Use it

- **One host:** in the online lobby, field « Serveur relais (facultatif) »: type `host` or
  `host:port`, then « Utiliser ». It is kept for the next games. Players need nothing: the
  relay is inside the invite link.
- **Every copy of a release:** set the repository variable `CARINGIE_RELAY` (`host:port`); the
  release workflow writes it into `caringie/net/relay`. A host's own setting wins over it.
- **Tests:** `--relay=host:port` on the host's command line; `--relay-room=NAME` asks for a fixed
  game name; `--relay-only` keeps only the relay in the link (host) or tries only it (player).
