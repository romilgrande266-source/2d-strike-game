# 2D Strike dedicated server: headless Godot 4.3.
# The default transport is WebSocket (STRIKE_TRANSPORT=ws). Hosts such as Render accept only
# HTTPS and WebSocket traffic, so UDP is not possible there.
#
# Build from the project root (the folder that contains project.godot):
#   docker build -f dedicated_server/Dockerfile -t 2d-strike-server .
#
# Render (no VPS): set STRIKE_TICKET_SECRET to the same value as the online API's GAME_TICKET_SECRET.
# Render needs an HTTP answer on its PORT, but Godot's WebSocket server only speaks WebSocket. So
# http_front.js listens on PORT, answers plain HTTP (health checks), passes WebSocket connections to
# Godot on 127.0.0.1:24580, and starts Godot itself.
#
# VPS with UDP open (ENet): run with STRIKE_TRANSPORT=enet and publish the port:
#   docker run -d --name strike --restart unless-stopped -p 24580:24580/udp -e STRIKE_TRANSPORT=enet -e STRIKE_ROOM=4821 2d-strike-server
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.3
ARG GODOT_RELEASE=stable

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates unzip wget nodejs \
 && rm -rf /var/lib/apt/lists/*

# Same Godot version as the game clients. Clients and server must match.
RUN wget -q "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-${GODOT_RELEASE}/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp/godot \
 && mv "/tmp/godot/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip

WORKDIR /app
COPY . /app
RUN godot --headless --path /app --import || true

# Settings are read from these variables (see the top of scripts/dedicated_server.gd).
# STRIKE_PORT is not set here: http_front.js sets it to 24580 for Godot and gives Render's PORT to itself.
ENV STRIKE_TRANSPORT=ws \
    STRIKE_ROOM=""

EXPOSE 10000 24580

CMD ["node", "/app/dedicated_server/http_front.js"]
