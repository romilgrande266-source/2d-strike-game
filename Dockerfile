FROM debian:bookworm-slim

ARG GODOT_VERSION=4.3
ARG GODOT_RELEASE=stable

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates unzip wget \
 && rm -rf /var/lib/apt/lists/*

RUN wget -q "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-${GODOT_RELEASE}/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp/godot \
 && mv "/tmp/godot/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip

# The game project is inside the uploaded zip (its top folder is mshk). Unpack it to /app.
COPY *.zip /tmp/project.zip
RUN unzip -q /tmp/project.zip -d /tmp/project \
 && mv /tmp/project/mshk /app \
 && rm -rf /tmp/project /tmp/project.zip

WORKDIR /app
RUN godot --headless --path /app --import || true

ENV STRIKE_TRANSPORT=ws \
    STRIKE_ROOM=""

EXPOSE 10000 24580

CMD ["sh", "-c", "exec godot --headless --path /app -s res://scripts/dedicated_server.gd"]
