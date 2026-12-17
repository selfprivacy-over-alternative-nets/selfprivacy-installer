# selfprivacy-installer — notes for Claude

Runs SelfPrivacy services as Tor hidden services (and over HTTPS) and connects the SelfPrivacy app to them; `README.md`
explains the setups.

- `backend/` — the test VM: `backend/build-and-run.sh` (VirtualBox; `SP_VM_MEMORY` sets its RAM, default 4096 MiB —
  `nixos-install` builds the whole system in the live ISO's RAM) and the NixOS modules in `backend/nixos/`.
- `flutter-app/selfprivacy.org.app/` — the app, a submodule with its own repo. Linux desktop build and the L3 tests:
  `nix develop .#linux` in that folder (one nixpkgs for the Flutter engine, GTK and the toolchain).
  Android: `nix develop .#android` there, then `flutter build apk --flavor production` (Gradle 9.1 — JDK 25 needs it —,
  JDK 21 and a read-only SDK with every piece the build asks for; a missing one fails the build: add it in
  flake-parts/fork.nix, where the fork keeps its Flutter 3.44 and both shells apart from upstream's flake).
- `scripts/` — helpers; `get_virtualbox.sh` installs VirtualBox 7.1 on Ubuntu 24.04 (noble).

The work's context — handovers, decisions, Claude's memory — is in the private repo `selfprivacy-context`, cloned next to
this one. This repo is **public**: never commit IP addresses, onion addresses, tokens, passwords or your domain; check
with `python3 ../selfprivacy-context/tools/scan_sensitive.py --deny /home/a/selfprivacy-private/redaction-map.txt <files>`.
Commands in docs are written in full, every argument explicit.

## The installer: `./selfprivacy` (moved here from dev-dashboard on 2026-12-17, req 230; `./dash` until req 232 — a
`./dash` typed here now only says what to type)
- **What it is.** `selfprivacy` at this repo's root is the installer the user types: `./selfprivacy install --to-usb <USB_STICK_PATH>
  --domain <YOUR_DOMAIN> [--reach …] [--backup backblaze] [--keepass …|--reinstall --keepass …]`, `./selfprivacy run reach.* / backup.*`
  on an installed server, `./selfprivacy app`, `./selfprivacy apk`, `./selfprivacy verify-box`, `./selfprivacy find-target`. Its catalog: `catalog.json` here
  (installs, reaches, backups, setups, the setup map's choices; repo/cwd paths relative to this folder). Its tools and their tests:
  `tools/` (the install chain `e2e_install_usb.sh` + `install_lib.sh` / `prompt_lib.sh` / `net_lib.sh` / `onion_lib.sh`, the
  Cloudflare / Tailscale / Backblaze tools, `runlog.py`, `rec_render.py` …). Its requirements: `requirements.md` here (numbered
  across the three repos: a new number = the highest in all three + 1). Its history: `git log -- selfprivacy tools catalog.json`.
- **It is also the tests' engine.** `selfprivacy-tests/dash` loads this file into its own namespace (`_SP_ENGINE_FILE`, then
  `exec`) and adds the L1–L3 runner, the recordings and publish. So: a top-level name the tests use (or patch in their tests) is
  an API — rename one only together with the tests' repo. `ROOT` is the program that runs (the tests' folder there);
  `ENGINE_ROOT` is this folder (its tools, its catalog); `entry_root(entry)` is what an entry's repo / cwd are relative to.
- **The contract.** `installer-spec.json` = the catalog + every command's flags, written by `./selfprivacy spec`, checked by
  `./selfprivacy spec --check` in CI. Commit it with the change that changes it. The site (dev-dashboard) keeps a copy in `contracts/`
  and writes its catalog from it (`./dash sync` there); the setup diagram's install lines and the matrix's commands are built from
  it. CI (`.github/workflows/installer.yml`): this repo's tests, the spec, then the tests' tests on this commit and the site's
  checks against this commit's spec — a change that breaks either fails here.
- **Where a run's record goes.** `SP_RESULTS_DIR`, else `testresults/` here, else the tests' clone beside this one
  (`../selfprivacy-tests/testresults`) — as before the split, real installs land in the matrix —, else `data/` here (ignored).
- **The stick's image** is built from this repo's flake (`ISO_FLAKE`, `backend/`): `backend/flake.nix` puts only `backend/` on
  the stick (`builtins.path`), so a change outside `backend/` (selfprivacy, tools) does not make a new image.
- **Rules from dev-dashboard that hold here too:** every argument explicit; nothing typed on the target; a first install makes a
  NEW KeePass database and never writes into an earlier one, `--reinstall` reads one and asks nothing (req 228); no real value in
  this public repo (scan with `python3 ../selfprivacy-context/tools/scan_sensitive.py --deny
  /home/a/selfprivacy-private/redaction-map.txt <files>`; `git config core.hooksPath .githooks` turns on the pre-push guard);
  run tests in `systemd-run --user --scope -p MemoryMax=3G`; never a KVM VM while a VirtualBox VM runs.
- **"dev-dashboard req N"** in a comment here (`backend/`, `tools/`, `selfprivacy`) means req N of the one numbering the three repos
  share: until 2026-12-17 every requirement was written in dev-dashboard's `requirements.md`; the installer's are now in
  `requirements.md` here, the tests' and the site's in theirs (look in all three for a number).
