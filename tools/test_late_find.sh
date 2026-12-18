#!/usr/bin/env bash
# req 238 without a stick, a server or a VM: the real chain (tools/e2e_install_usb.sh) writes a stand-in image to a file, then looks for
# the server — a fake ssh plays it, on a folder of its own. The server the stick has ALREADY installed (it was where this computer did not
# look: its cable in another router): the chain says so, goes on with it in orange (under selfprivacy the "[sp-tint] orange" line),
# skips what only the stick's installer can tell (steps 4 and 5), reads the disk and the firmware on the server, records SEEN=after-install,
# stamps it (TRANSPORT=none ends the run there). A server that never shows: the chain names the networks it looked on. The installer
# the stick started (live) still goes on to step 4.
#   bash tools/test_late_find.sh        (needs xorriso, or nix to fetch it)
set -u
HERE=$(cd "$(dirname "$0")" && pwd); . "$HERE/install_lib.sh"
bad=0; ok(){ echo "ok   $1"; }; fail(){ echo "FAIL $1"; bad=$((bad+1)); }
T=$(mktemp -d "${TMPDIR:-/tmp}/sp-late-test.XXXX"); trap 'rm -rf "$T"' EXIT

# a stand-in installer image: the files the chain looks for in it (the stick's real installer, a server flake of our fork)
mkdir -p "$T/img/installer" "$T/img/nixos" "$T/img/server"
cp "$HERE/../backend/installer/sp-install.sh" "$T/img/installer/"
echo '{ }' > "$T/img/nixos/sp-server.nix"
echo '{ inputs.c.url = "github:selfprivacy-over-alternative-nets/selfprivacy-nixos-config"; }' > "$T/img/server/flake.nix"
sp_xorriso -outdev "$T/in.iso" -map "$T/img" /selfprivacy-config >/dev/null 2>&1 || { echo "could not make the stand-in image (xorriso)"; exit 2; }
ssh-keygen -q -t ed25519 -N "" -C "sp-late-test" -f "$T/key"
printf '#!/usr/bin/env bash\nexit 0\n' > "$T/ready"; chmod +x "$T/ready"   # (the "stick" is written: nothing to start)

# the server: a fake ssh that runs the command on the folder of the host it is asked for (/etc and /iso there), with the server's own
# programs first (srv-bin: its root disk; the stick's installer where a test puts one); -n: no input
mkdir -p "$T/bin" "$T/srv-bin"
printf '#!/usr/bin/env bash\necho /dev/vda2\n' > "$T/srv-bin/findmnt"; printf '#!/usr/bin/env bash\necho vda\n' > "$T/srv-bin/lsblk"; chmod +x "$T/srv-bin"/*
cat > "$T/bin/ssh" <<EOF
#!/usr/bin/env bash
host=""; nin=""; for a in "\$@"; do case "\$a" in root@*) host=\${a#root@} ;; -n) nin=1 ;; esac; done; cmd="\${*: -1}"
[ -d "$T/fs/\$host" ] || exit 255
echo "\$cmd" >> "$T/fs/\$host.calls"
cmd=\${cmd//\/iso\//$T/fs/\$host/iso/}; cmd=\${cmd//\/etc\//$T/fs/\$host/etc/}
export PATH="$T/srv-bin:\$PATH"
if [ -n "\$nin" ]; then exec bash -c "\$cmd" < /dev/null; else exec bash -c "\$cmd"; fi
EOF
chmod +x "$T/bin/ssh"
server(){   # <ip> installed|live: what that host is
  rm -rf "$T/fs/$1" "$T/fs/$1.calls"; mkdir -p "$T/fs/$1/etc" "$T/fs/$1/iso/sp"
  case "$2" in installed) : > "$T/fs/$1/etc/sp-installed"; rmdir "$T/fs/$1/iso/sp" "$T/fs/$1/iso" ;; live) cp "$T/key.pub" "$T/fs/$1/iso/sp/authorized_keys" ;; esac
}
chain(){   # <neighbours (ip neigh lines)> [VAR=value …]: the chain as selfprivacy runs it (its run log, colours on), into $T/out
  local nb="$1"; shift
  rm -rf "$T/cache"
  ( export PATH="$T/bin:$PATH" DOMAIN=selfprivacy.box TRANSPORT=none KEY="$T/key" ISO="$T/in.iso" FLAKE="$HERE/../backend" \
      SP_STICK_FILE="$T/stick.img" SP_STICK_READY="$T/ready" SP_CACHE="$T/cache" SP_RUN_LOG="$T/run.log" SP_COLOR=1 \
      SP_SWEEP=0 SP_NEIGH_CMD="printf '$nb'" SP_FIND_WAIT=1 "$@"
    timeout 300 bash "$HERE/e2e_install_usb.sh" ) > "$T/out" 2>&1 < /dev/null
  echo $?
}
plain(){ sed 's/\x1b\[[0-9;]*m//g' "$T/out"; }

# 1. found only after the stick had installed it
server 10.9.9.9 installed
rc=$(chain '10.9.9.7 dev eth0 lladdr aa:aa:aa:aa:aa:07 STALE\n10.9.9.9 dev wlan0 lladdr aa:aa:aa:aa:aa:09 REACHABLE\n')
p=$(plain)
[ "$rc" = 0 ] && ok "found after the install: the run goes on to its end (exit 0)" || fail "found after the install: exit $rc — $(tail -5 "$T/out")"
case "$p" in *"found the server at root@10.9.9.9 (MAC aa:aa:aa:aa:aa:09) — but only after the stick had installed it"*"Take the stick out of the server."*)
  ok "…it says it found the server only after the stick had installed it, and to take the stick out" ;; *) fail "…the words: $p" ;; esac
grep -qx '\[sp-tint\] orange' "$T/out" && ok "…the '[sp-tint] orange' line for selfprivacy (the rest of the whole run orange)" || fail "…no [sp-tint] line"
after=$(sed -n '/\[sp-tint\] orange/,$p' "$T/out")
grep -q $'\033\[1;38;5;208m>>> found the server' <<< "$after" && ! grep -q $'\033\[1;3[26]m' <<< "$after" \
  && ok "…from there on the chain's own colours are orange (no green, no cyan)" || fail "…colours after the find: $(grep -o $'\033\[[0-9;]*m' <<< "$after" | sort -u | tr '\n' ' ')"
case "$p" in *"4. the server's disk"*|*"5. the "*"installs SelfPrivacy"*) fail "…steps 4 and 5 shown although the install is over" ;; *) ok "…steps 4 and 5 (watching the install) left out" ;; esac
grep -qE '(^|[;&| ])sp-install ' "$T/fs/10.9.9.9.calls" && fail "…it asked the installed server for the stick's installer (sp-install)" || ok "…the installed server is not asked for the stick's installer"
f=$(grep '^\[dash-found\]' "$T/out")
case "$f" in "[dash-found] IP=10.9.9.9 MAC=aa:aa:aa:aa:aa:09 DISK=/dev/vda BOOT="*" SEEN=after-install") ok "…recorded: the address, the disk and the firmware read on the server, SEEN=after-install" ;;
  *) fail "…the [dash-found] line: '$f'" ;; esac
[ -s "$T/fs/10.9.9.9/etc/dev-test-build.json" ] && ok "…and the server is stamped, as after a watched install" || fail "…not stamped"
grep -q 'steps 4 and 5 not watched' "$T/out" && ok "…the run's log says which steps were not watched" || fail "…no 'not watched' line"

# 2. never found: the networks it looked on are named
rm -rf "$T/fs"; mkdir -p "$T/fs"
rc=$(chain '10.9.9.7 dev eth0 lladdr aa:aa:aa:aa:aa:07 STALE\n' SP_SWEEP_NETS="192.0.2 198.51.100")
p=$(plain)
[ "$rc" = 1 ] && ok "never found: the run stops (exit 1)" || fail "never found: exit $rc"
case "$p" in *"the server did not show up on this computer's network (it looked on 192.0.2.x 198.51.100.x)."*"A cable into another router puts it on another network."*)
  ok "…it names the networks it looked on, and that a cable into another router is another network" ;; *) fail "…the words: $p" ;; esac
grep -q '\[sp-tint\]' "$T/out" && fail "…orange although nothing was found" || ok "…not orange"

# 3. the installer the stick started (live): found as before — step 4 follows, nothing orange
server 10.9.9.8 live
printf '#!/usr/bin/env bash\necho state=failed\necho "detail=(test) stopped here"\n' > "$T/srv-bin/sp-install"; chmod +x "$T/srv-bin/sp-install"   # (its status: stop the chain at step 4)
rc=$(chain '10.9.9.8 dev eth0 lladdr aa:aa:aa:aa:aa:08 STALE\n')
p=$(plain)
case "$p" in *">>> found: the installer runs on the server at root@10.9.9.8 (MAC aa:aa:aa:aa:aa:08)"*"4. the server's disk (ERASED)"*"the installer stopped before the install: (test) stopped here"*)
  ok "the stick's installer found (live): as before — step 4 follows" ;; *) fail "live: $p" ;; esac
grep -q '\[sp-tint\]' "$T/out" && fail "…orange for a watched install" || ok "…not orange"

echo; if [ "$bad" = 0 ]; then echo "all good"; else echo "$bad problem(s)"; fi; exit $(( bad > 0 ))
