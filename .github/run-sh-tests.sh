#!/usr/bin/env bash
# The installer's shell tests (tools/test_*.sh, backend/tests/*.sh) — each with stand-ins for the server, the stick, Tor,
# Tailscale and the companies' APIs, so a CI machine runs them as they are. A new test is run here unless it is named below.
#   bash .github/run-sh-tests.sh          (from this repo's root; backend/tests/* run from backend/, as their headers say)
# Left out, each for its reason (they are run by hand):
#   a VirtualBox / KVM machine:  tools/test_usb_vm.sh tools/test_backup_vm.sh tools/test_netboot_vm.sh tools/test_ts_reboot_vm.sh
#                                tools/test_wifi_prompt_vm.sh
#   an installed server:         tools/test_tor_switch_server.sh (--ip, --key of a server test_usb_vm.sh kept)
#   sudo and the installer ISO:  tools/test_install_lib.sh
#   nix (run in the ISO build):  backend/tests/server_layout.sh (.github/workflows/backend-build.yml)
set -uo pipefail
skip=(tools/test_usb_vm.sh tools/test_backup_vm.sh tools/test_netboot_vm.sh tools/test_ts_reboot_vm.sh tools/test_wifi_prompt_vm.sh
      tools/test_tor_switch_server.sh tools/test_install_lib.sh backend/tests/server_layout.sh)
failed=""
for t in tools/test_*.sh backend/tests/*.sh; do
  [ -e "$t" ] || continue
  case " ${skip[*]} " in *" $t "*) continue ;; esac
  echo "::group::$t"
  if [[ $t == backend/* ]]; then
    (cd backend && timeout 600 bash "${t#backend/}" < /dev/null); rc=$?
  else
    timeout 600 bash "$t" < /dev/null; rc=$?
  fi
  if [ $rc -eq 0 ]; then echo "--> passed"; else echo "--> FAILED (exit $rc)"; failed="$failed $t"; fi
  echo "::endgroup::"
done
if [ -n "$failed" ]; then echo "::error::failed:$failed"; exit 1; fi
echo "all passed"
