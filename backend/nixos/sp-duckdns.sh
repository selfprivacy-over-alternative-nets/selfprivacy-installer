#!/usr/bin/env bash
# selfprivacy-duckdns (sp-duckdns.nix): <name>.duckdns.org's AAAA record → this server's public IPv6 address, every 5 minutes.
# The token: /etc/selfprivacy/duckdns.env (DUCKDNS_TOKEN=, root only, from the USB stick — dev-dashboard req 193). It goes to
# DuckDNS on curl's standard input, never on a command line, and is never written anywhere else. What happened:
# /var/lib/selfprivacy/duckdns, one `key=value` a line — state (ok | refused | no-ipv6 | unreachable | failed), ipv6, at, why.
set -u
ENV=${SP_DUCKDNS_ENV:-/etc/selfprivacy/duckdns.env}
DOMAIN_FILE=${SP_DOMAIN_FILE:-/etc/nixos/domain}
OUT=${SP_DUCKDNS_OUT:-/var/lib/selfprivacy/duckdns}
API=${SP_DUCKDNS_API:-https://www.duckdns.org}
EVERY=${SP_DUCKDNS_EVERY:-300}
result(){ install -d -m 755 "${OUT%/*}"; printf '%s\n' "$@" "at=$(date -u +%FT%TZ)" > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"; printf '%s\n' "$*"; }
tok=$(sed -n 's/^DUCKDNS_TOKEN=//p' "$ENV" 2>/dev/null | head -1)
dom=$(tr -d '[:space:]' < "$DOMAIN_FILE" 2>/dev/null)
case "$dom" in
  *.duckdns.org) ;;
  *) result "state=failed" "why=${dom:-(no domain)} is not a DuckDNS name (<name>.duckdns.org): nothing to update"; exit 0 ;;
esac
if ! [[ "$tok" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  result "state=failed" "why=$ENV holds no DuckDNS token (8-4-4-4-12 hex digits)"; exit 0
fi
sub=${dom%.duckdns.org}; sub=${sub##*.}
while true; do
  v6=$(ip -6 addr show scope global 2>/dev/null | awk '$1 == "inet6" && !/temporary|deprecated/ { print $2 }' | cut -d/ -f1 | grep -E '^[23]' | head -1)
  if [ -z "$v6" ]; then
    result "state=no-ipv6" "why=no public IPv6 address on this server's network (IPv4 only, or the router hands out none)"
  else
    ans=$(printf 'url = "%s/update?domains=%s&token=%s&ipv6=%s"\n' "$API" "$sub" "$tok" "$v6" | curl -sS --max-time 30 --config - 2>&1)
    ans=${ans//$tok/…}
    case "$ans" in
      OK*) result "state=ok" "ipv6=$v6" ;;
      KO*) result "state=refused" "ipv6=$v6" "why=DuckDNS refused the update: the token is not your account's, or $dom is not one of its names" ;;
      *)   result "state=unreachable" "ipv6=$v6" "why=DuckDNS did not answer: $(printf '%s' "$ans" | tr '\n' ' ' | cut -c1-200)" ;;
    esac
  fi
  sleep "$EVERY"
done
