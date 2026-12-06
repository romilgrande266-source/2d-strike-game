# 2D Strike dedicated server

A headless Godot 4.3 process that hosts one room of up to 10 players on a VPS.
It runs the match on the server. Players send inputs and receive snapshots, so they
cannot set their own position, kills, money or the bomb state.

## What it does

- Runs bomb or team deathmatch matches (`scripts/dedicated_server.gd`, `scripts/net.gd`).
- Requires a 4-digit Room ID. A wrong ID is rejected.
- Assigns teams automatically (players can switch sides in the lobby). Bots fill empty seats unless `--bots=0`.
- Starts the match by itself once everyone is READY, after a 10 second countdown.
- Shows the result for 15 seconds, then reopens the room so everyone can READY up for the next match.
- Holds the seat of a player who drops. A bot plays it until the player reconnects with the same profile.

## What it does not do yet

- **Team names.** The engine still uses Counter-Terrorists (CT) and Terrorists (T) internally. The
  BLUE / RED names in the online hub are not applied to the match. Renaming them is a display change
  only, but the team IDs also drive bots, spawns and skins, so it was left for a separate change.
- **Online rooms.** `online_server/` does not start or hand out these servers yet, and the online hub
  does not connect to them. For now players join by IP and Room ID.
- **Security.** The Room ID is a shared password, not an account. ENet traffic is not encrypted.
  There is no anti-cheat beyond the server-side simulation, no rate limiting and no DDoS protection.
- **Modes.** Deathmatch and Arms Race are offline-only and are refused here.
- **Capacity.** The server has not been load-tested on a real VPS yet. Measure before you advertise it.

## Requirements

- A Linux VPS. Ubuntu 22.04 / 24.04 and Debian 12 are the intended targets. The Dockerfile and VPS setup have not been tested on a real host yet; the Godot tests in `tests/` run on Linux.
- UDP port **24580** open in the firewall.
- Godot **4.3** (the same version the game is built with).

## Run with Docker

```bash
# from the project root (the folder with project.godot)
docker build -f dedicated_server/Dockerfile -t 2d-strike-server .
docker run -d --name strike --restart unless-stopped \
  -p 24580:24580/udp -e STRIKE_ROOM=4821 2d-strike-server
docker logs -f strike
```

Open the firewall port:

```bash
sudo ufw allow 24580/udp
```

## Run without Docker (systemd)

Install the Godot 4.3 Linux binary as `/usr/local/bin/godot`, copy the project to `/opt/2d-strike`, and import it once:

```bash
cd /opt/2d-strike && godot --headless --path . --import
```

Create `/etc/systemd/system/2d-strike.service`:

```ini
[Unit]
Description=2D Strike dedicated server
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=/opt/2d-strike
Environment=STRIKE_ROOM=4821
Environment=STRIKE_MODE=bomb
ExecStart=/usr/local/bin/godot --headless --path /opt/2d-strike -s res://scripts/dedicated_server.gd
Restart=always
RestartSec=5
User=strike

[Install]
WantedBy=multi-user.target
```

Then `sudo systemctl enable --now 2d-strike`.

## Options

Pass options after `--` on the command line, or set the environment variable in brackets.

| Option | Default | Meaning |
| --- | --- | --- |
| `--room=NNNN` | random (printed) | 4-digit Room ID players must type [`STRIKE_ROOM`] |
| `--port=24580` | 24580 | UDP port [`STRIKE_PORT`] |
| `--mode=bomb` | bomb | `bomb` or `tdm` [`STRIKE_MODE`] |
| `--map=0` | 0 | 0, 1 or 2 [`STRIKE_MAP`] |
| `--team-size=5` | 5 | Players per side, 1 to 5 [`STRIKE_TEAM_SIZE`] |
| `--rounds=8` | 8 | Rounds to win, bomb mode [`STRIKE_ROUNDS`] |
| `--kill-limit=30` | 30 | Kills to win, team deathmatch [`STRIKE_KILL_LIMIT`] |
| `--difficulty=2` | 2 | Bot difficulty, 0 to 3 [`STRIKE_DIFFICULTY`] |
| `--bots=1` | 1 | Fill empty seats with bots. `0` leaves them empty [`STRIKE_BOTS`] |

## Join from the game

Every player needs the new build. The join handshake now sends the Room ID, so older
clients, including LAN players, cannot join a server running this build.

On the main menu, open **PLAY ON LAN**. Type the VPS address in the IP box and the 4-digit Room ID in
the Room ID box, then tap **JOIN BY IP**. Pick a team and tap **READY**. The match starts when
everyone is ready.

## Logs

Log lines start with `DEDICATED_`:

- `DEDICATED_SERVER_READY`: the server is listening. It prints the Room ID and the settings.
- `DEDICATED_STATUS`: every 30 seconds, with the number of players and whether a match is running.
- `DEDICATED_EVENT`: joins, leaves, READY, countdowns and seat holds.

## Tests

Both tests start a real server and real test players in headless Godot on this machine:

```bash
bash tests/run_dedicated_test.sh         # two players: match, drop, seat hold, reconnect (about 1.5 min)
bash tests/run_dedicated_cycle_test.sh   # two matches in a row with a lobby in between (about 2 min)
```

Set `GODOT=/path/to/godot` if the binary is not on PATH.

## Online play on Render (no VPS)

The project root has a `render.yaml` Blueprint that creates the game server on Render as a Docker web service in Singapore. It uses WebSocket (`STRIKE_TRANSPORT=ws`), because Render accepts only HTTPS and WebSocket traffic. The ticket secret is read from the online API's `GAME_TICKET_SECRET`, so you never copy it by hand.

Setup, once:
1. Push the whole project to a NEW GitHub repo that Render can access. Do not push it into the API's repo.
2. Render dashboard > New > Blueprint > pick that repo > Apply. This creates the `2d-strike-game` service.
3. On the online API service (`2d-strike-online-api`), set `GAME_SERVER_ADDRESS` to `2d-strike-game.onrender.com` (no `https://`) and `GAME_SERVER_PORT` to `443`. Save, which redeploys the API.
4. Redeploy the `2d-strike-game` service once so it picks up the secret.

To rotate the secret later, change `GAME_TICKET_SECRET` on the API service and redeploy both services.

Room settings (mode, bots, team size, and more) are chosen by the host in the room screen. On the online server, those settings come from the ticket and override the STRIKE_* variables. The STRIKE_* variables still apply to the VPS and LAN server.

Limits: a free Render instance sleeps after 15 minutes without traffic, and the first join after that can take about a minute. One free instance runs one room at a time. After each match, players press READY again in the lobby.

To test the ticket flow on your own PC: `bash tests/run_online_test.sh` (needs Godot 4.3 on PATH, or set `GODOT=/path/to/godot`).
