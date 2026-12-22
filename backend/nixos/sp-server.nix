# A REAL computer installed from the stick (dev-dashboard req 193), since req 207 on upstream SelfPrivacy's OWN server configuration
# (selfprivacy-nixos-config: its services — Nextcloud first —, Kanidm for the logins, nginx, the API with its rebuild units). This
# module is what the stick adds to it. The installed /etc/nixos has the layout of every upstream SelfPrivacy server:
#
#   flake.nix                   upstream's template — the very text the API writes when the app installs a service (so that
#                               rewrite keeps everything below); its inputs: upstream's config (with OUR API fork) and its modules
#   flake.lock                  the pins (backend/server/flake.lock; the stick never resolves anything itself)
#   userdata.json               the settings the app changes: domain, boot loader, which services run — written by the installer
#   hardware-configuration.nix  what `nixos-generate-config` found on the target
#   deployment.nix              imports ./altnet/sp-server.nix — this file
#   altnet/                     this folder of the backend (nixos/)
#   authorized_keys             this install's public key (sp-install-key.nix: SSH by that key only)
#
# Credentials never enter this configuration or the nix store (which every user can read): the installer writes them onto the
# server's disk for root only (the wifi's NetworkManager file, /etc/selfprivacy/cloudflared.env, the app's API token in
# /etc/selfprivacy/secrets.json — made by selfprivacy on your computer —, Tailscale's one-time key, the backups' keys, the DuckDNS
# token in /etc/selfprivacy/duckdns.env, which sp-duckdns.nix keeps using), and the services
# that use them once delete them (sp-tailscale.nix, sp-backup.nix). A stick without an API token: it is made here at the first start.
{ config, lib, pkgs, ... }:
let
  sp = config.selfprivacy;
  domain = sp.domain;
  # Both certificates upstream's config asks the ACME module for: the wildcard one (DNS-01 at the DNS provider, with the API token
  # in /etc/selfprivacy/secrets.json) and the bare domain's (HTTP-01).
  certs = [ domain "root-${domain}" ];
in
{
  imports = [ ./sp-install-key.nix ./sp-cloudflared.nix ./sp-tailscale.nix ./sp-backup.nix ./sp-duckdns.nix   # sp-backup: restic + rclone, /var/dkim
    ./sp-wifi-prompt.nix ];   # a new house: without internet for 2 minutes, the screen asks for a wifi (dev-dashboard req 213)

  # Only a test VM (backend flake: checks.x86_64-linux.server) runs without the install's key.
  options.spServer.testVm = lib.mkEnableOption "a test VM: no install key next to flake.nix";

  config = lib.mkMerge [ {
  assertions = [
    {
      assertion = config.spServer.testVm || builtins.pathExists ../authorized_keys;
      message = "SelfPrivacy: no authorized_keys next to flake.nix. This server takes no password over SSH, so without the "
        + "install's public key nobody could log in: cp /iso/sp/authorized_keys /mnt/etc/nixos/authorized_keys";
    }
  ];

  # ── Boot: upstream's selfprivacy.server.bootloader (userdata.json) picks systemd-boot or GRUB; on a home computer ───────────
  boot.loader.systemd-boot = lib.mkIf config.boot.loader.systemd-boot.enable {
    graceful = true;          # a firmware that refuses a boot entry: it still starts from the disk's default loader
    configurationLimit = 10;  # the EFI partition (512 MiB) holds the kernels of the last ten system versions
  };

  # ── Network: DHCP on whatever is there — the cable, or the wifi whose connection file the install wrote, or one picked on the
  # server's screen when it had no internet (sp-wifi-prompt.nix) ─────────────────────────────────────────────────────────────
  networking.networkmanager.enable = true;
  hardware.enableRedistributableFirmware = true;   # wifi chips and CPU microcode need it

  # ── SSH: this install's key and nothing else; no password works, on the network or the screen ─────────────────────────────
  spInstallKey.installed = true;

  # ── A laptop as the server keeps running with its lid closed (req 243): on battery, on power and docked alike. logind would
  # otherwise suspend it (its default for the lid), and a suspended server answers nothing. ───────────────────────────────────
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };

  # dev-dashboard's tools read userdata.json and secrets.json over SSH with python3 (upstream's system has jq only)
  environment.systemPackages = [ pkgs.python3 ];

  # ── Nix: upstream's servers take everything from cache.selfprivacy.org; this one from cache.nixos.org ONLY ─────────────────
  # (forced: upstream's list would otherwise be merged in, and every build here would ask upstream's cache — no request of
  # this server goes to SelfPrivacy's own machines because of a setting of ours)
  nix.settings.substituters = lib.mkForce [ "https://cache.nixos.org/" ];
  nix.settings.trusted-public-keys = lib.mkForce [ "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=" ];

  # ── The API's own token: the one from the stick (selfprivacy made it, dev-dashboard req 193), which the API takes into its token store
  # at its first start (its migration write_token_to_redis); made here only when the stick carried none ─────────────────────
  systemd.services.selfprivacy-make-api-token = {
    description = "SelfPrivacy: make this server's own API token (first start only)";
    wantedBy = [ "multi-user.target" ];
    before = [ "selfprivacy-api.service" "selfprivacy-api-worker.service" ];
    requiredBy = [ "selfprivacy-api.service" "selfprivacy-api-worker.service" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    path = [ pkgs.coreutils pkgs.openssl ];
    script = ''
      umask 077
      mkdir -p /etc/selfprivacy
      if [ ! -s /etc/selfprivacy/secrets.json ]; then
        printf '{"api":{"token":"%s"}}\n' "$(openssl rand -hex 32)" > /etc/selfprivacy/secrets.json
        echo "made a new API token (in /etc/selfprivacy/secrets.json)"
      fi
    '';
  };

  # ── Certificates without a DNS provider's token ────────────────────────────────────────────────────────────────────────
  # Every way in here ends at a company that shows its own certificate (Cloudflare, Tailscale) and reaches nginx on this server
  # without checking nginx's. Upstream's config orders real ones from Let's Encrypt through the DNS provider's API; without a
  # token that order can only fail. The ACME module's own self-signed certificates (acme-<name>.service, made at every start
  # until an order succeeded) stay, and the order and its timer are switched off. (Step 5 — the install line with a Cloudflare
  # API token — can turn them on.)
  systemd.services.acme-secrets.enable = false;

  # … the ACME module remakes those certificates at every start, but its own CA (/var/lib/acme/.minica) only when the key file is
  # missing. A plug pulled seconds after the first start can leave that file EMPTY (written, not yet on the disk): no certificate
  # could ever be made again, and nginx would stay down. An empty CA file is removed before the module looks, so it makes a new CA.
  systemd.services.selfprivacy-acme-ca-check = {
    description = "SelfPrivacy: an empty CA file of the self-signed certificates (a power cut) is made again";
    before = [ "acme-setup.service" ];
    requiredBy = [ "acme-setup.service" ];
    unitConfig.DefaultDependencies = false;
    after = [ "local-fs.target" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    path = [ pkgs.coreutils ];
    script = ''
      d=/var/lib/acme/.minica
      for f in "$d/key.pem" "$d/cert.pem"; do
        if [ -e "$f" ] && [ ! -s "$f" ]; then
          echo "$f is empty (a power cut?) — the CA is made again"
          rm -f "$d/key.pem" "$d/cert.pem"
          break
        fi
      done
    '';
  };

  # … and where the server talks to ITSELF over HTTPS, that certificate has to be accepted: Kanidm at auth.<domain> is this
  # machine (upstream's /etc/hosts says 127.0.0.1), so nothing crosses a network. The API (httpx: its users in Kanidm) gets a CA
  # file of the system's authorities plus the ACME module's own CA, which signed the self-signed certificates (chain.pem);
  # Nextcloud's login app (user_oidc: the OpenID discovery and the token at auth.<domain>) is told to accept it.
  systemd.services.selfprivacy-ca-bundle = {
    description = "SelfPrivacy: the CA file of this server — the system's authorities and the CA of its own certificates";
    after = [ "acme-${domain}.service" ];
    wants = [ "acme-${domain}.service" ];
    before = [ "selfprivacy-api.service" "selfprivacy-api-worker.service" ];
    requiredBy = [ "selfprivacy-api.service" "selfprivacy-api-worker.service" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    path = [ pkgs.coreutils ];
    script = ''
      install -d -m 755 /var/lib/selfprivacy
      cat ${config.security.pki.caBundle} /var/lib/acme/${domain}/chain.pem > /var/lib/selfprivacy/ca-bundle.pem.new
      chmod 644 /var/lib/selfprivacy/ca-bundle.pem.new
      mv /var/lib/selfprivacy/ca-bundle.pem.new /var/lib/selfprivacy/ca-bundle.pem
    '';
  };
  systemd.services.selfprivacy-api.environment.SSL_CERT_FILE = lib.mkForce "/var/lib/selfprivacy/ca-bundle.pem";
  systemd.services.selfprivacy-api-worker.environment.SSL_CERT_FILE = lib.mkForce "/var/lib/selfprivacy/ca-bundle.pem";
  services.nextcloud.settings.user_oidc."httpclient.allowselfsigned" = true;

  # … and so does every other service: the services the app switches on log in at auth.<domain> too — Forgejo, Matrix (its
  # logins, mas), Roundcube, Vikunja, HedgeDoc … —, and Forgejo's start waits until Kanidm's OpenID page answers there. Found on
  # the first real server with Git switched on (2026-12-18): it waited for ever ("self-signed certificate in certificate chain").
  # They are written in Go, Rust, Python, PHP and Node, and each reads its CAs elsewhere, so the system's CA file itself is this
  # server's (/etc/ssl/certs/ca-certificates.crt and its two other names: OpenSSL, libcurl, PHP and Rust's native roots read
  # it there), and every service NixOS defines is pointed at it (globalEnvironment goes into each one's environment; a unit's
  # own value wins — the API's above): Go and the curl command through SSL_CERT_FILE, Python's certifi through
  # NIX_SSL_CERT_FILE (else certifi takes the store's copy, without this CA), Node through NODE_EXTRA_CA_CERTS. The file is
  # never missing: every activation (each start, each rebuild — before any service starts) puts the system's authorities in
  # it when it is missing or empty; selfprivacy-ca-bundle above adds this server's CA once the ACME module made it.
  environment.etc = lib.genAttrs [ "ssl/certs/ca-certificates.crt" "ssl/certs/ca-bundle.crt" "pki/tls/certs/ca-bundle.crt" ]
    (_: { source = lib.mkForce "/var/lib/selfprivacy/ca-bundle.pem"; });
  system.activationScripts.selfprivacy-ca-bundle = ''
    ${pkgs.coreutils}/bin/install -d -m 755 /var/lib/selfprivacy
    [ -s /var/lib/selfprivacy/ca-bundle.pem ] || ${pkgs.coreutils}/bin/install -m 644 ${config.security.pki.caBundle} /var/lib/selfprivacy/ca-bundle.pem
  '';
  systemd.globalEnvironment = {
    SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt";
  };
  systemd.services.selfprivacy-ca-bundle.wantedBy = [ "multi-user.target" ];   # (also with no API service waiting for it)

  # ── The Tailscale route (sp-tailscale.nix): Funnel gives this server ONE name, <machine>.<tailnet>.ts.net, and hands nginx
  # that name (tailscale ipn/ipnlocal/serve.go: Out.Host = In.Host). Upstream's nginx answers only for its own names and
  # sends any other to its 404 server; the API answers for that one too, as before — the app connects there (dev-dashboard
  # HTTPS_APEX). The other web addresses: on your tailnet's domain (a stick install, req 234) each is a machine of its own in
  # the tailnet, whose Funnel hands nginx its exact name — sp-tailscale.nix.
  services.nginx.virtualHosts."api.${domain}".serverAliases = [ "~\\.ts\\.net$" ];
  }
  { systemd.services = lib.genAttrs (map (c: "acme-order-renew-${c}") certs) (_: { enable = false; }); }
  { systemd.timers = lib.genAttrs (map (c: "acme-renew-${c}") certs) (_: { enable = false; }); }
  {
  services.getty.helpLine = lib.mkForce (''

    =====================================================
    SelfPrivacy for ${domain}

    API:  https://api.${domain}/api/version
    Nextcloud:  https://cloud.${domain}
  '' + lib.optionalString config.selfprivacy.tor.enable ''
    Over Tor too: the install's run ends with this
    server's .onion address (the second way in).
  '' + ''

    No password works here: log in over SSH with the key
    of the install (on the computer that wrote the stick).

    No internet for 2 minutes (a new house, a new router)?
    Then this screen asks for a wifi and ITS password:
    the one on your router.
    =====================================================
  '');
  } ];
}
