#!/usr/bin/env bash
# Tests the second way in, Tor (req 209, req 214) — tools/onion_lib.sh as the install line's last step uses it, and the onion route
# (tools/add-cloudflare.sh --method none, as selfprivacy runs it) — without a server, Tor or the internet: `ssh` is a stand-in that runs what
# is sent "to the server" in a folder that plays the server's disk; `curl` is a stand-in for the Tor network (the onion answers after a
# number of tries, or never; the API takes the token or refuses a request without it); a stand-in `tor` and a listener play this
# computer's Tor. Shown: the onion address is looked at on the server first; a server from an older image, a Tor that made no address
# or does not run, an onion that never answers, a token not taken — each a failure that says what to do; no Tor here, or a Tor that
# does not get in — "not checked from here", and the address still named; a Tor started for you when none runs; the address shown
# only shortened in the run, and in full only in the line selfprivacy takes for the app's commands (or, without selfprivacy, in those commands);
# the token never on a command line and never printed. req 214: the onion where our fork of selfprivacy-nixos-config keeps it
# (/var/lib/tor/onion/selfprivacy-api), a server from before it (/var/lib/tor/hidden_service) still found, and a server with Tor off
# (--no-tor, or switched off in the app) said to be one — exit 4, nothing looked for. req 239: the Tor selfprivacy started (a stand-in
# that writes Tor's log lines, and a stand-in `ip` for this computer's networks) restarted once when the network changes or its time
# runs out, how far it is on the countdown, never fetched through before its log says it is in; another program's Tor not restarted.
#   bash tools/test_onion_reach.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T=$(mktemp -d "${TMPDIR:-/tmp}/sp-onion-reach.XXXXXX")
LISTENER=""
trap '[ -z "$LISTENER" ] || kill "$LISTENER" 2>/dev/null; pkill -f "sp-onion-reach-fake-tor $T" 2>/dev/null; rm -rf "$T"' EXIT
FAILS=0
check(){ if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1${3:+  [$3]}"; FAILS=$((FAILS+1)); fi; }
has(){ grep -qF -- "$2" <<< "$1"; }
ONION="$(printf 'abcdefgh%.0s' 1 2 3 4 5 6 7).onion"            # made up: an onion address's shape (put together: the scan stays quiet)
SHORT="abcdefgh…cdefgh.onion"
TOKEN="0123456789abcdef""0123456789abcdef0123456789abcdef0123456789abcdef"   # made up: a token's shape, in two halves
export SRV="$T/srv" C="$T/case"
mkdir -p "$T/local" "$T/local-notor" "$SRV/bin" "$C"

# ── this computer: ssh, curl (= the Tor network as seen through the SOCKS port) and tor are stand-ins ─────────────────────────
cat > "$T/local/ssh" <<'EOF'
#!/usr/bin/env bash
cmd="${@: -1}"
printf '%s\n' "$*" >> "$SRV/ssh-argv"
cmd=$(printf '%s' "$cmd" | sed -E "s#(^|[ '\"=:(])/(root|run|etc|var)/#\1$SRV/fs/\2/#g")
PATH="$SRV/bin:$PATH" exec bash -c "$cmd"
EOF
cat > "$T/local/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$C/curl-argv"
case " $* " in *" --socks5-hostname "*) ;; *) echo "curl without Tor: not in this test" >&2; exit 1 ;; esac
url=""; w=""; prev=""
for a in "$@"; do case "$a" in https://*) url=$a ;; esac; [ "$prev" = -w ] && w=$a; prev=$a; done
hdr=""; case " $* " in *" -K - "*) hdr=$(cat) ;; esac
say(){   # <body> <code>, as the call asked: -w '%{http_code}' (with -o /dev/null) the code; -w '\n%{http_code}' both; no -w the body
  case "$w" in '%{http_code}') printf '%s' "$2" ;; '') printf '%s' "$1" ;; *) printf '%s\n%s' "$1" "$2" ;; esac; }
case "$url" in
  https://check.torproject.org/|https://www.wikipedia.org/) [ -e "$C/tor-works" ] && { say "" 200; exit 0; }; say "" 000; exit 7 ;;
  */api/version)
    n=$(( $(cat "$C/onion-tries" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$C/onion-tries"
    [ "$n" -gt "$(cat "$C/onion-after")" ] && { say '{"version":"3.9.2"}' 200; exit 0; }; say "" 000; exit 97 ;;
  */graphql)
    if [ -e "$C/token-good" ] && printf '%s' "$hdr" | grep -qF "Bearer $(cat "$C/token-good")"; then say '{"data":{"api":{"devices":[]}}}' 200
    else say '{"errors":[{"message":"You must be authenticated to access this resource."}]}' 200; fi ;;
  *) echo "curl: no stand-in answer for $url" >&2; exit 1 ;;
esac
EOF
cat > "$T/local/tor" <<EOF
#!/usr/bin/env bash
# this computer's Tor, stood in for: it notes how it was started and opens the SOCKS port it was given — its folder (--DataDirectory)
# stays on its command line, as a real Tor's does. req 239: with \$C/tor-logs it writes a log as Tor does (5% while this network keeps
# Tor out, 100% once it gets in); with \$C/works-from-<n> it gets in from its n-th start on; with \$C/net-change this computer's
# network changes a second after its first start (a VPN switched on)
printf '%s\n' "\$*" >> "$C/tor-argv"
n=\$(wc -l < "$C/tor-argv")
port=""; dir=""; while [ \$# -gt 0 ]; do case "\$1" in --SocksPort) port=\$2 ;; --DataDirectory) dir=\$2 ;; esac; shift; done
[ ! -e "$C/works-from-\$n" ] || touch "$C/tor-works"
if [ -e "$C/tor-logs" ]; then
  { echo "Dec 18 20:57:00.000 [notice] Tor 0.4.9.11 opening log file."
    if [ -e "$C/tor-works" ]; then echo "Dec 18 20:57:04.000 [notice] Bootstrapped 100% (done): Done"
    else echo "Dec 18 20:57:01.000 [notice] Bootstrapped 5% (conn): Connecting to a relay"
      echo "Dec 18 20:57:20.000 [warn] Problem bootstrapping. Stuck at 5% (conn): Connecting to a relay. (Connection timed out; TIMEOUT; count 1)"; fi
  } >> "\$dir/tor.log"
fi
[ "\$n" != 1 ] || [ ! -e "$C/net-change" ] || ( sleep 1; echo "9: wg0-test    inet 10.64.0.2/32 scope global wg0-test" >> "$C/net" ) </dev/null >/dev/null 2>&1 &
exec -a "sp-onion-reach-fake-tor $T" python3 -c 'import socket,sys; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(8)
while True: s.accept()[0].close()' "\$port" --DataDirectory "\$dir"
EOF
cat > "$T/local/ip" <<EOF
#!/usr/bin/env bash
# this computer's networks, stood in for (req 239): its addresses from the case's file (\$C/net), else one cable; the rest is the real ip's
[ "\$*" = "-4 -o addr show" ] || exec $(command -v ip) "\$@"
cat "$C/net" 2>/dev/null || echo "2: eth0    inet 192.0.2.40/24 brd 192.0.2.255 scope global eth0"
EOF
cp "$T/local/ssh" "$T/local/curl" "$T/local/ip" "$T/local-notor/"
chmod +x "$T/local/"* "$T/local-notor/"*
# ── the server: its Tor's files, systemctl, and its own curl (the onion's web server on 127.0.0.1:7443) ──────────────────────────
cat > "$SRV/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "is-active --quiet tor") [ -e "$SRV/tor-active" ] ;;
  "cat tor.service") [ -e "$SRV/fs/etc/systemd/system/selfprivacy-onion-selfprivacy-api.service" ] || [ -e "$SRV/fs/etc/systemd/system/selfprivacy-onion-cert.service" ] ;;
  *) exit 0 ;;
esac
EOF
cat > "$SRV/bin/curl" <<'EOF'
#!/usr/bin/env bash
case " $* " in *" --connect-to ::127.0.0.1:7443 "*) [ -e "$SRV/onion-web" ] && { echo '{"version":"3.9.2"}'; exit 0; }; exit 7 ;; esac
exit 1
EOF
chmod +x "$SRV/bin/"*
free_port(){ python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
PORT=$(free_port)

server(){   # <new|req209|old|tor-off|no-address|tor-down|web-down>: the server as a case wants it
  local dir=onion/selfprivacy-api unit=selfprivacy-onion-selfprivacy-api tor=',"tor":{"enable":true}'
  [ "$1" = req209 ] && { dir=hidden_service; unit=selfprivacy-onion-cert; tor=""; }       # installed before req 214 (sp-onion.nix)
  [ "$1" = old ] && tor=""                                                                # an image from before req 209: no Tor at all
  [ "$1" = tor-off ] && tor=',"tor":{"enable":false}'                                     # req 214: --no-tor, or switched off in the app
  rm -rf "$SRV/fs" "$SRV/tor-active" "$SRV/onion-web" "$SRV/ssh-argv"; mkdir -p "$SRV/fs/etc/selfprivacy" "$SRV/fs/etc/nixos" "$SRV/fs/var/lib/tor/$dir" "$SRV/fs/etc/systemd/system"
  printf '{"api":{"token":"%s"}}\n' "$TOKEN" > "$SRV/fs/etc/selfprivacy/secrets.json"
  echo "{\"domain\":\"example.org\"$tor}" > "$SRV/fs/etc/nixos/userdata.json"
  case "$1" in old|tor-off) return ;; esac
  touch "$SRV/fs/etc/systemd/system/$unit.service"
  [ "$1" = no-address ] || echo "$ONION" > "$SRV/fs/var/lib/tor/$dir/hostname"
  [ "$1" = tor-down ] || touch "$SRV/tor-active"
  [ "$1" = web-down ] || touch "$SRV/onion-web"
}
here(){   # <running|start|none> <works|blocked> <onion answers after n tries | never> [token: good|refused]
  rm -rf "$C"; mkdir -p "$C"; [ -z "$LISTENER" ] || { kill "$LISTENER" 2>/dev/null; wait "$LISTENER" 2>/dev/null; LISTENER=""; }
  pkill -f "sp-onion-reach-fake-tor $T" 2>/dev/null; sleep 0.3
  LPATH="$T/local:$PATH"
  case "$1" in
    running) python3 -c 'import socket,sys; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(8)
while True: s.accept()[0].close()' "$PORT" & LISTENER=$!; sleep 0.5 ;;
    none) LPATH="$T/local-notor:$T/sys" ;;
  esac
  [ "$2" = works ] && touch "$C/tor-works"
  if [ "$3" = never ]; then echo 1000000 > "$C/onion-after"; else echo "$3" > "$C/onion-after"; fi
  [ "${4:-good}" = good ] && echo "$TOKEN" > "$C/token-good"
  return 0
}
lib(){   # [SP_APP_AT_END value]: sp_onion_way as the install line's last step calls it (COUNTDOWN=1: with install_lib.sh's countdown,
  # as under selfprivacy: "[sp-wait] …" lines). The Tor started here keeps its files in the case's folder.
  ( export PATH="$LPATH" KEY="$T/key" IP=192.0.2.10 SP_TOR_SOCKS="127.0.0.1:$PORT" SP_TOR_DATA="$C/tor-data" SP_TOR_BOOT=6 SP_ONION_LOOK=2 \
      SP_ONION_WAIT="${WAIT:-60}" SP_APP_AT_END="${1-1}"
    box(){ timeout 30 ssh -n "root@$IP" "$@"; }
    [ -z "${COUNTDOWN:-}" ] || { . "$HERE/install_lib.sh"; SP_PROGRESS_ALL=1; }
    . "$HERE/onion_lib.sh"; sp_onion_way ${STEP:-}; echo "rc=$?" ) 2>&1
}

echo "== 1. the server answers over Tor: looked at there, then through Tor from here"
server new; here running works 2
o=$(lib)
check "it passes (exit 0) and says so" "$(has "$o" "rc=0" && has "$o" "✓ $(printf 'Pass: %s' "$SHORT") reachable over Tor from this computer"; echo $?)" "$o"
check "req 217: two checks — this device's Tor first (Pass), then the server's" "$(a=$(grep -n 'Verify this device runs Tor:' <<< "$o" | cut -d: -f1); b=$(grep -n 'Verify the server runs Tor:' <<< "$o" | cut -d: -f1); [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] && sed -n "$((a+1))p" <<< "$o" | grep -q '✓ Pass$'; echo $?)" "$o"
check "…the address looked at on the server first: Tor runs, the onion's web server answers for it" "$(has "$o" "on the server: Tor runs, and the onion's web server answers"; echo $?)"
check "…waited for the new address to be published (it answered at the 3rd try)" "$(test "$(cat "$C/onion-tries")" -ge 3; echo $?)"
check "…the API's token taken over Tor, and a request without it refused" "$(has "$o" "token accepted over Tor" && has "$o" "unauthenticated request rejected over Tor" && ! has "$o" "FAIL"; echo $?)" "$o"
check "the address shows shortened in the run ($SHORT)" "$(has "$o" "the server's onion address: $SHORT"; echo $?)"
al=$(grep -n '^\[dash-app\] ' <<< "$o" | cut -d: -f1); tl=$(grep -n 'Verify this device runs Tor:' <<< "$o" | cut -d: -f1)
check "…in full only in the line selfprivacy takes (the app's commands at the end; req 240: said as soon as it is read on the server, before the waits — saved in KeePass at once)" "$(test "$(grep '^\[dash-app\] ' <<< "$o")" = "[dash-app] onion=$ONION ip=192.0.2.10 key=$T/key" && test -n "$al" && test -n "$tl" && test "$al" -lt "$tl" && test "$(grep -cF "$ONION" <<< "$o")" = 1; echo $?)" "$o"
check "the token: never printed, on no command line here or on the server" "$(! has "$o" "$TOKEN" && ! grep -qF "$TOKEN" "$C/curl-argv" "$SRV/ssh-argv"; echo $?)"
check "…it went to curl on its input, as a header" "$(grep -q -- '-K -' "$C/curl-argv"; echo $?)"

echo "== 2. without selfprivacy: the app's commands for the onion, here"
server new; here running works 0
o=$(lib "")
check "the app and the .apk command with the onion address, the token read over SSH" "$(has "$o" "./selfprivacy app --domain $ONION --token \"\$(ssh -i" && has "$o" "./selfprivacy apk --domain $ONION --token" && has "$o" "Orbot"; echo $?)" "$o"
check "…and no line for selfprivacy" "$(! has "$o" "[dash-app]"; echo $?)"

echo "== 3. what is wrong on the server: each a failure that says what to do"
server old; here running works 0
o=$(lib); check "a server from an image made before the second way in: 'write a stick again' (exit 1)" "$(has "$o" "rc=1" && has "$o" "installed from an image made before it" && ! has "$o" "[dash-app]"; echo $?)" "$o"
server no-address; here running works 0
o=$(lib); check "Tor made no address: says where to look (journalctl -u tor), exit 1 — the hint with the key and the options that survive a reinstall's new host key" "$(has "$o" "rc=1" && has "$o" "has made no onion address" && has "$o" "ssh -i $T/key -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@192.0.2.10 journalctl -u tor -n 30"; echo $?)" "$o"
server tor-down; here running works 0
o=$(lib); check "Tor does not run: exit 1, says so — and which units to look at" "$(has "$o" "rc=1" && has "$o" "its Tor or the onion's web server does not run" && has "$o" "-o StrictHostKeyChecking=no root@192.0.2.10 systemctl status tor nginx selfprivacy-onion-selfprivacy-api"; echo $?)" "$o"
server web-down; here running works 0
o=$(lib); check "the onion's web server does not answer: exit 1" "$(has "$o" "rc=1" && has "$o" "does not run" && ! has "$o" "through Tor from this computer"; echo $?)" "$o"

echo "== 3b. req 214: Tor as a setting"
server tor-off; here running works 0
o=$(lib); check "Tor off on the server (--no-tor, or the app): said so, with where to switch it on — exit 4, nothing looked for" "$(has "$o" "rc=4" && has "$o" "Tor is off on this server" && has "$o" "Server ▸ Settings ▸ Onion service (Tor)" && ! has "$o" "[dash-app]" && ! grep -q hostname "$SRV/ssh-argv"; echo $?)" "$o"
server req209; here running works 0
o=$(lib); check "a server installed before req 214 (its onion in /var/lib/tor/hidden_service): still found, and it answers (exit 0)" "$(has "$o" "rc=0" && has "$o" "reachable over Tor from this computer" && has "$o" "[dash-app] onion=$ONION"; echo $?)" "$o"
server req209; rm -f "$SRV/tor-active"; here running works 0
o=$(lib); check "…its Tor down: the unit it had then, to look at (selfprivacy-onion-cert)" "$(has "$o" "rc=1" && has "$o" "systemctl status tor nginx selfprivacy-onion-cert"; echo $?)" "$o"

echo "== 4. through Tor: an onion that never answers, a token not taken"
server new; here running works never
o=$(WAIT=6 lib); check "the onion never answers: exit 1 after the wait, says where to look; the address still named for selfprivacy" "$(has "$o" "rc=1" && has "$o" "did not answer through Tor within" && has "$o" "the server's Tor: ssh -i $T/key -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@192.0.2.10 journalctl -u tor -n 30" && has "$o" "[dash-app] onion=$ONION"; echo $?)" "$o"
check "…a server without req 241's ladder: no word of it" "$(! has "$o" "finds its own way" && ! has "$o" "selfprivacy-tor-way"; echo $?)" "$o"
server new; touch "$SRV/fs/etc/systemd/system/selfprivacy-tor-way.timer"
printf '#!/usr/bin/env bash\necho "Tor is not in after 12 min by the direct way (stuck at 5%%: Connecting to a relay): this network keeps it out. Next: obfs4 bridges"\n' > "$SRV/bin/selfprivacy-tor-way"; chmod +x "$SRV/bin/selfprivacy-tor-way"
here running works never
o=$(WAIT=6 lib); check "req 241: a server with the ladder — still exit 1, but says the onion comes only once the server is in (the ladder's own status line read from it), and the reach.onion command that looks again" "$(has "$o" "rc=1" && has "$o" "finds its own way into the Tor network" && has "$o" "where it is: Tor is not in after 12 min by the direct way" && has "$o" "./selfprivacy run reach.onion --on <SETUP> --ip 192.0.2.10 --key $T/key" && has "$o" "-o StrictHostKeyChecking=no root@192.0.2.10 selfprivacy-tor-way status"; echo $?)" "$o"
rm -f "$SRV/bin/selfprivacy-tor-way"
server new; here running works 0 refused
o=$(lib); check "the token is not taken over Tor: exit 1" "$(has "$o" "rc=1" && has "$o" "token accepted over Tor" && has "$o" "FAIL"; echo $?)" "$o"

echo "== 5. Tor on this computer"
mkdir -p "$T/sys"   # this computer's commands, all but tor
for f in /usr/bin/* /bin/* /usr/sbin/* /sbin/*; do b=${f##*/}; [ "$b" = tor ] || [ -e "$T/sys/$b" ] || ln -s "$f" "$T/sys/$b"; done
server new; here none works 0
o=$(lib); check "no Tor on this computer: NOT checked from here (exit 3) — how to get it; the address still named" "$(has "$o" "rc=3" && has "$o" "NOT checked from this computer: it has no Tor" && has "$o" "sudo apt install tor" && has "$o" "[dash-app] onion=$ONION"; echo $?)" "$o"
server new; here running blocked 0
o=$(lib); check "a Tor here that does not get into the Tor network: NOT checked from here (exit 3)" "$(has "$o" "rc=3" && has "$o" "does not get into the Tor network" && has "$o" "[dash-app] onion=$ONION"; echo $?)" "$o"
check "…req 217: the server's own answer, said as such: Pass, according to the server's own output" "$(has "$o" "✓ $(printf 'Pass: %s' "$SHORT") reachable (according to the server's own output)"; echo $?)" "$o"
check "…req 239: a Tor selfprivacy did not start is not restarted, and that is said" "$(has "$o" "not restarted: the Tor at 127.0.0.1:$PORT was not started by selfprivacy" && ! has "$o" "restarted it once" && test ! -e "$C/tor-argv"; echo $?)" "$o"
o=$(STEP=10 lib); check "…the install line's step 10: its two checks are 10.a and 10.b" "$(has "$o" "   10.a Verify this device runs Tor:" && has "$o" "   10.b Verify the server runs Tor:"; echo $?)" "$o"
o=$(SP_RUN_LOG=x lib); check "…under selfprivacy (a run log): the address's note for the log only ([sp-detail] lines), the checks on the screen" "$(has "$o" "[sp-detail]    the server's onion address: $SHORT" && has "$o" "Verify the server runs Tor:" && ! grep -q '^   the server.s onion address' <<< "$o"; echo $?)" "$o"
server new; here start works 0
o=$(lib); check "no Tor running here: one is started for you (its port, its own folder), and the onion checked through it" "$(has "$o" "rc=0" && has "$o" "started Tor on this computer for you" && grep -qF -- "--SocksPort $PORT --DataDirectory $C/tor-data" "$C/tor-argv"; echo $?)" "$o $(cat "$C/tor-argv" 2>/dev/null)"
check "…its folder only you can read" "$(test "$(stat -c %a "$C/tor-data")" = 700; echo $?)"

echo "== 5b. req 239: this computer's Tor restarted once — its network changed, or its time ran out"
sp_state(){ ( SP_TOR_DATA="$1"; . "$HERE/onion_lib.sh"; printf '%s|' "$(sp_tor_state)"; SP_TOR_OURS=1; sp_tor_note ); }
mkdir -p "$T/log1"
printf '%s\n' "Dec 18 13:00:00.000 [notice] Tor 0.4.9.11 opening log file." "Dec 18 13:00:01.000 [notice] Bootstrapped 100% (done): Done" \
  "Dec 18 20:57:00.000 [notice] Tor 0.4.9.11 opening log file." "Dec 18 20:57:01.000 [notice] Bootstrapped 5% (conn): Connecting to a relay" \
  "Dec 18 20:57:20.000 [warn] Problem bootstrapping. Stuck at 5% (conn): Connecting to a relay. (Connection timed out; TIMEOUT; count 1; recommendation warn)" \
  > "$T/log1/tor.log"
check "how far Tor is, from its log since its last start (Tor's own lines, 'Stuck at' too): 5%, connecting to a relay" \
  "$(test "$(sp_state "$T/log1")" = "5% Connecting to a relay| Tor 5%, connecting to a relay"; echo $?)" "$(sp_state "$T/log1")"
echo "Dec 18 20:59:05.000 [notice] Bootstrapped 100% (done): Done" >> "$T/log1/tor.log"
check "…then 100%" "$(test "$(sp_state "$T/log1")" = "100% Done| Tor 100%, done"; echo $?)" "$(sp_state "$T/log1")"
echo "Dec 18 21:10:00.000 [notice] Tor 0.4.9.11 opening log file." >> "$T/log1/tor.log"
check "…a Tor just started again: nothing yet (not the 100% of its last start); no log: nothing" \
  "$(test "$(sp_state "$T/log1")" = "|" && test "$(sp_state "$T/nolog")" = "|"; echo $?)" "$(sp_state "$T/log1")"

server new; here start blocked 0; touch "$C/tor-logs" "$C/net-change" "$C/works-from-2"
o=$(STEP=10 COUNTDOWN=1 lib)
check "a Tor selfprivacy started, this network keeping Tor out; this computer's network changes (a VPN): Tor restarted at once, then in (exit 0)" \
  "$(has "$o" "rc=0" && test "$(wc -l < "$C/tor-argv")" = 2 && has "$o" "restarted it once: this computer's network changed" && ! has "$o" "it was not in after"; echo $?)" "$o"
check "…said under 10.a, after 'started Tor … for you', before its Pass" \
  "$(sed -n '/10.a Verify this device runs Tor:$/,/✓ Pass$/p' <<< "$o" | grep -c -e 'started Tor on this computer for you' -e 'restarted it once' | grep -qx 2; echo $?)" "$o"
check "…no fetch through Tor while its log says it is not in yet: one, once it is" "$(test "$(grep -c check.torproject "$C/curl-argv")" = 1; echo $?)" "$(cat "$C/curl-argv")"
check "…the countdown says how far Tor is ('Tor 5%, connecting to a relay'), then counts from the start again, 'once more'" \
  "$(grep -q '^\[sp-wait\] [0-9]* 36 10.a Verify this device runs Tor {t}: Tor 5%, connecting to a relay$' <<< "$o" \
     && grep -q '^\[sp-wait\] 36 36 10.a Verify this device runs Tor, once more {t}:' <<< "$o"; echo $?)" "$(grep sp-wait <<< "$o" | head -4)"
check "…the network it started on, kept beside its files (for a later run)" "$(test -s "$C/tor-data/sp-net"; echo $?)"

server new; here start blocked 0; touch "$C/tor-logs"
o=$(STEP=10 lib)
check "the time runs out: Tor restarted once, given its time again — still not in: NOT checked from here (exit 3), not restarted twice" \
  "$(has "$o" "rc=3" && test "$(wc -l < "$C/tor-argv")" = 2 && has "$o" "restarted it once: it was not in after 36 seconds" \
     && has "$o" "does not get into the Tor network, also after the restart"; echo $?)" "$o"
check "…its log never said it was in: never fetched through" "$(! grep -qs check.torproject "$C/curl-argv"; echo $?)" "$(cat "$C/curl-argv" 2>/dev/null)"
server new; here start blocked 0; touch "$C/works-from-2"
o=$(STEP=10 lib)
check "…in after the restart (a Tor without a log: fetched through, as before): exit 0" \
  "$(has "$o" "rc=0" && has "$o" "restarted it once: it was not in after" && test "$(wc -l < "$C/tor-argv")" = 2; echo $?)" "$o"

server new; here start blocked 0; touch "$C/tor-logs" "$C/works-from-2"
mkdir -p "$C/tor-data"; echo 12345 > "$C/tor-data/sp-net"   # (an earlier run's Tor, started on another network — still running)
setsid "$T/local/tor" --SocksPort "$PORT" --DataDirectory "$C/tor-data" --Log "notice file $C/tor-data/tor.log" </dev/null >/dev/null 2>&1 &
for _ in 1 2 3 4 5 6 7 8 9 10; do (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && break; sleep 0.3; done
t0=$SECONDS; o=$(STEP=10 lib)
check "an earlier run's Tor, started on another network: restarted at once (not after its time), then in — not said to be started now" \
  "$(has "$o" "rc=0" && has "$o" "restarted it once: this computer's network changed" && ! has "$o" "started Tor on this computer for you" \
     && test "$(wc -l < "$C/tor-argv")" = 2 && [ $(( SECONDS - t0 )) -lt 12 ]; echo $?)" "$o"

echo "== 6. the onion route as selfprivacy runs it: add-cloudflare.sh --method none"
route(){ ( cd "$HERE/.." && PATH="$LPATH" SP_NONINTERACTIVE=1 SP_APP_AT_END=1 SP_TOR_SOCKS="127.0.0.1:$PORT" SP_TOR_DATA="$C/tor-data" SP_TOR_BOOT=6 \
  SP_ONION_LOOK=2 SP_ONION_WAIT="${WAIT:-60}" bash tools/add-cloudflare.sh --key "$T/key" --ip 192.0.2.10 --setup usb-0a --method none --domain-kind none 2>&1; echo "rc=$?" ); }
server new; here running works 1
o=$(route); check "the server answers over Tor: done (exit 0), the line for the app's commands there" "$(has "$o" "rc=0" && has "$o" "4/4  done (none)" && has "$o" "[dash-app] onion=$ONION ip=192.0.2.10"; echo $?)" "$o"
check "…the address otherwise only shortened, the token nowhere" "$(test "$(grep -cF "$ONION" <<< "$o")" = 1 && ! has "$o" "$TOKEN"; echo $?)"
server tor-down; here running works 0
o=$(route); check "the server's Tor does not run: NOT done (exit 1), says why" "$(has "$o" "rc=1" && has "$o" "NOT done (none)" && has "$o" "onion address does not answer"; echo $?)" "$o"
server new; here running blocked 0
o=$(route); check "this network keeps Tor out: done, with the word that it could not be tried here" "$(has "$o" "rc=0" && has "$o" "could not be tried from this computer"; echo $?)" "$o"
server tor-off; here running works 0
o=$(route); check "req 214: Tor off on the server: NOT done (exit 1) — no way in from outside the home network, says so" "$(has "$o" "rc=1" && has "$o" "NOT done (none)" && has "$o" "Tor is off on this server"; echo $?)" "$o"

echo "== 7. the install line's last step"
s=$(cat "$HERE/e2e_install_usb.sh")
check "the chain reads the library and ends with the second way in, after the tunnel's step" "$(has "$s" '. "$HERE/onion_lib.sh"' && has "$s" 'say "10. Verify second way in: Tor' && test "$(grep -n 'say "10. Verify second way in' <<< "$s" | head -1 | cut -d: -f1)" -gt "$(grep -n 'say "9. Verify Cloudflare tunnel' <<< "$s" | cut -d: -f1)"; echo $?)"
check "…its answer is read under set -e: 'not checked from here' (3) or a failure (1) reaches the case below, not the chain's end" "$(has "$s" 'orc=0; sp_onion_way 10 || orc=$?' && ! grep -qE '^sp_onion_way( 10)?; orc=' <<< "$s"; echo $?)"
check "req 214: the stick carries the Tor setting (/sp/tor: on, or off with --no-tor)" "$(has "$s" 'printf '"'"'%s\n'"'"' "$TOR" > "$SPD/tor"' && has "$s" '"tor=$SPD/tor"'; echo $?)"
check "…with --no-tor the last step looks that no Tor runs on the server, and the tunnel's failure still fails the run" "$(sed -n '/if \[ "\$TOR" = off \]; then/,/^fi/p' <<< "$s" | grep -q 'say "10. Verify second way in: Tor — off (--no-tor)"' && sed -n '/if \[ "\$TOR" = off \]; then/,/^fi/p' <<< "$s" | grep -qF '[ -z "${tunnel_bad:-}" ] || exit 1'; echo $?)"
check "…an image without the Tor setting is refused before anything is written (our fork of selfprivacy-nixos-config, the installer's tor_setting)" "$(has "$s" 'selfprivacy-over-alternative-nets/selfprivacy-nixos-config' && has "$s" "grep -q 'tor_setting'"; echo $?)"
check "…a tunnel that did not connect still gets the Tor step before the run fails" "$(has "$s" 'tunnel_bad=1' && test -n "$(sed -n '/say "9. Verify Cloudflare tunnel/,/say "10. Verify second way in/p' <<< "$s")" && ! sed -n '/say "9. Verify Cloudflare tunnel/,/say "10. Verify second way in/p' <<< "$s" | grep -q '^ *exit 1'; echo $?)"
check "…only the second way in failing: exit 5 (selfprivacy still runs the route after it)" "$(has "$s" '*) exit 5 ;;'; echo $?)"

echo; if [ "$FAILS" = 0 ]; then echo "all good"; else echo "$FAILS problem(s)"; exit 1; fi
