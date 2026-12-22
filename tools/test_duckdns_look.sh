#!/usr/bin/env bash
# Tests the Direct IPv6 + DuckDNS part of tools/add-cloudflare.sh (req 193, req 242): the server keeps its AAAA record and its
# Let's Encrypt certificate by itself (backend nixos/sp-duckdns.nix) with the token on its disk, so the step only LOOKS — at what the
# updater wrote (/var/lib/selfprivacy/duckdns), at the certificate order's unit and at whose certificate the server holds — and sends
# no token when the stick carried it; after another install the token goes over SSH on its input into the same file, never on a
# command line. Without a server or the internet: the step's functions run here, the server is a stand-in that answers each kind of
# question from a list.
#   bash tools/test_duckdns_look.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T=$(mktemp -d "${TMPDIR:-/tmp}/sp-duckdns-look.XXXXXX"); trap 'rm -rf "$T"' EXIT
FAILS=0
check(){ if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1${3:+  [$3]}"; FAILS=$((FAILS+1)); fi; }

S="$HERE/add-cloudflare.sh"
fns=$(awk '/^duckdns_(hint|token_to_server|look)\(\)/{on=1} on{print} on && /^}/{on=0}' "$S")
grep -q '^duckdns_look()' <<< "$fns" && grep -q '^duckdns_token_to_server()' <<< "$fns" && grep -q 'cat /var/lib/selfprivacy/duckdns' <<< "$fns"
check "tools/add-cloudflare.sh has the look (duckdns_look) and the token's way in (duckdns_token_to_server)" $?
grep -q 'SP_DUCKDNS_ON_STICK:-}" = 1 \]; then duckdns_look' "$S" && grep -q 'systemctl cat selfprivacy-duckdns.service.*duckdns_token_to_server && duckdns_look' "$S" \
  && grep -q 'else duckdns_updater_old' "$S"
check "the ipv6 branch: the stick carried the token → only the look; a server with the updater's unit → the token in, then the look; an older image → the /run updater" $?
old=$(awk '/^duckdns_updater_old\(\)/{on=1} on{print} on && /^}/{on=0}' "$S")
grep -q "curl -fsS --config -" <<< "$old" && grep -q "sed -n 's/^DUCKDNS_TOKEN=//p' /etc/selfprivacy/duckdns.env" <<< "$old" && ! grep -q 'token=\${DUCKDNS_TOKEN}' <<< "$old"
check "the /run updater for an older image reads the token from a root-only file for curl's input, not from its command line" $?

# the server: each kind of question answered from its list (the next one each time; the last stays; `none` = nothing); what it was asked
answers(){ local k="$1"; shift; printf '%s\n' "$@" > "$T/$k-answers"; echo 0 > "$T/$k-count"; }
next(){ local f="$T/$1-answers" c="$T/$1-count" n a; n=$(( $(cat "$c" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$c"
  a=$(sed -n "${n}p" "$f" 2>/dev/null); [ -n "$a" ] || a=$(tail -1 "$f" 2>/dev/null); [ "$a" = none ] || printf '%b\n' "$a"; }
box(){ printf '%s\n' "$1" >> "$T/asked"; echo >> "$T/calls"
  case "$1" in
    "cat /var/lib/selfprivacy/duckdns"*) next duck ;;
    "systemctl show "*) next cert ;;
    "python3 -c "*) printf '%s\n' "$ISSUER" ;;
    "umask 077; mkdir -p /etc/selfprivacy; cat > /etc/selfprivacy/duckdns.env.new"*) cat > "$T/env-sent"; printf '%s\n' "${SAME:-new}" ;;
  esac; }
msg(){ printf '%s\n' "$*"; }
detail(){ msg "$@"; }
fail_later(){ APPLY_FAILED="${APPLY_FAILED:+$APPLY_FAILED; }$1"; }
sleep(){ :; }
eval "$fns"
run(){ local f="$1"; shift; : > "$T/asked"; : > "$T/calls"; rm -f "$T/env-sent"; echo 0 > "$T/duck-count"; echo 0 > "$T/cert-count"   # <function> [VAR=value …]
  OUT=$( APPLY_FAILED=""; KEY=/k; IP=192.0.2.9; DOMAIN=myserver.duckdns.org; INTERACTIVE=0; DUCKDNS_TOKEN=""; SP_DUCKDNS_WAIT=4; SP_CERT_WAIT=3
         G=""; R=""; B=""; X=""; GR=""; Y=""; SAME=""
         for kv in "$@"; do eval "$kv"; done
         "$f" 2>&1; echo "FAILED=$APPLY_FAILED" ); }
asked(){ grep -c "^$1" "$T/asked"; }; calls(){ wc -l < "$T/calls"; }
TOK="0000aaaa-11bb-22cc-33dd-444444eeeeee"   # made up
# what `systemctl show` answers (one line an answer, its line breaks as \n: the stand-in expands them): active state, sub state, result,
# the condition's result and when it was looked at (0 = never), when the program last ended (0 = it never ran)
unit(){ printf 'LoadState=loaded\\nActiveState=%s\\nSubState=%s\\nResult=%s\\nConditionResult=%s\\nConditionTimestampMonotonic=%s\\nExecMainExitTimestampMonotonic=%s' "$@"; }
DONE=$(unit inactive dead success yes 123456 987654); NOTYET=$(unit inactive dead success no 0 0)
RUNNING=$(unit activating start success yes 123456 0); NOFILE=$(unit inactive dead success no 123456 0)
BROKE=$(unit activating auto-restart exit-code yes 123456 987654); OLD='LoadState=not-found\nActiveState=inactive\nSubState=dead\nResult=success\nConditionResult=no\nConditionTimestampMonotonic=0\nExecMainExitTimestampMonotonic=0'
ISSUER=$'Let\'s Encrypt\nMar 20 00:00:00 2027 GMT'
HINT='ssh -i /k -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@192.0.2.9'

answers duck 'state=ok\nipv6=2001:db8::9\nat=2026-12-23T00:00:00Z'; answers cert "$NOTYET" "$RUNNING" "$DONE"
run duckdns_look
grep -q 'kept so by the server itself' <<< "$OUT" && grep -q '2001:db8::9' <<< "$OUT" && grep -q "certificate for \*.myserver.duckdns.org from Let's Encrypt" <<< "$OUT" \
  && grep -q 'until Mar 20 00:00:00 2027 GMT' <<< "$OUT" && grep -q '^FAILED=$' <<< "$OUT"
check "the updater says ok, the order was not started, then at it, then done → the step passes with the address and the certificate's issuer and end" $? "$OUT"
[ "$(asked 'cat /var/lib/selfprivacy/duckdns')" = 1 ] && [ "$(asked 'systemctl show ')" = 3 ] && [ "$(asked 'python3 -c ')" = 1 ] \
  && [ "$(calls)" = 5 ] && ! grep -q 'DUCKDNS_TOKEN\|duckdns.env' "$T/asked" && [ ! -e "$T/env-sent" ]
check "… and all it asked the server was to read: the updater's file, the order's unit, the certificate — no token, nothing put there" $? "$(cat "$T/asked")"
grep -q "acme-order-renew-myserver.duckdns.org.service" "$T/asked" && grep -q "/var/lib/acme/myserver.duckdns.org/cert.pem" "$T/asked"
check "… the order's unit and the certificate's file are the domain's" $?

answers duck 'state=refused\nipv6=2001:db8::9\nwhy=DuckDNS refused the update: the token is not your account'"'"'s'; answers cert "$DONE"
run duckdns_look
grep -q 'refused' <<< "$OUT" && grep -q "the token is not your account's" <<< "$OUT" && grep -q 'FAILED=the server does not keep myserver.duckdns.org' <<< "$OUT" \
  && [ "$(calls)" = 1 ] && grep -qF "($HINT journalctl -u selfprivacy-duckdns)" <<< "$OUT"
check "DuckDNS refused → the step fails at once, says why and where to look (the ssh line takes a changed host key)" $? "$OUT"

answers duck 'state=no-ipv6\nwhy=no public IPv6' 'state=no-ipv6\nwhy=no public IPv6' 'state=ok\nipv6=2001:db8::9'; answers cert "$DONE"
run duckdns_look
grep -q '^FAILED=$' <<< "$OUT" && [ "$(asked 'cat /var/lib/selfprivacy/duckdns')" = 3 ]
check "no IPv6 yet at the server's start → the step waits for the updater's next round, then passes" $? "$OUT"

answers duck none; answers cert "$DONE"
run duckdns_look
grep -q 'no word from it' <<< "$OUT" && grep -q 'FAILED=the server does not keep' <<< "$OUT" && [ "$(asked 'cat /var/lib/selfprivacy/duckdns')" = 4 ] && [ "$(asked 'systemctl')" = 0 ]
check "no word from the updater in the time given (SP_DUCKDNS_WAIT) → the step fails, without looking at the certificate" $? "$OUT"

answers duck 'state=failed\nwhy=myserver.example.org is not a DuckDNS name'; answers cert "$DONE"
run duckdns_look
grep -q 'not a DuckDNS name' <<< "$OUT" && grep -q 'FAILED=' <<< "$OUT" && ! grep -q '^FAILED=$' <<< "$OUT" && [ "$(calls)" = 1 ]
check "the updater gave up (not a DuckDNS name, no token) → the step fails at once" $? "$OUT"

answers duck 'state=ok\nipv6=2001:db8::9'; answers cert "$BROKE"
run duckdns_look
grep -q 'the certificate order at Let'"'"'s Encrypt failed' <<< "$OUT" && grep -q 'exit-code' <<< "$OUT" && grep -q 'tries again in 15 minutes' <<< "$OUT" \
  && grep -qF "($HINT journalctl -u acme-order-renew-myserver.duckdns.org)" <<< "$OUT" && grep -q "FAILED=no certificate from Let's Encrypt for myserver.duckdns.org" <<< "$OUT" \
  && [ "$(asked 'systemctl')" = 1 ] && [ "$(asked 'python3')" = 0 ]
check "the order failed (it restarts in 15 minutes) → the step fails at once, with the journal line" $? "$OUT"

answers cert "$NOFILE"
run duckdns_look
grep -q "did not run: the server has no DuckDNS token's file" <<< "$OUT" && grep -q 'FAILED=no certificate' <<< "$OUT" && [ "$(asked 'systemctl')" = 1 ]
check "the order never ran (its condition: no token's file) → the step fails at once and says so" $? "$OUT"

answers cert "$OLD"
run duckdns_look
grep -q 'an image from before req 242' <<< "$OUT" && grep -q 'self-signed' <<< "$OUT" && grep -q 'FAILED=no certificate' <<< "$OUT" && [ "$(asked 'systemctl')" = 1 ]
check "a server whose system has no such order (an older image) → the step fails at once and says so" $? "$OUT"

answers cert "$RUNNING"
run duckdns_look
grep -q 'still at it' <<< "$OUT" && grep -q 'FAILED=the certificate for myserver.duckdns.org was not there in time' <<< "$OUT" && [ "$(asked 'systemctl')" = 3 ]
check "the order still at it after the time given (SP_CERT_WAIT) → the step fails and says it goes on by itself" $? "$OUT"

answers cert "$DONE"; ISSUER=$'minica root ca 1a2b3c\nDec 24 00:00:00 2026 GMT'
run duckdns_look
grep -q "not Let's Encrypt's: minica root ca 1a2b3c" <<< "$OUT" && grep -q 'FAILED=no certificate' <<< "$OUT"
check "the order says done but the server holds a self-signed certificate → the step fails and names the issuer" $? "$OUT"
ISSUER=$'Let\'s Encrypt\nMar 20 00:00:00 2027 GMT'

run duckdns_token_to_server "DUCKDNS_TOKEN=${TOK^^}"
[ "$(cat "$T/env-sent" 2>/dev/null)" = "DUCKDNS_TOKEN=$TOK" ] && grep -q 'is on the server now' <<< "$OUT" && grep -q '^FAILED=$' <<< "$OUT" \
  && ! grep -qi "$TOK" "$T/asked" && [ "$(calls)" = 1 ] && grep -q 'umask 077' "$T/asked" \
  && grep -q 'rm -f /var/lib/selfprivacy/duckdns' "$T/asked" && grep -q 'systemctl restart selfprivacy-duckdns.service' "$T/asked" \
  && grep -q "systemctl start --no-block 'acme-order-renew-myserver.duckdns.org.service'" "$T/asked"
check "after another install: the token goes over SSH on its input into the root-only file (lower-cased), never in a command line; the old result removed, the updater restarted, the order started" $? "$OUT; asked: $(cat "$T/asked")"

run duckdns_token_to_server "DUCKDNS_TOKEN=$TOK" "SAME=same"
grep -q 'already holds this DuckDNS token' <<< "$OUT" && grep -q '^FAILED=$' <<< "$OUT"
check "… a server that holds this very token: said, the updater started again" $? "$OUT"

run duckdns_token_to_server "DUCKDNS_TOKEN=not-a-token"
grep -q 'no DuckDNS token (36 characters' <<< "$OUT" && grep -q 'FAILED=no DuckDNS token for myserver.duckdns.org' <<< "$OUT" && [ ! -s "$T/asked" ] && [ ! -e "$T/env-sent" ]
check "… a token that is none (and no terminal to ask at) → refused before anything goes to the server" $? "$OUT"

echo
if [ "$FAILS" = 0 ]; then echo "all good"; else echo "PROBLEMS: $FAILS"; fi
exit "$FAILS"
