# The Direct IPv6 + DuckDNS route (dev-dashboard req 193 — every credential on the stick — and verify item 60): the server keeps
# <name>.duckdns.org's AAAA record pointed at its own public IPv6 address, every 5 minutes, by itself — a service of its system,
# back after every start (an updater written into /run over SSH, as before, was gone after a restart).
# The DuckDNS token came on the USB stick: the installer put it, for root only, in /etc/selfprivacy/duckdns.env (DUCKDNS_TOKEN=).
# It stays there — the updater needs it every 5 minutes, as the tunnel needs cloudflared.env — and goes to DuckDNS on curl's
# standard input (`--config -`), never on a command line. The name is the server's domain (/etc/nixos/domain). What it did:
# /var/lib/selfprivacy/duckdns (state ok | refused | no-ipv6 | unreachable | failed, ipv6, at, why — never the token); dev-dashboard's
# make-reachable step reads it over SSH. Without the file (any other route) nothing starts.
#
# The certificate (req 242): on this route a friend's browser and the app reach nginx on this server itself — no company's
# certificate in between, as there is on the Cloudflare and Tailscale routes (sp-server.nix: the self-signed ones stay, no order).
# A server whose domain is a DuckDNS name orders its two certificates from Let's Encrypt the way upstream orders the wildcard one at
# a DNS provider: by DNS-01, proving the name at DuckDNS with the same token (lego's duckdns provider reads DUCKDNS_TOKEN from the
# same file; DuckDNS keeps one TXT record a name, which it answers for _acme-challenge.<name>.duckdns.org too — made for this).
# The bare name's certificate (root-<domain>, upstream: HTTP-01 over port 80) comes by DNS-01 as well, after the wildcard one — no
# port 80 to open on the router, and one TXT record at a time. Both orders wait for the token's file: a DuckDNS name installed
# without one (no --reach ipv6 --name duckdns) keeps the self-signed certificates and never fails an order at every start.
# Renewal: the module's own timers, every day, 30 days before the end. The step reads what the order did (systemctl show) and
# whose certificate nginx serves, then looks from your computer like a friend would (tools/add-cloudflare.sh --method ipv6).
{ config, lib, pkgs, ... }:
let
  domain = config.selfprivacy.domain;
  isDuck = lib.hasSuffix ".duckdns.org" domain;
  env = "/etc/selfprivacy/duckdns.env";
  wild = "acme-order-renew-${domain}.service";
in
{
  config = lib.mkMerge [
    {
      systemd.services.selfprivacy-duckdns = {
        description = "SelfPrivacy: keep <name>.duckdns.org's AAAA record pointed at this server (every 5 minutes)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        unitConfig.ConditionPathExists = env;
        path = [ pkgs.curl pkgs.iproute2 pkgs.gawk pkgs.coreutils pkgs.gnugrep pkgs.gnused ];
        serviceConfig = {
          Type = "simple";
          Restart = "on-failure";
          RestartSec = 30;
          ExecStart = "${pkgs.bash}/bin/bash ${./sp-duckdns.sh}";
        };
      };
    }
    (lib.mkIf isDuck {
      security.acme.certs = {
        "${domain}" = {   # *.<name>.duckdns.org: api, auth, cloud, git, … — upstream's order, at DuckDNS instead of the DNS provider
          dnsProvider = lib.mkForce "duckdns";
          environmentFile = lib.mkForce env;
          dnsPropagationCheck = lib.mkForce true;
        };
        "root-${domain}" = {   # <name>.duckdns.org itself: by DNS-01 too (no port 80), after the wildcard one
          webroot = lib.mkForce null;
          dnsProvider = "duckdns";
          environmentFile = env;
          dnsPropagationCheck = true;
        };
      };
      systemd.services = {
        "acme-order-renew-${domain}" = { enable = lib.mkForce true; unitConfig.ConditionPathExists = env; };
        "acme-order-renew-root-${domain}" = { enable = lib.mkForce true; unitConfig.ConditionPathExists = env; after = [ wild ]; };
      };
      systemd.timers = {
        "acme-renew-${domain}".enable = lib.mkForce true;
        "acme-renew-root-${domain}".enable = lib.mkForce true;
      };
    })
  ];
}
