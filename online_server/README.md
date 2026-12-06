# Mini Strike Online API

Node.js 20+ HTTP service. Deploy this directory as a Render Docker web service using `Dockerfile`; health check: `/health`. Set `PORT` from the platform. For matches, set `GAME_SERVER_ADDRESS` (the game service host, without `https://`), `GAME_TICKET_SECRET` (the same value as the game service's `STRIKE_TICKET_SECRET`), and optionally `GAME_SERVER_PORT` (default `443`). The API signs a ticket for each member when a match starts, and the game server checks it. This does not start the Godot game server itself.

Endpoints are implemented in `server.js`: registration (username and password), login, logout, online presence, player search, friend requests/respond/remove, room create/join/read, room settings (host), team/ready, host kick/start, game tickets (`/api/rooms/ticket`), leave, and friend room invites.

Room members are dropped after 2 minutes without a request while the room is in the lobby, and after 30 minutes while the match runs (matches make no API calls).

Passwords are stored as salted scrypt hashes. Friends and requests are kept by username, so they survive a logout and login. Room settings include `map` (0 to 12, the playable maps in the game).

**Prototype limitations:** accounts and state are in memory and reset on restart; session tokens are bearer credentials; there is no password recovery, login rate limiting, persistent database, rate limiting, abuse moderation, or dedicated authoritative Godot ENet server. Use only for testing with trusted players until those are added. Deploy behind HTTPS.
