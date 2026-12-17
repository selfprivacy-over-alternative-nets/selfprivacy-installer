#!/usr/bin/env bash
# nixos/sp-duckdns.sh (the Direct IPv6 + DuckDNS route's updater, dev-dashboard req 193) without a server, DuckDNS or IPv6: a
# stand-in `ip` names the server's addresses, a stand-in DuckDNS (python, on 127.0.0.1) answers OK / KO and notes what it got.
# Shown: the AAAA update carries the domain's first label, the token and the public address (not a temporary or a ULA one); the
# token is not on curl's command line or the updater's (what `ps` shows any user) and in no result; KO, no IPv6, no answer, no DuckDNS name, no token: each said in the result file.
#   bash tests/duckdns_updater.sh
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/sp-duckdns.XXXXXX"); trap 'kill $SRV 2>/dev/null; rm -rf "$T"' EXIT
bad=0; ok(){ echo "ok    $1"; }; no(){ echo "FAIL  $1"; bad=$((bad+1)); }
TOK="0000aaaa-11bb-22cc-33dd-444444eeeeee"   # made up
mkdir -p "$T/bin"
cat > "$T/bin/ip" <<'X'
#!/bin/sh
cat "$SP_T/addrs"
X
cat > "$T/bin/curl" <<'X'
#!/bin/sh
{ printf 'curl %s\n' "$*"; ps -eo args | grep -E '(^|/)(curl|sp-duckdns|bash .*sp-duckdns)'; } > "$SP_T/ps-during"   # (curl's command line, and what any user sees of the updater while it runs)
exec "$SP_REAL_CURL" "$@"
X
chmod +x "$T/bin/ip" "$T/bin/curl"
cat > "$T/srv.py" <<'X'
import http.server, sys, os
T = sys.argv[1]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        open(os.path.join(T, "got"), "a").write(self.path + "\n")
        body = open(os.path.join(T, "answer")).read().encode()
        self.send_response(200); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(os.path.join(T, "port"), "w").write(str(s.server_port))
s.serve_forever()
X
python3 "$T/srv.py" "$T" & SRV=$!
for _ in $(seq 1 50); do [ -s "$T/port" ] && break; sleep 0.1; done
ADDRS='2: eth0: <BROADCAST,MULTICAST,UP>
    inet6 2001:db8:1:2::77/64 scope global temporary dynamic
    inet6 fd00::5/64 scope global
    inet6 2001:db8:1:2:a:b:c:d/64 scope global dynamic mngtmpaddr'
run(){   # <domain> <token> <answer>: one round of the updater; $OUT = what it wrote
  printf '%s\n' "$ADDRS" > "$T/addrs"; printf '%s' "$3" > "$T/answer"; rm -f "$T/got" "$T/out" "$T/ps-during"
  echo "$1" > "$T/domain"; printf 'DUCKDNS_TOKEN=%s\n' "$2" > "$T/env"
  SP_T="$T" SP_REAL_CURL=$(command -v curl) PATH="$T/bin:$PATH" SP_DUCKDNS_ENV="$T/env" SP_DOMAIN_FILE="$T/domain" SP_DUCKDNS_OUT="$T/out" \
    SP_DUCKDNS_API="http://127.0.0.1:$(cat "$T/port")" SP_DUCKDNS_EVERY=60 timeout 5 bash "$HERE/nixos/sp-duckdns.sh" > "$T/said" 2>&1
  OUT=$(cat "$T/out" 2>/dev/null)
}
run myserver.duckdns.org "$TOK" OK
grep -qx "/update?domains=myserver&token=$TOK&ipv6=2001:db8:1:2:a:b:c:d" "$T/got" && ok "the update: the name's first label, the token, the public address (not the temporary one, not the ULA)" || no "the update → $(cat "$T/got" 2>/dev/null)"
grep -qx "state=ok" <<< "$OUT" && grep -qx "ipv6=2001:db8:1:2:a:b:c:d" <<< "$OUT" && ok "DuckDNS said OK: state=ok, the address in the result" || no "result → $OUT"
! grep -qF "$TOK" "$T/ps-during" && ! grep -qF "$TOK" "$T/out" "$T/said" && grep -q '^curl .*--config -' "$T/ps-during" && ok "the token is not on curl's command line (curl reads it on its input), nor in any result or line said" || no "the token shows: $(grep -c . "$T/ps-during") line(s)"
run a.b.myserver.duckdns.org "$TOK" OK
grep -q "domains=myserver&" "$T/got" && ok "a deeper name (api.<name>.duckdns.org): the DuckDNS name is the label before duckdns.org" || no "deeper name → $(cat "$T/got")"
run myserver.duckdns.org "$TOK" KO
grep -qx "state=refused" <<< "$OUT" && ok "DuckDNS said KO: state=refused, and why" || no "KO → $OUT"
ADDRS='    inet6 fd00::5/64 scope global'; run myserver.duckdns.org "$TOK" OK; ADDRS_KEEP=1
grep -qx "state=no-ipv6" <<< "$OUT" && [ ! -e "$T/got" ] && ok "no public IPv6: state=no-ipv6, DuckDNS not asked" || no "no IPv6 → $OUT"
ADDRS='    inet6 2001:db8::9/64 scope global'
run example.org "$TOK" OK
grep -qx "state=failed" <<< "$OUT" && grep -q "not a DuckDNS name" <<< "$OUT" && [ ! -e "$T/got" ] && ok "a domain that is no DuckDNS name: state=failed, nothing sent" || no "not duckdns → $OUT"
run myserver.duckdns.org "not-a-token" OK
grep -qx "state=failed" <<< "$OUT" && grep -q "holds no DuckDNS token" <<< "$OUT" && [ ! -e "$T/got" ] && ok "no token of the right shape: state=failed, nothing sent" || no "bad token → $OUT"
kill $SRV; wait $SRV 2>/dev/null
run myserver.duckdns.org "$TOK" OK
grep -qx "state=unreachable" <<< "$OUT" && ! grep -qF "$TOK" "$T/out" && ok "DuckDNS does not answer: state=unreachable (curl's error, never the token)" || no "unreachable → $OUT"
echo; [ "$bad" = 0 ] && echo "duckdns_updater: all ok" || echo "duckdns_updater: $bad problem(s)"; exit $(( bad > 0 ))
