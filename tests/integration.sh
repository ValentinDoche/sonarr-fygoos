#!/bin/bash
# Integration test: install and run the built package the way FygoOS does,
# then check the socket, the localhost port, External access and the desktop
# entry. Used by the release workflow; also runs in WSL.
#   tests/integration.sh [package.fpk]
set -u
APP=sonarr PREFIX=/app/sonarr PORT=18989 SHARE=Sonarr OK="200|302" # 302: Sonarr login redirect
PKG="${1:-dist/sonarr.fpk}"
PORT2=18990 BUSY=18991 # another port to switch to, a port taken by another program
W="$(mktemp -d)" && [ -d "$W" ] || exit 1
fails=0 other=""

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
# PIDs of the processes that run a binary, replaced since or not, on one line.
procs() { echo $(find /proc/[0-9]*/exe -maxdepth 0 \( -lname "$1" -o -lname "$1 (deleted)" \) -printf '%h\n' 2>/dev/null | cut -d/ -f3); }
alive() { local p; for p in "$@"; do kill -0 "$p" 2>/dev/null && { echo yes; return; }; done; echo no; }
# Another program that listens on a port: a copy of the gateway, in a file named
# Sonarr like ours but elsewhere (the scripts compare the path of the binary).
other_start() { # port
  mkdir -p "$W/other/bin" && cp "$gw" "$W/other/bin/Sonarr"
  printf 'port_access=false\nport=%s\n' "$1" > "$W/other.settings"
  "$W/other/bin/Sonarr" -socket "$W/other.sock" -prefix /other -target 127.0.0.1:9 -settings "$W/other.settings" >/dev/null 2>&1 &
  other=$!
  check "another program listens on $1" 502 "$(wait_code "http://127.0.0.1:$1/other/")"
}
other_stop() { [ -z "$other" ] || { kill "$other"; wait "$other"; other=""; } 2>/dev/null; }
cleanup() {
  other_stop
  # Everything that runs from the test folder, even what the scripts lost. Several
  # looks: a Sonarr that restarts itself may still start the next one.
  local pids
  for _ in {1..10}; do
    pids="$(procs "$W/*")"; [ -n "$pids" ] || break
    kill -KILL $pids 2>/dev/null; sleep 1
  done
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

saved() { tr '\n' ' ' < "$W/var/settings"; }
entry() { cmp -s "$W/entry.package" "$W/app/ui/config" && echo package || echo changed; }

cp "$W/app/ui/config" "$W/entry.package"
check "no CRLF in cmd/*" 0 "$(grep -l $'\r' "$W"/pkg/cmd/* | wc -l)"
check "cmd/main is executable" yes "$([ -x "$W/pkg/cmd/main" ] && echo yes || echo no)"

check "the package's desktop entry is a window" 1 "$(grep -c '"type": "iframe"' "$W/entry.package")"
check "settings form: port and External access only" "wizard_port wizard_port_access " "$(grep -o '"field": "[^"]*"' "$W/pkg/wizard/config" | cut -d'"' -f4 | tr '\n' ' ')"

check install_callback 0 "$(wizard_port=$PORT wizard_port_access=false cmd install_callback)"

# --- Slow start and dead process: Sonarr's binary is replaced by a fake one.
bin="$(. "$W/pkg/cmd/common"; echo "$SONARR_BIN")"
gw="$(. "$W/pkg/cmd/common"; echo "$GATEWAY_BIN")"
pids() { rpid="$(procs "$bin")" gpid="$(procs "$gw")"; }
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
check "slow start: the page says what to do" 1 "$(curl -s -m 5 --unix-socket "$W/app/app.sock" "http://x$PREFIX/" | grep -c 'stop and start Sonarr in the App Center')"

# A known API key in the first config.xml, written by main start: the restarts
# below need the key that the running Sonarr has in memory.
key=0123456789abcdef0123456789abcdef
sed -i "s:</Config>:  <ApiKey>$key</ApiKey>\n&:" "$W/share/$SHARE/config.xml"
check "first config.xml, with an API key" 1 "$(grep -A 9 '<UpdateMechanism>External<' "$W/share/$SHARE/config.xml" | grep -c "<ApiKey>$key<")"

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
check "healthy: not restarted" "$rpid $gpid" "$(procs "$bin") $(procs "$gw")"
cp -p "$bin" "$W/Sonarr.real" && mv -f "$W/Sonarr.real" "$bin"
check "replaced: stop" 0 "$(cmd main stop)"
check "replaced: processes stopped" no "$(alive "$rpid" "$gpid")"

mv "$bin" "$W/Sonarr.real"
printf '#!/bin/bash\nexit 1\n' > "$bin"; chmod 755 "$bin"
check "dead process: start fails" 1 "$(SONARR_START_WAIT=3 cmd main start)"
check "dead process: error message" 1 "$(grep -F "logs/sonarr.txt in the Sonarr shared folder" "$W/err" | grep -cF "$W/var/sonarr.out")"
check "dead process: no gateway" "" "$(procs "$gw")"
check "dead process: status" 3 "$(cmd main status)"
mv -f "$W/Sonarr.real" "$bin"
rm -f "$W/err"

r="$(cmd main start)"; check start 0 "$r"; [ "$r" = 0 ] || dump
check status 0 "$(cmd main status)"
sleep 2
check "socket answers" "$OK" "$(sock "http://x$PREFIX/")"
check "localhost port answers" "$OK" "$(wait_code "http://127.0.0.1:$PORT$PREFIX/")"
check "Sonarr listens on localhost only" "127.0.0.1:48989" "$(ss -Hltn "( sport = :48989 )" | awk '{print $4}')"
check "LAN blocked" 000 "$(code "http://$lan:$PORT$PREFIX/")"
check "CSP header" 1 "$(curl -s -m 5 -o /dev/null -D - -H 'Accept: text/html' --unix-socket "$W/app/app.sock" "http://x$PREFIX/" | grep -ci '^content-security-policy:')"
check "desktop entry after the install" package "$(entry)"

check "External access on" 0 "$(wizard_port=$PORT wizard_port_access=true cmd config_callback)"
sleep 6
check "LAN open" "$OK" "$(code "http://$lan:$PORT$PREFIX/")"
check "desktop entry with External access on" package "$(entry)"

check "External access off" 0 "$(wizard_port=$PORT wizard_port_access=false cmd config_callback)"
sleep 6
check "LAN closed again" 000 "$(code "http://$lan:$PORT$PREFIX/")"

check "port missing from the form" 0 "$(cmd config_callback)"
check "saved port kept" "$PORT" "$(sed -n 's/^port=//p' "$W/var/settings")"
check "port 80 refused" 1 "$(wizard_port=80 cmd config_callback)"
echo keep > "$W/target"
mv "$W/var/settings" "$W/settings.bak" && ln -s "$W/target" "$W/var/settings"
check "symlinked settings refused" 1 "$(wizard_port=$PORT cmd config_callback)"
check "symlink target untouched" keep "$(cat "$W/target")"
rm -f "$W/var/settings" && mv "$W/settings.bak" "$W/var/settings"

check "no message contains the word 'failed'" 0 "$(grep -hE 'fail "|report "|unavailable "' "$W"/pkg/cmd/* | grep -ci failed)"

# --- The gateway holds the saved port: another one can be chosen, and the first
# one again at once, while the gateway still listens on it.
check "other port" 0 "$(wizard_port=$PORT2 cmd config_callback)"
check "back to the first port at once" 0 "$(wizard_port=$PORT cmd config_callback)"
# The saved port taken by another program: saving the form again says so.
other_start "$BUSY"
cp "$W/var/settings" "$W/settings.bak"
sed -i "s/^port=.*/port=$BUSY/" "$W/var/settings"
check "saved port held by another program" 1 "$(wizard_port=$BUSY cmd config_callback)"
check "saved port held by another program: reason" "Port $BUSY is already used on the NAS\\..*" "$(cat "$W/err")"
mv -f "$W/settings.bak" "$W/var/settings"
rm -f "$W/err"
# Refused ports: the reason is given, nothing is saved.
before="$(saved)"
refused() { # port, error message
  check "port '$1' refused" 1 "$(wizard_port="$1" wizard_port_access=true cmd config_callback)"
  check "port '$1': reason" "$2" "$(cat "$W/err")"
  check "port '$1': settings kept" "$before" "$(saved)"
  rm -f "$W/err"
}
refused "$BUSY" "Port $BUSY is already used on the NAS\\..*"
refused 48989 "Port 48989 is used internally by Sonarr\\..*"
for p in 1023 65536 80a; do refused "$p" "The port must be a number between 1024 and 65535\\."; done
other_stop
check "the first port answers" "$OK" "$(wait_code "http://127.0.0.1:$PORT$PREFIX/")"
# The gateway holds the port on 127.0.0.1, another program on the LAN address only:
# External access cannot be turned on.
perl -MIO::Socket::INET -e '$s = IO::Socket::INET->new(LocalAddr => $ARGV[0], Listen => 1) or exit 1; sleep' "$lan:$PORT" &
other=$!
sleep 1
check "port shared with a program on the LAN address" 2 "$(ss -Hltn "( sport = :$PORT )" | awk '{print $4}' | grep -cxF -e "127.0.0.1:$PORT" -e "$lan:$PORT")"
refused "$PORT" "Port $PORT is already used on the NAS\\..*"
other_stop
check "port no longer shared: accepted" 0 "$(wizard_port=$PORT wizard_port_access=true cmd config_callback)"
check "External access off again" 0 "$(wizard_port=$PORT cmd config_callback)"

# --- Restart button of Sonarr: it starts a new process, then ends. For a moment
# there are two of them, then the new one is alone and does not listen yet.
api() { code -H "X-Api-Key: $key" "${@:2}" "http://127.0.0.1:48989$PREFIX/api/v3/system/$1"; }
restart() { # name: once Sonarr answers, ask it to restart. $old: its PID
  for _ in {1..90}; do [ "$(api status)" = 200 ] && break; sleep 1; done
  old="$(procs "$bin")"
  check "$1: restart through the API" "20[0-9]" "$(api restart -X POST)"
}
wait_new() { # the PID on Sonarr's port, once it is not $old
  local p
  for _ in {1..90}; do p="$(listener 48989)"; [ -n "$p" ] && [ "$p" != "$old" ] && break; sleep 1; done
  echo "$p"
}
none_left() { # name: no process of ours, now and 5 s later
  check "$1: no process left" " " "$(procs "$bin") $(procs "$gw")"
  sleep 5
  check "$1: no process left, 5 s later" " " "$(procs "$bin") $(procs "$gw")"
}

# The new process is frozen before it listens, like on a very slow NAS.
restart "frozen restart"
new=""
for _ in {1..1000}; do
  for p in $(procs "$bin"); do [ "$p" = "$old" ] || new="$p"; done
  [ -n "$new" ] && break
done
sleep 0.05 # a fork that has not launched the binary yet would block the old process
kill -STOP "$new"
for _ in {1..30}; do [ "$(alive "$old")" = no ] && break; sleep 0.5; done
check "frozen restart: only the new process, which does not listen" "$new " "$(procs "$bin") $(listener 48989)"
check "frozen restart: status" 0 "$(cmd main status)"
check "frozen restart: start" 0 "$(cmd main start)"
check "frozen restart: no other Sonarr started" "$new" "$(procs "$bin")"
kill -CONT "$new"
check "frozen restart: stop" 0 "$(cmd main stop)"
none_left "frozen restart"

# Stop, then start, at several moments of the restart.
for t in 0 0.3 0.6; do
  check "stop $t s after a restart: start before" 0 "$(cmd main start)"
  restart "stop $t s after a restart"
  sleep "$t"
  check "stop $t s after a restart" 0 "$(cmd main stop)"
  none_left "stop $t s after a restart"
done
check "start after stop" 0 "$(cmd main start)"
for t in 0 0.3 0.6; do
  restart "start $t s after a restart"
  sleep "$t"
  check "start $t s after a restart" 0 "$(cmd main start)"
  new="$(wait_new)"
  check "start $t s after a restart: Sonarr has another PID" yes "$([ -n "$new" ] && [ "$new" != "$old" ] && echo yes || echo no)"
  check "start $t s after a restart: only one Sonarr" "$new" "$(procs "$bin")"
  check "start $t s after a restart: status" 0 "$(cmd main status)"
done

# --- Another port: the gateway follows without a restart.
gpid="$(procs "$gw")"
check "port change" 0 "$(wizard_port=$PORT2 cmd config_callback)"
check "port change: the new port answers" "$OK" "$(wait_code "http://127.0.0.1:$PORT2$PREFIX/")"
check "port change: the old port is closed" 000 "$(code "http://127.0.0.1:$PORT$PREFIX/")"
check "port change: same gateway" "$gpid" "$(listener "$PORT2")"

# --- The gateway was killed: its socket is still there, and it cannot start.
kill -KILL "$gpid"; sleep 1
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

check "Sonarr's config.xml kept" "$key" "$(sed -n 's:.*<ApiKey>\(.*\)</ApiKey>.*:\1:p' "$W/share/$SHARE/config.xml")"
pids
check stop 0 "$(cmd main stop)"
check "both processes stopped" no "$(alive "$rpid" "$gpid")"
check "status after stop" 3 "$(cmd main status)"
check "socket removed" no "$([ -e "$W/app/app.sock" ] && echo yes || echo no)"

# --- Sonarr's internal port taken by another program, also named Sonarr. PID files
# left by an older version of the package that now belong to it change nothing.
other_start 48989
check "internal port taken: start fails" 1 "$(cmd main start)"
check "internal port taken: reason" "Port 48989 is taken by another app.*" "$(cat "$W/err")"
check "internal port taken: nothing started" " " "$(procs "$bin") $(procs "$gw")"
rm -f "$W/err"
echo "$other" | tee "$W/var/sonarr.pid" "$W/share/$SHARE/sonarr.pid" > "$W/var/gateway.pid"
check "another Sonarr: status" 3 "$(cmd main status)"
check "another Sonarr: stop" 0 "$(cmd main stop)"
check "another Sonarr: left alone" yes "$(alive "$other")"
other_stop

# --- Upgrade while a Sonarr that the scripts lost still runs: its app folder is
# deleted, then extracted again. It ends; an app already restarted does not.
check "upgrade: start before" 0 "$(cmd main start)"
pids
rm -rf "$W/app" && mkdir "$W/app" && tar -xzf "$W/pkg/app.tgz" -C "$W/app"
check "upgrade: the old Sonarr still runs" "$bin \\(deleted\\)" "$(readlink "/proc/$rpid/exe")"
check "upgrade, old processes running" 0 "$(cmd upgrade_callback)"
check "upgrade: old processes stopped" no "$(alive "$rpid" "$gpid")"
check "upgrade: Sonarr's port is free" "" "$(listener 48989)"
check "upgrade: start" 0 "$(cmd main start)"
pids
check "upgrade, healthy app" 0 "$(cmd upgrade_callback)"
check "upgrade: healthy app not restarted" "$rpid $gpid" "$(procs "$bin") $(procs "$gw")"
check "upgrade: healthy app, status" 0 "$(cmd main status)"

# --- Upgrade from 4.0.20-5 or older with the desktop icon set to a new browser tab:
# open_mode in the settings and, if FygoOS kept the file, a url entry in ui/config.
# Same text as what write_entry wrote in these versions.
old_tab() {
  printf 'port_access=true\nport=%s\nopen_mode=tab\n' "$PORT2" > "$W/var/settings"
  cat > "$W/entry.tab" <<JSON
{
  ".url": {
    "sonarr.main": {
      "title": "Sonarr",
      "icon": "images/icon_{0}.png",
      "type": "url", "protocol": "http", "port": "$PORT2", "url": "/app/sonarr/",
      "allUsers": false,
      "control": { "accessPerm": "readonly" }
    }
  }
}
JSON
}
# The scripts of an upgrade that write, in the order of FygoOS: install_callback runs
# too. The settings must not change by a single byte.
upgrade() { # name, [VAR=value...]
  old_tab
  cp "$W/var/settings" "$W/settings.old"
  cp "$W/entry.tab" "$W/app/ui/config"
  check "$1: install_callback, upgrade_callback" "0 0" "$(export TRIM_APP_STATUS=UPGRADE "${@:2}"; echo "$(cmd install_callback) $(cmd upgrade_callback)")"
  check "$1: settings unchanged" yes "$(cmp -s "$W/settings.old" "$W/var/settings" && echo yes || echo no)"
  check "$1: the package's entry is back" package "$(entry)"
}
upgrade "upgrade, tab mode, values of the old form" wizard_port=$PORT2 wizard_port_access=true wizard_open_mode=tab
upgrade "upgrade, tab mode, other values" wizard_port=$PORT wizard_port_access=false
upgrade "upgrade, tab mode"
sleep 6
check "upgrade, tab mode: port and External access kept" "$OK" "$(code "http://$lan:$PORT2$PREFIX/")"
check "upgrade, tab mode: saving without a port keeps it" 0 "$(wizard_port_access=true cmd config_callback)"
check "upgrade, tab mode: open_mode dropped by the save" "port_access=true port=$PORT2 " "$(saved)"
check "upgrade, tab mode: the save leaves the entry alone" package "$(entry)"
rm "$W/var/settings"
check "upgrade, no settings file" 0 "$(TRIM_APP_STATUS=UPGRADE wizard_port=$PORT2 cmd install_callback)"
check "upgrade, no settings file: created" "port_access=false port=$PORT2 " "$(saved)"
check "upgrade, package's entry" 0 "$(cmd upgrade_callback)"
check "upgrade, package's entry: kept" package "$(entry)"
rm "$W/app/ui/config" && ln -s "$W/entry.tab" "$W/app/ui/config" && cp "$W/entry.tab" "$W/entry.bak"
check "upgrade, symlinked entry" 0 "$(cmd upgrade_callback)"
check "upgrade, symlinked entry: target untouched" same "$(cmp -s "$W/entry.tab" "$W/entry.bak" && echo same || echo changed)"
rm "$W/app/ui/config" && cp "$W/entry.package" "$W/app/ui/config"

# --- Uninstall while Sonarr runs: it is stopped, also when the data is kept.
check "uninstall, app running" 0 "$(wizard_delete_data=false cmd uninstall_callback)"
none_left "uninstall, app running"

# --- Uninstall on Sonarr's own data. The real script deletes nothing here, even
# when asked to: the test folder is not in /vol* or /var/apps.
data() { (cd "$W" && find var share -type f -print0 | sort -z | xargs -0 sha256sum); }
kept="$(data)"
check "Sonarr's data is there" 2 "$(grep -cE 'Sonarr/(sonarr\.db|config\.xml)$' <<< "$kept")"
check "uninstall, Sonarr's data kept" 0 "$(wizard_delete_data=false cmd uninstall_callback)"
check "no message" no "$([ -e "$W/err" ] && echo yes || echo no)"
check "data unchanged" yes "$([ "$(data)" = "$kept" ] && echo yes || echo no)"
check "uninstall, delete refused outside a volume" 0 "$(wizard_delete_data=true cmd uninstall_callback)"
check "both folders refused" 2 "$(grep -c 'is not a Sonarr data folder' "$W/err")"
check "data unchanged" yes "$([ "$(data)" = "$kept" ] && echo yes || echo no)"
rm -f "$W/err"

# ---- Uninstall: keep or delete the data --------------------------------------
# uninstall_callback only deletes in /vol* and /var/apps. The test runs a copy
# where these two are moved to $U, so nothing outside $U can be deleted.
U="$W/uninstall"
UVAR="$U/vol1/@appdata/sonarr" USHARE="$U/vol1/@appshare/Sonarr"
mkdir "$W/un" && cp "$W/pkg/cmd/common" "$W/un/common"
sed "s#/vol\*/?\*|/var/apps/?\*)#$U/vol*/?*|$U/var/apps/?*)#" "$W/pkg/cmd/uninstall_callback" > "$W/un/uninstall_callback"
check "uninstall: paths moved in the test copy" 1 "$(grep -cF "$U/vol*/?*|$U/var/apps/?*)" "$W/un/uninstall_callback")"
uninstall_setup() { # fresh data folders, the links to them, a TV folder
  rm -rf "$W/uninstall"
  mkdir -p "$UVAR" "$USHARE/Backups" "$U/vol1/TV" "$U/home/Sonarr" "$U/home/sonarr" \
    "$U/var/apps/sonarr/shares" "$U/tv-link" "$U/bin"
  touch "$UVAR/settings" "$USHARE/sonarr.db" "$USHARE/.hidden" "$USHARE/Backups/b.zip" \
    "$U/vol1/TV/episode.mkv" "$U/home/Sonarr/episode.mkv" "$U/home/sonarr/file"
  ln -s "$U/vol1/TV" "$USHARE/tv"
  ln -s "$UVAR" "$U/var/apps/sonarr/var"
  ln -s "$USHARE" "$U/var/apps/sonarr/shares/Sonarr"
  ln -s "$U/vol1/TV" "$U/tv-link/Sonarr"
  printf '#!/bin/sh\nexit 1\n' > "$U/bin/rm" && chmod 755 "$U/bin/rm"
}
uninstall() { # wizard value, TRIM_PKGVAR, share path, [VAR=value...]: exit code and number of messages
  local r
  env wizard_delete_data="$1" TRIM_PKGVAR="$2" TRIM_DATA_SHARE_PATHS="$3" TRIM_TEMP_LOGFILE="$U/err" \
    "${@:4}" bash "$W/un/uninstall_callback" >/dev/null 2>&1
  r=$?
  echo "$r $(cat "$U/err" 2>/dev/null | wc -l)"
}
no_share() { grep -c '^Sonarr shared folder not found' "$U/err"; }
left() { find "$1" -mindepth 1 | wc -l; } # 1 entry in $UVAR, 5 in $USHARE
tv() { find "$U/vol1/TV" "$U/home" -type f | wc -l; } # always 3

for keep in false "" yes; do
  uninstall_setup
  check "uninstall, keep ('$keep')" "0 0" "$(uninstall "$keep" "$UVAR" "$USHARE")"
  check "data kept" "1 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
done
# An upgrade runs this script too: it stops Sonarr but never deletes anything.
uninstall_setup
kept="$(cd "$U" && find vol1 home -type f -print0 | sort -z | xargs -0 sha256sum)"
check "upgrade, delete ignored" "0 0" "$(uninstall true "$UVAR" "$USHARE" TRIM_APP_STATUS=UPGRADE)"
check "upgrade: data kept" "1 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
check "upgrade: files unchanged" yes "$([ "$(cd "$U" && find vol1 home -type f -print0 | sort -z | xargs -0 sha256sum)" = "$kept" ] && echo yes || echo no)"
rm "$USHARE/sonarr.db" "$USHARE/tv" && cp "$W/var/settings" "$UVAR/settings"
check "upgrade while Sonarr runs: start" 0 "$(TRIM_PKGVAR="$UVAR" TRIM_DATA_SHARE_PATHS="$USHARE" cmd main start)"
check "upgrade while Sonarr runs, delete ignored" "0 0" "$(uninstall true "$UVAR" "$USHARE" TRIM_APP_STATUS=UPGRADE)"
none_left "upgrade while Sonarr runs"
check "upgrade while Sonarr runs: data kept" yes "$([ -s "$USHARE/sonarr.db" ] && [ -s "$USHARE/config.xml" ] && [ -s "$UVAR/settings" ] && echo yes || echo no)"
uninstall_setup
check "uninstall, delete" "0 0" "$(uninstall true "$UVAR" "$USHARE" TRIM_APP_STATUS=UNINSTALL)"
check "data deleted, episodes elsewhere kept" "0 0 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
# Sonarr still runs on that data: it would create its folders again.
uninstall_setup
rm "$USHARE/sonarr.db" "$USHARE/tv" && cp "$W/var/settings" "$UVAR/settings"
check "uninstall, delete while Sonarr runs: start" 0 "$(TRIM_PKGVAR="$UVAR" TRIM_DATA_SHARE_PATHS="$USHARE" cmd main start)"
check "uninstall, delete while Sonarr runs: it uses that data" yes "$([ -f "$USHARE/sonarr.db" ] && echo yes || echo no)"
check "uninstall, delete while Sonarr runs" "0 0" "$(uninstall true "$UVAR" "$USHARE")"
none_left "uninstall, delete while Sonarr runs"
check "data still deleted, 5 s later" "0 0 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
check "uninstall, delete through symlinks" "0 0" "$(uninstall true "$U/var/apps/sonarr/var" "$U/var/apps/sonarr/shares/Sonarr")"
check "data deleted, episodes elsewhere kept" "0 0 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
check "uninstall, share links to a TV folder" "0 1" "$(uninstall true "$UVAR" "$U/tv-link/Sonarr")"
check "TV folder kept" "0 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
check "uninstall, paths outside /vol* and /var/apps" "0 2" "$(uninstall true "$U/home/sonarr" "$U/home/Sonarr")"
check "nothing deleted" "1 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
check "uninstall, wrong TRIM_PKGVAR, no share" "0 2" "$(uninstall true "$U/vol1" "$U/none")"
check "missing share reported" 1 "$(no_share)"
check "nothing deleted" "1 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
check "uninstall, empty TRIM_PKGVAR, no share" "0 2" "$(uninstall true "" "$U/none")"
check "nothing deleted" "1 5 3" "$(left "$UVAR") $(left "$USHARE") $(tv)"
uninstall_setup
mkdir -p "$U/vol2/Sonarr" "$U/vol1/my apps" && touch "$U/vol2/Sonarr/file"
mv "$UVAR" "$U/vol1/my apps/sonarr"
check "uninstall, several share paths, final slash, space" "0 0" "$(uninstall true "$U/vol1/my apps/sonarr" "$U/vol1/TV/:$USHARE/:$U/vol2/Sonarr")"
check "only the first /Sonarr emptied" "0 0 1 3" "$(left "$U/vol1/my apps/sonarr") $(left "$USHARE") $(left "$U/vol2/Sonarr") $(tv)"
uninstall_setup
check "uninstall, failed deletion is reported" "0 2" "$(uninstall true "$UVAR" "$USHARE" PATH="$U/bin:$PATH")"
# ---- End of uninstall --------------------------------------------------------

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else dump; echo "$fails check(s) failed."; exit 1; fi
