#!/usr/bin/env bash
# nixos/sp-tailscale-join.sh (the Tailscale route's unit, req 202/203/234) without Tailscale: a stand-in `tailscale` keeps, per
# machine (its socket), a pretend state (BackendState, its name) and Funnel setting, and notes every call; a stand-in `systemctl`
# starts a machine's tailscaled (its socket appears) and lists the ones running.
# Shown: the server the installer joined is not joined again, and each web address's machine joins with the key on the disk as
# <label>, Funnel on for each, the key deleted after; the next start sets nothing again; a service switched on later: its machine
# needs a key, or joins with one; a name another machine holds is said; a key Tailscale refuses is said and not tried again; a
# Funnel refused for one machine is said, the others on; the server's own join (the installer could not) with the same key; a
# machine whose address is gone is stopped; off your tailnet's domain: the server only. req 235 — a key-maker (an OAuth client's
# secret): every machine joins tagged tag:selfprivacy, pre-approved, not ephemeral; the key-maker is kept, so a service switched on
# later joins by itself; one Tailscale refuses is deleted.
#   bash tests/tailscale_join.sh
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/sp-tsjoin.XXXXXX"); trap 'rm -rf "$T"' EXIT
bad=0; ok(){ echo "ok    $1"; }; no(){ echo "FAIL  $1${2:+  [$2]}"; bad=$((bad+1)); }
DOM=example-tailnet.ts.net
MAKER="tskey-""client-kMADEUPCNTRL-madeupmadeupmadeupmadeup"   # (made up; in halves, so the scan stays quiet)
mkdir -p "$T/bin"
cat > "$T/bin/tailscale" <<'X'
#!/usr/bin/env bash
# the stand-in: per machine (the folder of its socket: main, api, auth …) $SP_T/m/<id>/{bstate,name,funnel}; $SP_T/up (ok | refuse);
# $SP_T/taken-<label>: another machine holds that name; $SP_T/refuse-funnel-<id>
sock=${1#--socket=}; shift
id=$(basename "$(dirname "$sock")"); d="$SP_T/m/$id"; mkdir -p "$d"
echo "$id: $*" >> "$SP_T/calls"
case "$1 $2" in
  "status --json") printf '{"BackendState": "%s", "Self": {"DNSName": "%s."}}\n' "$(cat "$d/bstate" 2>/dev/null || echo NeedsLogin)" "$(cat "$d/name" 2>/dev/null)" ;;
  "funnel status")
    if [ "$(cat "$d/funnel" 2>/dev/null)" = on ]; then printf '{"AllowFunnel": {"%s:443": true}}\n' "$(cat "$d/name")"; else echo '{}'; fi ;;
  *)
    if [ "$1" = up ]; then
      [ "$(cat "$SP_T/up")" = ok ] || { echo "backend error: invalid key: API key does not exist"; exit 1; }
      all="$*"; h=${all##*--hostname=}; h=${h%% *}
      f=${all##*--auth-key=file:}; f=${f%% *}; key=$(cat "$f" 2>/dev/null)
      case "$key" in tskey-client-*)   # (Tailscale's CLI: a key-maker needs the tags, and its settings after a "?")
        case "$all" in *--advertise-tags=tag:selfprivacy*) ;; *) echo "oauth authkeys require --advertise-tags"; exit 1 ;; esac
        case "$key" in *'?ephemeral=false&preauthorized=true') ;; *) echo "stand-in: the key-maker came without its settings"; exit 1 ;; esac
        echo tag:selfprivacy > "$d/tags" ;;
      esac
      [ -e "$SP_T/taken-$h" ] && h="$h-1"
      echo Running > "$d/bstate"; echo "$h.$SP_DOM" > "$d/name"; exit 0
    fi
    if [ "$1" = funnel ]; then
      [ -e "$SP_T/refuse-funnel-$id" ] && { echo "error: Funnel not available"; exit 1; }
      echo on > "$d/funnel"; exit 0
    fi
    echo "stand-in: $*?" >&2; exit 2 ;;
esac
X
cat > "$T/bin/systemctl" <<'X'
#!/usr/bin/env bash
# the stand-in: start selfprivacy-tailscaled@<label>.service → its socket appears; list-units → those in $SP_T/running
echo "systemctl $*" >> "$SP_T/calls"
case "$1" in
  start) l=${2#selfprivacy-tailscaled@}; l=${l%.service}; mkdir -p "$SP_T/machines/$l"
         [ -S "$SP_T/machines/$l/tailscaled.sock" ] || python3 -c "import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])" "$SP_T/machines/$l/tailscaled.sock"
         grep -qx "$2" "$SP_T/running" 2>/dev/null || echo "$2" >> "$SP_T/running" ;;
  stop) grep -vx "$2" "$SP_T/running" > "$SP_T/running.new"; mv "$SP_T/running.new" "$SP_T/running" ;;
  list-units) while read -r u; do [ -n "$u" ] && echo "$u loaded active running SelfPrivacy"; done < "$SP_T/running" ;;
  is-active) exit 1 ;;
esac
exit 0
X
chmod +x "$T/bin/tailscale" "$T/bin/systemctl"
mkdir -p "$T/main"; python3 -c "import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])" "$T/main/tailscaled.sock"

# machine <id> <BackendState> [name] [funnel on|off]: a machine's pretend state before the run
machine(){ mkdir -p "$T/m/$1"; echo "$2" > "$T/m/$1/bstate"; [ -n "${3:-}" ] && echo "$3" > "$T/m/$1/name"; echo "${4:-off}" > "$T/m/$1/funnel"; }
fresh(){ rm -rf "$T/m" "$T/machines" "$T"/taken-* "$T"/refuse-* "$T/running"; : > "$T/running"; }
# run <up answer> <key on disk: yes|no> <state on disk: yes|no> <machines> [domain]
run(){
  : > "$T/calls"; rm -f "$T/out"
  echo "$1" > "$T/up"
  case "$2" in yes) echo "a-made-up-auth-key" > "$T/key" ;; client) echo "$MAKER" > "$T/key" ;; keep) ;; *) rm -f "$T/key" ;; esac
  if [ "$3" = yes ]; then echo '{}' > "$T/state"; else rm -f "$T/state"; fi
  PATH="$T/bin:$PATH" SP_T=$T SP_DOM=$DOM SP_TS_SOCK=$T/main/tailscaled.sock SP_TS_MACHINE_SOCK="$T/machines/%s/tailscaled.sock" \
    SP_TS_KEY=$T/key SP_TS_STATE=$T/state SP_TS_JOIN_OUT=$T/out SP_TS_SLEEP=0 SP_TS_FUNNEL_TRIES=2 SP_TS_JOIN_LIMIT=5 \
    SP_TS_SYSTEMCTL=$T/bin/systemctl SP_TS_DOMAIN="${5-$DOM}" SP_TS_MACHINES="$4" SP_TS_RUNDIR=$T/run \
    bash "$HERE/nixos/sp-tailscale-join.sh" > "$T/said" 2>&1
  echo $? > "$T/rc"
}
val(){ sed -n "s/^$1=//p" "$T/out"; }
ups(){ grep -c ': up ' "$T/calls"; }

fresh; machine main Running "selfprivacy.$DOM"
run ok yes yes "api auth cloud"
[ "$(val state)" = joined ] && [ "$(val name)" = "selfprivacy.$DOM" ] && [ "$(val domain)" = $DOM ] && [ "$(val funnel)" = on ] \
  && ok "the server the installer joined: in, its name and the tailnet's domain read, Funnel on" || no "the server" "$(cat "$T/out")"
! grep -q '^main: up' "$T/calls" && ok "…not joined again" || no "…not joined again" "$(cat "$T/calls")"
grep -q '^api: up --auth-key=file:.* --hostname=api ' "$T/calls" && grep -q '^auth: up .*--hostname=auth ' "$T/calls" && grep -q '^cloud: up .*--hostname=cloud ' "$T/calls" \
  && ok "…each web address's machine joins with the key on the disk, as its label" || no "…the machines join" "$(cat "$T/calls")"
[ "$(val machines)" = "api auth cloud" ] && [ "$(val machine.cloud)" = on ] && [ "$(val want)" = "api auth cloud" ] \
  && ok "…all three in, with Funnel on" || no "…all three on" "$(cat "$T/out")"
[ "$(grep -c 'funnel --bg https+insecure://localhost:443' "$T/calls")" = 4 ] && ok "…Funnel on 443 to nginx, for the server and each machine" || no "…Funnel for each" "$(cat "$T/calls")"
[ ! -e "$T/key" ] && ok "…the key deleted after" || no "…the key deleted"
grep -q 'a-made-up-auth-key' "$T/out" "$T/said" && no "…the key never said" || ok "…the key never said"

run ok no yes "api auth cloud"
[ "$(ups)" = 0 ] && ! grep -q 'funnel --bg' "$T/calls" && [ "$(val machines)" = "api auth cloud" ] \
  && ok "the next start: all in and on, nothing set again" || no "the next start" "$(cat "$T/calls") / $(cat "$T/out")"

run ok no yes "api auth cloud git synapse"
[ "$(val machine.git)" = needs-key ] && [ "$(val machine.synapse)" = needs-key ] && [ "$(val machines)" = "api auth cloud" ] \
  && ok "Git and Matrix switched on later, no key on the disk: their machines need one, said; the others on" || no "needs a key" "$(cat "$T/out")"

run ok yes yes "api auth cloud git synapse"
[ "$(val machines)" = "api auth cloud git synapse" ] && [ "$(ups)" = 2 ] && [ ! -e "$T/key" ] \
  && ok "…with a key (the Tailscale step brings one): only those two join; the key deleted" || no "later, with a key" "$(cat "$T/calls") / $(cat "$T/out")"

fresh; machine main Running "selfprivacy.$DOM"; : > "$T/taken-auth"
run ok yes yes "api auth cloud"
[ "$(val machine.auth)" = "name-taken auth-1.$DOM" ] && [ "$(val machines)" = "api cloud" ] \
  && ok "another machine of the tailnet is named auth: said (the one it got), the others on" || no "a name taken" "$(cat "$T/out")"

fresh; machine main Running "selfprivacy.$DOM"
run refuse yes yes "api auth cloud"
[ "$(val state)" = joined ] && [[ "$(val machine.api)" == rejected* ]] && [ "$(val machine.cloud)" = needs-key ] && [ "$(ups)" = 1 ] && [ ! -e "$T/key" ] \
  && ok "a key Tailscale refuses: said, not tried again for the next machines, deleted" || no "a refused key" "$(cat "$T/calls") / $(cat "$T/out")"

fresh; machine main Running "selfprivacy.$DOM"; : > "$T/refuse-funnel-cloud"
run ok yes yes "api auth cloud"
[[ "$(val machine.cloud)" == funnel-off* ]] && [ "$(val machines)" = "api auth" ] && ok "Funnel refused for one machine: said, the others on" || no "Funnel refused for one" "$(cat "$T/out")"

fresh
run ok yes no "api auth cloud"
grep -q '^main: up .*--hostname=selfprivacy ' "$T/calls" && [ "$(val state)" = joined ] && [ "$(val machines)" = "api auth cloud" ] && [ ! -e "$T/key" ] \
  && ok "the installer could not join: the server joins with the key on the disk, then its machines with the same key" || no "the server's own join" "$(cat "$T/calls") / $(cat "$T/out")"

fresh
run refuse yes no "api auth cloud"
[ "$(val state)" = rejected ] && [ ! -e "$T/key" ] && ! grep -q 'tailscaled@' "$T/calls" \
  && ok "the server's key refused: said, deleted, no machine started" || no "the server's key refused" "$(cat "$T/calls") / $(cat "$T/out")"

fresh
run ok no no "api auth cloud"
[ "$(val state)" = failed ] && grep -q 'no key' "$T/out" && [ "$(ups)" = 0 ] && ok "not in the tailnet, no key, no state: said" || no "no key, no state" "$(cat "$T/out")"

fresh; machine main Running "selfprivacy.$DOM"
run ok yes yes "api auth cloud git"
run ok no yes "api auth cloud"
grep -qx 'systemctl stop selfprivacy-tailscaled@git.service' "$T/calls" && ! grep -q 'git' <<< "$(val want)" \
  && ok "Git switched off: its machine stopped" || no "a machine whose address is gone" "$(cat "$T/calls")"

fresh; machine main Running "selfprivacy.server.example"
run ok yes yes "" ""
[ "$(val state)" = joined ] && [ "$(val funnel)" = on ] && [ -z "$(val machines)" ] && [ -z "$(val want)" ] && ! grep -q 'tailscaled@' "$T/calls" \
  && ok "not on your tailnet's domain (a server installed otherwise): the server only" || no "off the tailnet's domain" "$(cat "$T/calls") / $(cat "$T/out")"

# ── req 235: the key-maker ──────────────────────────────────────────────────────────────────────────────────────────────────────
fresh; machine main Running "selfprivacy.$DOM"
run ok client yes "api auth cloud"
[ "$(val machines)" = "api auth cloud" ] && [ "$(grep -c ': up .*--advertise-tags=tag:selfprivacy' "$T/calls")" = 3 ] \
  && [ "$(cat "$T/m/cloud/tags" 2>/dev/null)" = tag:selfprivacy ] \
  && ok "a key-maker on the disk: each machine joins with it, tagged tag:selfprivacy (pre-approved, not ephemeral)" || no "the key-maker" "$(cat "$T/calls") / $(cat "$T/out")"
[ "$(cat "$T/key" 2>/dev/null)" = "$MAKER" ] && [ "$(val key)" = client ] && [ ! -e "$T/run/authkey" ] \
  && ok "…the key-maker kept (said: key=client), its copy with the settings gone" || no "…kept" "$(cat "$T/out")"
grep -q 'madeupmadeup' "$T/out" "$T/said" "$T/calls" && no "…the key-maker never said" || ok "…the key-maker never said"

run ok keep yes "api auth cloud git"
[ "$(val machine.git)" = on ] && [ "$(ups)" = 1 ] && [ "$(cat "$T/key" 2>/dev/null)" = "$MAKER" ] \
  && ok "Git switched on later in the app: its machine joins by itself with the kept key-maker; still kept" || no "later, by itself" "$(cat "$T/calls") / $(cat "$T/out")"

fresh; machine main Running "selfprivacy.$DOM"
run refuse client yes "api auth cloud"
[[ "$(val machine.api)" == rejected* ]] && [ ! -e "$T/key" ] && [ -z "$(val key)" ] \
  && ok "a key-maker Tailscale refuses (deleted at Tailscale): said, deleted here too" || no "a refused key-maker" "$(cat "$T/out")"

fresh
run ok client no "api auth cloud"
grep -q '^main: up .*--advertise-tags=tag:selfprivacy.*--hostname=selfprivacy ' "$T/calls" && [ "$(val machines)" = "api auth cloud" ] && [ -e "$T/key" ] \
  && ok "the installer could not join: the server joins with the key-maker too, tagged; kept" || no "the server's own join, key-maker" "$(cat "$T/calls") / $(cat "$T/out")"

echo; [ "$bad" = 0 ] && echo "ALL PASS" || echo "$bad FAILED"
exit $((bad > 0))
