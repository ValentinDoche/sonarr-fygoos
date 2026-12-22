#!/bin/bash
# Integration test: install and run the built package the way FygoOS does,
# then check the socket, the localhost port, External access and the desktop
# entry. Used by the release workflow; also runs in WSL.
#   tests/integration.sh [package.fpk]
set -u
APP=sonarr PREFIX=/app/sonarr PORT=18989 SHARE=Sonarr OK="200|302" # 302: Sonarr login redirect
PKG="${1:-dist/sonarr.fpk}"
W="$(mktemp -d)" && [ -d "$W" ] || exit 1
fails=0

check() { # name, expected (regex), actual
  if [[ "$3" =~ ^($2)$ ]]; then echo "ok   $1 ($3)"; else echo "FAIL $1: got '$3', want '$2'"; fails=$((fails + 1)); fi
}
code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$@"; }
sock() { code --unix-socket "$W/app/app.sock" "$@"; }
dump() { echo "--- error file"; cat "$W/err" 2>/dev/null; echo "--- logs"; tail -n 30 "$W"/var/*.log "$W"/var/*.out 2>/dev/null; }
listener() { ss -Hltnp "( sport = :$1 )" 2>/dev/null | grep -o 'pid=[0-9]*' | head -n 1 | cut -d= -f2; } # PID on a port
wait_code() { # url: its HTTP code once it answers, 000 after 15 s
  local c
  for _ in {1..15}; do c="$(code "$1")"; [ "$c" = 000 ] || break; sleep 1; done
  echo "$c"
}
alive() { local p; for p in "$@"; do kill -0 "$p" 2>/dev/null && { echo yes; return; }; done; echo no; }
cleanup() {
  bash "$W/pkg/cmd/main" stop >/dev/null 2>&1
  # A Sonarr that the scripts lost: stop it only if it runs from the test folder.
  local pid; pid="$(listener 48989)"
  if [ -n "$pid" ] && [[ "$(readlink "/proc/$pid/exe")" == "$W"/* ]]; then kill -KILL "$pid"; sleep 1; fi
  rm -rf "$W"
}
trap cleanup EXIT

mkdir -p "$W/pkg" "$W/app" "$W/var"
tar -xzf "$PKG" -C "$W/pkg" && tar -xzf "$W/pkg/app.tgz" -C "$W/app" || { echo "FAIL cannot extract $PKG"; exit 1; }
export TRIM_APPDEST="$W/app" TRIM_PKGVAR="$W/var" TRIM_TEMP_LOGFILE="$W/err" TRIM_APPNAME="$APP"
if [ -n "$SHARE" ]; then
  mkdir -p "$W/share/$SHARE"
  export TRIM_DATA_SHARE_PATHS="$W/share/$SHARE"
fi
lan="$(hostname -I | awk '{print $1}')"
cmd() { bash "$W/pkg/cmd/$1" "${@:2}" >/dev/null 2>&1; echo $?; }

check "no CRLF in cmd/*" 0 "$(grep -l $'\r' "$W"/pkg/cmd/* | wc -l)"
check "cmd/main is executable" yes "$([ -x "$W/pkg/cmd/main" ] && echo yes || echo no)"

check install_callback 0 "$(wizard_port=$PORT wizard_port_access=false cmd install_callback)"

# --- Slow start and dead process: Sonarr's binary is replaced by a fake one.
bin="$(. "$W/pkg/cmd/common"; echo "$SONARR_BIN")"
gw="$(. "$W/pkg/cmd/common"; echo "$GATEWAY_BIN")"
pids() { rpid="$(cat "$W/var/sonarr.pid")" gpid="$(cat "$W/var/gateway.pid")"; }
mv "$bin" "$W/Sonarr.real"
# Alive but never listening: a copy of bash that takes the place of the script,
# so that /proc/<pid>/exe is the path of Sonarr's binary. Not a copy of sleep: a
# multi-call coreutils picks the tool from the file name.
cat > "$W/Sonarr.slow" <<'SH'
#!/bin/bash
cp "$BASH" "$0.new" && mv -f "$0.new" "$0" && exec "$0" -c 'for _ in {1..300}; do sleep 1; done'
SH
chmod 755 "$W/Sonarr.slow"
cp -p "$W/Sonarr.slow" "$bin"
check "slow start" 0 "$(SONARR_START_WAIT=3 cmd main start)"
pids
check "slow start: status" 0 "$(cmd main status)"
check "slow start: the gateway answers" 502 "$(sock "http://x$PREFIX/")"

# Both binaries replaced while running: start must switch to the new ones.
mv -f "$W/Sonarr.real" "$bin"
cp -p "$gw" "$W/gateway.new" && mv -f "$W/gateway.new" "$gw"
check "replaced while running" "$bin \\(deleted\\)" "$(readlink "/proc/$rpid/exe")"
check "replaced: status" 0 "$(cmd main status)"
check "replaced: start" 0 "$(cmd main start)"
check "replaced: old processes stopped" no "$(alive "$rpid" "$gpid")"
pids
check "replaced: new Sonarr runs" "$bin" "$(readlink "/proc/$rpid/exe")"
check "replaced: new gateway runs" "$gw" "$(readlink "/proc/$gpid/exe")"
check "healthy: start again" 0 "$(cmd main start)"
check "healthy: not restarted" "$rpid $gpid" "$(cat "$W/var/sonarr.pid") $(cat "$W/var/gateway.pid")"
cp -p "$bin" "$W/Sonarr.real" && mv -f "$W/Sonarr.real" "$bin"
check "replaced: stop" 0 "$(cmd main stop)"
check "replaced: processes stopped" no "$(alive "$rpid" "$gpid")"

mv "$bin" "$W/Sonarr.real"
printf '#!/bin/bash\nexit 1\n' > "$bin"; chmod 755 "$bin"
check "dead process: start fails" 1 "$(SONARR_START_WAIT=3 cmd main start)"
check "dead process: error message" 1 "$(grep -c 'sonarr\.txt' "$W/err")"
check "dead process: no gateway" no "$([ -e "$W/var/gateway.pid" ] && echo yes || echo no)"
check "dead process: status" 3 "$(cmd main status)"
mv -f "$W/Sonarr.real" "$bin"
rm -f "$W/err"

r="$(cmd main start)"; check start 0 "$r"; [ "$r" = 0 ] || dump
check status 0 "$(cmd main status)"
sleep 2
check "socket answers" "$OK" "$(sock "http://x$PREFIX/")"
check "localhost port answers" "$OK" "$(wait_code "http://127.0.0.1:$PORT$PREFIX/")"
check "LAN blocked" 000 "$(code "http://$lan:$PORT$PREFIX/")"
check "CSP header" 1 "$(curl -s -m 5 -o /dev/null -D - -H 'Accept: text/html' --unix-socket "$W/app/app.sock" "http://x$PREFIX/" | grep -ci '^content-security-policy:')"
check "desktop entry is a window" 1 "$(grep -c '"type": "iframe"' "$W/app/ui/config")"

check "External access on" 0 "$(wizard_port=$PORT wizard_port_access=true wizard_open_mode=tab cmd config_callback)"
sleep 6
check "LAN open" "$OK" "$(code "http://$lan:$PORT$PREFIX/")"
check "desktop entry is a tab" 1 "$(grep -c '"type": "url"' "$W/app/ui/config")"

check "External access off" 0 "$(wizard_port=$PORT wizard_port_access=false wizard_open_mode=tab cmd config_callback)"
sleep 6
check "LAN closed again" 000 "$(code "http://$lan:$PORT$PREFIX/")"
check "desktop entry back to window" 1 "$(grep -c '"type": "iframe"' "$W/app/ui/config")"

check "port 80 refused" 1 "$(wizard_port=80 cmd config_callback)"
echo keep > "$W/target"
mv "$W/var/settings" "$W/settings.bak" && ln -s "$W/target" "$W/var/settings"
check "symlinked settings refused" 1 "$(wizard_port=$PORT cmd config_callback)"
check "symlink target untouched" keep "$(cat "$W/target")"
rm -f "$W/var/settings" && mv "$W/settings.bak" "$W/var/settings"

# --- Restart button of Sonarr: a new process takes over, with another PID.
key="$(sed -n 's:.*<ApiKey>\(.*\)</ApiKey>.*:\1:p' "$W/share/$SHARE/config.xml")"
old="$(listener 48989)" new=""
check "restart through the API" "20[0-9]" "$(code -X POST -H "X-Api-Key: $key" "http://127.0.0.1:$PORT$PREFIX/api/v3/system/restart")"
for _ in {1..90}; do new="$(listener 48989)"; [ -n "$new" ] && [ "$new" != "$old" ] && break; sleep 1; done
check "restart: Sonarr has another PID" yes "$([ -n "$new" ] && [ "$new" != "$old" ] && echo yes || echo no)"
check "restart: status" 0 "$(cmd main status)"
check "restart: start" 0 "$(cmd main start)"
check "restart: not started twice" "$new" "$(listener 48989)"
check "restart: stop" 0 "$(cmd main stop)"
check "restart: Sonarr stopped" no "$(alive "$old" "$new")"
check "restart: start after stop" 0 "$(cmd main start)"
check "restart: status after start" 0 "$(cmd main status)"

# --- The gateway was killed: its socket is still there, and it cannot start.
kill -KILL "$(cat "$W/var/gateway.pid")"; sleep 1
check "dead gateway: socket left" yes "$([ -S "$W/app/app.sock" ] && echo yes || echo no)"
mv "$gw" "$W/gateway.real"
printf '#!/bin/bash\nexit 1\n' > "$gw"; chmod 755 "$gw"
check "dead gateway: start fails" 1 "$(cmd main start)"
check "dead gateway: error message" 1 "$(grep -c 'gateway\.log' "$W/err")"
check "dead gateway: status" 3 "$(cmd main status)"
mv -f "$W/gateway.real" "$gw"
check "dead gateway: start again" 0 "$(cmd main start)"
check "dead gateway: socket answers again" "$OK" "$(sock "http://x$PREFIX/")"
rm -f "$W/err"

check stop 0 "$(cmd main stop)"
check "status after stop" 3 "$(cmd main status)"
check "socket removed" no "$([ -e "$W/app/app.sock" ] && echo yes || echo no)"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else dump; echo "$fails check(s) failed."; exit 1; fi
