# The way in through Tailscale Funnel, when the install takes that route (dev-dashboard `--reach tailscale`, its
# requirements.md req 203): Tailscale's daemon as a service of THIS system — like the Cloudflare tunnel (sp-cloudflared.nix) — so
# it starts whenever the server starts. Before, the route wrote its own unit into /run, which every start empties: after a
# restart the server was gone from the internet.
#
# The daemon runs in userspace networking (Funnel needs no kernel tunnel). The server's identity in the tailnet and its
# Funnel setting are kept in /var/lib/tailscale. No credential is in this configuration or the nix store. The server joins once,
# with a one-time auth key that dev-dashboard makes through your tailnet's API before the stick is written (req 202):
#   - from a USB stick (dev-dashboard req 193: nothing typed on the server, every credential on the stick): the installer writes
#     /etc/selfprivacy/tailscale and the key, for root only, into /etc/selfprivacy/tailscale-authkey; at the first start
#     selfprivacy-tailscale-join (sp-tailscale-join.sh) joins with it, switches Funnel on and deletes the key. What it did is in
#     /var/lib/selfprivacy/tailscale-join (no secret): the install line's Tailscale step reads it and checks the way in.
#   - a server installed otherwise: dev-dashboard's step hands the key over SSH (tools/add-cloudflare.sh --method tailscale), and
#     writes /etc/selfprivacy/tailscale.
# Without /etc/selfprivacy/tailscale the service does not start: a server on another route runs no Tailscale.
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.tailscale ];   # the `tailscale` command the route's step uses: the same, pinned version

  systemd.services.selfprivacy-tailscaled = {
    description = "SelfPrivacy: Tailscale, this server's way in through its Funnel";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/tailscale";
    serviceConfig = {
      ExecStart = "${pkgs.tailscale}/bin/tailscaled --tun=userspace-networking --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock";
      RuntimeDirectory = "tailscale";    # /run/tailscale: its socket, and the auth key's file for the moment the server joins
      StateDirectory = "tailscale";      # /var/lib/tailscale: who the server is in the tailnet, and its Funnel setting
      Restart = "always";
      RestartSec = 5;
    };
  };

  # The first start of a server installed from a stick that carried the key: it joins, switches Funnel on, deletes the key.
  # (Type simple: it may wait for the internet; the start of the server does not wait for it.)
  systemd.services.selfprivacy-tailscale-join = {
    description = "SelfPrivacy: join the tailnet with the stick's one-time key and switch Funnel on (first start only)";
    wantedBy = [ "multi-user.target" ];
    after = [ "selfprivacy-tailscaled.service" "network-online.target" "nginx.service" ];
    wants = [ "selfprivacy-tailscaled.service" "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/tailscale-authkey";
    path = [ pkgs.tailscale pkgs.jq pkgs.coreutils pkgs.gnugrep pkgs.gnused pkgs.iproute2 ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.bash}/bin/bash ${./sp-tailscale-join.sh}";
    };
  };
}
