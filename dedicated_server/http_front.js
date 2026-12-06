// Front door for the 2D Strike game server on Render (see dedicated_server/Dockerfile).
//
// Render checks a web service with plain HTTP and needs an HTTP answer on its port. Godot's WebSocket
// server answers only WebSocket connections, so this process listens on Render's PORT and:
//   - answers plain HTTP requests itself (health checks, browsers), and
//   - passes WebSocket connections on to the Godot game server on 127.0.0.1.
// It also starts the Godot game server. If that server stops, this process exits too, so Render
// restarts the whole service.
"use strict";
const http = require("node:http");
const net = require("node:net");
const { spawn } = require("node:child_process");

const PORT = Number(process.env.PORT || 10000);                     // set by Render
const GAME_PORT = Number(process.env.GAME_INTERNAL_PORT || 24580);  // Godot's WebSocket port, not public

let stopping = false;
const game = spawn("godot", ["--headless", "--path", "/app", "-s", "res://scripts/dedicated_server.gd"], {
	stdio: "inherit",
	env: { ...process.env, STRIKE_TRANSPORT: "ws", STRIKE_PORT: String(GAME_PORT) },
});
game.on("error", (e) => {
	console.log(`cannot start the game server: ${e.message}`);
	process.exit(1);
});
game.on("exit", (code, signal) => {
	console.log(`game server stopped (code ${code}, signal ${signal}), exiting so Render restarts the service`);
	process.exit(stopping ? 0 : (code || 1));
});
for (const sig of ["SIGTERM", "SIGINT"]) {
	process.on(sig, () => {
		stopping = true;
		game.kill(sig);
		setTimeout(() => process.exit(0), 3000).unref();
	});
}

const server = http.createServer((req, res) => {
	// Plain HTTP: Render's health check or a browser. The game itself uses WebSocket (see "upgrade").
	res.writeHead(200, { "content-type": "text/plain" });
	res.end("2D Strike game server: ok\n");
});

server.on("upgrade", (req, socket, head) => {
	const upstream = net.connect(GAME_PORT, "127.0.0.1", () => {
		// Send the handshake to Godot exactly as it arrived, then any bytes that came after it.
		const lines = [`${req.method} ${req.url} HTTP/${req.httpVersion}`];
		for (let i = 0; i < req.rawHeaders.length; i += 2) lines.push(`${req.rawHeaders[i]}: ${req.rawHeaders[i + 1]}`);
		upstream.write(lines.join("\r\n") + "\r\n\r\n");
		if (head && head.length) upstream.write(head);
		socket.pipe(upstream).pipe(socket);
	});
	upstream.on("error", () => socket.destroy());
	upstream.on("close", () => socket.destroy());
	socket.on("error", () => upstream.destroy());
	socket.on("close", () => upstream.destroy());
});

server.listen(PORT, "0.0.0.0", () => {
	console.log(`game front listening on ${PORT}, game server on 127.0.0.1:${GAME_PORT}`);
});
