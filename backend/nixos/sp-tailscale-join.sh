#!/usr/bin/env bash
# selfprivacy-tailscale-join (sp-tailscale.nix): at every start of a server on the Tailscale route (/etc/selfprivacy/tailscale).
#   1. the server in the tailnet, as `selfprivacy`: a server installed from a stick is in it already — the live installer joined
#      and put Tailscale's state on this disk (installer/sp-install.sh, req 234). Where it could not, it joins with the key on the
#      disk, for root only (/etc/selfprivacy/tailscale-authkey: req 193 + 202, nothing typed on the server; made pre-approved,
#      valid 6 hours) — tried again while the server has no internet yet; a key Tailscale refuses (run out, withdrawn) is not
#      tried again. Funnel on, to nginx: the app's address, https://selfprivacy.<tailnet>.ts.net.
#   2. req 234 — on your tailnet's domain (SP_TS_DOMAIN): a machine for each web address (SP_TS_MACHINES: "api auth cloud …"),
#      its own tailscaled (selfprivacy-tailscaled@<label>). One not in yet joins with the key on the disk, as <label>; Funnel on
#      for each, to nginx. A machine whose address is gone (its service switched off) is stopped.
#   3. the key deleted: it has done its work, or cannot. req 235: a key-maker (an OAuth client's secret, tskey-client-…, which
#      may only make keys for machines with the tag tag:selfprivacy) is kept — with it a service switched on later (its address:
#      a new machine, SP_TS_MACHINES at that rebuild) joins by itself; only one Tailscale refuses is deleted. Each join with it
#      makes a key of its own: one machine, pre-approved, not ephemeral, tagged.
# What it did goes into /var/lib/selfprivacy/tailscale-join, one `key=value` a line, never a secret: state (joining | joined |
# needs-approval | rejected | failed), name (the server's name in the tailnet), funnel (on | off), domain, key=client (the
# key-maker is kept), and with machines:
# want (their labels), machines (those on: in, with Funnel), and machine.<label>= on | needs-key | name-taken <the name it got> |
# funnel-off | needs-approval | rejected | failed — and why. The install line's Tailscale step reads it over SSH, and checks each
# address from the internet.
set -u
KEY=${SP_TS_KEY:-/etc/selfprivacy/tailscale-authkey}
SOCK=${SP_TS_SOCK:-/run/tailscale/tailscaled.sock}
STATE=${SP_TS_STATE:-/var/lib/tailscale/tailscaled.state}
MSOCK=${SP_TS_MACHINE_SOCK:-/run/tailscale-machines/%s/tailscaled.sock}   # (printf: the label)
OUT=${SP_TS_JOIN_OUT:-/var/lib/selfprivacy/tailscale-join}
LIMIT=${SP_TS_JOIN_LIMIT:-21600}     # the key's own life (6 hours): no use trying longer
TRIES=${SP_TS_FUNNEL_TRIES:-30}      # Funnel: 30 tries, 10 s apart
DOMAIN=${SP_TS_DOMAIN:-}
MACHINES=${SP_TS_MACHINES:-}
SYSTEMCTL=${SP_TS_SYSTEMCTL:-systemctl}
RUNDIR=${SP_TS_RUNDIR:-/run/selfprivacy-tailscale}   # (req 235: the key-maker with its settings, for one join at a time)
TS=(tailscale "--socket=$SOCK")
LINES=()
CLIENT=""; case "$(head -c 13 "$KEY" 2>/dev/null)" in tskey-client-) CLIENT=yes ;; esac
TAGS=(); [ -n "$CLIENT" ] && TAGS=(--advertise-tags=tag:selfprivacy)
key_file(){   # the file `tailscale up --auth-key=file:` reads: the key itself, or the key-maker with what its keys are to be
  [ -n "$CLIENT" ] || { printf '%s' "$KEY"; return; }
  install -d -m 700 "$RUNDIR"
  ( umask 077; printf '%s?ephemeral=false&preauthorized=true\n' "$(head -n 1 "$KEY")" > "$RUNDIR/authkey" )
  printf '%s' "$RUNDIR/authkey"
}
drop_key(){   # the key is done: deleted — a key-maker only when Tailscale refused it ($1 = refused)
  rm -f "$RUNDIR/authkey"
  { [ -z "$CLIENT" ] || [ "${1:-}" = refused ]; } && rm -f "$KEY"
  return 0
}
result(){ install -d -m 755 "${OUT%/*}"; printf '%s\n' "$@" "${LINES[@]}" > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"; printf '%s\n' "$*"; }
one_line(){ tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//' | cut -c1-300; }
state_of(){ tailscale "--socket=$1" status --json 2>/dev/null | jq -r '.BackendState // empty' 2>/dev/null; }
name_of(){ tailscale "--socket=$1" status --json 2>/dev/null | jq -r '.Self.DNSName // empty' 2>/dev/null | sed 's/\.$//'; }
state(){ state_of "$SOCK"; }
refused(){ grep -qiE 'invalid key|not valid|expired|already been used|unauthori[sz]ed|revoked|not permitted' <<< "$1"; }
pause(){ sleep "${SP_TS_SLEEP:-$1}"; }
funnel_is_on(){ tailscale "--socket=$1" funnel status --json 2>/dev/null | jq -e --arg k "$2:443" '.AllowFunnel[$k] == true' >/dev/null 2>&1; }
funnel_on(){   # <socket>: Funnel on for 443, to this server's nginx — tried again for a while (your tailnet's policy may take a moment
  # to show the line selfprivacy added for Funnel); on failure prints what Tailscale said
  local name f="" i; name=$(name_of "$1")
  for i in $(seq 1 "$TRIES"); do
    funnel_is_on "$1" "$name" && return 0
    f=$(timeout 25 tailscale "--socket=$1" funnel --bg https+insecure://localhost:443 2>&1)
    funnel_is_on "$1" "$name" && return 0
    [ "$i" -lt "$TRIES" ] && pause 10
  done
  printf '%s' "${f:-no answer}" | one_line; return 1
}
screen(){   # a key Tailscale refused is said on the server's screen too (below the login text), with what to do
  systemctl is-active --quiet selfprivacy-wifi-prompt 2>/dev/null && return 0   # (the wifi question has the screen: req 213)
  local ip; ip=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')
  printf '\nSelfPrivacy: this server could not join your tailnet — %s\nJoin it from the computer that wrote the stick (selfprivacy makes a new key): ./selfprivacy run reach.tailscale --on <SETUP> --ip %s --key <SSH_KEY>\n\n' \
    "$1" "${ip:-<BOX_LAN_IP>}" > /dev/console 2>/dev/null || true
}
t0=$SECONDS

result "state=joining" "why=waiting for Tailscale's service on this server"
until [ -S "$SOCK" ]; do
  if [ $((SECONDS - t0)) -ge 300 ]; then
    drop_key; result "state=failed" "why=Tailscale's service (selfprivacy-tailscaled) did not start within 5 minutes"; exit 1
  fi
  pause 2
done

# ── 1. the server in the tailnet ───────────────────────────────────────────────────────────────────────────────────────────────
st=""
for _ in $(seq 1 15); do   # (tailscaled reads its state first: Starting / NoState for a moment)
  st=$(state)
  case "$st" in Running|NeedsMachineAuth|NeedsLogin|Stopped) break ;; esac
  pause 2
done
if [ "$st" != Running ] && [ "$st" != NeedsMachineAuth ] && [ ! -s "$KEY" ]; then
  # no key: in the tailnet once (its state is on this disk), only not up yet — the network; tailscaled keeps trying by itself
  [ -s "$STATE" ] || { result "state=failed" "why=not in the tailnet, and no key to join with"; exit 1; }
  until st=$(state); [ "$st" = Running ] || [ "$st" = NeedsMachineAuth ]; do
    if [ $((SECONDS - t0)) -ge "$LIMIT" ]; then result "state=failed" "why=Tailscale on this server did not come up (state: ${st:-none})"; exit 1; fi
    result "state=joining" "why=Tailscale on this server is not up yet (state: ${st:-none}; the internet?)"
    pause 20
  done
fi
while [ "$st" != Running ] && [ "$st" != NeedsMachineAuth ]; do
  out=$(timeout 90 "${TS[@]}" up --auth-key="file:$(key_file)" "${TAGS[@]}" --hostname=selfprivacy --accept-dns=false --timeout=60s 2>&1)
  st=$(state)
  { [ "$st" = Running ] || [ "$st" = NeedsMachineAuth ]; } && break
  if refused "$out"; then
    drop_key refused; result "state=rejected" "why=Tailscale refused the stick's key: $(one_line <<< "$out")"
    screen "Tailscale refused the key the stick carried (run out, or withdrawn: selfprivacy withdraws it when its run ends)"; exit 1
  fi
  if [ $((SECONDS - t0)) -ge "$LIMIT" ]; then
    drop_key; result "state=failed" "why=not in the tailnet after $((LIMIT / 3600)) hours: $(one_line <<< "$out")"; exit 1
  fi
  result "state=joining" "why=not in the tailnet yet (the internet?): $(one_line <<< "$out")"
  pause 20
done
name=$(name_of "$SOCK")
if [ "$st" = NeedsMachineAuth ]; then
  drop_key
  result "state=needs-approval" "name=$name" "funnel=off" "why=your tailnet wants every new machine approved, and this key was not made pre-approved"
  exit 0
fi
main=("state=joined" "name=$name")
[ -n "$DOMAIN" ] && main+=("domain=$DOMAIN")
[ -n "$CLIENT" ] && main+=("key=client")
if fout=$(funnel_on "$SOCK"); then main+=("funnel=on"); else main+=("funnel=off" "why=Funnel did not come on: $fout"); fi

# ── 2. a machine for each web address (req 234) ────────────────────────────────────────────────────────────────────────────────
if [ -n "$DOMAIN" ]; then
  want=$(tr ' ' '\n' <<< "$MACHINES" | sed '/^$/d' | sort -u | tr '\n' ' ' | sed 's/ $//')
  LINES=("want=$want")
  # a machine whose address is gone: stopped (it stays in your tailnet, offline; its state stays here for when it is back)
  for unit in $("$SYSTEMCTL" list-units --plain --no-legend --type=service 'selfprivacy-tailscaled@*' 2>/dev/null | awk '{ print $1 }'); do
    label=${unit#selfprivacy-tailscaled@}; label=${label%.service}
    case " $want " in *" $label "*) ;; *) "$SYSTEMCTL" stop "$unit" >/dev/null 2>&1 || true ;; esac
  done
  on=""; spent=""
  for label in $want; do
    [[ "$label" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || { LINES+=("machine.$label=failed not a name"); continue; }
    result "${main[@]}" "why=the machine $label: starting"
    sock=$(printf "$MSOCK" "$label")
    "$SYSTEMCTL" start "selfprivacy-tailscaled@$label.service" >/dev/null 2>&1
    for _ in $(seq 1 60); do [ -S "$sock" ] && break; pause 2; done
    if [ ! -S "$sock" ]; then LINES+=("machine.$label=failed its Tailscale service did not start"); continue; fi
    mst=""
    for _ in $(seq 1 15); do
      mst=$(state_of "$sock")
      case "$mst" in Running|NeedsMachineAuth|NeedsLogin|Stopped) break ;; esac
      pause 2
    done
    if [ "$mst" != Running ] && [ "$mst" != NeedsMachineAuth ]; then
      if [ ! -s "$KEY" ] || [ -n "$spent" ]; then
        # in the tailnet once (its state is here) and only not up yet: a moment more; else a key is needed
        for _ in $(seq 1 15); do mst=$(state_of "$sock"); [ "$mst" = Running ] && break; [ "$mst" = NeedsLogin ] && break; pause 4; done
        [ "$mst" = Running ] || { LINES+=("machine.$label=needs-key"); continue; }
      else
        for try in 1 2 3; do
          mout=$(timeout 90 tailscale "--socket=$sock" up --auth-key="file:$(key_file)" "${TAGS[@]}" --hostname="$label" --accept-dns=false --timeout=60s 2>&1)
          mst=$(state_of "$sock")
          { [ "$mst" = Running ] || [ "$mst" = NeedsMachineAuth ]; } && break
          refused "$mout" && { spent=yes; break; }
          pause 10
        done
        if [ -n "$spent" ]; then LINES+=("machine.$label=rejected Tailscale refused the key: $(one_line <<< "$mout")"); continue; fi
        { [ "$mst" = Running ] || [ "$mst" = NeedsMachineAuth ]; } || { LINES+=("machine.$label=failed $(one_line <<< "$mout")"); continue; }
      fi
    fi
    [ "$mst" = NeedsMachineAuth ] && { LINES+=("machine.$label=needs-approval"); continue; }
    got=$(name_of "$sock")
    # another machine of your tailnet holds the name (Tailscale then names this one <label>-1): its address would not reach it
    [ "$got" = "$label.$DOMAIN" ] || { LINES+=("machine.$label=name-taken $got"); continue; }
    if mf=$(funnel_on "$sock"); then LINES+=("machine.$label=on"); on="$on $label"; else LINES+=("machine.$label=funnel-off $mf"); fi
  done
  LINES=("machines=${on# }" "${LINES[@]}")
fi

# ── 3. the key: done (a key-maker is kept — refused, it says so) ───────────────────────────────────────────────────────────────
if [ -n "$CLIENT" ] && [ -n "${spent:-}" ]; then
  drop_key refused
  m=(); for x in "${main[@]}"; do [ "$x" = key=client ] || m+=("$x"); done; main=("${m[@]}")
else
  drop_key
fi
result "${main[@]}"
