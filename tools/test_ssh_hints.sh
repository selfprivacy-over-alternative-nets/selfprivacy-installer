#!/usr/bin/env bash
# Every ssh command the installer PRINTS for you to type — a hint such as "… what it says: ssh … journalctl -u tor" — works after a
# reinstall too (req 236's note of 2026-12-23): a new install gives the server a new host key, and a plain `ssh -i KEY root@IP` is
# then refused ("REMOTE HOST IDENTIFICATION HAS CHANGED") by the old key in ~/.ssh/known_hosts. So a hint goes through ssh_hint
# (tools/net_lib.sh: the install's key and the two options the chain itself uses, -o UserKnownHostsFile=/dev/null
# -o StrictHostKeyChecking=no) or carries them itself; the test VM's hints (backend/build-and-run.sh) carry its SSH_OPTS. This test
# reads the sources: no printed `ssh … root@…` without them.
#   bash tools/test_ssh_hints.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE/.."
FAILS=0
check(){ if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1${3:+  [$3]}"; FAILS=$((FAILS+1)); fi; }

echo "== ssh_hint: the key, the two options, root at the server"
h=$( . tools/net_lib.sh; ssh_hint '~/.ssh/sp_example' 192.0.2.10 )
check "the hint's text" "$(test "$h" = 'ssh -i ~/.ssh/sp_example -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@192.0.2.10'; echo $?)" "$h"

echo "== the sources: no printed ssh hint without the options"
# a hint: `ssh root@…` or `ssh -i KEY root@…` (or the VM's `ssh -p PORT root@localhost`) in a line of the sources that is not a comment
bad=$(grep -nE '(^|[^_A-Za-z"])ssh (-i [^ ]+ |-p \$SSH_PORT )?root@' tools/*.sh tools/*.py selfprivacy backend/build-and-run.sh backend/nixos/*.sh 2>/dev/null \
  | grep -v '^tools/test_' | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | grep -vE 'UserKnownHostsFile|\$SSH_OPTS' \
  | grep -vE "can't ssh root@\\\$IP with|waiting for ssh root@")   # (add-cloudflare.sh, finish_box_setup.sh: a sentence, not a command)
check "no hint without the options in tools/, selfprivacy, the VM script" "$(test -z "$bad"; echo $?)" "$bad"
for f in tools/e2e_install_usb.sh tools/onion_lib.sh tools/add-cloudflare.sh; do
  n=$(grep -c 'ssh_hint "' "$f")
  check "$f: its hints go through ssh_hint ($n)" "$(test "$n" -ge 1; echo $?)"
done
check "tools/check_backup.py: its hint carries the options" "$(grep -q 'ssh -i {a.key} -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@{a.ip} journalctl' tools/check_backup.py; echo $?)"
check "the chain's own ssh (SSHO) and token_cmd use the same two options" \
  "$(grep -q 'SSHO="-i $KEY -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null' tools/e2e_install_usb.sh && grep -q 'StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@%s' tools/net_lib.sh; echo $?)"

echo; if [ "$FAILS" = 0 ]; then echo "all good"; else echo "$FAILS problem(s)"; exit 1; fi
