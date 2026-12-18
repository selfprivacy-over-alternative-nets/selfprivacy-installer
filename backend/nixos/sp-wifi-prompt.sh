#!/usr/bin/env bash
# The wifi prompt of an installed SelfPrivacy server (dev-dashboard req 213). sp-wifi-prompt.nix says what runs it, and when.
#   sp-wifi-prompt.sh watch     the look that runs all the time (selfprivacy-online-watch): online? if not, look for wifis every
#                               minute and, after SP_WIFI_AFTER seconds, start the prompt
#   sp-wifi-prompt.sh prompt    the prompt on the screen (selfprivacy-wifi-prompt, on tty1)
#   sp-wifi-prompt.sh online    exits 0 when this server is online (to look by hand, over SSH)
# Environment: SP_WIFI_AFTER (seconds without internet before the prompt; 120), SP_WIFI_CHECK (host:port that must answer; the
# place this server takes its software from, cache.nixos.org:443), SP_WIFI_NEED=wifi (req 238: the stick's installer, whose install
# line asked for a wifi — the prompt ends once a wifi is joined, not once there is internet: a cable is not enough there).
#
# A wifi picked here becomes a NetworkManager connection like the one the installer wrote for the stick's wifi: saved for root
# only, joined by itself after every start. nmcli makes the connection (it writes the wifi's name the way NetworkManager reads it),
# then its password is written into that connection's file, as the installer writes the stick's: never on a command line (which
# every user of the server could read), and with no secret agent — after a wrong password NetworkManager asks an agent again and
# again for a new one (that ask does not count against auth-retries), where without one it gives up at once and says so.
set -u
umask 077
export LC_ALL=C   # nmcli's messages in English (the answers below are matched on them); a password's length in bytes, as WPA counts it
AFTER=${SP_WIFI_AFTER:-120}
CHECK=${SP_WIFI_CHECK:-cache.nixos.org:443}
PROMPT_UNIT=selfprivacy-wifi-prompt.service
B=$'\e[1m' G=$'\e[1;32m' R=$'\e[1;31m' Y=$'\e[1;33m' O=$'\e[0m'
TAB=$'\t'
log(){ echo "$*" >&2; }   # to the journal: in the prompt, stdout is the screen

now(){ local u; read -r u _ < /proc/uptime; echo "${u%.*}"; }   # seconds since the start (the clock may jump once it is online)
routes(){ { ip route show default; ip -6 route show default; } 2>/dev/null | sed 's/ expires [0-9]*sec//'; }   # (IPv6: counts down)
has_route(){ [ -n "$(routes)" ]; }
# The check's host, looked up through the server's resolvers (upstream's configuration puts 1.1.1.1 and 1.0.0.1 before the
# router's: a slow or blocked one is waited for), one address per line, IPv4 first.
addresses(){
  timeout 20 getent ahosts "${CHECK%:*}" 2>/dev/null | awk '$2 == "STREAM" { print $1 }' | awk '!/:/ { print; next } { v6[n++] = $0 }
    END { for (i = 0; i < n; i++) print v6[i] }' | awk '!seen[$0]++' | head -4
}
connects(){ timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$1" "${CHECK##*:}" 2>/dev/null; }   # <address>
# Each address on its own, IPv4 first: a network whose IPv6 swallows packets (an address and a route, but nothing gets through)
# must not hide a working IPv4 — one connection to the name would wait on IPv6 until it gave up.
reaches(){ local a; for a in $(addresses); do connects "$a" && return 0; done; return 1; }
online(){ has_route && reaches; }
NEED=${SP_WIFI_NEED:-}
# what ends the prompt: the internet — or, where a wifi is asked for (SP_WIFI_NEED=wifi), a wifi joined and the internet
done_yet(){ if [ "$NEED" = wifi ]; then [ -n "$(device_of wifi)" ] && online; else online; fi; }
headline(){ if [ "$NEED" = wifi ]; then printf '%sThe installer joins a wifi%s (the install line asked for one):' "$B" "$O"; else printf '%sSelfPrivacy has no internet.%s' "$B" "$O"; fi; }

look(){   # <device>: what the server sees through it, in words — its address, the router, the check's name, IPv4, IPv6
  local dev=$1 a gw addrs v4 v6 out
  a=$(ip -4 -o addr show dev "$dev" scope global 2>/dev/null | awk '{ split($4, x, "/"); print x[1]; exit }')
  [ -n "$a" ] || { echo "no address from the router yet (DHCP)"; return; }
  out="address $a"
  gw=$(ip -4 route show default dev "$dev" 2>/dev/null | awk '{ print $3; exit }')
  if [ -z "$gw" ]; then out+=" · no router given"
  elif ping -c 1 -W 2 "$gw" >/dev/null 2>&1; then out+=" · the router $gw answers"
  else out+=" · the router $gw does not answer"
  fi
  addrs=$(addresses)
  if [ -z "$addrs" ]; then echo "$out · ${CHECK%:*}: not found (names cannot be looked up)"; return; fi
  out+=" · ${CHECK%:*} found"
  v4=$(grep -v : <<<"$addrs" | head -1); v6=$(grep : <<<"$addrs" | head -1)
  if [ -n "$v4" ]; then if connects "$v4"; then out+=" · IPv4: it answers"; else out+=" · IPv4: no answer"; fi; fi
  if [ -n "$v6" ] && [ -n "$(ip -6 -o addr show dev "$dev" scope global 2>/dev/null)" ]; then
    if connects "$v6"; then out+=" · IPv6: it answers"; else out+=" · IPv6: no answer"; fi
  fi
  echo "$out"
}

device_of(){   # <type: wifi|ethernet>: its connected devices
  nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: -v t="$1" '$2 == t && $3 ~ /^connected/ { print $1 }'
}

how(){   # how the server is online now: "by cable", 'by wifi "<name>"' — the way to the check's host (a cable without internet
         # can hold a default route too)
  local dev t s addr
  addr=$(addresses | head -1)
  dev=$({ [ -z "$addr" ] || ip route get "$addr"; ip route show default; ip -6 route show default; } 2>/dev/null \
    | awk '{ for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit } }')
  t=$(nmcli -g GENERAL.TYPE device show "$dev" 2>/dev/null)
  case $t in
    ethernet) echo "by cable" ;;
    wifi) s=$(nmcli --escape no -t -f ACTIVE,SSID device wifi list ifname "$dev" --rescan no 2>/dev/null | sed -n 's/^yes://p' | head -1)
          echo "by wifi \"$s\"" ;;
    *) echo "through ${dev:-the network}" ;;
  esac
}

cable(){   # the cable, in words
  local t st s=""
  while IFS=: read -r t st; do
    [ "$t" = ethernet ] || continue
    case $st in
      connected*) s="plugged in, but no internet through it" ;;
      connecting*) [ -n "$s" ] || s="plugged in, getting an address" ;;
    esac
  done < <(nmcli -t -f TYPE,STATE device 2>/dev/null)
  echo "${s:-none}"
}

wifi_devices(){ nmcli -t -f TYPE device 2>/dev/null | grep -cx wifi; }

saved_wifis(){   # "<uuid><TAB><name>" for every wifi this server has saved
  local u t
  while IFS=: read -r u t; do
    [ "$t" = 802-11-wireless ] || continue
    printf '%s\t%s\n' "$u" "$(nmcli --escape no -g 802-11-wireless.ssid connection show uuid "$u" 2>/dev/null)"
  done < <(nmcli -t -f UUID,TYPE connection show 2>/dev/null)
}

joined_wifi(){ nmcli --escape no -t -f ACTIVE,SSID device wifi list --rescan no 2>/dev/null | sed -n 's/^yes://p' | head -1; }

scan(){   # "<signal><TAB><security><TAB><name>" for every wifi in range, strongest first, each name once (hidden ones have none)
  local out
  out=$(nmcli --escape no -t -f SIGNAL,SECURITY,SSID device wifi list --rescan yes 2>/dev/null) \
    || out=$(nmcli --escape no -t -f SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null)
  printf '%s\n' "$out" | awk -F: '
    { sig = $1; sec = $2; name = substr($0, length($1) + length($2) + 3) }
    name == "" || name == "--" { next }
    !(name in best) || sig + 0 > best[name] + 0 { best[name] = sig; secs[name] = sec }
    END { for (n in best) printf "%s\t%s\t%s\n", best[n], secs[n], n }' | sort -t "$TAB" -k1,1nr | head -20
}

# ── watch ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
watch(){
  local since="" last_scan=0 last_ok=0 last_routes="" t ok r
  echo "online = a default route, and $CHECK answers; without internet for ${AFTER}s the screen asks for a wifi"
  while :; do
    t=$(now); ok=0; r=$(routes)
    if [ -n "$r" ]; then
      # online at the last look and the very same routes still there (a wifi that goes takes its route along; a cable without
      # internet keeps its own): the next connection in 10 minutes, no traffic in between
      if [ "$last_ok" -gt 0 ] && [ $((t - last_ok)) -lt 600 ] && [ "$r" = "$last_routes" ]; then ok=1
      elif reaches; then ok=1; last_ok=$t; last_routes=$r
      fi
    fi
    if [ "$ok" = 1 ]; then
      [ -z "$since" ] || echo "online again, $(how)"
      since=""
      sleep 30
      continue
    fi
    last_ok=0
    if [ -z "$since" ]; then
      since=$t
      echo "no internet (cable: $(cable)) — if that lasts ${AFTER}s, the screen asks for a wifi"
    fi
    # look for wifis: NetworkManager joins a saved one by itself as soon as it shows up
    if [ $((t - last_scan)) -ge 60 ]; then nmcli device wifi rescan >/dev/null 2>&1; last_scan=$t; fi
    if [ $((t - since)) -ge "$AFTER" ] && ! systemctl -q is-active "$PROMPT_UNIT"; then
      echo "no internet for $((t - since))s: the screen asks for a wifi"
      systemctl --no-block start "$PROMPT_UNIT"
    fi
    sleep 10
  done
}

# ── prompt ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
LIST=() MSG="" DONE=0 SHOW=0 PW="" TTY_SAVED=""   # SHOW: the password shows as it is typed (Alt+S; kept until the prompt closes)

tty_back(){ [ -z "$TTY_SAVED" ] || stty "$TTY_SAVED" 2>/dev/null; TTY_SAVED=""; }   # the terminal as it was before the password

pw_line(){   # the password's line, drawn again in place: as typed (SHOW), else one * per character (its length shows, never itself)
  if [ "$SHOW" = 1 ]; then printf '\r\e[K  %s' "$PW"; else printf '\r\e[K  %s' "${PW//?/\*}"; fi
}

read_password(){   # the password, key by key, into PW; 1 = no more keys (stdin ended)
  # Alt+S shows it as it is typed, or hides it again; Backspace takes the last character back; Enter ends it; other keys that are
  # no character (arrows, function keys, Alt with another letter) do nothing. The terminal is "no echo, key by key" for the whole
  # password — between two keys too, so the keys of a fast typist never show — and put back after it (or by the trap in prompt()).
  # Alt+S on the Linux console: Esc then "s" (the US keymap's alt_is_meta gives Meta_s; the kernel's default meta mode sends Esc
  # first); a console set to give Alt as the 8th bit sends "s" + 128 — both count.
  local c n
  PW=""
  TTY_SAVED=$(stty -g 2>/dev/null) || TTY_SAVED=""
  [ -z "$TTY_SAVED" ] || stty -echo -icanon min 1 time 0 2>/dev/null
  pw_line
  while :; do
    IFS= read -rsn1 -d '' c || { tty_back; printf '\n'; return 1; }
    case $c in
      $'\n' | $'\r') break ;;
      $'\x7f' | $'\b') PW=${PW%?} ;;
      $'\e')
        IFS= read -rsn1 -d '' -t 0.1 n || n=""
        case $n in
          s | S) SHOW=$((1 - SHOW)); log "the password $([ "$SHOW" = 1 ] && echo "shows as it is typed" || echo "is hidden again") (Alt+S)" ;;
          "[" | O)   # an arrow, a function key, Delete, …: the rest of it goes too (the console's F1–F5 are Esc [ [ A…E)
            IFS= read -rsn1 -d '' -t 0.1 n || n=""
            if [ "$n" = "[" ]; then IFS= read -rsn1 -d '' -t 0.1 n || true
            else while [[ $n == [0-9\;] ]]; do IFS= read -rsn1 -d '' -t 0.1 n || break; done
            fi ;;
        esac ;;
      $'\xf3' | $'\xd3') SHOW=$((1 - SHOW)); log "the password $([ "$SHOW" = 1 ] && echo "shows as it is typed" || echo "is hidden again") (Alt+S)" ;;
      "" | [[:cntrl:]]) ;;
      *) [ "${#PW}" -ge 72 ] || PW+=$c ;;   # (72: the line stays on one row; a wifi password has 63 at most, said after Enter)
    esac
    pw_line
  done
  tty_back
  printf '\n'
}

draw(){   # the screen: the state, the wifis in range (into LIST), the question
  local line sig sec name bars i=0 names joined known="" k dev looks=""
  printf '\e[H\e[2J\e[3J%s Looking for wifis ...\n' "$(headline)"
  LIST=()
  [ "$(wifi_devices)" -eq 0 ] || mapfile -t LIST < <(scan)
  names=$(for line in "${LIST[@]}"; do printf '%s\n' "${line#*"$TAB"*"$TAB"}"; done)
  joined=$(joined_wifi)
  while IFS="$TAB" read -r _ k; do
    [ -n "$k" ] || continue
    if [ "$k" = "$joined" ]; then known+=" · wifi \"$k\": joined, but no internet through it"
    elif grep -qxF -- "$k" <<<"$names"; then known+=" · wifi \"$k\": in range, but not joined"
    else known+=" · wifi \"$k\": not found"
    fi
  done < <(saved_wifis | sort -t "$TAB" -k2 -u)
  # a cable or a wifi that is connected, but without internet: what the server sees through it (photograph it for whoever helps)
  for dev in $(device_of ethernet); do looks+="  Cable ($dev): $(look "$dev")"$'\n'; done
  for dev in $(device_of wifi); do looks+="  Wifi \"$joined\" ($dev): $(look "$dev")"$'\n'; done
  printf '\e[H\e[2J\e[3J%s  Cable: %s%s\n%s' "$(headline)" "$(cable)" "$known" "$looks"
  if [ "$(wifi_devices)" -eq 0 ]; then
    printf 'This computer shows no wifi (or has no driver for it): plug in a cable.\nStill trying by itself every minute.\n\n'
  else
    if [ "$NEED" = wifi ]; then printf 'Still trying by itself every minute. Pick a wifi (a cable is not enough here):\n\n'
    else printf 'Still trying by itself every minute. Plug in a cable, or pick a wifi:\n\n'; fi
    for line in "${LIST[@]}"; do
      i=$((i + 1)); sig=${line%%"$TAB"*}; sec=${line#*"$TAB"}; sec=${sec%%"$TAB"*}; name=${line#*"$TAB"*"$TAB"}
      bars="█   "; [ "$sig" -lt 30 ] || bars="██  "; [ "$sig" -lt 55 ] || bars="███ "; [ "$sig" -lt 80 ] || bars="████"
      printf '  %2d  %-32s %s%s\n' "$i" "$name" "$bars" "$([ -n "$sec" ] && [ "$sec" != "--" ] || echo "  (no password)")"
    done
    [ "$i" -gt 0 ] || printf '      (no wifi in range)\n'
    printf '   0  a wifi not in this list (type its name)\n\n'
  fi
  [ -z "$MSG" ] || printf '%s\n\n' "$MSG"
  MSG=""
  if [ "$(wifi_devices)" -eq 0 ]; then printf '(Enter: look again) '
  else printf 'Number (Enter alone: look for wifis again): '
  fi
}

finish(){   # <words>: the prompt closes — said for 10 seconds, then the login text comes back
  printf '\n\n%s%s%s\nThis screen goes back to its normal text in 10 seconds.\n' "$G" "$1" "$O"
  log "$1 — the wifi prompt closes"
  DONE=1
  sleep 10
}

kf_escape(){   # a value as a key file's string: backslash, space and tab escaped (GLib drops unescaped spaces at a value's ends)
  local s=$1
  s=${s//\\/\\\\}; s=${s// /\\s}; s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

join_wifi(){   # <name> <security as nmcli shows it; "?" = not known (a wifi not in the list)> — sets MSG, or finishes
  local name=$1 sec=$2 key pw="" uuid out rc f tmp esc l u k enter t0 said
  case $sec in
    *802.1X*) MSG="${R}\"$name\" asks for a user name as well (a company's or a school's wifi): this screen cannot join it.${O} Pick another, or plug in a cable."; return ;;
    *WEP*) MSG="${R}\"$name\" uses WEP, an old kind of wifi this screen does not join.${O} Pick another, or plug in a cable."; return ;;
    "" | "--") key="" ;;
    *OWE*) key=owe ;;
    *WPA1* | *WPA2*) key=wpa-psk ;;
    *WPA3*) key=sae ;;
    "?") key="?" ;;
    *) key=wpa-psk ;;
  esac
  if [ -n "$key" ] && [ "$key" != owe ]; then
    enter="Enter alone: back to the list"; [ "$key" != "?" ] || enter="Enter alone: it has none"
    printf '\nPassword of wifi "%s", the one on your router.\nAlt+S shows or hides it as you type. %s.\n' "$name" "$enter"
    read_password || return
    pw=$PW PW=""
    if [ -z "$pw" ]; then
      [ "$key" = "?" ] || return   # Enter alone: back to the list
      key=""
    elif [ "$key" = "?" ]; then key=wpa-psk
    fi
    if [ "$key" = wpa-psk ] && { [ "${#pw}" -lt 8 ] || [ "${#pw}" -gt 64 ] || { [ "${#pw}" = 64 ] && [[ $pw = *[!0-9a-fA-F]* ]]; }; }; then
      MSG="${R}That password has ${#pw} characters; a wifi password has 8 to 63.${O} Try again, or pick another number."
      return
    fi
  fi
  printf '\nJoining "%s" ... (this can take a minute)\n' "$name"
  log "joining the wifi \"$name\", picked on the screen"
  # autoconnect off until it has joined: NetworkManager would otherwise try it at once, without its password
  local args=(connection add type wifi con-name "$name" ssid "$name" connection.autoconnect no)
  [ "$sec" != "?" ] || args+=(802-11-wireless.hidden yes)
  [ -z "$key" ] || args+=(wifi-sec.key-mgmt "$key")
  out=$(nmcli "${args[@]}" 2>&1)
  uuid=$(grep -o '([0-9a-f-]\{36\})' <<<"$out" | tr -d '()' | head -1)
  if [ -z "$uuid" ]; then
    MSG="${R}Could not save the wifi \"$name\":${O} $out"; log "could not save \"$name\": $out"; return
  fi
  if [ -n "$pw" ]; then
    f=$(nmcli --escape no -t -f UUID,FILENAME connection show 2>/dev/null | sed -n "s|^$uuid:||p" | head -1)
    rc=1
    if [ -f "$f" ] && grep -qx '\[wifi-security\]' "$f"; then
      esc=$(kf_escape "$pw")
      tmp=$(mktemp "$f.XXXXXX") \
        && while IFS= read -r l; do printf '%s\n' "$l"; [ "$l" != "[wifi-security]" ] || printf 'psk=%s\n' "$esc"; done < "$f" > "$tmp" \
        && sync "$tmp" && mv -f "$tmp" "$f" && nmcli connection load "$f" >/dev/null 2>&1 && rc=0
      [ -z "${tmp:-}" ] || rm -f "$tmp"
    fi
    pw="" esc=""
    if [ "$rc" != 0 ]; then
      nmcli connection delete uuid "$uuid" >/dev/null 2>&1
      MSG="${R}Could not save the password of \"$name\".${O} Try again, or pick another number."; log "could not write the password into ${f:-(no file)}"
      return
    fi
  fi
  t0=$(date '+%Y-%m-%d %H:%M:%S')
  out=$(nmcli --wait 60 connection up uuid "$uuid" 2>&1); rc=$?
  if [ "$rc" != 0 ]; then
    sleep 1
    # what NetworkManager and the wifi chip (wpa_supplicant) said about this try — on the screen too, so it can be photographed
    said=$(journalctl -q -o cat --no-pager --since "$t0" -u NetworkManager -u wpa_supplicant 2>/dev/null \
      | grep -E 'Handshake failed|ASSOC-REJECT|AUTH-REJECT|timed out|took too long|TEMP-DISABLED|-> failed|not found|NETWORK-NOT-FOUND' \
      | sed -E 's/^<[a-z]+> +\[[0-9.]+\] +//' | awk '!seen[$0]++' | tail -3 | cut -c1-150)
    nmcli connection delete uuid "$uuid" >/dev/null 2>&1
    log "could not join \"$name\": $(tr '\n' ' ' <<<"$out")"
    [ -z "$said" ] || log "the wifi said: $(tr '\n' ' ' <<<"$said")"
    case $out in
      *"Timeout"*)
        MSG="${R}\"$name\" did not let this server in within a minute${O} (a wrong password, or too far away?). Try again, or pick another number." ;;
      *"Secrets were required"* | *"supplicant"* | *"802.1X"* | *"secrets"*)
        MSG="${R}That password did not work for \"$name\".${O} Try again, or pick another number. (This screen reads the keyboard as a US one.)" ;;
      *"could not be found"* | *"No network with SSID"*)
        MSG="${R}\"$name\" is out of reach now.${O} Pick another number, or press Enter to look again." ;;
      *) MSG="${R}Could not join \"$name\".${O} Try again, or pick another number." ;;
    esac
    MSG+=$'\n'"  NetworkManager: $(sed -n 's/^Error: //p' <<<"$out" | head -1 | cut -c1-150)"
    while IFS= read -r l; do [ -z "$l" ] || MSG+=$'\n'"  The wifi: $l"; done <<<"$said"
    return
  fi
  nmcli connection modify uuid "$uuid" connection.autoconnect yes >/dev/null 2>&1
  # joined: the wifi's other saved connections (an old password) go, so the one that works is the one it uses
  while IFS="$TAB" read -r u k; do
    [ "$u" != "$uuid" ] && [ "$k" = "$name" ] && nmcli connection delete uuid "$u" >/dev/null 2>&1
  done < <(saved_wifis)
  log "joined \"$name\"; saved"
  printf '%sConnected to "%s".%s It is saved: this server joins it by itself after every start.\nIs the internet there? ' "$G" "$name" "$O"
  for _ in 1 2 3 4 5 6; do
    if done_yet; then finish "Online by wifi \"$name\"."; return; fi
    printf '.'; sleep 5
  done
  MSG="${Y}Connected to \"$name\", but no internet through it yet.${O} Still trying every minute; or pick another wifi, or plug in a cable."
}

prompt(){
  local ans n line rc sec
  trap '' INT QUIT TSTP   # Ctrl-C does not end it: it ends when the server is online
  # ended while a password is typed (the installer ends its menu once it is online): the terminal back first, then ended as before
  trap 'tty_back' EXIT
  trap 'tty_back; trap - TERM EXIT; kill -TERM $$' TERM
  trap 'tty_back; trap - HUP EXIT; kill -HUP $$' HUP
  chvt 1 2>/dev/null || true
  if done_yet; then log "online already$( [ "$NEED" != wifi ] || echo ", on a wifi"): no wifi prompt"; return 0; fi
  log "no internet$( [ "$NEED" != wifi ] || echo " by wifi (one is asked for)"): the wifi prompt is on the screen (tty1)"
  while [ "$DONE" = 0 ]; do
    draw
    while :; do
      IFS= read -r -t 5 ans && break
      rc=$?
      [ "$rc" -gt 128 ] || sleep 5   # nothing to read from (no keyboard): just keep waiting for the internet
      if done_yet; then if [ "$NEED" = wifi ]; then finish "On the wifi \"$(joined_wifi)\"."; else finish "Online $(how)."; fi; return 0; fi
    done
    ans=${ans//[[:space:]]/}
    case $ans in
      "") ;;
      0)
        printf '\nName of the wifi, exactly as your router shows it (Enter alone: back to the list): '
        IFS= read -r line || continue
        [ -z "$line" ] || join_wifi "$line" "?" ;;
      *[!0-9]*) MSG="${R}\"$ans\" is not a number from the list.${O} Type one of the numbers, then Enter." ;;
      *)
        n=$((10#$ans))
        if [ "$n" -ge 1 ] && [ "$n" -le "${#LIST[@]}" ]; then
          line=${LIST[n - 1]}
          sec=${line#*"$TAB"}; sec=${sec%%"$TAB"*}
          join_wifi "${line#*"$TAB"*"$TAB"}" "$sec"
        else
          MSG="${R}There is no number $ans in the list.${O} Type one of the numbers, then Enter."
        fi ;;
    esac
  done
}

case "${1:-}" in
  watch) watch ;;
  prompt) prompt ;;
  online) if online; then echo "online $(how)"; else echo "not online"; exit 1; fi ;;
  *) echo "usage: $0 watch | prompt | online" >&2; exit 2 ;;
esac
