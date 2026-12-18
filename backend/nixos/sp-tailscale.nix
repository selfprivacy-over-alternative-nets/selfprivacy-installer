# The way in through Tailscale Funnel, when the install takes that route (`--reach tailscale`, dev-dashboard req 203): Tailscale's
# daemon as a service of THIS system — like the Cloudflare tunnel (sp-cloudflared.nix) — so it starts whenever the server starts.
#
# The daemon runs in userspace networking (Funnel needs no kernel tunnel). The server's identity in the tailnet and its Funnel
# setting are kept in /var/lib/tailscale. No credential is in this configuration or the nix store. selfprivacy makes the server's
# key through your tailnet's API (req 202):
#   - from a USB stick (req 193: nothing typed on the server, every credential on the stick): a key-maker (req 235) — an OAuth
#     client that may only make keys for machines with the tag tag:selfprivacy. The LIVE INSTALLER joins with it as the machine
#     `selfprivacy` (installer/sp-install.sh, req 234) and puts Tailscale's state on the server's disk — the installed server is
#     that machine —, and the key-maker on the disk, for root only (/etc/selfprivacy/tailscale-authkey), where it stays: the
#     machines below join with it, now and when a service is switched on later. Where the installer could not join, the server
#     joins at its first start with it.
#   - a server installed otherwise: an auth key (pre-approved, valid 6 hours, withdrawn when the run ends), which selfprivacy's
#     step hands over SSH (tools/add-cloudflare.sh --method tailscale); it writes /etc/selfprivacy/tailscale.
# Without /etc/selfprivacy/tailscale nothing here starts: a server on another route runs no Tailscale.
#
# req 234 — every web address, a machine of its own. Funnel gives a machine ONE name, <machine>.<tailnet>.ts.net, and the server
# has many addresses: api., auth. (the logins), cloud. (Nextcloud), git., synapse. … each <name>.<its domain>. So the installer,
# once in the tailnet, gives the server your tailnet's own domain (userdata.json "domain": "<tailnet>.ts.net"). Then each web
# address of this server — each nginx virtual host <label>.<domain>, whatever service made it, now or after a rebuild — is a
# machine named <label> in your tailnet: a tailscaled of its own here (selfprivacy-tailscaled@<label>, its state in
# /var/lib/tailscale-machines/<label>), Funnel on its 443 to this server's nginx, which knows the name. Upstream's names, links,
# logins and LDAP base are then right as they are: nothing of upstream's is changed for this route. `selfprivacy` stays the app's
# address (the API, as before). A service switched on later gets its machine at that rebuild — joined with the key-maker on the
# disk (req 235); without one the install line's Tailscale step brings a key (./selfprivacy run reach.tailscale). Not through Funnel: mail,
# and a call's sound and picture (Jitsi's media is UDP; Funnel carries HTTPS only).
{ config, lib, pkgs, ... }:
let
  inherit (lib) mkIf mkForce;
  domain = config.selfprivacy.domain;
  onTailnet = builtins.match "[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.ts\\.net" domain != null;
  # the server's web addresses: the virtual hosts <label>.<domain> (onion copies and other names are not)
  labelOf = host:
    let m = builtins.match "([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)\\.${lib.escapeRegex domain}" host;
    in if m == null then null else lib.head m;
  hosts = lib.mapAttrsToList (name: vhost: if vhost.serverName != null then vhost.serverName else name) config.services.nginx.virtualHosts;
  machines = lib.optionals onTailnet
    (lib.sort lib.lessThan (lib.unique (lib.filter (l: l != null && l != "selfprivacy") (map labelOf hosts))));
in
{
  environment.systemPackages = [ pkgs.tailscale ];   # the `tailscale` command the route's step uses: the same, pinned version

  # (also read by the installer, in the installed system before its first start: which machines the key is for)
  environment.etc."selfprivacy/tailscale-machines".text = lib.concatStringsSep " " machines + "\n";

  systemd.services.selfprivacy-tailscaled = {
    description = "SelfPrivacy: Tailscale, this server's way in through its Funnel";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/tailscale";
    serviceConfig = {
      ExecStart = "${pkgs.tailscale}/bin/tailscaled --tun=userspace-networking --statedir=/var/lib/tailscale --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock";
      RuntimeDirectory = "tailscale";    # /run/tailscale: its socket
      StateDirectory = "tailscale";      # /var/lib/tailscale: who the server is in the tailnet, and its Funnel setting
      StateDirectoryMode = "0700";
      Restart = "always";
      RestartSec = 5;
    };
  };

  # req 234: the machine <label> — one per web address; started by selfprivacy-tailscale-join, for the addresses there are now.
  # (--port=0: each its own UDP port, beside the main one's 41641. --statedir: where Funnel keeps the machine's HTTPS certificate —
  # without it tailscaled has no folder for one (its log: "no TailscaleVarRoot") and Funnel ends every visit in a TLS error; the
  # main one has it only because its state file is at Tailscale's default path, so it is named there too. Found on the first real
  # install, 2026-12-17: a VM test has no real tailnet to fetch a certificate from)
  systemd.services."selfprivacy-tailscaled@" = {
    description = "SelfPrivacy: Tailscale, the machine %i of this server in your tailnet (its web address %i.<domain>)";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/tailscale";
    serviceConfig = {
      ExecStart = "${pkgs.tailscale}/bin/tailscaled --tun=userspace-networking --port=0 --statedir=/var/lib/tailscale-machines/%i --state=/var/lib/tailscale-machines/%i/tailscaled.state --socket=/run/tailscale-machines/%i/tailscaled.sock";
      RuntimeDirectory = "tailscale-machines/%i";
      StateDirectory = "tailscale-machines/%i";
      StateDirectoryMode = "0700";
      Restart = "always";
      RestartSec = 5;
    };
  };

  # At every start, and whenever the machines change (a rebuild after a service was switched on or off): the server in the
  # tailnet, each web address's machine too — joined with the key on the disk where one is not in yet —, Funnel on each, then the
  # key deleted. What it did is in /var/lib/selfprivacy/tailscale-join (no secret): the install line's Tailscale step reads it.
  # (Type simple: it may wait for the internet; the start of the server does not wait for it. RemainAfterExit: a rebuild that
  # changes the machines starts it again.)
  systemd.services.selfprivacy-tailscale-join = {
    description = "SelfPrivacy: in the tailnet, a machine for each web address, and Funnel on";
    wantedBy = [ "multi-user.target" ];
    after = [ "selfprivacy-tailscaled.service" "network-online.target" "nginx.service" ];
    wants = [ "selfprivacy-tailscaled.service" "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/tailscale";
    path = [ pkgs.tailscale pkgs.jq pkgs.coreutils pkgs.gnugrep pkgs.gnused pkgs.gawk pkgs.iproute2 config.systemd.package ];
    environment = {
      SP_TS_DOMAIN = if onTailnet then domain else "";
      SP_TS_MACHINES = lib.concatStringsSep " " machines;
    };
    serviceConfig = {
      Type = "simple";
      RemainAfterExit = true;
      ExecStart = "${pkgs.bash}/bin/bash ${./sp-tailscale-join.sh}";
    };
  };

  # req 234: on your tailnet's domain the server reaches its own addresses here, not out through Funnel and back
  networking.hosts."127.0.0.1" = mkIf onTailnet (map (label: "${label}.${domain}") machines);

  # The API's own web login (its /login) is at the app's address too — https://selfprivacy.<tailnet>.ts.net/login, as well as
  # https://api.<tailnet>.ts.net/login: Kanidm takes that way back as well.
  selfprivacy.auth.clients.selfprivacy-api.originUrl = mkIf onTailnet (mkForce [
    "https://api.${domain}/login/callback"
    "https://selfprivacy.${domain}/login/callback"
  ]);
}
