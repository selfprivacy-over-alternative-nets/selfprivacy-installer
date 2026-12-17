# The Direct IPv6 + DuckDNS route (dev-dashboard req 193 — every credential on the stick — and verify item 60): the server keeps
# <name>.duckdns.org's AAAA record pointed at its own public IPv6 address, every 5 minutes, by itself — a service of its system,
# back after every start (an updater written into /run over SSH, as before, was gone after a restart).
# The DuckDNS token came on the USB stick: the installer put it, for root only, in /etc/selfprivacy/duckdns.env (DUCKDNS_TOKEN=).
# It stays there — the updater needs it every 5 minutes, as the tunnel needs cloudflared.env — and goes to DuckDNS on curl's
# standard input (`--config -`), never on a command line. The name is the server's domain (/etc/nixos/domain). What it did:
# /var/lib/selfprivacy/duckdns (state ok | refused | no-ipv6 | unreachable | failed, ipv6, at, why — never the token); dev-dashboard's
# make-reachable step reads it over SSH. Without the file (any other route) nothing starts.
{ pkgs, ... }:
{
  systemd.services.selfprivacy-duckdns = {
    description = "SelfPrivacy: keep <name>.duckdns.org's AAAA record pointed at this server (every 5 minutes)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/duckdns.env";
    path = [ pkgs.curl pkgs.iproute2 pkgs.gawk pkgs.coreutils pkgs.gnugrep pkgs.gnused ];
    serviceConfig = {
      Type = "simple";
      Restart = "on-failure";
      RestartSec = 30;
      ExecStart = "${pkgs.bash}/bin/bash ${./sp-duckdns.sh}";
    };
  };
}
