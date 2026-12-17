# Backups to Backblaze B2 (dev-dashboard requirements.md req 205): what the API's own backup code needs on the server.
#
# SelfPrivacy's API backs up with restic, through rclone to Backblaze B2 (selfprivacy_api/backup/backuppers/restic_backupper.py:
# `restic -o rclone.args=serve restic --stdio --b2-account … --b2-key … -r rclone::b2:<bucket>`). Upstream's server configuration
# puts both programs on the API's PATH; ours did not, so a backup could not even start. No credential is in this configuration
# or the nix store: the server gets a key limited to its own bucket, and the API keeps it in its redis database with the backups'
# encryption key (initializeRepository):
#   - from a USB stick (dev-dashboard req 193: every credential on the stick, nothing typed on the server): the installer writes
#     the bucket, that key and the encryption key (selfprivacy made it, or took an earlier server's from your KeePass database) for root
#     only into /etc/selfprivacy/backup-setup.env; at the first start selfprivacy-backup-setup (sp-backup-setup.py) hands them to
#     the API, makes a first backup (new backups) and deletes the file. What it did is in /var/lib/selfprivacy/backup-setup (no
#     secret): the install line's backup step reads it, and counts the snapshots at Backblaze from your computer.
#   - a server installed otherwise: dev-dashboard's step hands them over SSH (`./selfprivacy run backup.backblaze`, tools/add_backup.py).
#
# The API's backup of itself (service `selfprivacy-api`, "General server settings") copies /etc/nixos/userdata.json,
# /etc/selfprivacy/secrets.json and /var/dkim before it runs restic, and puts them back on a restore. A server without a mail
# server has no /var/dkim, and the copy failed there: the directory is made, empty, for root only.
{ pkgs, ... }:
let
  tools = [ pkgs.restic pkgs.rclone ];
in
{
  systemd.services.selfprivacy-api.path = tools;          # initializeRepository (restic init), the snapshot list, a restore
  systemd.services.selfprivacy-api-worker.path = tools;   # the backups themselves: huey's tasks, the daily automatic backup
  environment.systemPackages = tools;                     # the same, pinned versions by hand on the server (restic snapshots …)

  systemd.tmpfiles.rules = [ "d /var/dkim 0700 root root - -" ];

  # The first start of a server whose stick carried the backups' keys. (Type simple: it waits for the API and the internet; the
  # start of the server does not wait for it.)
  systemd.services.selfprivacy-backup-setup = {
    description = "SelfPrivacy: switch the backups to Backblaze B2 on with the keys from the stick (first start only)";
    wantedBy = [ "multi-user.target" ];
    after = [ "selfprivacy-api.service" "selfprivacy-api-worker.service" "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/etc/selfprivacy/backup-setup.env";
    path = [ pkgs.iproute2 ];   # (a failure is said on the screen with this server's address)
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.python3}/bin/python3 ${./sp-backup-setup.py}";
    };
  };
}
