# 2D STRIKE – Counter-Strike style 2D tactical shooter (Godot 4)

A top-down **Counter-Terrorist vs Terrorist** shooter built with **Godot 4.3 (GDScript)**.
Play offline against smart bots, or with up to **10 players over your local Wi-Fi (LAN)**,
with no internet connection needed. Runs on PC and Android (landscape, mouse or touch).

* Art: the two art sheets are sliced into PNGs in `assets/sprites` and used across the game: the 22 gun sprites (kill feed, HUD weapon slots, buy menu), grenade, molotov and C4 icons, HUD and touch-button icons, team badges, menu buttons whose label matches the art, emote silhouettes, rarity badges, rifle skin previews, casings, tracer heads, explosion and wall-dust effects, crates and debris on the 2D maps, and drifting leaves and snow on the menu. Each falls back to the code drawing if its file is missing. Sounds and music are synthesised at start-up.
* Renderer: **GL Compatibility** (OpenGL ES 3), so it runs on low-end Android devices.
* Android: separate **ARM64 (arm64-v8a)** and **32-bit ARMv7 (armeabi-v7a)** APKs, built by GitHub Actions.

## What is in the game

| Area | What is included |
| --- | --- |
| Modes | **Bomb Defusal** (plant / defuse, economy, first to N rounds), **Team Deathmatch** (respawns, kill limit, timer), **Deathmatch** free-for-all (kill and death counters, scoreboard, MVP) and **Arms Race** (one weapon stage per kill, finish with a knife kill). Deathmatch and Arms Race are offline only |
| **Weapons** | 22 guns: pistols (Glock-18, USP-S, P250, Five-SeveN, Desert Eagle), SMGs (MAC-10, UMP-45, MP5, P90), shotguns (Shotgun, Nova, XM1014, MAG-7), rifles (AK-47, M4A1, FAMAS, Galil AR, AUG, SG 553), snipers (AWP, Scout, G3SG1). Buy them in the buy menu |
| **Graphics and view** | Settings > Graphics: Auto, Low, Medium or High. Auto picks Low on phones with 4 or fewer cores. Low caps particles and decals, lowers MSAA and limits the frame rate to 40 FPS. Settings > 3D view switches to a real 3D battlefield: walls, crates and soldiers are 3D, the camera follows the local soldier from above, and the 3D view has its own button layout with a CAM button for camera distance. Turn it off for the 2D top-down view |
| **Ragdoll knockback** | Hits push the soldier back. A killed soldier is launched, slides to a stop with limbs flailing and leaves a blood trail |
| **Grenades** | Smoke (blocks enemy bot sight for 14 s), Flashbang (blinds enemy bots), HE (area damage on landing), Molotov (fire zone for 6 s). One of each type can be carried |
| Offline | Full match against bots on 3 maps, 4 bot difficulties, 5 bot personalities (Aggressive, Defensive, Tactical, Balanced, Support). **AI BOT SETUP** sets 1 to 9 bots (you are the tenth soldier, so 10 soldiers at most) and automatic team balance on or off |
| **LAN multiplayer** | Create Room / Join Room, automatic room discovery on the local network, join by IP, lobby with player names, READY status (info only), team choice (Terrorists / Counter-Terrorists), up to 10 players, host controls the match settings, bots fill empty seats, reconnect with the same seat, disconnect notices |
| Sync | Player movement, aim, shooting, reloads, kills, kill notifications, round and match results are all synchronised from the host |
| **Characters** | 4 Counter-Terrorist and 4 Terrorist characters with names, descriptions, accessories and previews. Colour options per side. Saved |
| **Shop** | Gun skins for every gun (2 or 3 per gun, Common to Legendary) and Knife. Terrorist, Counter-Terrorist and special character outfits. Rarity: Common, Rare, Epic, Legendary. Previews, owned inventory, equip / unequip, daily rotation (30% off a set of featured items each day). Bought with in-game coins earned by playing. Saved locally. No real-money purchases |
| **Menus** | Pseudo-3D buttons (raised lower edge, drop shadow, press-in), panels pop in with their buttons fading in one after another, screens fade through black |
| **Kill notifications** | KILL, HEADSHOT, DOUBLE KILL, TRIPLE KILL, MULTI KILL and ELIMINATION (last enemy alive), with animated popups, ring bursts, a kill feed (with HS tags) and a sound per type. Each kill shows a silhouette of the weapon used (pistol, SMG, shotgun, rifle, sniper, knife, grenade, molotov, bomb). **Voice callouts** speak your own kills ("Headshot", "Double kill", "Ace", ...) with the device's text-to-speech voice when one is available, on top of the sound effect. Toggle with Settings > Voice callouts. Synced in LAN |
| Mouse | Visible cursor on PC (can be hidden), aim follows the cursor, mouse sensitivity setting, right click to aim down sights |
| **Spectator** | Eliminated players watch living players and bots, with **PREV / NEXT** buttons, **FREE CAM**, the followed player's name and team, and who is still alive. Dead players cannot control a character. You return to play in the next round (or respawn after 3 s in TDM) |
| **Customize buttons** | Settings > CUSTOMIZE BUTTONS: drag each on-screen button or stick anywhere, resize it, set its opacity, save, or reset. Offline and multiplayer layouts are saved separately. Buttons: FIRE, AIM, JUMP, R, USE, SWAP, BUY, RAD, TAB, II, LOCK. Sticks: MOVE and AIM / FIRE. A stick's position applies while it is locked (Lock move stick / Lock fire stick in Settings). Unlocked, it appears under your thumb, so only its size and opacity apply |
| AI | Vision, hearing, aim error, cover, callouts, rotations, retakes, buddies that follow you, radio orders |
| In-game buttons | FIRE, AIM, RELOAD, JUMP, CROUCH (hold: slower, tighter spread), SPRINT (hold: faster, no shooting or aiming), NADE (picks or cycles grenades), SWAP (weapon switch), EMOTE (GG, NICE, WAIT, THANKS, ENEMY; shared with everyone, 1.5 s cooldown), PAUSE, TAB (scoreboard), CAM (3D view). Every button can be moved, resized and made transparent in Settings > Customize buttons. Keyboard: C crouch, Ctrl sprint, G grenade, V emote |
| Controls | Keyboard + mouse, or Android twin-stick touch with floating or locked sticks (long aim: the aim stick fires after a short hold. The AIM button and right mouse also draw a dashed line of fire) |

## Controls

| Action | Keyboard / mouse | Touch |
| --- | --- | --- |
| Move | `W A S D` / arrows | Left stick |
| Aim | Mouse | Right stick (drag to aim, pushing fires) |
| Fire | Left mouse button | **FIRE** button (or push the aim stick) |
| Aim down sights | Right mouse button (tighter spread, zoom) | **AIM** button (hold) |
| Jump (short hop in the move direction) | `Space` | **JUMP** |
| Plant / defuse | Hold `E` (or `F`) | Hold **USE** |
| Reload | `R` | **R** |
| Weapons | `1` `2` `3`, mouse wheel, `Q` last weapon | **SWAP**, or swipe up (next weapon) / down (previous) in the top-centre of the screen |
| Grenades | `4` selects the grenade slot, `4` again cycles grenade types, fire throws | **SWAP** cycles to them, **FIRE** throws |
| Buy menu | `B` (during freeze time) | **BUY** (drag the list up / down to scroll, even from a button) |
| Radio | `Z` | **RAD** |
| Scoreboard | hold `Tab` | **TAB** |
| Walk quietly | hold `Shift` | – |
| Pause | `Esc` / `P` | **II** or Android back button |
| Spectator | **PREV** / **NEXT** / **FREE CAM** buttons | same buttons |

Jump note: the game is top-down, so there is no vertical jump. JUMP is a short hop (0.2 s burst of
speed, 1.1 s cooldown) that gets you over a corner quickly, and it can be placed like any other button.

## Playing over the LAN

**Quick join:** the host taps **PLAY ON LAN**, then **CREATE ROOM**, and reads the 4-digit **Room ID** on screen. Everyone else taps **PLAY ON LAN**, types that Room ID in the **ROOM ID** box and taps **JOIN**. The game finds the room by itself, over Wi-Fi or a phone hotspot. The IP box is a backup.

1. All players connect to the **same Wi-Fi** (or the same router / hotspot). No internet is used.
2. One player taps **PLAY ON LAN**, then **CREATE ROOM**.
3. Everyone else taps **PLAY ON LAN** (rooms on your network show there). The room appears under *Rooms on your network* – tap **JOIN**.
   If it does not appear (some routers block broadcast), type the host's IP address (shown in the room panel
   as "Others can join by IP") and tap **JOIN**. The game port is **24580** (UDP, ENet); discovery uses **24590** (UDP).
4. Everyone taps **JOIN COUNTER-TERRORISTS** or **JOIN TERRORISTS**, then **READY** when set. READY only shows the others that you are ready. It does not start the match. The host chooses the mode, map, team size,
   rounds, kill limit and bot difficulty, then taps **START MATCH**. Empty seats get bots unless the host turns **BOTS** off. With bots off, each team needs at least one human player.
5. If a player loses the connection, their seat stays with a bot. They tap **RECONNECT** and take it back.
   A late joiner cannot enter a match that is already running – they join once it ends.

The host runs the match. If the host leaves, the room ends for everyone.

### Playing over a phone hotspot (no Wi-Fi, no internet)

**Quick join works here too.** Once the host has created a room, the others type its 4-digit Room ID and tap **JOIN**. No IP address is needed. If the room is not found, use the IP box as a backup.

You do not need a Wi-Fi router. One device turns on its hotspot and the others connect to it. Nothing needs internet access.

1. **Host:** turn on the hotspot. On Android: *Settings > Network & internet > Hotspot & tethering > Wi-Fi hotspot*. If some phones cannot see the hotspot, set its band to 2.4 GHz. Turning off mobile data on the host is recommended, because the game does not need it and it can get in the way of room discovery.
2. **Other players:** connect to the host's hotspot using its name and password. A "no internet" warning is fine.
3. **Host:** open the game and tap **PLAY ON LAN**, then **CREATE ROOM**.
4. **Other players:** tap **PLAY ON LAN**, then tap **JOIN** on the room.
5. **If the room does not appear,** join by IP instead. The host's IP is shown in the room panel under the room title. If it is not shown, open the hotspot's Wi-Fi details on a connected player's phone and read the **Gateway** address. Typical values: 192.168.43.1 on Android and 192.168.137.1 on a Windows Mobile Hotspot. Type it in the join box and tap **JOIN**.

Ports used: game 24580 (UDP), room discovery 24590 (UDP).

**Windows host:** if joining fails, set the hotspot network to Private and allow Godot or the exported game through Windows Defender Firewall when it asks.

**Troubleshooting**
- Room not listed: turn off mobile data on the host, then reopen PLAY ON LAN, or join by IP.
- "Could not reach the host": check the IP, make sure the hotspot is still on, and make sure everyone is connected to the same hotspot.
- Phones cannot see the hotspot: set the hotspot band to 2.4 GHz.

## Project structure

```
project.godot              Godot 4 configuration, autoloads (Global, Sfx, Profile, Net), input map
export_presets.cfg         "Android ARM64", "Android ARMv7" and "Web" export presets
scenes/
  boot.tscn                Boot screen (waits while sounds are synthesised)
  menu.tscn                Main menu (built in code, see scripts/menu.gd)
  lobby.tscn               LAN lobby: create / join rooms, teams, match settings
  game.tscn                Match scene
scripts/
  global.gd                (autoload) settings, offline match config, input map
  profile.gd               (autoload) coins, owned items, equipped skins, characters, button layouts
  net.gd                   (autoload) LAN host / client, room discovery, lobby, match channels, reconnect
  audio.gd                 (autoload) synthesised sound effects and music
  catalog.gd               Characters, outfits, gun skins, rarity, daily offers, bot rosters
  game.gd                  Match rules, rounds, bomb, economy, combat, input, camera, spectating, LAN sync
  actor.gd                 Soldier: movement, jump, weapons, network state, drawing (static, reused in previews)
  bot_brain.gd             Bot AI
  hud.gd                   HUD, radar, kill feed, scoreboard, buy / pause / radio / result / reconnect panels
  kill_notice.gd           Kill notification popups
  spectate.gd              Spectator overlay (PREV / NEXT / FREE CAM)
  touch_controls.gd        Multi-touch sticks and customisable buttons
  ui_fx.gd                 Tween animations: panel pop-in, button fade-in, fade between scenes
  controls_editor.gd       Drag-and-drop button layout editor
  loadout.gd               Character selection and shop
  soldier_preview.gd       Soldier preview used by the shop and character menu
  lobby.gd                 LAN lobby logic
  weapon_db.gd, map_data.gd, game_map.gd, fx.gd, ui_theme.gd, sprites.gd (art-sheet loader with fallbacks)
assets/sprites/            PNG sprites sliced from the art sheet (see assets/sprites/README.md)
tests/
  smoke_test.gd            Headless simulation of full bot matches on every map and mode
  duel_test.gd, map_check.gd   Fairness and navigation checks
.github/workflows/build.yml   CI: smoke test + signed ARM64 and ARMv7 APKs (+ GitHub Release on tags)
```

## Run it (desktop)

1. Install **Godot 4.3** (standard build, not .NET): <https://godotengine.org/download>
2. Open the project (`project.godot`) and press **F5**.

Headless test (also what CI runs):

```bash
godot --headless --path . --import
godot --headless --path . -s res://tests/smoke_test.gd            # full simulation (~1 min)
godot --headless --path . -s res://tests/smoke_test.gd -- quick   # short version
```

## Build the Android APKs

### Option A – GitHub Actions (recommended)

1. Create a GitHub repository and push this folder to it (`.github/workflows/build.yml` is already in place).
2. Open the **Actions** tab. *Build 2D Strike (Android APKs)* runs on every push, or run it manually.
3. When it finishes, download the artifacts:
   * `2d-strike-arm64-v8a` – 64-bit ARM (almost every phone since 2017)
   * `2d-strike-armeabi-v7a` – 32-bit ARM (older / low-end phones)
4. Push a tag such as `v1.3.0` to also publish both APKs on the **Releases** page.

The workflow runs the headless smoke test first, then builds each architecture in its own job
(JDK 17, Android SDK build-tools 34.0.0, Godot 4.3 export templates) and checks the signature and native library.

**Signing.** Without configuration the workflow generates a throw-away keystore, so the APKs install fine.
To publish updates with your own key, add repository secrets `ANDROID_KEYSTORE_BASE64` (`base64 -w0 my.keystore`),
`ANDROID_KEY_ALIAS` and `ANDROID_KEYSTORE_PASSWORD`.

### Option B – build locally

Requirements: Godot 4.3 with matching export templates, JDK 17, Android SDK (`platform-tools`,
`build-tools;34.0.0`, `platforms;android-34`) and the SDK / JDK paths in `Editor → Editor Settings → Export → Android`.

```bash
keytool -genkeypair -keystore release.keystore -alias strike -keyalg RSA -keysize 2048 -validity 10000
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$PWD/release.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=strike
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=<password>
mkdir -p build
godot --headless --path . --import
godot --headless --path . --export-release "Android ARM64" build/2d-strike-arm64-v8a.apk
godot --headless --path . --export-release "Android ARMv7" build/2d-strike-armeabi-v7a.apk
```

## Install on a phone

1. Copy the APK that matches your phone. Not sure? Use **arm64-v8a**; if Android says *"App not installed / incompatible"*, use **armeabi-v7a**.
2. Open the file and allow **Install unknown apps** when asked.
3. Or over USB: `adb install build/2d-strike-arm64-v8a.apk`.

**Permissions.** The game makes **no internet connection**. Android requires the INTERNET permission for any
network socket, including local Wi-Fi, so the APK requests it. Offline play never uses the network.
Minimum Android version: 5.0 (API 21).

## Notes for developers

* The host is authoritative. Clients send inputs and commands; the host sends 20 snapshots per second plus
  reliable events (kills, messages, sounds, round and match results) and unreliable shot events.
* Actors are created from a roster built once per match, so index *n* refers to the same soldier on every machine.
* Offline matches use the same code path with one local human. Bot logic is unchanged.
* Profile data (coins, items, layouts) is stored as `user://profile.json`; settings in `user://settings.cfg`.

## License

MIT – see `LICENSE`.

## Game modes

**AI bot setup (offline):** Play > AI BOT SETUP sets the number of bots (1 to 9), difficulty, personality and automatic team balance. With balance on, the sides differ by at most one soldier. With balance off, every bot joins the enemy side. Bomb Defusal, Team Deathmatch and Deathmatch use these settings; Arms Race is one free-for-all pool.

**Deathmatch (offline):** free for all, everyone is hostile to everyone. Kills and deaths are counted per soldier, respawn takes 3 s, and the match ends at the kill limit or when the timer runs out. The most kills wins; the MVP is shown on the result screen.

**Arms Race (offline):** every kill moves you one stage up the ladder (glock, p250, usp, mp5, mac10, nova, ak47, m4a1, awp, knife). Your loadout is the knife plus the current stage weapon, and you cannot buy. The first knife kill on the last stage wins; if time runs out, the highest stage wins.

**Ranked lobby:** Rank opens a search screen and a 10-slot lobby, 5 Counter-Terrorists and 5 Terrorists, with names, character previews and bot status. START MATCH unlocks when you press READY. **Online ranked is not available yet**: this build has no matchmaking server, so ranked matches are offline against AI bots and are saved to your offline rank only.

**Practice (offline, no rank):** train against AI bots on the Training Range map. Pick a bot difficulty, choose Stationary, Moving or Both targets, and toggle unlimited ammo. A live accuracy line shows hits and shots, and your totals are saved to your practice stats. Practice never ends; leave from the pause menu.

**Rank (offline, bots):** a competitive bomb match against AI bots. Results are saved to your OFFLINE RANK: points, tier, wins, losses, kills, deaths and match history. Win = +25 RP scaled by difficulty (+1 per kill, up to +10). Loss = -15 RP scaled by difficulty. Tier-ups and wins also pay coins. Offline rank never appears on the online leaderboard.

**Save files:** progress is stored in `user://profile.json`. Each save is written to a temp file, checked by reading it back, and only then swapped in. The previous file is kept as `profile.json.bak`, which is used automatically if the main file is damaged.

**Online mode:** not included in this build. Real internet play needs a hosted game server with matchmaking and a leaderboard database. Until one is deployed and configured, the LAN and hotspot modes are the only multiplayer options.

## Mobile control modes

Choose the mode in **Main menu > Settings > CONTROLS > CONTROL MODE**. The preview shows where the sticks and the FIRE button sit for the selected mode, and the choice is saved at once.

**JOYSTICK FIRE** (default): the left stick moves, and the right stick aims and fires. Push the right stick toward a target and hold it past the firing threshold to shoot. The FIRE button is not used in this mode and is not shown.

**JOYSTICK AIM**: the left stick moves, and the right stick only aims. Tap or hold the FIRE button to shoot. The right stick never fires in this mode.

Settings that apply to both modes:
- Joystick sensitivity (left stick move speed)
- Aim sensitivity (how fast the soldier turns to follow the right stick)
- Firing sensitivity (JOYSTICK FIRE only: how far the right stick must be pushed to fire)
- Touch size, touch opacity, and the saved button positions (Settings > CUSTOMIZE BUTTONS)

RESET CONTROLS TO DEFAULT restores the mode, sensitivities, sizes, opacity, lock options, and the saved HUD layout.

Note: the FIRE button size and position are editable in the CUSTOMIZE BUTTONS editor while JOYSTICK AIM is selected, because the button is only shown in that mode.


## Internet social / room service (new integration)

The main menu now has **ONLINE (INTERNET)**. This opens `scenes/online_hub.tscn`, where a player can register a username, search players, send friend requests, accept/reject requests, remove friends, create/join 4-digit rooms, invite friends, switch BLUE/RED teams, set READY, copy the room ID, leave, and (as host) kick players or mark the room as starting. The online service is separate from the existing LAN ENet transport; the original LAN and offline modes are retained.

### Deploy the matchmaking/social API

1. Push the `online_server/` folder to a GitHub repository.
2. Create a Render **Web Service** from that repository, using the included `online_server/Dockerfile` (or deploy as a Node service with `node online_server/server.js`).
3. Set the health check path to `/health`. Render supplies `PORT`.
4. Copy the HTTPS service URL.
5. In Godot, run the game, choose **ONLINE (INTERNET)**, paste the HTTPS URL into the server field, press **SET SERVER**, then enter a username and a password (6+ characters). Press **REGISTER** the first time, and **LOG IN** after that. **LOG OUT** ends the session.
6. Share the same service URL with other players. The session token is saved locally in `user://mini_strike_online.cfg` so the hub logs you back in; the password is never saved.

In the room, the host picks the **MODE**, **MAP** (any of the 13 playable maps), **BOTS** and **TEAM** size. Every gun fires automatically (offline, LAN and internet): hold FIRE to keep shooting.

### Important networking boundary

This update implements the **internet account-presence, player lookup, friend-request, invitation, and room-management API**. It does **not** turn the existing ENet LAN game transport into internet gameplay. The existing `scripts/net.gd` still hosts matches on a player's device over direct ENet UDP (port 24580), and the online room API currently returns a `gameServer` field but does not run a dedicated Godot game process. Therefore real internet movement/shooting replication, server-side hit validation, bomb-state authority, NAT traversal/relay, and secure persistent accounts are **not yet implemented by this update**. A headless dedicated Godot ENet game server now exists (see `dedicated_server/README.md`). The online room API still does not start or hand out game servers, and the online hub does not connect to them yet. Do not advertise the online rooms as playable internet matches until that integration is done.

The API currently keeps its data in memory. A service restart clears accounts (so players must register again), friends, requests, and rooms. A free Render instance sleeps after inactivity, which also clears them. For a public release, add PostgreSQL/Redis persistence, password/account recovery, rate limits, TLS-only enforcement, moderation/reporting, and anti-abuse controls. This is a functional prototype service, not a production-secure identity system.

### Current game modes

- **Offline / bots:** unchanged.
- **LAN / hotspot:** unchanged; still uses ENet direct connections and local room discovery.
- **Internet social & matchmaking:** uses the new HTTPS API. Internet gameplay is pending a dedicated authoritative game server.
