#!/bin/sh
# Start the OT6 TLM's pieces on px13 at boot, as mtklein, with no login:
#   ot6-rc            claude remote-control in ~/ot6, reattaching to the session in ~/.local/state/ot6-rc-session
#   ot6-live          live.py at http://px13:8611/ with the Macs as peers
#   ot6-critic-tunnel ssh tunnel to the mbp's ollama on localhost:11434
# Rerun after editing; it rewrites the units. Enables only; nothing starts now (the running rc and live.py stay as they are).
set -e
U="$HOME/.config/systemd/user"
mkdir -p "$U"

mkdir -p "$HOME/.local/bin" "$HOME/.local/state"
cat > "$HOME/.local/bin/ot6-rc.new" <<'EOF'
#!/bin/sh
claude="$HOME/.local/bin/claude"
saved="$HOME/.local/state/ot6-rc-session"
pointer="$HOME/.claude/projects/$(pwd | tr / -)/bridge-pointer.json"
errors="$XDG_RUNTIME_DIR/ot6-rc.errors"

if [ -s "$saved" ]; then
  id=$(cat "$saved")
  echo "reattaching to $id"
  "$claude" rc --session-id "$id" 2>"$errors"
  status=$?
  cat "$errors" >&2
  grep -q "Session $id not found" "$errors" || exit "$status"
  echo "$id no longer exists: starting a new session"
  mv "$saved" "$saved.gone"
fi

touch "$errors"
"$claude" rc &
child=$!
while kill -0 "$child" 2>/dev/null; do
  if [ "$pointer" -nt "$errors" ]; then
    id=$(sed -n 's/.*"sessionId":"\(session_[A-Za-z0-9]*\)".*/\1/p' "$pointer")
    if [ -n "$id" ] && [ "$id" != "$(cat "$saved" 2>/dev/null)" ]; then
      echo "$id" >"$saved.new" && mv "$saved.new" "$saved"
    fi
  fi
  sleep 10
done
wait "$child"
EOF
chmod 755 "$HOME/.local/bin/ot6-rc.new"
mv "$HOME/.local/bin/ot6-rc.new" "$HOME/.local/bin/ot6-rc"

cat > "$U/ot6-rc.service" <<'EOF'
[Unit]
Description=OT6 TLM: claude remote-control in ~/ot6, reattaching to the saved session
StartLimitIntervalSec=0

[Service]
WorkingDirectory=%h/ot6
ExecStartPre=/bin/sh -c 'until getent hosts api.anthropic.com >/dev/null; do sleep 2; done'
ExecStart=%h/.local/bin/ot6-rc
TimeoutStartSec=infinity
TimeoutStopSec=30
Restart=always
RestartSec=15

[Install]
WantedBy=default.target
EOF

cat > "$U/ot6-live.service" <<'EOF'
[Unit]
Description=OT6 live.py worker viewer (http://px13:8611/)

[Service]
WorkingDirectory=%h/ot6
# Its GitHub checks rerun only every 10 minutes: start on a working network.
ExecStartPre=/bin/sh -c 'until getent hosts github.com >/dev/null; do sleep 2; done'
ExecStart=/usr/bin/env python3 tools/stream/live.py --bind 0.0.0.0 --port 8611 --peer mbp.local --peer air.local
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
EOF

cat > "$U/ot6-critic-tunnel.service" <<'EOF'
[Unit]
Description=OT6 critic: ssh tunnel to ollama on the mbp (localhost:11434)

[Service]
ExecStart=/usr/bin/env ssh -N -o BatchMode=yes -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -L 11434:127.0.0.1:11434 mbp.local
Restart=always
RestartSec=30

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable ot6-rc.service ot6-live.service ot6-critic-tunnel.service
# Linger: run mtklein's user services at boot without anyone logging in.
loginctl enable-linger "$USER" || sudo loginctl enable-linger "$USER"
loginctl show-user "$USER" -p Linger
