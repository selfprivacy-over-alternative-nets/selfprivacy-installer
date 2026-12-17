# The live installer started over the network (dev-dashboard verify item 58: the LAN-cable and wifi install lines, like the stick's
# — req 190): the SAME installer as the stick's image (flake.nix: installerModules), booted by iPXE from selfprivacy on your computer
# instead of from a stick. What a stick carries comes another way:
#
#   the install's public key   on the kernel command line, `sp.key=<the key line, base64>` (selfprivacy writes it into the boot script it
#                              serves, a fresh key for every install). It becomes /iso/sp/authorized_keys before sp-install-key runs,
#                              so the live installer trusts that key only, exactly as on a stick. A network-booted installer NEVER
#                              takes an empty password over SSH (the plain ISO does): without the key nobody gets in at all.
#   /sp/domain, disk, …        not at boot: selfprivacy finds the computer that booted, connects with that key, shows you which one it is,
#   + the credentials          and only then copies /sp's files and the credentials (/iso/sp/block, the stick's block as a file)
#                              over SSH and starts the install (`systemctl start sp-autoinstall`). Until then this installer erases
#                              nothing: started over the network by mistake, it only waits.
#   the configuration          /iso/selfprivacy-config → the backend flake in the image's store (the stick has it on the ISO).
#
# installer/sp-install.sh tells the two apart by /iso/sp/block (a file: started over the network) and needs nothing else.
{ config, lib, pkgs, ... }:
let
  cfg = config.spNetboot;
in {
  options.spNetboot = {
    enable = lib.mkEnableOption "the live installer started over the network by selfprivacy (key on the kernel command line)";
    configSource = lib.mkOption {
      type = lib.types.path;
      description = "The backend flake the installer copies onto the new disk (what /iso/selfprivacy-config is on a stick).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.tmpfiles.rules = [
      "d /iso 0755 root root -"
      "d /iso/sp 0700 root root -"
      "L+ /iso/selfprivacy-config - - - - ${cfg.configSource}"
      # installer/sp-install.sh: started over the network — its words name the installer and selfprivacy's install line, never a stick
      "f /iso/netboot 0644 root root - started over the network by selfprivacy"
    ];

    systemd.services.sp-netboot-key = {
      description = "SelfPrivacy: the install key from the kernel command line (started over the network by selfprivacy)";
      wantedBy = [ "multi-user.target" ];
      before = [ "sp-install-key.service" "sshd.service" ];
      after = [ "local-fs.target" "systemd-tmpfiles-setup.service" ];
      unitConfig.ConditionKernelCommandLine = "sp.key";
      serviceConfig.Type = "oneshot";
      path = [ pkgs.coreutils ];
      script = ''
        key=""
        for w in $(cat /proc/cmdline); do case "$w" in sp.key=*) key=''${w#sp.key=} ;; esac; done
        install -d -m 700 /iso/sp
        printf '%s' "$key" | base64 -d > /iso/sp/authorized_keys.new
        grep -qE '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+' /iso/sp/authorized_keys.new \
          || { echo "sp-netboot-key: sp.key on the kernel command line is no SSH public key — nobody can get in over SSH"; rm -f /iso/sp/authorized_keys.new; exit 1; }
        chmod 600 /iso/sp/authorized_keys.new; mv /iso/sp/authorized_keys.new /iso/sp/authorized_keys
        echo "sp-netboot-key: SSH takes this install's key only (from the kernel command line)"
      '';
    };

    # never the plain ISO's empty password over SSH: only the key from the command line gets in
    services.openssh.settings.PermitEmptyPasswords = lib.mkForce "no";
    security.pam.services.sshd.allowNullPassword = lib.mkForce false;

    system.stateVersion = lib.mkDefault lib.trivial.release;   # as the stick's image (installation-cd-base.nix)

    # NetworkManager as on the stick (sp-install.sh uses nmcli; the netboot profile switches it off)
    networking.networkmanager.enable = lib.mkForce true;
    # The whole installer is loaded into the computer's memory, twice for a moment (iPXE's copy and the kernel's): the stick's
    # 840 MiB of firmware made it 1.56 GB, and a 4 GB computer could not start it (the kernel's EFI stub: out of resources —
    # dev-dashboard's tools/test_netboot_vm.sh). A computer started over the network has its cable: it needs the firmware of a
    # wired card at most (Realtek, Broadcom), never a wifi card's or a graphics card's. The installed server gets all of it.
    hardware.enableRedistributableFirmware = lib.mkForce false;
    hardware.firmware = [
      (pkgs.runCommand "sp-wired-nic-firmware" { } ''
        mkdir -p $out/lib/firmware
        for d in rtl_nic tigon bnx2 bnx2x; do cp -r ${pkgs.linux-firmware}/lib/firmware/$d $out/lib/firmware/; done
      '')
    ];
    # nixos-install runs with --flake … --no-channel-copy: the channel (nixpkgs' source again, 198 MiB) is never used
    system.installer.channel.enable = false;

    services.getty.helpLine = lib.mkForce ''

      =====================================================
      SelfPrivacy installer — started over the network
      by selfprivacy on your computer. It waits for selfprivacy: selfprivacy
      shows you this computer, then sends what the
      install needs. Until then nothing is erased.
      =====================================================
    '';
  };
}
