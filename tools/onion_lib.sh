# onion_lib.sh — the second way in, Tor (req 209): what the install line (tools/e2e_install_usb.sh, its last step) and the onion
# route (tools/add-cloudflare.sh --method none, `./selfprivacy run reach.onion`) share. An installed server is also an onion service unless it
# was installed with --no-tor (req 214: "tor": {"enable": false} in its userdata.json; the app's Server ▸ Settings switches it on and
# off): our fork of selfprivacy-nixos-config (tor/tor.nix) makes its key and address when Tor first starts, in
# /var/lib/tor/onion/selfprivacy-api (a server installed before req 214: /var/lib/tor/hidden_service, by the backend's sp-onion.nix).
# The caller defines `box` (a command on the server over SSH), and KEY and IP (the server's address on your network).
#
#   sp_onion_way [step]     the server's onion address: looked at on the server (Tor runs, the address is there, the onion's web server
#                           answers for it), then through Tor from this computer (/api/version, and the API's token accepted and a
#                           request without it refused: tools/verify_install_native_ethernet.py --transport onion). The address shows
#                           only shortened (sp_onion_short); in full only in "[dash-app] onion=<address> ip=<IP> key=<KEY>" — said as soon as it is read on the
#                           server (req 240: selfprivacy saves it in your KeePass database at once) —, which selfprivacy
#                           takes out of the run's output and shows only with the app's commands at the end of the run — never
#                           recorded (without selfprivacy, SP_APP_AT_END unset: the app's commands for the onion, here). 0 = it answers through Tor; 1 = it does not (the server's Tor or the onion is not right);
#                           3 = not checked from here (no Tor on this computer, or this network keeps Tor out) — the address is still named;
#                           4 = Tor is off on this server (req 214: --no-tor, or switched off in the app) — nothing to look at
#   sp_tor_here [text] [text again]   a Tor client on this computer at 127.0.0.1:9050 — the port the SelfPrivacy app uses — that
#                           really gets into the Tor network: the one running, else one started for you (no sudo; its files in
#                           ~/.cache/dash-tor; it keeps running for the app). 0 = it works; 1 = no Tor on this computer; 2 = Tor here does
#                           not get into the Tor network. With a text: the wait counted down on that line (sp_countdown; {n} in it = how
#                           far the Tor selfprivacy started is, from its log: " Tor 5%, connecting to a relay"). req 239: the Tor selfprivacy
#                           started — in this run or an earlier one — is restarted once, and given the whole time again ("text again"),
#                           when this computer's network changed since it started (a VPN switched on, another network: Tor does not notice
#                           that, and after failed tries it waits longer and longer before the next) or when the time runs out; a Tor
#                           selfprivacy did not start is only waited for. SP_TOR_AGAIN says what happened: net | time | "" (not restarted),
#                           SP_TOR_NOTMINE=1: the Tor on the port is not selfprivacy's
#   sp_onion_wait <addr> <seconds>   until the onion answers /api/version through it (a new address is published in the Tor network
#                           within a few minutes); 1 = it did not in that time
#                           (a server with req 241's ladder may be climbing it for an hour or more first — then sp_onion_way says so, with
#                           `selfprivacy-tor-way status` from the server and the reach.onion command that looks again)
#   sp_onion_short <addr>   the address as a run's log shows it: its first 8 and last 6 letters, as selfprivacy's published records do
#   sp_tor_setting          what the server's userdata.json says: on | off (req 214); on for a server from before req 214 (no key)
#
# req 217: what sp_onion_way shows is two checks — "<step>.a Verify this device runs Tor" (Pass, or orange: not checked from here and
# why), then "<step>.b Verify the server runs Tor" (Pass — through Tor from this computer; or, not checked from here, orange: according
# to the server's own output). The details (the address's note, the onion's own checks) go into selfprivacy's run log (sp_detail).
#
# For the tests: SP_TOR_SOCKS (the Tor client's address here; the app's is 127.0.0.1:9050), SP_TOR_DATA (the folder of a Tor started
# here), SP_TOR_BOOT (seconds it may take to get in, 150), SP_ONION_LOOK (looks at the server for its address, 3 s apart: 40),
# SP_ONION_WAIT (seconds the onion may take to answer through Tor, 600).

declare -F token_cmd >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/net_lib.sh"   # token_cmd: the token read over SSH, never its value

SP_ONION_DIR=/var/lib/tor/onion/selfprivacy-api   # the API's onion (req 214); /var/lib/tor/hidden_service before it
SP_ONION_DIR_OLD=/var/lib/tor/hidden_service
SP_TOR_SOCKS=${SP_TOR_SOCKS:-127.0.0.1:9050}

declare -F sp_detail >/dev/null || sp_detail(){ if [ -n "${SP_RUN_LOG:-}" ]; then printf '[sp-detail] %s\n' "$*"; else printf '%s\n' "$*"; fi; }   # (tools/install_lib.sh's, when it is not read)
sp_onion_ok(){ printf '      %s✓%s %s\n' "${C_OK-${G-}}" "${C_0-${X-}}" "$*"; }      # req 217: a check of the second way in that passed
sp_onion_warn(){ printf '      %s%s%s\n' "${C_WARN-${Y-}}" "$*" "${C_0-${X-}}"; }     # … and one that could not be made from here (orange)

declare -F sp_countdown >/dev/null || { sp_countdown(){ :; }; sp_countdown_end(){ :; }; }   # (tools/install_lib.sh's: the time left, on the line)

sp_onion_short(){ local o=${1%.onion}; printf '%s…%s.onion' "${o:0:8}" "${o: -6}"; }

sp_tor_port_open(){ (exec 3<>"/dev/tcp/${SP_TOR_SOCKS%:*}/${SP_TOR_SOCKS##*:}") 2>/dev/null; }

sp_tor_works(){   # a fetch through the proxy: a port that listens is not yet a Tor that gets anywhere (selfprivacy's req 189)
  local u
  for u in https://check.torproject.org/ https://www.wikipedia.org/; do
    case "$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 --socks5-hostname "$SP_TOR_SOCKS" "$u" 2>/dev/null)" in 200|301|302) return 0 ;; esac
  done
  return 1
}

sp_tor_dir(){ printf '%s' "${SP_TOR_DATA:-$HOME/.cache/dash-tor}"; }

# req 239: this computer's networks, as one number — its addresses (not those of containers and VMs), its routing rules and its default
# routes: a VPN switched on (its own address, its own rules) or another network changes it; the same network gives the same number.
sp_net_mark(){
  { ip -4 -o addr show 2>/dev/null | awk '$2 !~ /^(lo|docker|veth|br-|virbr|vboxnet|vnet)/ { print $2, $4 }'
    ip -4 rule show 2>/dev/null
    ip -4 route show table all default 2>/dev/null; } | sort | cksum | cut -d' ' -f1
}

sp_tor_mine(){   # the Tor selfprivacy started, in this run or an earlier one (its --DataDirectory is ours): its process numbers
  local re
  re=$(sp_tor_dir | sed 's/[][\.*^$+?(){}|]/\\&/g')
  pgrep -u "$(id -u)" -f -- "--DataDirectory $re( |\$)" 2>/dev/null
}

sp_tor_state(){   # how far the Tor selfprivacy started is, from its log since it last started: "<percent> <Tor's words>", or nothing
  local f; f="$(sp_tor_dir)/tor.log"
  [ -r "$f" ] || return 0
  tail -c 65536 "$f" 2>/dev/null | awk '
    /opening log file/ { s = "" }
    match($0, /(Bootstrapped|Stuck at) [0-9]+% \([a-z_]+\): [^.(]*/) {
      x = substr($0, RSTART, RLENGTH); sub(/^(Bootstrapped|Stuck at) /, "", x); sub(/ \([a-z_]+\):/, "", x); sub(/ +$/, "", x); s = x }
    END { if (s != "") print s }'
}

sp_tor_note(){   # the countdown's {n}: " Tor 5%, connecting to a relay" — for the Tor selfprivacy started (its log); else nothing
  local s w
  [ -n "${SP_TOR_OURS:-}" ] || return 0
  s=$(sp_tor_state); [ -n "$s" ] || return 0
  w=${s#* }; [ "$w" != "$s" ] || w=""
  printf ' Tor %s%s' "${s%% *}" "${w:+, ${w,}}"
}

sp_tor_start(){   # a Tor of selfprivacy's own on the port, its folder ~/.cache/dash-tor: 0 = its port answers; 1 = no Tor here; 2 = it does not
  local d; d=$(sp_tor_dir)
  command -v tor >/dev/null 2>&1 || return 1
  mkdir -p "$d" && chmod 700 "$d"
  sp_net_mark > "$d/sp-net"   # (req 239: the network it started on — a later run restarts it on another one)
  setsid tor --SocksPort "${SP_TOR_SOCKS##*:}" --DataDirectory "$d" --Log "notice file $d/tor.log" </dev/null >/dev/null 2>&1 &
  for _ in $(seq 1 15); do sleep 2; sp_tor_port_open && return 0; done
  return 2
}

sp_tor_restart(){   # the Tor selfprivacy started, stopped and started again: a new Tor tries at once
  local p
  p=$(sp_tor_mine); [ -n "$p" ] || return 1
  # shellcheck disable=SC2086
  kill $p 2>/dev/null
  for _ in $(seq 1 20); do
    # shellcheck disable=SC2086
    kill -0 $p 2>/dev/null || break; sleep 0.5
  done
  sp_tor_start
}

sp_tor_in(){   # this computer's Tor gets into the Tor network — the Tor selfprivacy started: fetched through only once its log says it
  local s   # is in (a fetch through a Tor that is not in yet waits 20 s for nothing, and a network that changed meanwhile would go unseen)
  if [ -n "${SP_TOR_OURS:-}" ] && [ -r "$(sp_tor_dir)/tor.log" ]; then
    s=$(sp_tor_state); [ "${s%% *}" = 100% ] || return 1
  fi
  sp_tor_works
}

sp_tor_here(){   # [text] [text again]
  local d t0 base most=$(( 30 + ${SP_TOR_BOOT:-150} )) text="${1:-}" again="${2:-${1:-}}" rc
  d=$(sp_tor_dir)
  SP_TOR_STARTED="" SP_TOR_AGAIN="" SP_TOR_NOTMINE="" SP_TOR_OURS=""
  if ! sp_tor_port_open; then
    command -v tor >/dev/null 2>&1 || return 1
    SP_TOR_STARTED=1 SP_TOR_OURS=1   # (said by the caller, under its line — the countdown is on that line meanwhile)
    [ -z "$text" ] || SP_COUNTDOWN_NOTE=sp_tor_note sp_countdown "$most" "$text"
    if [ -n "$(sp_tor_mine)" ]; then sp_tor_restart; else sp_tor_start; fi || { sp_countdown_end; return 2; }   # (one of ours that hangs)
  else
    [ -z "$(sp_tor_mine)" ] || SP_TOR_OURS=1
    [ -z "$text" ] || SP_COUNTDOWN_NOTE=sp_tor_note sp_countdown "$most" "$text"
  fi
  [ -n "$SP_TOR_OURS" ] || SP_TOR_NOTMINE=1
  base=""; [ -z "$SP_TOR_OURS" ] || base=$(cat "$d/sp-net" 2>/dev/null)   # (the network our Tor started on; else: this one)
  [ -n "$base" ] || base=$(sp_net_mark)
  t0=$SECONDS
  while :; do
    sp_tor_in && { sp_countdown_end; return 0; }
    if [ -n "$SP_TOR_OURS" ] && [ -z "$SP_TOR_AGAIN" ]; then   # (once)
      if [ "$(sp_net_mark)" != "$base" ]; then SP_TOR_AGAIN=net
      elif [ $(( SECONDS - t0 )) -ge "${SP_TOR_BOOT:-150}" ]; then SP_TOR_AGAIN=time; fi
      if [ -n "$SP_TOR_AGAIN" ]; then
        [ -z "$text" ] || SP_COUNTDOWN_NOTE=sp_tor_note sp_countdown "$most" "$again"
        sp_tor_restart; rc=$?
        [ "$rc" = 0 ] || { sp_countdown_end; return 2; }
        t0=$SECONDS
        continue
      fi
    fi
    [ $(( SECONDS - t0 )) -lt "${SP_TOR_BOOT:-150}" ] || { sp_countdown_end; return 2; }
    sleep 3
  done
}

sp_secs(){ if [ "$1" -ge 120 ]; then printf '%d minutes' $(( $1 / 60 )); else printf '%d seconds' "$1"; fi; }

sp_onion_wait(){   # <address> <seconds>
  local o=$1 secs=$2 t0=$SECONDS n=0
  while :; do
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 --socks5-hostname "$SP_TOR_SOCKS" -k "https://$o/api/version" 2>/dev/null)" = 200 ] && return 0
    [ $(( SECONDS - t0 )) -lt "$secs" ] || return 1
    n=$(( n + 1 )); [ $(( n % 6 )) != 0 ] || sp_detail "      … not yet ($(( SECONDS - t0 )) s): a new onion address takes a few minutes to appear in the Tor network"
    sleep 5
  done
}

sp_tor_setting(){
  case "$(box 'jq -r "if has(\"tor\") then .tor.enable else \"none\" end" /etc/nixos/userdata.json' 2>/dev/null | tr -d '[:space:]')" in
    false) echo off ;;
    *) echo on ;;
  esac
}

sp_onion_way(){
  local o="" k="${KEY/#$HOME/\~}" rc tok out unit=selfprivacy-onion-selfprivacy-api sa="${1:+$1.a }" sb="${1:+$1.b }"
  if [ "$(sp_tor_setting)" = off ]; then
    echo "   Tor is off on this server (installed with --no-tor, or switched off in the app): it has no second way in."
    echo "   To switch it on: the app's Server ▸ Settings ▸ Onion service (Tor) — the server then makes its onion address (a minute)."
    return 4
  fi
  for _ in $(seq 1 "${SP_ONION_LOOK:-40}"); do
    o=$(box "cat $SP_ONION_DIR/hostname 2>/dev/null || cat $SP_ONION_DIR_OLD/hostname" 2>/dev/null | tr -d '[:space:]')
    [[ "$o" =~ ^[a-z2-7]{56}\.onion$ ]] && break
    o=""; sleep 3
  done
  box "test -e /etc/systemd/system/$unit.service" 2>/dev/null || unit=selfprivacy-onion-cert   # a server from before req 214
  if [ -z "$o" ]; then
    if ! box "systemctl cat tor.service >/dev/null 2>&1 && test -e /etc/systemd/system/$unit.service" 2>/dev/null; then
      echo "   this server has no second way in: it was installed from an image made before it (no Tor on it) — write a stick again"
    else
      echo "   the server's Tor has made no onion address — what it says: $(ssh_hint "$k" "$IP") journalctl -u tor -n 30"
    fi
    return 1
  fi
  if ! box "systemctl is-active --quiet tor && curl -sfk --connect-to ::127.0.0.1:7443 https://$o/api/version >/dev/null" 2>/dev/null; then
    echo "   the server has an onion address, but its Tor or the onion's web server does not run — $(ssh_hint "$k" "$IP") systemctl status tor nginx $unit"
    return 1
  fi
  sp_detail "   the server's onion address: $(sp_onion_short "$o") (made on the server: the same after every restart; a new install makes a new one)"
  sp_detail "   on the server: Tor runs, and the onion's web server answers for that address"
  # req 240: named for selfprivacy as soon as it is read — it saves it in your KeePass database at once (a run stopped during the
  # waits below has it too); the app's commands with it still come at the end of the whole run (req 201)
  [ "${SP_APP_AT_END:-}" != 1 ] || echo "[dash-app] onion=$o ip=$IP key=$k"
  # req 216: each wait counted down on its own line ("10.a Verify this device runs Tor 2:41:"), which stays as it is said here after it
  # (req 239: the countdown is sp_tor_here's — with how far its Tor is, {n}; restarted once, the line says "once more")
  sp_tor_here "${sa}Verify this device runs Tor {t}:{n}" "${sa}Verify this device runs Tor, once more {t}:{n}"; rc=$?
  sp_countdown_end
  echo "   ${sa}Verify this device runs Tor:"
  [ -z "$SP_TOR_STARTED" ] || { echo "      started Tor on this computer for you (no sudo; it keeps running for the app)"; sp_detail "      (as you; its files in ~/.cache/dash-tor)"; }
  case "$SP_TOR_AGAIN" in
    net) echo "      restarted it once: this computer's network changed (a VPN, another network — Tor does not notice that by itself)" ;;
    time) echo "      restarted it once: it was not in after $(sp_secs $(( 30 + ${SP_TOR_BOOT:-150} )))" ;;
  esac
  [ "$rc" = 0 ] || [ -z "$SP_TOR_NOTMINE" ] \
    || echo "      not restarted: the Tor at $SP_TOR_SOCKS was not started by selfprivacy (restart it yourself after you change networks)"
  case "$rc" in
    0) sp_onion_ok "Pass" ;;
    1) sp_onion_warn "NOT checked from this computer: it has no Tor (sudo apt install tor — the app needs it here too, to use this way in)" ;;
    *) sp_onion_warn "NOT checked from this computer: its Tor does not get into the Tor network${SP_TOR_AGAIN:+, also after the restart} (does this network keep Tor out?)" ;;
  esac
  if [ "$rc" = 0 ]; then
    sp_detail "      through Tor from this computer (a new address takes a few minutes to be published) …"
    sp_countdown "${SP_ONION_WAIT:-600}" "${sb}Verify the server runs Tor {t}:"
    sp_onion_wait "$o" "${SP_ONION_WAIT:-600}" && rc=0 || rc=$?
    sp_countdown_end
    echo "   ${sb}Verify the server runs Tor:"
    if [ "$rc" != 0 ]; then
      echo "      the onion did not answer through Tor within $(( ${SP_ONION_WAIT:-600} / 60 )) min — the server's Tor: $(ssh_hint "$k" "$IP") journalctl -u tor -n 30"
      # req 241 (2026-12-23): a server this network keeps out of the Tor network finds its own way in by itself — the direct way for
      # 46 min, then obfs4, Snowflake and meek bridges in turn — and its onion is published only once it is in; so right after an
      # install on such a network this answer is expected, not the end: the ladder's own words, and the command that looks again
      if box "test -e /etc/systemd/system/selfprivacy-tor-way.timer" 2>/dev/null; then
        echo "      this server finds its own way into the Tor network when a network keeps it out (the direct way for 46 min, then obfs4, Snowflake and meek bridges in turn): its onion is up only once it is in — expected right after an install on such a network, not the end"
        box "selfprivacy-tor-way status" 2>/dev/null | head -3 | sed 's/^/      where it is: /' || true
        echo "      look again once it is in: ./selfprivacy run reach.onion --on ${SETUP:-<SETUP>} --ip $IP --key ${KEY:-<SSH_KEY>}   (its way, any time: $(ssh_hint "$k" "$IP") selfprivacy-tor-way status)"
      fi
      rc=1
    else
      tok=$(box 'jq -r .api.token /etc/selfprivacy/secrets.json' 2>/dev/null)
      out=$(SP_API_TOKEN="$tok" SP_TOR_SOCKS="$SP_TOR_SOCKS" SP_RUN_LOG= python3 "$(dirname "${BASH_SOURCE[0]}")/verify_install_native_ethernet.py" --transport onion --onion "$o")
      rc=$?
      out=$(sed "s/$o/$(sp_onion_short "$o")/g; s/^/      /" <<< "$out")
      if [ "$rc" = 0 ]; then   # (its checks — /api/version, the token taken, a request without it refused — for the run's log)
        while IFS= read -r l; do sp_detail "$l"; done <<< "$out"
        sp_onion_ok "$(printf 'Pass: %s reachable over Tor from this computer (the token taken, a request without it refused)' "$(sp_onion_short "$o")")"
      else printf '%s\n' "$out"; rc=1; fi
    fi
  else
    echo "   ${sb}Verify the server runs Tor:"
    printf '      %s✓%s Pass: %s reachable %s(according to the server'"'"'s own output)%s\n' "${C_OK-${G-}}" "${C_0-${X-}}" "$(sp_onion_short "$o")" "${C_WARN-${Y-}}" "${C_0-${X-}}"
    rc=3
  fi
  if [ "${SP_APP_AT_END:-}" != 1 ]; then   # (run by selfprivacy: named above; the app's commands come at the end of the whole run — req 201)
    tok=$(token_cmd "$k" "$IP")
    echo "   The second way in, Tor — save this onion address in KeePass: $o"
    echo "     ./selfprivacy app --domain $o --token $tok"
    echo "     ./selfprivacy apk --domain $o --token $tok      (a phone needs Orbot running)"
  fi
  return "$rc"
}
