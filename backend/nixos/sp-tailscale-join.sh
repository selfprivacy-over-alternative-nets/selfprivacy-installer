#!/usr/bin/env bash
# selfprivacy-tailscale-join (sp-tailscale.nix): the first start of a server whose USB stick carried a one-time Tailscale auth key
# (dev-dashboard req 193 + req 202: nothing typed on the server; selfprivacy made the key through your tailnet's API before the stick was
# written: pre-approved, one-time, valid 6 hours). The installer put it, for root only, in /etc/selfprivacy/tailscale-authkey.
#   1. joins the tailnet with it, as `selfprivacy` — tried again while the server has no internet yet; a key Tailscale refuses
#      (spent, run out, withdrawn) is not tried again
#   2. deletes the key: once the server is in, it is spent; once it was refused, it is of no use
#   3. switches Funnel on (https://<machine>.<tailnet>.ts.net → nginx on this server), tried again for a few minutes: your
#      tailnet's policy may take a moment to show the line selfprivacy added for Funnel
# What it did goes into /var/lib/selfprivacy/tailscale-join, one `key=value` a line, never a secret: state (joining | joined |
# needs-approval | rejected | failed), name (the machine's name in the tailnet), funnel (on | off), why. dev-dashboard's Tailscale
# step reads it over SSH and checks the way in from the internet.
set -u
KEY=/etc/selfprivacy/tailscale-authkey
SOCK=/run/tailscale/tailscaled.sock
OUT=/var/lib/selfprivacy/tailscale-join
LIMIT=${SP_TS_JOIN_LIMIT:-21600}     # the key's own life (6 hours): no use trying longer
TS=(tailscale "--socket=$SOCK")
result(){ install -d -m 755 "${OUT%/*}"; printf '%s\n' "$@" > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"; printf '%s\n' "$*"; }
one_line(){ tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//' | cut -c1-300; }
state(){ "${TS[@]}" status --json 2>/dev/null | jq -r '.BackendState // empty' 2>/dev/null; }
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
    rm -f "$KEY"; result "state=failed" "why=Tailscale's service (selfprivacy-tailscaled) did not start within 5 minutes"; exit 1
  fi
  sleep 2
done
st=$(state)
while [ "$st" != Running ] && [ "$st" != NeedsMachineAuth ]; do
  out=$(timeout 90 "${TS[@]}" up --auth-key="file:$KEY" --hostname=selfprivacy --accept-dns=false --timeout=60s 2>&1)
  st=$(state)
  { [ "$st" = Running ] || [ "$st" = NeedsMachineAuth ]; } && break
  if grep -qiE 'invalid key|not valid|expired|already been used|unauthori[sz]ed|revoked' <<< "$out"; then
    rm -f "$KEY"; result "state=rejected" "why=Tailscale refused the stick's key: $(one_line <<< "$out")"
    screen "Tailscale refused the key the stick carried (used up, run out, or withdrawn: selfprivacy withdraws it when its run ends)"; exit 1
  fi
  if [ $((SECONDS - t0)) -ge "$LIMIT" ]; then
    rm -f "$KEY"; result "state=failed" "why=not in the tailnet after $((LIMIT / 3600)) hours: $(one_line <<< "$out")"; exit 1
  fi
  result "state=joining" "why=not in the tailnet yet (the internet?): $(one_line <<< "$out")"
  sleep 20
done
rm -f "$KEY"   # spent: the server is in the tailnet
name=$("${TS[@]}" status --json 2>/dev/null | jq -r '.Self.DNSName // empty' | sed 's/\.$//')
if [ "$st" = NeedsMachineAuth ]; then
  result "state=needs-approval" "name=$name" "funnel=off" "why=your tailnet wants every new machine approved, and this key was not made pre-approved"
  exit 0
fi
url=""; fout=""
for _ in $(seq 1 30); do   # (`funnel --bg` waits when Funnel is not allowed yet: capped)
  fout=$(timeout 25 "${TS[@]}" funnel --bg https+insecure://localhost:443 2>&1)
  url=$("${TS[@]}" funnel status 2>/dev/null | grep -oE 'https://[a-zA-Z0-9.-]+\.ts\.net' | head -1)
  [ -n "$url" ] && break
  sleep 10
done
if [ -n "$url" ]; then result "state=joined" "name=$name" "funnel=on"
else result "state=joined" "name=$name" "funnel=off" "why=Funnel did not come on: $(one_line <<< "$fout")"; fi
