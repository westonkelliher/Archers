# Architecture (web multiplayer port)

## Now (v1): host-authoritative browser + relay
- **Game core** (existing Godot scenes/scripts) is untouched where possible. Its input boundary is the GameNite controlpad string protocol (`move:x,y`, `bow:x,y`, `upgrade:*`, `ready`, `name:*`) — we reuse it verbatim as the network protocol.
- **`netplay/local_input.gd`** — keyboard/mouse → protocol strings (LMB drag-*back* to draw; release fires opposite the drag). Any input source is just a `(client_id, msg)` emitter.
- **`netplay/relay.gd`** — WebSocket to a Cloudflare Durable Object room. Host mode: receives clients' input strings, broadcasts state snapshots. Client mode: sends inputs, applies snapshots.
- **Snapshots**: host serializes entity state to JSON @ ~20Hz; clients render *puppet-mode* instances of the real scenes (physics/collision off, `apply_state()`), so visuals never fork from the game.
- **`web/`** — Cloudflare worker: static Godot web export + `ArchersRoom` DO (dumb relay, room-per-code). Self-contained; deploys independently of weston.pub.

## Why
Zero-install join (URL → playing), one cheap serverless host, and ~90% reuse of the existing game.

## Evolution path (commercial fork)
1. **Dedicated authoritative server**: relay DO already isolates transport; swap "host browser" for headless Godot on a VM — game core unchanged.
2. **Client prediction + interpolation** for the local player (snapshot layer already isolates rendering from simulation).
3. **Binary snapshots** (delta-compressed) replacing JSON — only `relay.gd` serialize/deserialize changes.
4. **Extract game rules from main.gd** (round/lobby state machine) into a sim module with no rendering, enabling server builds without assets.

## Local play: gamepads + co-op campaign
- **`netplay/pad_input.gd`** — one more `(client_id, msg)` emitter: each joypad is player `pad-N`. Built for GameCube pads on a USB adapter (`play.sh` runs `wii-u-gc-adapter`, which exposes one joypad per port). `netplay/pad_hud.gd` draws their upgrade cards.
- **`campaign/`** — co-op PvE, enabled by `Autoloader.game_mode == "campaign"` (lobby button). Local only: its entities are not in the netplay snapshot.
  - `campaign.gd` — director: stage loop, objectives, downs/revives, upgrade phases, party-size scaling, effect helpers.
  - `stages.gd` — all content as data (acts, waves, timers, rewards).
  - `enemy.gd` / `boss.gd` — one script per family, behaviour by `kind`; visuals built from existing art.
  - `telegraph.gd` — ground warnings; `hud.gd` — stage line, boss bar, banners, results.
  - `dev/bot_run.gd` — headless bot playthrough (errors + balance); `dev/pad_test.gd` — pad input test.
- Hooks in the game core are small: `main.gd` (start button, drop-in, `winCheck`) and `player.gd` (no friendly fire in campaign).
