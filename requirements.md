# Requirements — the installer

Numbered across the three repos since the repo split of 2026-12-17 (req 230): a number is never used twice, and a new requirement takes the highest number in all three + 1. Here: 19–29, 70–73, 117–158, 160–164, 167, 190, 192–199, 201–203, 205–218, 220, 225, 228, 231–232. The others:
- selfprivacy-tests/requirements.md: 1–18, 30–51, 65–66, 77–92, 98–116, 159, 189, 191, 204, 219, 221, 223–224, 226–227
- dev-dashboard/requirements.md: 52–64, 67–69, 74–76, 93–97, 165–166, 168–188, 200, 222, 229–230
- dev-dashboard/flow_requirements.md: the setup diagram's (FR#)

A requirement is in the repo whose purpose it serves; the code of the engine every run goes through (the gates, a run's record) is the installer's dash, which the tests load as their engine.

## Network setups
*(Setup ids = the setup diagram's Install × Network views, `<method>-<net>` — renamed 2026-10-30, req 168. The old ids in brackets are still accepted as aliases.)*
19. `vm` (was `vm-local`): VirtualBox VM on the host (build-and-run.sh), no external wiring. The diagram's VM view has no Network toggle.
20. `cable-0a` (was `lan-setup-0a`): direct cable, router out of path, netboot install; cable later replugged into router R for its IP; no wifi config.
21. `cable-0b` (was `lan-setup-0b`): as cable-0a, plus a wifi config for the same router R.
22. `cable-0c` (was `lan-setup-0c`): as cable-0a, plus a wifi config for a different router (the diagram's Y).
23. `cable-0d` (was `lan-setup-0d`): direct-cable install; cable later removed; target runs wifi-only (wifi reaching the internet).
24. `wifi-0a` (was `lan-setup-1`): laptop on router R's wifi, target wired to R (requires R configured for netboot).
25. `wifi-0d` (was `lan-setup-2`): laptop and target both on router R's wifi (requires R configured for netboot).
26. `usb-0a`: installer USB → target internal disk (manual boot); target wired to router R for internet.
27. `usb-0d` (new; replaces `usb-0b`, which the diagram has no view for): as usb-0a, but the cable is removed — target runs wifi-only.
28. `usb-0c`: as usb-0a, plus a wifi config for a different router (the diagram's Y).
29. Use one diagram per setup family (direct-cable family, usb family) to avoid duplication, without altering any option.

## Setup availability (preflight)
70. At the start of a test, verify the specified setup is available, as far as it can be checked.
71. USB setups: a USB device is present (and empty, if emptiness is required).
72. Wifi setups: a wifi spec (SSID, plus credentials as needed) must be specified.
73. Verify the specified wifi is in range / yields internet only when that is possible without disturbing the current wifi connection (e.g. a scan confirms the SSID is in range; the PASSWORD can only be verified by associating, so it is tested only when a wifi radio is free — not the one in use — otherwise it is flagged as not-verified (orange warning); internet-through-it is not checked if that would require connecting).

## Install UX — verify the right target device
117. The harness helps you install to the RIGHT physical device, not just the right code. `dash find-target` discovers candidates — the netboot DHCP leases first (a device that booted into the installer), then a scan of every connected LAN incl. the direct-cable netboot subnet — shows each MAC+IP, and asks you to confirm the one matching the MAC shown on the target's own screen before printing the install command. The install itself stays MAC-locked (it finds/adopts the box only by the MAC you pass), so it can never silently talk to a different machine.

## Install UX — adapt to the target hardware
118. Installing to a DIFFERENT physical device adapts automatically: before writing anything, the install checks whether the deploy flake's disks (by stable id) exist on the target and, on a mismatch, retargets the disk layout (+ netboot MAC pin) from the target's real hardware — asking ONCE, up front, which disk to WIPE. A disko pinned to one machine's serials isn't portable; the install adapts instead of failing with a cryptic disko error.
119. The fine install setups are runnable ids: `install.cable-0a..0c` / `install.wifi-0a|0d` / `install.usb-0a|0d|0c` resolve to their Install method's installer (`install.cable` / `install.wifi` / `install.usb`) while recording the fine setup as the method; `install.vm` is the VM. A setup that leaves the target on wifi (cable-0b/0d/0c, wifi-0d, usb-0d/0c) requires a wifi spec (`--env WIFI_SSID=…`), verified in range by a non-disruptive scan (reqs 72–73) before anything is written.

## End-to-end flow (install a box → test it) + where secrets live
*(Visualised in the README: `docs/deployer.svg` = what the installer is made of + what you provide;
`docs/flow.svg` = the 3 steps below.)* *(Deleted 2026-12-17 with the other PlantUML diagrams of README.md / networks.md: the diagram site, flow.html, replaces them — flow_requirements.md FR1.)*

120. The whole flow is three steps; each prints what you feed the next:
   - **0. Get ready** — cable the device to this laptop, boot it in UEFI network mode (it shows its MAC),
     then start the address server: `sudo bash ~/netboot/start-netboot-server.sh` (leave it running).
   - **1. Find the device** — `./dash find-target` → prints the target's MAC + IP, e.g.
     `MAC 80:e8:2c:15:81:8b   IP 192.168.100.29`.
   - **2. Install** — paste the MAC + IP from step 1:
     ```
     ./dash run install.cable-0d --on cable-0d \
       --ip <IP-from-step-1> --key ~/.ssh/<your-key> \
       --env FLAKE=<path to selfprivacy-altnet-deployer> \
       --env MAC=<MAC-from-step-1> --env DOMAIN=<your-web-address e.g. selfprivacy.example.com> \
       --env WIFI_SSID=<your-wifi-name> --env WIFI_PSK=<your-wifi-password> \
       --env NETBOOT=auto --env TRANSPORT=none
     ```
     → it confirms which disk to WIPE `[y/N]`, installs, and prints `done` (auto-adapts disks + MAC to
     this device; see reqs 116/118).
   - **3. Test the running box** —
     ```
     ./dash run L3.connect.desktop --on cable-0d --reach portfwd --name buy --net https \
       --ip <box-IP> --key ~/.ssh/<your-key> --token <box-api-token>
     ```
     → `pass` (green) = it works; `fail` (red) → the log says why.
121. **Where sensitive data lives:** the wifi password, the box's API token, the TLS certificate and ssh
   keys are written only into the deployer's `state/` folder on this computer. `state/` is git-ignored and
   excluded from the mirror (`rsync --exclude state`), so it is never pushed/uploaded. To version it
   safely too, lock the whole folder with ONE passphrase — `age -p` over a tar of `state/` → one
   encrypted `state.age` (symmetric = post-quantum-adequate) that can go in a private repo.
   *Changed since:* reqs 190 / 192 / 193 / 210 / 220 — the USB-stick line writes nothing into `state/`: a fresh key in `~/.ssh` (and
   in KeePass with `--keepass`), the secrets asked or read from KeePass, the API token and the certificate made on the server;
   `state/` is the cable / wifi route's (`tools/e2e_install_native_ethernet.sh`). **Built 2026-12-18:** the lock itself,
   `selfprivacy-context/tools/lock_folder.sh lock --folder <FOLDER> --out <FILE.age>` (a tar through `age -p`; `list --in`, `unlock --in
   --into <EMPTY_FOLDER>`; never overwrites; an `--out` inside a public git repo is refused; its test `tools/test_lock_folder.py` types a
   made-up passphrase into a pseudo-terminal). **Not done yet (your passphrase):** running it, once for `state/` → `state.age` in the
   deployer repo, once for `~/selfprivacy-private/` → a file that leaves this laptop. *Asked 2026-11-13:* *round0 R1 has got worse … Neither has been
   rotated. Can you rotate them now? Why was it not encrypted? I thought that was one of the requirements.* Rotated 2026-11-13: a
   new API token in the deployer's seed and a new console-recovery password (its hash in the deployer's `host.nix`, the password in
   KeePass); both take effect on the next fresh install. Out of the public record 2026-12-09 (req 200). A USB-stick server makes its
   own API token (req 192) and trusts only its install's fresh key (req 190).

## Install UX — fill in the flake automatically
122. After `dash find-target` confirms a target, it resolves the last two blanks of the install command for you (via `tools/resolve_flake.sh`): the deploy FLAKE is auto-found (the sibling folder whose `flake.nix` declares `nixosConfigurations.box` — i.e. `selfprivacy-altnet-deployer`; a list to pick from, or a prompt, if there are zero or several), and the DOMAIN is suggested from that flake. It then asks which network setup to use (cable-0a/0b/0d/0c — how the box gets online after install), prompting for the wifi SSID + password (entered hidden) only when the chosen setup needs wifi, and prints the fully-filled command (wifi password masked) and offers to run it.

## Install UX — the flow ends with the next steps spelled out
123. When an install finishes, the installer prints a **NEXT STEPS** block so the operator never has to
   reconstruct them: (a) the exact **L3 integration-test command** that drives the app against this
   backend (`./dash run L3.connect.desktop --on <the setup just installed> --reach <reach> [--name <name>] --net …
   --ip … --key … --token "$(ssh … secrets.json …)"` — the reach of the chosen public method, and the token as a
   command that READS it, never its value: reqs 171, 176); (b) the **5 DNS A-records** to add
   (`api`/`cloud`/`git`/`matrix`/`meet`.<domain>) pointing at the box's LAN IP (home access) or the
   router's public IP (public access + forward :443); (c) a **concise on-box command**
   (`ping -c1 1.1.1.1 && hostname -I`) to find the box's IP + confirm internet, for when the host can't
   see it (e.g. a wifi setup — after power-cycle the box is on a different radio/MAC/network). On the live
   path (box already online) the DNS records and L3 command are printed with the real IP already filled in.
   The suggested `--on` reflects the fine setup actually installed (`dash` passes `SP_SETUP`).

## Guided post-install finish (reboot → online → DNS → verify)
124. After an install, the operator can be walked through the whole finish **interactively**
   (`tools/finish_box_setup.sh`, offered automatically at the end of an interactive install and
   runnable standalone later): (1) prompt to **reboot** the box (wifi-only: unplug the install cable);
   (2) **wait** until it is reachable over SSH again (by `--ip`, or found by `--mac`, or typed in from
   the console's `hostname -I`); (3) **confirm it booted the installed system** (secrets.json present,
   not the in-RAM installer); (4) **verify internet**; (5) **read the box's public IP** (and LAN IP);
   (6) print the **5 DNS A-records with that IP already filled in**; (7) ask **"did you enter them?"** and,
   on yes, **verify they actually resolve** to that IP — querying PUBLIC resolvers (1.1.1.1 / 8.8.8.8) so
   the laptop's cache or `/etc/hosts` can't mask the result. Each record is classified: ✓ matches the
   public IP, ⚠ resolves to the box's LAN/private IP (home-only, not reachable from outside), ✗ wrong IP
   or not propagated yet; a re-check loop handles propagation delay. On success it prints the ready L3
   integration-test command. All CLI args explicit; `--domain`/`--key` required. Fully non-interactive
   installs (CI/pipes) are unchanged — the guided finish is only offered when a terminal is present.
   **Placement preserves timing integrity:** under `dash` the install runs in a captured pipe, so `dash`
   launches the guided finish on the real terminal only AFTER the install record is written — the human's
   time inside it (incl. DNS-propagation waits) never counts toward the install's recorded `duration_s`,
   so a clean install is never mis-marked `slow`. A standalone run of the installer (`stdout` is a tty)
   offers it inline instead. The two paths are mutually exclusive (keyed on whether stdout is a terminal).

## HTTPS tunnels (public reachability without router access)
125. A box behind double-NAT or a third-party gateway (no inbound port-forward possible) can still be
   reached from the public internet by an **outbound tunnel the box dials itself** — nothing is forwarded
   IN. `tools/add-cloudflare.sh` wires this up over SSH, offered interactively at the end of an install
   (`e2e_install_native_ethernet.sh`) or run standalone later.
126. It asks **three things, with no silent defaults**: (1) *Do you already have a paid domain?* → it
   prints the exact DNS records to set; (2) *Do you want a free domain?* → a Cloudflare **quick** tunnel
   needs none (random `*.trycloudflare.com`), or register a free **custom** domain at `https://nic.eu.org`
   and pass it in; (3) *transport* = `cloudflare` (free), `ngrok` (free tier = random `*.ngrok-free.app`),
   or `router` (free but needs admin on every NAT hop).
127. **Cloudflare** transport: with no domain → an account-less **quick tunnel** fronting the
   `api.<box-domain>` vhost only (URL is temporary, changes on restart); with a `--domain` → a
   **headless named tunnel** — you create the tunnel in the Cloudflare dashboard on your laptop and paste
   its **connector token** (`--cf-tunnel-token`); the box only runs `cloudflared tunnel run --token …`,
   installed + started over SSH. The 5 public hostnames (api/cloud/git/matrix/meet) are added once in the
   dashboard (each auto-creates its DNS CNAME). **Nothing is ever typed on the box** — no on-box
   `cloudflared tunnel login`.
128. **ngrok** transport: installs ngrok on the box (unfree → `--impure`), takes the free authtoken, runs
   `ngrok http https://localhost:443` with the box's Host header; a custom domain is a paid ngrok feature
   (called out explicitly).
129. **router** transport: not automatable for arbitrary routers — it prints the port-forward
   (`TCP 443 → <box-lan>:443`) + the 5 A-records at the public IP, and defers DNS verification to
   `finish_box_setup.sh`.
130. Whatever the transport, the tunnel runs as a **persistent systemd unit** on the box (cloudflared/ngrok
   installed into root's nix profile = gc-rooted, survives reboot), and the script ends by printing the
   `./dash app` / `--dart-define=HTTPS_DOMAIN=…` command and the matching `./dash run L3.connect.desktop --on …
   --reach … --net …` line (or, over a one-hostname tunnel, the `./dash report` line), with the token as a
   command that reads it over SSH — never its value (reqs 171, 176). A route that did not come up (no tunnel
   URL, service not active, not publicly reachable, a human step needed under `SP_NONINTERACTIVE`) makes it
   exit non-zero, so a `reach.*` run is never recorded as a pass: under `SP_NONINTERACTIVE` every route must
   answer `https://<host>/api/version` from the public internet (the install verifier's check) — onion: tor
   active with a published hostname — and a missing value (`need`) aborts instead of continuing empty.
131. All CLI args explicit; `--key`/`--ip` required; a non-interactive run must pass every choice
   (`--method`, `--domain-kind`, …) or fail fast — the same command reproduces the same setup for anyone.
   Preflight refuses to run unless the box is reachable **and** is the installed system (`secrets.json`
   present), not the in-RAM installer.
132. The public-access choice is made **up-front**, at the "your web address" prompt in
   `resolve_flake.sh` (right after the device is connected) — because the chosen method **decides the
   domain**, and the domain is baked into the box at deploy time (vhost routing + LE cert); asking it at
   the end would be too late. `add-cloudflare.sh --plan` asks the three questions with **no box needed**
   and hands back `DOMAIN` + method (`PUBLIC_METHOD` / `PUBLIC_DOMAIN_KIND` / `PUBLIC_CF_NAMED`) as
   `KEY=VALUE` on stdout; those flow via `--env` into the install and drive the end-of-install apply, so
   the domain is never asked twice and a Cloudflare **custom** domain is consistent end-to-end. A quick
   tunnel / free-ngrok / none keep the flake's **default** domain baked in — their public URL is decided
   post-install (random `*.trycloudflare.com` / `*.ngrok-free.app`).
133. The public-access apply is **embedded** and runs **entirely over SSH** — the operator never opens a
   shell on the box. When a method was chosen up-front, `finish_box_setup.sh` (which already rebooted the
   box, brought it online and discovered its IP) runs `add-cloudflare.sh` as its final **step 8** with
   that IP; `dash` and `e2e_install_native_ethernet.sh` forward `--public-method` / `--public-cf-named`
   to it. So `dash find-target` → install → finish → tunnel is one unbroken flow with **zero manual box
   interaction**; the only human step for a named tunnel is pasting a Cloudflare token on the laptop.
134. **Pinggy** transport (`--method pinggy`): an **SSH-based** tunnel the box dials out over `ssh -p 443
   -R0:localhost:443 … a.pinggy.io` — **nothing to install** (ssh is already on the box), run as a
   persistent systemd unit. Free tier = random `*.pinggy.link` with ~60-min sessions; a `--pinggy-token`
   (pinggy.io account) makes it persistent + custom. Caveat logged: SelfPrivacy vhosts are Host-routed on
   :443, so a Host-header rewrite may be needed for the api vhost.
135. **LocalTunnel** transport (`--method localtunnel`): installs `nodePackages.localtunnel` (`lt`) into
   the box's nix profile and runs `lt --port 443 --local-https --allow-invalid-cert --host
   https://localtunnel.me [--subdomain <prefix>]` as a systemd unit → `https://<prefix>.loca.lt`. Caveats
   logged: loca.lt shows a one-time browser interstitial (API/app clients send `Bypass-Tunnel-Reminder:
   true`), and it fronts ONE endpoint (Host-routed cloud/git/… need separate tunnels).
136. **Free-domain source** is a menu (`--domain-source`): **`eu-org`** (nic.eu.org — a real DELEGABLE
   domain whose NS point to Cloudflare; works with a Cloudflare tunnel AND the router method, but SLOW
   manual approval), **`duckdns`** / **`afraid`** (instant, but A/TXT only — **router method only**, they
   can't host a Cloudflare tunnel's CNAME/NS), or **`other`**. The menu states these limits honestly and
   steers tunnel users to `eu-org`. DuckDNS, when chosen for the router method, prints its dynamic-DNS
   updater line (it maps a name to YOUR public IP — still needs :443 forwarded).
137. **Direct IPv6** transport (`--method ipv6`): the only route that is reliable + no-port-forward AND
   **decentralised** (no relay) — because IPv6 has no NAT to traverse. It reads the box's global IPv6
   (`2000::/3`), fails fast with a clear message if the ISP is IPv4-only/CGNAT, and publishes an **AAAA**
   record for the chosen domain — for a `*.duckdns.org` domain with `--duckdns-token` it installs a
   persistent on-box updater (`duckdns-aaaa-sp`) that keeps the AAAA on the box's current IPv6 across
   reboots/prefix-changes; otherwise it prints the AAAA to set. The box's own Let's Encrypt provisions
   the cert. Caveat logged: visitors must also have IPv6. The route map lives in `docs/tunneling.puml`
   (rendered `docs/tunneling.svg`, referenced from `networks.md` → Tunneling) with the A–E scoring. *(Deleted 2026-12-17 with the other PlantUML diagrams of README.md / networks.md: the diagram site, flow.html, replaces them — flow_requirements.md FR1.)*
138. **Public vs private IP must ALWAYS be explicit** — in every operator-facing message AND in the
   code/comments. Any IP (or a command that yields one) is labelled either **LAN / private** (to connect
   to the box over the local network — `hostname -I` → 192.168.x.x) or **public** (reachable from
   anywhere, for DNS records / port-forward — `curl -s https://api.ipify.org` for IPv4, or
   `ip -6 addr show scope global` for the public IPv6). Never ask for or print "the IP" unqualified.
   Concretely: `finish_box_setup.sh` steps 1–2 ask for the box's **LAN IP** (only to SSH in) and read the
   **public** IP themselves at step 5; DNS-record prompts state LAN (home-only) vs public (from-anywhere);
   every `--ip` flag is the box's LAN/SSH address, never a public one.
139. **Tailscale Funnel** transport (`--method tailscale`): the recommended FREE way to reach the box
   from any IPv4 visitor behind an uncontrolled router (CGNAT/double-NAT) without IPv6 or port-forward.
   Installs tailscale on the box, runs `tailscaled --tun=userspace-networking` (no kernel TUN) as a
   systemd unit, joins the tailnet with a one-time **auth key** (generated in the admin console — nothing
   typed on the box), and `tailscale funnel https+insecure://localhost:443` → a **stable**
   `https://<host>.<tailnet>.ts.net` with a valid cert. One-time admin-console prerequisites (HTTPS certs
   + the `funnel` node attribute) are printed if Funnel isn't live. It's ONE hostname → the app connects
   at the apex (`HTTPS_APEX`); the full api./cloud./… suite still needs a real domain + CF tunnel/forward.
140. **IPv6 autodetect runs on the box's FINAL network, not the install path.** IPv6 is a property of the
   network the box ends up on — which for `cable-0c/0d` / usb variants can be a different wifi/router
   than the install cable or the laptop — so a pre-install check is meaningless. `tools/net_lib.sh`
   `box_global_ipv6` probes the box (post-reboot, in `finish_box_setup` step 4b) for a global-unicast
   (`2000::/3`) address with working v6 egress on ANY interface, and says to re-run if the box later moves.
141. **The box's domain is an install PARAMETER, never a hardcoded personal domain.** The deploy flake
   reads `./domain.local` (tracked, generic default `selfprivacy.box`); the installer dirty-overwrites it
   per deploy and restores the generic default afterwards, so a real/personal domain only ever enters as a
   chosen value and never lands in the committed codebase. Cert source (`cert-source.local`) defaults to
   `selfsigned` (any domain / tunnel), `external-le` when a real LE cert for the domain is injected.

## Robust prompts & tunnel apply (hardened 2026-10-09)
142. **Every interactive question validates its answer and re-asks until it's valid — it NEVER quits or
   silently defaults on a bad answer.** A single typo must never drop the whole flow (losing all prior
   answers). Only an explicit `n`/blank cancels where cancelling is meaningful; no-TTY / non-interactive
   runs fail fast naming the exact flag to pass, instead of looping forever. Enforced across: the
   `dash find-target` target pick + confirm; `resolve_flake.sh` (flake / network-setup / wifi SSID+PSK /
   run-now); `add-cloudflare.sh` `run_wizard` AND the flag-fallback (`need()` re-asks until non-empty;
   `ask_choice` re-asks fixed choices; domains validated via `is_domain`); `finish_box_setup.sh` (box LAN
   IP validates four octets 0-255; the "added the records?"/"re-check?" gates via a `yesno` helper); the
   `dash` "Finish setup now? [Y/n]" gate (an IP typed there re-asks with a hint, is not read as "no");
   `make_keepass_db.sh` master-password (re-ask until non-empty + matching); `e2e_install_usb.sh`
   device-path confirm (mismatch re-asks; blank aborts — it's a destructive erase, exact match required).
143. **The Tailscale auth-key step is self-explanatory and self-verifying.** The prompt prints
   step-by-step instructions (open the admin console, sign up if needed, Generate auth key, copy, paste),
   rejects anything not starting `tskey-`, and VERIFIES the key the only way possible — by joining and
   checking the box reaches `Running` — re-asking in place on failure. Keys are SINGLE-USE: a fresh key
   is needed for every setup (tick **Reusable** for several boxes). A rejected key is distinguished from a
   connectivity problem using the real `tailscale up` output, pointing at `journalctl -u tailscaled-sp`.
144. **When a step can't be reliably automated, the script captures the EXACT action and walks the
   operator through it — it never fails vaguely.** Enabling Tailscale Funnel is a one-time, browser-only,
   tailnet-owner consent: the script captures the exact pre-filled `https://login.tailscale.com/f/funnel?
   node=…` URL that `tailscale funnel` prints, shows click-by-click steps, waits, and retries until Funnel
   actually serves. Blocking remote commands (`funnel --bg`, `up`) are `timeout`-capped so a prompt can
   never hang the flow.
145. **On-box services are installed the NixOS-correct way.** `/etc/systemd/system` is a read-only
   Nix-store symlink, so imperative tunnel units are written to the writable `/run/systemd/system` and
   `systemctl start`-ed (not `enable`-d). Caveat logged: `/run` is cleared on reboot, so re-run the apply
   after a box reboot; true reboot-persistence would bake the unit into the deploy flake.
146. **Re-running an apply is idempotent and non-destructive.** The Tailscale apply authenticates only
   when the box isn't already on the tailnet — it polls `BackendState` after the (re)started daemon
   reconnects (absorbing the race), never passes `--reset`, so it never logs the box out or spawns
   duplicate nodes (`selfprivacy-1`, `-2`, …). `tailscale status --json` is parsed whitespace-tolerantly
   (`"Key": "val"` has a space after the colon — a naive `":"` matcher silently never matches).
147. **Every operator-facing command states WHICH DEVICE to run it on and is copy-paste-runnable.**
   Commands that SSH into the box say "on THIS laptop" (never on the box); the printed Flutter command
   includes `cd <…/selfprivacy.org.app> &&` so it runs from the app's own project root (where
   `pubspec.yaml` is), not from `dev-dashboard`.
148. **Single-hostname tunnels expose the API/app endpoint ONLY — set that expectation explicitly.**
   tailscale / cloudflare-quick / ngrok-free / pinggy / localtunnel each give ONE public hostname.
   Opening it in a browser shows the box's default nginx page at `/` and GraphiQL at `/graphql` — there
   is NO web login page; the server is managed from the SelfPrivacy app (point it at the host with
   `HTTPS_APEX=1`). The browser login frontends (`api.<domain>` → `/user`, Nextcloud `cloud.`, Forgejo
   `git.`, …) are name-based nginx vhosts; a single hostname reaches the API vhost only if the Host header
   matches `api.<domain>`, and **Tailscale Funnel cannot rewrite the Host header** (unlike ngrok /
   cf-quick `--host-header`), so over Funnel only `/graphql` (which the default server also serves) is
   reached and the app works while the browser frontends do not. Full browser / 5-subdomain access needs
   a real domain + a Cloudflare NAMED tunnel (or router port-forward / direct IPv6). **Open TODO:** make
   the SelfPrivacy API nginx the `default_server` on the box so the funnel host reaches the API vhost in a
   browser too (deployer-module change + box rebuild).

## North-star objective & reachability wait
149. **NORTH STAR: the whole `find-target` → install → finish → public-access flow must work end-to-end
   for a NON-TECHNICAL user ("grandma") on a random laptop and random home network, with ZERO manual
   device fixing.** This is the point of the project — not getting one SelfPrivacy box up, but perfecting
   the SCRIPTS so anyone can. Every rough edge hit while testing is a bug to fix **in the script** (wizard
   / deployer / apply), never a one-off patch typed on the box by hand. The operator — human OR AI — must
   not SSH into the box to make it work; if something only works after hand-fixing the device, the script
   is not done. Success = the user runs the printed commands only, answers plain-language questions, waits,
   and ends with a working public URL + the app connecting — understanding none of the internals. A
   developer re-installing repeatedly is a tester, not the target user; artifacts that only appear from
   repeated re-installs (e.g. duplicate tunnel identities) must be handled by the script, not blamed on
   the user.
150. **The apply WAITS until the box is actually reachable from the public internet, with visible
   progress — it never stops at "serving on the box".** Serving locally ≠ publicly reachable: tunnel
   providers (Tailscale Funnel, Cloudflare, …) publish public DNS for a NEW name minutes after it is
   enabled. `add-cloudflare.sh` `wait_reachable()` polls the public URL FROM THE LAPTOP (which uses public
   DNS, unlike the box's MagicDNS) until it responds — printing progress — up to a generous ceiling
   (`SP_REACH_TIMEOUT`, default 600s), and only THEN presents the app command. Each attempt is shown as a
   numbered check with elapsed time and a PLAIN reason derived from curl's exit code (6 = "address not
   published yet (DNS)", 7 = "not accepting connections", 28 = "timed out", 35/60 = "TLS/cert warming up",
   22 = "HTTP error") so the user sees it is actively doing something. Polling uses a GENTLE backoff
   (10→30s) — ~20 checks over 10 min, not 40 — to avoid hammering DNS / the tunnel provider and tripping
   rate limits. On timeout it explains in plain language and names the single likely cause (leftover
   duplicate nodes from repeated re-installs — a testing artifact, not something a one-time setup hits).
   The non-technical user just waits; they never debug DNS, delete nodes, or re-run by hand. (Applies to
   every single-hostname tunnel method, not only tailscale.)

## Known limitation (single-hostname tunnels)
151. **Live GraphQL subscriptions (WebSocket) don't work through a single-hostname tunnel yet — but
   queries do, and this is NOT a find-target bug.** Over Tailscale Funnel (and the other one-name
   tunnels) HTTP POST `/graphql` works, so the app connects and all one-shot data loads (domain, DNS,
   disk, service list). The app's live views (Services/Jobs/Logs) open `wss://<apex>/graphql` and fail
   with HTTP 400 "not upgraded to websocket". Same family as req 148: the funnel forwards `Host: *.ts.net`
   which doesn't reach the `api.<domain>` vhost carrying the websocket-upgrade proxy config, and the WS
   upgrade over the tunnel isn't negotiated. (Not reproducible with curl — curl negotiates the upgrade
   differently and gets 200 GraphiQL — so the precise failure point is unconfirmed.) The box API serves
   subscriptions fine on the LAN / `api.` vhost; this is a SelfPrivacy-stack/deployer gap, not the
   find-target flow. Candidate fix (deployer, needs redeploy + a real WS-client test): make the API vhost
   the `default_server` WITH the `Upgrade`/`Connection` headers so any Host — incl. the funnel apex —
   gets full API incl. subscriptions.
   **RESOLVED (root cause was NOT missing config):** the onion/default vhost's `/graphql` ALREADY has
   `proxyWebsockets = true` in `selfprivacy-tor-core.nix` (commit a93945a). The box lacked it because the
   deployer's `spbackend` `path:` input in `flake.lock` was **stale** (pinned pre-a93945a content) — so
   every reinstall deployed the old backend. Re-locking `spbackend` fixed it; `nix eval` confirms
   `virtualHosts.onion.locations."/graphql".proxyWebsockets == true`, so the Funnel apex now serves
   subscriptions. Tailscale was never the limitation. See req 152.
152. **A `path:` flake input must never silently deploy STALE source.** The deployer pins the Manager
   backend (`spbackend`) as a `path:` input; its `flake.lock` narHash does NOT auto-update when the
   backend changes, so committed backend fixes (e.g. the onion `/graphql` websocket upgrade) never reached
   the box until the lock was manually re-locked — a silent reproducibility hole that invalidated testing.
   Requirement: before an install/deploy, the deployer's `spbackend` (and any `path:` input) lock must be
   verified fresh against the current committed source — re-lock, or GATE like req 40/41 does for
   selfprivacy-api (fail/warn when `flake.lock` ≠ the checkout). A deploy must reflect the committed source,
   not a stale pin.

## Deploy-config completeness & explicit launch
153. **The deploy seed must provide EVERY `userdata.json` key the API resolvers read.** A missing key is
   a direct `KeyError` in a Strawberry resolver → the query returns `data: null` → the app's screen
   skeleton-loads forever (looks like "won't load", not an error). Concretely: `get_system_domain_info`
   (`selfprivacy_api/.../system.py`) reads `user_data["domain"|"hostname"|"dns"]["provider"]`; the seed
   (`secrets-seed.nix`) omitted `hostname` → `KeyError('hostname')` → the Domain&DNS "required DNS records"
   screen hung on skeletons. Fix = seed `hostname` (domain's first label). GENERAL rule: userdata
   completeness is part of deploy correctness; after install, smoke-test the key app queries
   (`system.domainInfo`, `services.allServices`, …) return non-null so a missing field can't silently hang
   the UI.
154. **`./dash app` requires every launch value EXPLICITLY — no cache, no auto-resolve (reinforces req 2).**
   It launches the Flutter app against the box's PUBLIC url (works from anywhere — the app reaches the box
   over the tunnel, not the LAN). Mandatory: `--domain`, `--token`, and `--apex`|`--no-apex`. It must NOT
   cache the target to a state file, must NOT SSH the box to auto-resolve the url/token, must NOT reuse a
   prior value — so the printed command is fully reproducible and can't silently hit a stale target (the
   `selfprivacy-5` vs `-6` trap). Auto-finding the local Flutter checkout dir (a derived local path) is OK.
   *Changed since (2026-12-17, verify item 55):* `--token` may be left out: `./dash app` / `./dash apk` then ask the token hidden
   (`app_token`) — the matrix's not-wired cells show `./dash app --domain <HOST> --apex`; `--token "$TOKEN"` (an install's end, req
   217) still works, and an empty one is refused.

## Tailscale account & credentials
155. **The Tailscale credential is an EXPLICIT input and the resulting domain is an OUTPUT — neither is
   ever a stored default.** (The auth-key prompt / sign-up / verify flow itself is req 143; this requirement
   only adds the input/output discipline.) The credential is a single-use **auth key** (`tskey-auth-…`),
   supplied explicitly (`--tailscale-authkey` or the interactive prompt), never baked in or defaulted; a
   fresh key is generated per install (req 143), exactly as a new user would. (No OAuth client / ACL-tag
   path — it adds setup a first-time user shouldn't face, and its only advantage was non-expiry for
   persistence, which the project does not do.) The resulting `<hostname>.<tailnet>.ts.net` is an OUTPUT
   discovered AFTER the node joins — printed, then passed explicitly to `./dash app --domain` — not a value
   the script stores, caches, or auto-reuses (reinforces req 2 / 154).
156. **No identity reuse or persistence — every install is a clean new-user install; node cleanup is a
   TESTER-only step run OUTSIDE the install flow, never a default install behaviour.** The project does not
   persist, reuse, or seed the Tailscale identity (no `--reuse`, no stored `tailscaled.state`, no stored
   credentials): each install reproduces exactly what a brand-new user goes through. A genuine new user has
   ZERO prior nodes, so node deletion is NOT part of their flow — only a developer re-installing repeatedly
   accumulates stale `selfprivacy*` nodes (a testing artifact, req 149). Before a re-test the tester deletes
   ALL stale `selfprivacy*` nodes (at least the one holding the clean base name) in the Tailscale admin
   console (login.tailscale.com/admin/machines) so the `selfprivacy` name is free. This MUST NOT be folded
   into the default install flow: the install must stay runnable with only an auth key, but node deletion
   needs a higher-privilege Tailscale **API key** that new users do not have — and a "default, no-arg" reset
   could only work by STORING that key, reintroducing the exact stored-default trap this discipline avoids.
   If the tester automates the cleanup it is a SEPARATE command taking the API key EXPLICITLY every run
   (never stored), run before the install, so the flow a new user experiences is byte-for-byte unchanged.
   Rationale: persisting/reusing credentials or state would (a) stop reproducing the new-user experience,
   (b) hide that new users do NOT have those credentials, and (c) bake in defaults for values that must
   remain variables.

## Tailscale pre-continue checks (block + guide, never auto-fix)
157. **The install VERIFIES the box got the clean `selfprivacy` name and BLOCKS with instructions until it
   does — it detects and guides, but never deletes nodes itself.** As soon as it can (right after
   `tailscale up` — the earliest the box has tailnet visibility without an API key), the script reads the
   box's assigned name from `tailscale status --json`. If the name carries a `-N` suffix
   (`selfprivacy-3`, …), a stale/dead node still owns the base name: the script PAUSES, prints
   `login.tailscale.com/admin/machines`, and tells the operator to delete ALL `selfprivacy*` nodes
   (including the just-created `selfprivacy-N`), then re-checks — looping (re-run `tailscale up` with a fresh
   single-use key, req 143) until the box registers as the clean `selfprivacy`, then continues. A genuine
   new user's account is empty, so this never triggers for them (invisible); only a repeat-installing tester
   hits it. The install only DETECTS and GUIDES the manual deletion — it never deletes (deletion needs a
   higher-privilege API key new users lack, and stays a manual browser step, req 156).
158. **The install VERIFIES Tailscale Funnel + HTTPS are enabled for the tailnet and BLOCKS with
   instructions until they are.** Funnel requires two one-time, tailnet-owner, browser-only settings (HTTPS
   certificates + the `funnel` node attribute) that a brand-new account lacks. If Funnel isn't live, the
   script PAUSES, shows the exact pre-filled `login.tailscale.com/f/funnel?node=…` URL it captured, tells the
   operator to enable HTTPS + Funnel, and re-checks — looping until Funnel actually serves, and only THEN
   prints the public URL. (Reinforces reqs 139/144; stated here explicitly as a gating check with the same
   detect → pause → re-check pattern as req 157.)

## DOMAIN, DNS & Services fixing with TAILSCALE
160. **On a Tailscale (single-hostname tunnel) setup the app's Domain tile MUST SHOW THE DOMAIN — a real
   value, never a grayed-out / skeleton box — even though DNS management is Not-Applicable
   (`DnsProvider.NONE`).** For this instance/user the shown domain must be the live funnel URL
   **`https://selfprivacy.<tailnet>.ts.net`** (e.g. `https://selfprivacy.tail-example.ts.net`). "No DNS
   provider to manage" must degrade to "nothing to configure here", NOT to a blank/greyed Domain box.
161. **On the Domain & DNS screen (Providers → Domain and DNS) the per-service required-DNS-records
   section — the `Services` / `Emails` / `Other` categories under "Type 'A' records required for each
   service" — MUST RENDER, never skeleton-load forever.** For a tunnel / provider-NONE setup
   `requiredDnsRecords` is `[]` (nothing to create), so this section must resolve to an empty / "no records
   needed" state, NOT perpetual loading placeholders. (CONFIRMED via screenshot 2026-10-11: the domain
   header shows the funnel URL `selfprivacy.<tailnet>.ts.net` and "Records are OK" renders — req 160 met —
   but this required-records list is stuck on grey skeleton bars. handover13's "app needs NO change" claim
   was wrong for this section. The left-nav **Services** tab, driven by `services.allServices`, loads fine;
   this is specifically the Domain & DNS records list when there are zero required records.)
162. **Both outcomes MUST BE CONFIRMED VISUALLY** — a screenshot of the running app showing (a) the domain
   and (b) the services list populated. **Logs / backend GraphQL probes are NOT sufficient evidence** —
   they have produced false positives. A "pass" requires the pixels, not just a 200 from `/graphql`. If a
   failure is only tunnel-propagation latency (the public `.ts.net` address not live yet), say so
   explicitly and distinguish it from an app/backend bug.
163. **The app connects over a single-hostname tunnel on an IPv4-only client — and it DOES, no fix
   needed.** Tailscale Funnel publishes BOTH AAAA (IPv6) + A (IPv4). VERIFIED 2026-10-11 with a standalone
   Dart test: the default `HttpClient` returns **HTTP 200 in ~700ms** when AAAA+A both resolve on this
   IPv4-only laptop — it falls back from the unreachable IPv6 to the working IPv4 by itself. **Correction of
   an earlier wrong diagnosis in this file's history:** the original "Network is unreachable (errno 101) /
   Domain grayed / lists spin" was because the **funnel was not publicly live yet** (propagation —
   `wait_reachable` was still timing out; reqs 150/162), NOT an app fallback failure. An attempted
   `connectionFactory` IPv4-forcing change was tried and **REVERTED** — a Dart test proved it broke TLS
   (HttpClient does NOT do the TLS/SNI upgrade on a connectionFactory socket). The `/etc/hosts` IPv4 pin
   used while chasing this was unnecessary and removed. **Lesson: reproduce + confirm the root cause before
   writing the fix** (reinforces req 162: evidence, not assumptions).

## Public-reachability: recommended default vs expert choice
164. **Default (non-expert) public reachability = the ONE proven, zero-config, always-works path (Tailscale
   Funnel); `--expert-mode` exposes the full method menu.** A non-technical user must not face an 8-way
   choice. `add-cloudflare.sh` defaults to recommending **Tailscale Funnel** — it needs NO autodetection
   because it works on ANY network (CGNAT / double-NAT / a router you don't control) with only outbound
   internet. `--expert-mode` shows the full list (cloudflare/tailscale/ipv6/ngrok/pinggy/localtunnel/router/
   none). **Why a full auto-pick of "the best path" is NOT possible up front:** the method is chosen BEFORE
   the box exists (req 132), so a box's public IPv6 (the `ipv6`+DuckDNS path) is only knowable post-install
   (req 140), and true inbound :443 reachability (the `router` path) can't be tested from behind the NAT
   without an EXTERNAL probe. So those can't be reliably recommended up front. For now the only OTHER proven
   path, **ipv6+DuckDNS**, is SURFACED (not auto-picked) when the operator's own machine has IPv6. Future
   enhancement: post-install, detect the box's IPv6 (req 140 already probes it) and OFFER switching to the
   decentralised ipv6+DuckDNS path. The `--expert-mode` flag currently lives on `add-cloudflare.sh`; thread
   it through `resolve_flake.sh`/`dash` so an expert can choose during `find-target` too (follow-up).

## IPv6 must be verified on the TARGET, not assumed from the host
167. **An IPv6-requiring method must be verified against the target's ACTUAL network — up-front AND
   post-boot — never assumed from the host's IPv6.** The `[0b]` host-IPv6 detection is only a HINT: the host
   may be on a different network than the box's final one (`cable-0c` = other wifi, `0d` = wifi-only).
   (a) **Up-front:** if an IPv6-only method (direct-IPv6 / DuckDNS+IPv6) is chosen AND `[Q2]` places the
   target on a DIFFERENT network than this host, PROMPT **"ARE YOU SURE THE TARGET WILL ALSO HAVE IPV6?"**
   before installing. (b) **Post-boot (regardless of that answer):** after the box reboots onto its final
   network with internet, it SELF-VERIFIES a global IPv6 (`net_lib.sh box_global_ipv6`, req 140); if an
   IPv6-requiring method was chosen but no global IPv6 is present, it prints a clear **"NO IPV6"** error —
   not a silent failure and not a generic "unreachable". Extends req 137 (the `ipv6` method already
   fails-fast when the box lacks v6) with the explicit host≠target warning + the named NO-IPV6 post-boot
   error. (Script wiring of the prompt + the named error is a follow-up; the detection already exists.)

## Test matrix layout — one view at a time, like the diagram (2026-11-04)
190. **An install asks a new user only for what is theirs; everything else is derived, offered or discovered — and printed and
   recorded in full.** (User, on the port-forward DuckDNS story's install line: *how can grandma have an ssh key … think again
   about what is really required and what can be a default … fill them in as default for transparency, but don't let the user
   guess; `--domain`, not `--env DOMAIN=`; `--to-usb <path>` with a simple overview — and the other USB sticks too, against
   confirmation bias; the logging stores the full command; fresh credentials every fresh install; reproducible from any device:
   never local resources, the flake from the public repo.*) The USB-stick install line is
   `./dash run install --to-usb <path> --domain <domain>` (`--wifi <SSID>` → usb-0d; `--on usb-0c --wifi <SSID>` for the
   two-router case). `--domain` replaces `--env DOMAIN=` for every install: checked (syntax; a DuckDNS name must exist in DNS —
   it is claimed on duckdns.org first; a bought domain that does not resolve yet is a warning), and the transport is then https
   unless `--env TRANSPORT=` says otherwise. `--to-usb` takes the path the stick is opened at (or its /dev path), resolves it to
   the drive — also a stick formatted whole (no partition table: the filesystem on /dev/sdX itself), the path as a `file://` link
   (`%20` for a space), `~/…` or with a trailing slash; a refusal says why (no such folder / a folder on this computer's own disk /
   not a drive) —, refuses one that holds this computer's system or is not removable, shows an overview — make, total size, free space,
   path — of that drive AND of every other removable drive (marked NOT chosen), and asks you to type ERASE (three tries, blank
   aborts, req 142 / 216; without a terminal `--env USB_CONFIRMED=/dev/sdX` stands in for the answer; *as it is, accepted 2026-12-17 —
   first asked: confirm the stick by its name*). The setup is
   derived (usb-0a; usb-0d with `--wifi`; `--on` may agree, never contradict). Every install gets a FRESH key pair
   (`~/.ssh/selfprivacy-<domain>-<YYYYMMDD-HHMM>_ed25519`, unless `--key` names one); its public half is put INTO the installer
   image (xorriso, `/sp/authorized_keys`), and the backend's `nixos/sp-install-key.nix` makes the live installer and the installed
   server trust that key only — no password or empty-password login over SSH any more (the plain ISO's root-without-password
   stays for the console). The image and the pins the box is stamped with come from the PUBLIC repo (`ISO_FLAKE` =
   `github:selfprivacy-over-alternative-nets/selfprivacy-installer?dir=backend#packages.x86_64-linux.default`; the lock is read
   with `nix flake metadata`), never from a checkout on this computer. The box's IP and MAC are no longer typed: after the boot
   the chain finds the one host on the LAN that accepts this install's key and reports `[dash-found] IP=… MAC=…`, which dash
   records (`found`). Before anything runs, dash prints the command with every value written out (`ran as …`) and stores it with
   the run (`cmd_full`, secrets redacted; the matrix shows it in the run's detail), so the written command stays the whole truth
   (reqs 1, 2, 6): what is derived is visible, never guessed. Tests without a stick or a box: `python3 tools/test_install_args.py
   ./dash` (lsblk, DNS, ssh-keygen and the terminal stood in for) and `bash tools/test_install_lib.sh <iso>` (the re-mastered image
   keeps its boot images; the read-back verify; discovery by key; the pins from a lock and from git). Verified in VirtualBox
   (2026-11-12): the rebuilt installer image, re-mastered with a throwaway key, boots and 31 s later accepts that key and refuses
   the password-less root login the plain image still allows (same image without the key: the service is skipped, nothing
   changes); the installed-system half by `nix eval` with and without the key file. Found on the way: an ssh agent offering its
   other keys first got cut off by the key-only server (MaxAuthTries), so every SSH call that names a key now passes
   `IdentitiesOnly=yes` (dash `_ssh_base`, the chains, add-cloudflare.sh, finish_box_setup.sh, retarget_device.sh, the verify).
   Not verified on hardware: a complete fresh USB install (the cardinal rule). The backend's key module lives on this checkout
   until it is pushed; the public-repo image carries it only from then on.
   *(2026-12-04, the user, on giving the stick's folder: "normal users just go to the usb drive, open its root folder, then copy that
   path" — a stick formatted whole, without a partition table, was refused until then.)* *Changed by req 216:* on an install line
   the `ran as …` line, the new key's line, Tor's and the disk rule's go to the run's log; the record keeps `cmd_full` as before.
   *Changed since:* the key module is on
   the public repo's main (c2d3219, req 192); complete USB-stick installs on hardware passed 2026-12-04…12-11 (req 193).
   *(2026-11-11, the user: I understand for different constructions different basic commands should be shown in the diagram — built
   as FR152's `cmdWhen`, one line per Install × Network view.)* *Changed by req 231 (verify item 58):* the no-key / no-MAC /
   public-flake rule now holds for the LAN-cable and wifi lines too — `./dash run install --over-cable <NETWORK_PORT> --domain …` and
   `./dash run install --over-wifi <WIFI_PORT> --domain …` start the stick's own installer over the network, with a fresh key pair and
   the public repo's image; nothing on them is an address, a MAC, a key or a local path, and the wifi's password is asked hidden.

192. **A run's secrets are asked, never typed on a command line; a USB-stick install makes the server reachable in the same run.**
   (User, 2026-12-04, on step 2 of `flow.html#setup-map;method=usb;net=0a;reach=cloudflare;name=buy;scenario=first`: *what do I run to
   install to the USB stick — the installer should prompt me for the credentials it needs; give me the command that can be copied in
   that step's box.*) **Asked:** a catalog entry lists the secrets it needs in **`asks`** (`env`, `what`, `why`, `prompt`, `check`).
   `dash run` asks each one that `--env` did not give **hidden** on the terminal (getpass) before anything runs, checks its shape (a wrong
   paste re-asks, blank aborts — req 142; no terminal → refused, with why) and hands it to the chain **in its environment only**: never on
   a command line (shell history, the process list), never printed (its length only), never in the record, the log or the transcript
   (`run_entry` redacts the asked values and anything shaped like `eyJ…`; `redact_cmdline` too). `--env NAME=…` still gives one for
   automation — checked and redacted the same way. First user: `reach.cloudflare-buy` asks **`CF_TUNNEL_TOKEN`**, checked by
   `cf_tunnel_token` (base64 of a JSON object with the account, the tunnel and its secret — `a`, `t`, `s`; the whole install command
   Cloudflare shows is cut down to its `eyJ…` word; a JWT with dots, a cut-off paste and other JSON are refused). Its content is never
   printed: `a` is the Cloudflare account's ID. The catalog's command and template no longer carry the token (`tools/add-cloudflare.sh`
   reads `CF_TUNNEL_TOKEN` from its environment, and asks it hidden when run by hand). *(Changed by req 206: what is asked is ONE
   Cloudflare API token, `CF_API_TOKEN`, checked by `cf_apitoken`; dash makes the tunnel and fetches its token through the API.)*
   **`--reach R [--name N]` on a USB-stick install** (`./dash run install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> --reach
   cloudflare --name buy`): the route's secrets are asked right after the drive is confirmed — before the stick is written — and once the
   install passed and the chain reported the server's address (`[dash-found] IP=…`, the one host that accepts this install's key, on its
   own network), `reach.R-N` runs on that server with this install's key and domain, recorded as its own run with its written-out command
   (`./dash run reach.cloudflare-buy --on usb-0a --ip <found> --key <this install's key> --env DOMAIN=…`; the asked secret is not on it —
   dash asks it again). The install's chain never sees the route's secret *(changed by req 193: the stick carries it to the server, so
   the chain gets it)*; the guided finish (`tools/finish_box_setup.sh`, the A-records
   path) is skipped — the route does its part. A failed install, or no address reported, runs no route and prints the command to run.
   Refused on a cable / wifi install (the server moves to its own network after it, at an address the chain does not know): there the
   make-reachable command follows the install (`./dash run reach.cloudflare-buy --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY> --env
   DOMAIN=<YOUR_DOMAIN>`, the token asked).
   **The USB install's verify is on your home network** (`verify_install_native_ethernet.py --transport https-lan --domain … --lan-ip
   <found>`): the server answers for `api.<domain>` at its LAN address with a certificate made for `<domain>` — the proof the domain went
   into the install (a server built for another name fails: *the domain did not reach the install*) — and accepts its API token. Right after
   an install nothing public exists yet: proving the way in from the internet is the route's make-reachable step (req 130's `prove_public`).
   It was the public check before, which could not pass before any route existed.
   **Which secrets a setup needs** (Cloudflare + a bought domain, USB, cable into your router): only the tunnel token *(req 206: only
   a Cloudflare API token — the tunnel token is made from it)*. The domain is on the
   line (not secret); the SSH key is made fresh (req 190); the server makes its own API token and its own self-signed certificate
   (Cloudflare reaches it with *No TLS Verify*), so no certificate or DNS-API credential is needed; the Cloudflare account is used in the
   browser (FR162), never by dash. A server on wifi would also need the wifi password — the USB chain does not ask it yet (see below) *(req 193: asked, or read from KeePass)*.
   Tests: `python3 tools/test_install_args.py ./dash` (69 checks; req 192: the token's shape, the hidden ask, `--reach` on an install,
   the whole run with mocked runs: the install without the token and without the guided finish, the route on the found address, nothing
   printed, a failed install or no address → no route) and `python3 tools/test_verify_lan.py` (the LAN verify against a stand-in HTTPS
   server with a box-like self-signed certificate: the right domain passes; another name, a wrong token or no server fail).
   NOT verified (the cardinal rule): no USB install on hardware, no Cloudflare tunnel made by this command. **Gaps found doing this** —
   the USB route cannot give a working server yet: (1) the stick carries the backend flake, whose only HTTPS configuration is a VirtualBox
   guest built for `example.com` — `--domain` never reaches the installed server (the new LAN verify catches exactly that); (2) step 3 of the
   chain is a by-hand install on the target's screen; (3) *(resolved 2026-12-04: the public repo's `main` has `sp-install-key.nix` since c2d3219, so the image
   built from it trusts the install's key)*; (4) on wifi (usb-0d / usb-0c) the wifi password is never asked; (5) the usb-0c line is the usb-0d one (its `--on usb-0c` is
   missing from the catalog template). *(Gaps 1, 2, 4 and 5: resolved by req 193.)*

193. **The USB stick installs SelfPrivacy by itself, for your domain; nothing is typed on the server — everything it needs is on the stick.**
   (Handover 22 §2; user, 2026-12-04, three steers: *"why can't you just prepare the USB stick such that it does a complete installation
   with the pre-set data?"* — *"Assume I will not be able to type anything in the target device, especially not a 184 char long token by
   hand. So store all credentials on the usb"* — *"at best ask the user a password for the keepass database that contains all tokens
   required for the setup … Ensure all credentials are known a-priori and are stored onto the usb drive that are needed for the whole
   selfprivacy target device to come live."*) This replaces the chain's by-hand step 3 (req 192's gaps 1, 2, 4, 5).
   *Changed since:* the configuration is upstream's server layout (req 207: `nixos-install …#default`, the boot loader in
   `userdata.json`; `selfprivacy-https`, `sp-box.nix`, `boot-device` gone); the wait for the internet is a 3-minute countdown, then the
   server's own wifi menu (req 216, req 213); a Tor-only server is `--reach onion` (req 209, 214); real installs with both disk fixes
   below passed on the same computer on 2026-12-10 and 2026-12-11. **What rides on the stick** (as built since 2026-12-17 — the user
   asked for *all credentials* on it; before, only the tunnel token and the wifi did): the app's API token, the Cloudflare tunnel
   token, the wifi's name and password, the server's one-time Tailscale key and the server's Backblaze keys with the backups'
   encryption key — see **Every credential on the stick** below; the server uses each by itself at its first start. For the wifi the stick
   carries the name and password, not this computer's network settings: the server gets a WPA2-Personal connection (`key-mgmt=wpa-psk`,
   addresses by DHCP); a WPA3-only or a company's (802.1X) wifi is not joined from the stick — the wifi menu on the server's screen
   knows WPA3; else a cable.
   **The line** is still `./dash run install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> [--wifi <SSID>] [--reach cloudflare --name
   buy] [--disk only|ask|<serial number>] [--keepass <FILE.kdbx>]`. **Which disk:** `--disk only` (the default) erases the server's ONE
   internal disk after a 30-second countdown on its screen, with no question; with several internal disks it asks (*as it is, accepted
   2026-12-17 — Handover 22 §2 had you type which disk to erase*). Everything is asked on YOUR computer before the stick is written: the drive's
   name (req 190), then the secrets — each hidden (req 192), or **one password, the KeePass database's** (`--keepass`: asked once, handed
   to `keepassxc-cli` on its stdin, kept in memory only; a secret is read by its entry's title — an ask's `keepass`: *Cloudflare tunnel
   token*, *Wifi <SSID>*, the value as the entry's password, in any group, any case; a missing, doubled or wrong-shaped entry is said and
   that secret asked instead; `SP_KEEPASS_PASSWORD` answers the question for automation; the database is only read). New ask: the
   **wifi's password** (`install.usb`, `when: WIFI_SSID`, check `wpa_psk`: 8–63 characters or 64 hex). The route's secret (the tunnel
   token) now goes to the install's chain too. No secret is on a command line, in the record, the log or the written-out command (which
   names `--disk`, `--keepass` and `--reach/--name`; `SECRET_ENV`).
   **What the chain writes** (`tools/e2e_install_usb.sh`, `tools/install_lib.sh`): into the image (`sp_remaster_iso … name=file`)
   `/sp/authorized_keys` (the fresh key), `/sp/domain`, `/sp/disk` (`only` | `ask` | the serial number of the server's disk — `--disk`
   refuses a NAME like `sda` or `nvme0n1`, in dash and in the chain: Linux names the disks anew at every start, and in the VM runs the
   same disk was `sda` at one start and `sdb` at the next), `/sp/never-erase` (the serial numbers and WWNs of THIS computer's disks, one
   per line — a stick left in the computer that wrote it can never wipe it; a disk of this computer without either is named at write
   time: the stick cannot recognise that one) and `/sp/secrets` (the credentials' names);
   and after the image, on the first MiB boundary, ONE block of 1 MiB (`sp_write_block`: `SP-SECRETS-V1`, `FOR=<sha256 of the key>`,
   `NAME=value` lines — through pipes only, never a file on this computer). Before anything is erased the chain checks that the image
   can install by itself (`installer/sp-install.sh`, `nixos/sp-box.nix` in it) — an image from an older backend is refused. The drive
   to write: never a disk this computer runs from (`sp_system_disks`: through LVM and encryption down to the disk); what it is when the
   run starts (serial number, WWN, size, model — `sp_disk_ident`) must still be at that name when it is written, minutes later (a drive
   pulled and another one plugged in is refused); what an earlier, never-used image left after itself on the stick is wiped first
   (`sp_wipe_old_block`).
   **What the stick does** (backend, PUBLIC repo: `backend/installer/sp-install.sh`, started by `nixos/sp-autoinstall.nix` when
   `/iso/sp/domain` exists; only ever in the live installer): reads its block (it must be this stick's — `FOR` — and hold every name in
   `/sp/secrets`; no block = *not written completely*, nothing erased); lists the disks — looking until two looks agree, so a disk that
   shows up late is counted — each with its serial number, and never offers the stick itself, a disk whose serial number is in
   `never-erase`, a USB or removable drive, a memory card (a built-in card reader says neither "USB" nor "removable"; built-in eMMC
   storage is not taken for a card), a read-only one or one under 16 GB. **It decides by itself** when the rule is `only` and exactly
   ONE disk is offered, or when the rule is a serial number (or WWN) and an offered disk has it: that disk, after 30 seconds on the
   screen (*switch this computer off to stop*), then the disks are looked at again — a change means it no longer decides by itself.
   Otherwise it waits for an answer — `sp-install answer <name or serial number>` from the chain over SSH (asked on your computer,
   req 142: a wrong one says why and re-asks, blank aborts), or typed on the server's screen. **Right before the erase** (after the
   wait for the internet) the chosen disk is looked at once more: still there under its name, still one that may be erased, the same
   size and serial number as when it was chosen — else nothing is erased. Then: partition (UEFI: GPT + EFI partition, systemd-boot; BIOS: MBR,
   GRUB on the disk's by-id name; BIOS over 2 TB refused), copy the flake from the stick to `/etc/nixos`, write `domain`,
   `authorized_keys`, `hardware-configuration.nix` (`nixos-generate-config`) and, on BIOS, `boot-device` next to `flake.nix`, 4 GB of swap
   on the new disk under 6 GB of memory, `nixos-install --flake /etc/nixos#selfprivacy-https`, the credentials onto the server's disk
   for root only (`/etc/selfprivacy/cloudflared.env`, `/etc/NetworkManager/system-connections/selfprivacy-wifi.nmconnection`), and —
   at once, before anything else can go wrong — the block is overwritten with `SP-DONE-V1`: **a used stick holds no credential and never
   erases a disk again** (to install again, write it again; a failed install leaves the stick as it was, so starting from it again
   retries). Whether the wipe worked is said on the screen and to the chain (`sp-install follow` ends with `stick=used` or `stick=kept`):
   a stick that could not be written keeps its credentials, and the chain says so in capitals instead of *it holds no credential*. It restarts into the server; a firmware that
   prefers the stick starts it again — the stick finds its own install on the disk (same key, same domain), says *PULL THE STICK OUT* and
   restarts from the disk the moment it is out. The install downloads the system: the server needs its cable, or the stick's wifi
   (joined through NetworkManager after 20 s without internet — NOT verified, see below).
   **The configuration** (`nixosConfigurations.selfprivacy-https` = `selfprivacy-https-core.nix` + `sp-install-key.nix` + `sp-box.nix`):
   the domain comes from the file `domain` next to `flake.nix` — without it, or with something that is no domain name, it refuses to
   build (no example.com to fall back on); UEFI unless `boot-device` exists (systemd-boot, `graceful`: a firmware that refuses a boot
   entry still starts from the disk's default loader; the last ten system versions on the 512 MiB EFI partition); NetworkManager; SSH by the install's key only, no password on
   the network or the screen; the API token is the one the stick carried (*changed 2026-12-17*: before, it was made on the server at
   its first start and never on the stick; a server without one from the stick still makes its own); a self-signed certificate for
   the domain; `selfprivacy-cloudflared` — the tunnel as a service of the system (token from its root-only file, never a command line,
   back after a restart), started only when the file is there.
   **What the chain does meanwhile**: finds the LIVE installer by the key (`sp_discover_by_key … live`), shows the disks and the
   countdown or relays the question (an hour at most), follows the install's own output (`sp-install follow <line>`, reconnecting;
   an address that answers but is no longer the installer means the server is up already; four hours at most),
   finds the INSTALLED server by the same key (`… installed`; it may have another address), relays *pull the stick out*, checks the
   wifi (usb-0d: the cable comes out, the server must answer on wifi alone), prints `[dash-found] IP=… MAC=… DISK=… BOOT=…`, stamps,
   verifies on the home network (req 192; the server's API token goes to the verify in the environment and to `curl` on its input —
   on no command line) and — with a token — that the tunnel registered at Cloudflare (if not: the server is
   installed, the line to give it the right token is printed, the run fails). `--reach cloudflare --name buy` then runs
   `reach.cloudflare-buy` as before: `tools/add-cloudflare.sh` sees the server's own tunnel service, leaves a token that is already there
   (else writes it over SSH on stdin and restarts the service — no second connector) and proves the public way in. `TRANSPORT=onion` is
   refused on a stick (the backend has no Tor configuration for a real computer). usb-0c's line names its setup (`wifi_args_by_setup`:
   `--on usb-0c --wifi <SSID>` — in app.js `cellCmd0`, `checks/cf_step_cmds.py`, `checks/fr152_portfwd_steps_apply.py`; the six step
   scripts re-run, `parity_cmds` 0 problems). `install.usb`'s budget is an hour.
   Every SSH call of the chain has a time limit (an installer whose stick was just pulled takes the connection and then says nothing:
   the first screen-answer run hung there). A server that does not show up after the install: the message names the start order (a
   BIOS computer with several disks may try another disk first).
   **Decisions made without the user** (they were away; each is theirs to overrule): the default disk rule `only` with the 30 s countdown
   (the alternative `--disk ask` needs an answer over SSH or on the screen); `--disk` takes a serial number, never a name; USB and
   removable disks and memory cards are never a target; a stick is
   single-use; the credentials sit in a block after the image, not in a file of it (so they can be wiped); the API token is still made
   on the server *(overruled by the user 2026-12-17: dash makes it, the stick carries it — **Every credential on the stick** below)*;
   no console password on the server (key only — a lost key means a reinstall); only the Cloudflare route's secret rides
   on the stick — the other routes (Tailscale, DuckDNS …) are still set up by dash over SSH after the install (nothing typed on the
   server there either) *(overruled by the user 2026-12-17: the Tailscale key, the DuckDNS token and the backups' keys ride on the
   stick too, and the server uses each by itself at its first start — same paragraph)*; the server still downloads about 2 GB (no offline stick); the Cloudflare story's install step still draws the
   token going to the server after it is up.
   **Reviewed** by a second, independent reading of the installer and the chain (asked: how could the wrong disk be erased, a secret
   leak, the install hang) before the final runs; what it found is in the text above — the memory card, the serial number instead of a
   name, the looks before the erase, the drive's identity at write time, the stick marked earlier and its result reported, the time
   limits, the API token off the command line, `graceful`. Left as they are, known: a computer started the old way (BIOS / "legacy" /
   CSM) gets the BIOS layout even when it also knows UEFI — the instructions say *take the entry that says UEFI*; no hybrid layout.
   **Tests.** `python3 tools/test_install_args.py ./dash` (120 checks: the wifi ask, KeePass — stood in for, and the real `keepassxc-cli`
   on a throwaway database —, `--disk` with a serial number and the refusal of a name, the written-out command, the token reaching the
   install's chain); `bash tools/test_sp_install.sh [<installer.iso>]` (55 checks, 69 with the real image, no root: the block written
   here is read by the backend's installer on a small and on the real image, another key's block and a missing credential are refused,
   a used stick is marked and holds no credential, a stick that cannot be wiped says so, its image stays intact; fake lsblk: which
   disks are offered and why not the others, which one each rule takes by itself, the look before the erase — another disk under the
   name, the disk gone, the disk no longer erasable —, the answer by name and by serial number, the status, the log; this computer's
   serial numbers with spaces, a disk without one, the earlier image's leftovers); `python3 tools/test_verify_lan.py` (+2: the token
   from the environment, on none of `curl`'s command lines); `bash tools/test_install_lib.sh` (+4: live installer and installed server
   told apart); and **for real, in VirtualBox** — `bash tools/test_usb_vm.sh --firmware bios|efi
   --iso <installer.iso> --hostonly <vboxnetN> --flake <backend dir> [--token] [--two-disks] [--screen-answer] [--nvme] [--used-disk] [--left-over-id]`:
   the real chain, a VM as the server that starts from the stick's image (its first disk, hot-pluggable) with a blank second disk
   (`--two-disks`: and a third; the stick is then written for the second one's serial number; `--nvme`: that disk is an NVMe SSD, UEFI
   only; `--used-disk`: it holds an earlier install's two partitions and file systems), example.org.
   **Verified 2026-12-04** — three complete runs from nothing on the final code (VirtualBox 7.2.6, 4 GB, the image built from the
   backend as it is in the checkout; each: the chain's own steps, then what the chain cannot see — the server's state over SSH, the
   used stick read back, a power cycle without the stick, the used stick started on another, blank computer), all checks good:
   (1) **BIOS, one disk, no credentials** (26 checks): the 30 s countdown, the install, the stick starts again and says *PULL THE STICK
   OUT*, the server restarts from its disk when it is out; chain exit 0 after 12 min. (2) **UEFI, two disks, a (fake) tunnel token,
   `TARGET_DISK=<the 40 GB disk's serial number>`** (32 checks): the stick takes that disk by itself (countdown, no question), the
   server is on the disk with that serial number and the other one has no partition; systemd-boot; the token is on the server's disk
   for root only, on no command line, gone from the stick (and was on it before), still there after a restart; the chain passes
   steps 1–8 and fails at 9 as it must (Cloudflare refuses the fake token; the line to give the right one is printed). (3) **BIOS, two
   disks, rule `only`, no terminal at the chain** (29 checks): the stick does not choose by itself and asks; answered as from the
   server's screen — a name that is no disk and the stick itself are refused, the 40 GB disk's name is taken; the chain goes on by
   itself; the server is on that disk, the other one untouched. In every run: the certificate is for example.org, the server's own API
   token is accepted, another key is refused, SSH takes no password, root has none; the used stick's image is intact, it is marked
   `SP-DONE-V1`, and on a blank computer it says *has done its install* and erases nothing. The disk the installer called `sdb` was
   `sda` on the installed BIOS servers and `sdc` / `sdb` on the UEFI ones — why `--disk` takes a serial number.
   Earlier rounds of the same day, kept as logs under `~/.cache/sp-usb-vm/` and not counted: a run that hung on an SSH call without
   a time limit (fixed); a BIOS run whose install went to the second disk, from which VirtualBox's BIOS never starts (the test now
   names the first); two runs with a wrong check in the test itself (a disk name taken for fixed; the stick's own partitions counted
   as the other disk's).
   **NOT verified** (the cardinal rule: only a complete run on the real thing counts): no real stick, no real computer; wifi at all (the
   installer joining it, the server joining it, usb-0d's *pull the cable* step — VirtualBox has no wifi); a real Cloudflare tunnel
   (the token in the VM runs is a fake one: it reaches the server's disk, the service starts, Cloudflare refuses it and the chain
   reports that); `dash run install --to-usb …` end to end (the VM runs call the chain directly, so no record is written); a stick
   written while a USB drive holds the image (`sudo dd`, the block after it on a real device); a BIOS computer with a disk over 2 TB
   (refused by design). **A real stick needs the backend change on the public repo's `main`** (the image is built from
   `github:…?dir=backend`): until then the chain stops at *this installer image cannot install by itself* — before anything is erased. *(On it
   since 2026-12-04, backend `4251cf1`.)*
   **A stick that is still open on this computer** (the first runs on a real stick, 2026-12-04: the stick's folder was open in a Files
   window, `umount` answered *target is busy* and the run ended there, before anything was erased): the write step now unmounts
   the stick the desktop's way, then with udisks, then — only when nothing of the user's has it open — as root; a program that still
   has it open is named (*in use — by: nautilus (pid …)*, and for a file manager: *close that window (or that tab), or click on another
   folder in it*) and the run waits, up to 5 minutes, and goes on by itself once the stick is free — the credentials are not asked
   again. Never forced: a forced unmount only hides the folder while the filesystem lives on and can still write over the new image.
   Tried on the real stick with GNOME Files 50 holding it (no unmount of ours makes Files let go — so it is the waiting that counts),
   and on a mounted test disk of this user (free: unmounted at once; held 7 s, then let go: named, went on after 8 s; held for good:
   stops, still mounted, *Nothing erased*); `tools/test_install_lib.sh` holds the cases with stand-in tools. The recorded command
   now quotes a value with a space (`--wifi 'Home Wifi 5'`), so the line can be pasted to run again.
   **The first run on real hardware passed, 2026-12-04** (`install.usb-0d`, 12m49s, the whole line `./dash run install --to-usb … --domain …
   --wifi … --reach cloudflare --name buy`): a real stick, a UEFI computer with an NVMe disk (the one internal disk: the countdown, no
   question), found on the network while it started from the stick, installed, found again as the installed server; it joined the wifi
   with the stick's password, the LAN verify passed (certificate for the domain, API version, the server's own token), and the tunnel
   started with the stick's token and registered at Cloudflare. That takes *a real stick, a real computer, wifi, a real tunnel token* and
   *`dash run install --to-usb …` end to end* off the NOT-verified list above. Still not verified: a BIOS computer, a computer with
   several disks, a wifi-only install (no cable at all), and the route's own step after the install — it was refused by the pin gate
   (the backend's lock names the API's commit before a merge that changed no file) and would then have been refused once more: the
   stamp of that server holds no pins. Both are put right in req 195, without touching the server or the lock.
   **The second real install failed, 2026-12-08 — the partitions were taken by their place in a list** (`install.usb-0d`, 7m33s: *No
   space left on device* under `/mnt/nix/store`, seconds into step 4/6; the same computer, its disk now holding the first install).
   Looked at on the live installer as it stood there, failed: the system's file system was on the 512 MiB partition (32768 files at
   most — full a third of the way into the first download) and the EFI file system on the 954 GB one. The installer had made the two
   partitions right and then taken "the first in lsblk's list" for the EFI partition — and lsblk lists by device number. On a SATA
   disk partition N has the disk's number + N; on an **NVMe** disk the kernel hands the numbers out as they are free, and right after
   the old partitions are deleted that is any order (that day: partition 2 got 259:1, partition 1 got 259:3). Chance decides: the
   first real install ran the same code, and so did a third one the same evening, which passed.
   **Put right in the backend's `installer/sp-install.sh`:** a partition is taken by its NUMBER, as the kernel records it
   (`/sys/block/<disk>/<partition>/partition` — `take_parts`: exactly the partitions of the layout, or it waits and then stops);
   before a file system is made, the system's partition must be the big one and the EFI one the small one (`check_parts`); before
   anything is downloaded, what is opened at `/mnt` must be that partition, with the room of the disk (`check_target`); and a disk
   step that fails names itself and shows what its command said (`must`: partitioning, the file systems, opening them, the copy,
   the swap) — in the VM the same mix-up ended as *the install stopped (exit 1) — the lines above say why* with no line that said
   why (the 4 GB of swap did not fit; its error went to no log).
   **Tests:** `bash tools/test_sp_install.sh` (+10: by number also with partition 2 first in the list, a wrong set of partitions,
   the sizes, the room — with that day's numbers —, a failing step; it FAILS on the installer as it was) and `tools/test_usb_vm.sh
   --nvme --used-disk` (the VM's disk is an NVMe SSD that holds an earlier install; while it installs the test reads which
   partition got which device number and where the system goes; on the server: `/` is partition 2 and big, `/boot` partition 1).
   **Verified 2026-12-08** (VirtualBox 7.2.6, its NVMe controller): the image that failed, `--nvme --used-disk` — it failed there
   too (run 1, right after step 3) and passed step 3 with the numbers in order (run 2): chance, as on the real computer. Twelve
   rounds of the installer's erase + partition steps on one such disk: partition 2 first in lsblk's list in 5 of them (four times
   with the very numbers of the real computer), the fixed installer's choice right in all 12. Complete runs from nothing on the
   fixed image, all checks good: UEFI + NVMe + an earlier install + a (fake) token, twice (33 checks each; once with the numbers in
   order, once with partition 2 first); the same without a token (28 checks, partition 2 first); BIOS + SATA (28 checks).
   Not verified: the fixed image on the real computer (it reaches a stick only from the public repo's `main`).
   **The fourth real install could not start, 2026-12-08 21:44 — `/boot` was named by a left-over ID** (the fixed image, on the same
   computer; the install itself passed all six steps in 4 minutes). After its restart the server's screen said *Timed out waiting
   for device /dev/disk/by-uuid/…*, *Failed to start Networking Setup*, *Cannot open access to console, the root account is
   locked* — emergency mode on a server that takes no password: no way in at all. The installer let `nixos-generate-config` name
   the file systems. That tool does not read a partition's ID from the partition: it takes the FIRST name in the live system's
   list `/dev/disk/by-uuid/` whose device number is the partition's. On a disk that held an install before, that list can still
   hold the name of the file system that was on the same partition until a minute ago (the system — systemd 258's udev — loses
   track of it when the kernel hands the old partitions' device numbers to the new ones); when that left-over name sorts before
   the new one, it is taken. The system came up from its own disk (`/` was right), then waited 90 seconds for a `/boot` that was
   nowhere. Chance again: the third install, the same evening, had the same code path.
   **Put right in the backend's `installer/sp-install.sh`:** the installer made the file systems, so it names them itself, by the ID
   it reads ON each partition (`fs_id`: `blkid -p`, which asks the partition, never the system's list); `nixos-generate-config` is
   asked for the hardware only (`--no-filesystems`; `hardware_file`). And before the restart — before the credentials go onto the
   disk and the stick is marked used — the installed system's own `/etc/fstab` is read back and every partition it will wait for
   must be on the disk under that ID (`check_start`): a system that could not start stops the install THERE, with what it waits
   for and what is there, and the stick is good for another try.
   **Tests:** `bash tools/test_sp_install.sh` (+18: the hardware file with a stand-in `nixos-generate-config` that names `/boot` by
   a left-over ID, as that day; BIOS; an unreadable partition; a broken hardware file; the check before the restart — right, that
   day's fault, no `/`, a partition nobody made, an unreadable partition, BIOS, a list that cannot be read; the order in the
   install; it FAILS on the installer as it was. The two steps are called as the install calls them, as plain lines: a first
   version of this fix ended the installer without a word when `blkid` found no file system — `set -e` — and a test that called
   the step with `&&` behind it could not see that) and `tools/test_usb_vm.sh --left-over-id` (while the stick counts down, the live system's list gets a
   left-over name that points at the EFI partition and sorts first; the test reads the IDs on the partitions, the names listed for
   the EFI partition and what the hardware file says, and the server must start without the stick).
   **Verified 2026-12-08** (VirtualBox 7.2.6, an NVMe disk that holds an install, the installer image itself: systemd 258, kernel
   6.12.69). The installer's erase + partition + file-system steps, repeated on one disk: `nixos-generate-config` named `/boot`
   by the ID of the file system BEFORE in 3 of 30 rounds and in 1 of 60 — each time the live system's list held two names for the
   EFI partition, the left-over one sorting first; the fixed installer's hardware file was right, and read by Nix, in 60 of 60
   (that round too). Complete runs from nothing, one at a time: `--firmware efi --nvme --used-disk --left-over-id` on **the image
   as it was** — the test fails it (7 problems, among them: the hardware file names `/boot` by the left-over name, nothing was checked before
   the restart, the server does not come back), and after the restart the server's screen shows *Timed out waiting for device
   /dev/disk/by-uuid/0000-0BAD*, *Dependency failed for /boot*, *Failed to start Networking Setup*, *Cannot open access to
   console, the root account is locked*: the lines of the real computer; the same, with a (fake) token, on **the fixed image** —
   all 36 checks good (the left-over name was in the list when the hardware file was written; the file names the IDs on the
   partitions; the check before the restart ran; the server starts without the stick); `--firmware bios` on the fixed image —
   all 29 checks good (`/` alone, named and checked the same way). `tools/test_sp_install.sh` on the fixed image: 99 checks.
   Not verified: the fixed image on the real computer; that the name the real computer waited for was a left-over one (its screen
   showed the same lines; the ID in the first of them was not noted).
   *Seen on the way, not put right:* twice a VM's install stopped in step 4 while this computer was busy with something else (a
   second VM installing; an image being built) — the system builds a few Python packages from source, each runs its own tests,
   and a test that depends on timing failed (strawberry-graphql: `test_channel_listen_timeout`; sanic: two of `test_tls.py`).
   Alone, the same install passed every time. A slow or busy server can meet that; the install then stops with the build's own
   lines, nothing is half-installed, and the stick is good for another try.
   **Every credential on the stick** (built 2026-12-17; the user, on the verify file's line *"You asked: all credentials on the stick.
   → Now: only the Cloudflare tunnel token and the wifi are on the stick. The Tailscale key and the Backblaze server key go over SSH
   after the install; the API token is made on the server. Put those on the stick as well."*). The stick's block now also carries:
   - `API_TOKEN` — the app's token, made by dash (64 hex) on every stick install (`tools/e2e_install_usb.sh` makes one when run on its
     own). The installer writes it, root only, to `/etc/selfprivacy/secrets.json` (`{"api":{"token":…}}`); the API takes it at its
     first start (upstream's `write_token_to_redis`), and `selfprivacy-make-api-token` (`sp-server.nix`) makes none when the file holds
     one. The chain's step 8 compares what the server holds with what dash made (never shown), the verify proves the API takes it; at
     the end dash reads it back over SSH into KeePass as before (req 216).
   - `TAILSCALE_AUTHKEY` — the server's one-time, pre-approved key dash makes with your API token before the stick is written
     (req 202). The installer writes it to `/etc/selfprivacy/tailscale-authkey` (root only) next to the marker
     `/etc/selfprivacy/tailscale` (req 203); at the first start `selfprivacy-tailscale-join` (backend `nixos/sp-tailscale.nix` +
     `sp-tailscale-join.sh`) runs `tailscale up --auth-key=file:… --hostname=selfprivacy --accept-dns=false`, deletes the key once
     it joined — or once Tailscale refused it —, turns Funnel on (`https+insecure://localhost:443`) and writes what happened, never
     the key, to `/var/lib/selfprivacy/tailscale-join` (`state=joined|needs-approval|rejected|failed`, `name=`, `funnel=`, `why=`).
     The route's step (`tools/add-cloudflare.sh` with `SP_TS_ON_STICK=1`) only LOOKS: it waits for that file, fails while the key is
     still on the disk, and proves the public way in as before — no key goes over SSH. dash still withdraws the key when its run
     ends (a joined machine stays on the tailnet; a server that did not join is told to run `./dash run reach.tailscale …`).
   - The backups (`--backup backblaze`): `B2_BUCKET_ID`, `B2_BUCKET_NAME`, `B2_SERVER_KEY_ID`, `B2_SERVER_KEY` (the server's key,
     for that bucket only), `SP_BACKUP_MODE` (`new` | `attach`) and `SP_BACKUP_SECRET`, the backups' encryption key. New backups:
     dash MAKES that key (`secrets.token_urlsafe(256)`, as the API makes it) and saves it in your KeePass database (*SelfPrivacy
     backups ‹bucket›*) BEFORE the stick is written — a database that refuses it stops the run, nothing written; an entry for that
     bucket that is there already is used; without `--keepass` it goes to `~/.config/selfprivacy/backup-keys/‹bucket›.key` (0600)
     and dash says to move it. An earlier server's backups: the key from KeePass, as before. The installer writes them to
     `/etc/selfprivacy/backup-setup.env` (root only); at the first start `selfprivacy-backup-setup` (`nixos/sp-backup.nix` +
     `sp-backup-setup.py`, standard library) hands them to the API (`initializeRepository` with `localSecret`, then — new backups —
     once more without it, so the API makes the repository with THAT key), checks the API holds that key, and: new — every day, the
     quotas, a first backup of the server's settings; attach — the snapshots listed, automatic backups left off. A server that backs
     up elsewhere is not moved; a server key Backblaze refuses fails at once, and so does a wrong encryption key (the API reads a
     key that does not open the repository as "no snapshots" — restic's error, in JSON, taken for an empty list —, so the server
     looks at Backblaze itself, with its key, whether the repository is there); no internet yet is tried again for 30 minutes. It deletes the file either way and writes `/var/lib/selfprivacy/backup-setup` (`state=ok|failed`, `mode`,
     `snapshots`, `why` — never a secret). The install line's last step is `tools/check_backup.py` (the catalog's `stick_cmd`): it
     only LOOKS — over SSH at that file and the unit's lines (the file with the keys must be gone), and from this computer with the
     server's key at the bucket (the repository; the first snapshot). The server's key is the server's once the chain found the
     installed server (`b2_taken`): it is not deleted at the run's end even when the look fails; a run that never reached its server
     still deletes it. `./dash run backup.backblaze …` on its own still works over SSH (req 205), for a server set up before.
   - `DUCKDNS_TOKEN` — Direct IPv6 + DuckDNS (`--reach ipv6 --name duckdns`; asked hidden or read from KeePass, *DuckDNS token*,
     req 172 / verify item 60). The installer writes `DUCKDNS_TOKEN=…` to `/etc/selfprivacy/duckdns.env` (root only; it stays: the
     token is not used up, and the updater needs it every 5 minutes). `selfprivacy-duckdns` (backend `nixos/sp-duckdns.nix` +
     `sp-duckdns.sh`) points `<name>.duckdns.org`'s AAAA record at the server's public IPv6 address from its first start on, every
     5 minutes — the token goes to DuckDNS on curl's standard input, never on a command line — and writes
     `/var/lib/selfprivacy/duckdns` (`state=ok|refused|no-ipv6|unreachable|failed`, `ipv6`, `why`; never the token). A name that is
     not `*.duckdns.org` or a file without a token: `failed`, said once, no retries. The route's step (`add-cloudflare.sh --method
     ipv6` with `SP_DUCKDNS_ON_STICK=1`) only looks at that file (up to 6 min 40 s: one round of the updater after a start without
     IPv6) — no token over SSH. After another install the step still puts an updater on the server over SSH, as before.
   Each value's shape is checked by the installer before anything is erased (`secrets_check`: the API token 32–256 of
   `[A-Za-z0-9_-]`, the Tailscale key `tskey-…`, the backups' settings all or none, the mode `new`/`attach`, the DuckDNS token
   8-4-4-4-12 hex; a wrong one: *write the stick again*). An image whose installer does not take these names off the stick is
   refused before the stick is written (*this installer image does not take … off the stick*); the catalog's `image_needs` adds
   `nixos/sp-tailscale-join.sh` / `nixos/sp-backup-setup.py` / `nixos/sp-duckdns.sh` to the image check. Your own API tokens (Tailscale's, Cloudflare's) and Backblaze's master key never go
   on the stick (`"stick": false`); the used stick is wiped (`SP-DONE-V1`) as before.
   **Tests:** `tools/test_sp_install.sh` (the block read back with every new name; the files written, 0700 folder and 0600 files,
   their exact content; the lines said without a value; wrong shapes and half the backups' settings refused), `tools/test_install_args.py`
   (the install chain gets the Tailscale key, the DuckDNS token and the backups' values, never your tokens or the master key; the
   route's step gets neither key nor token; the last step is `check_backup.py` without the encryption key; the server's key kept or
   deleted as above),
   `tools/test_backup.py` (§14b: the encryption key made, saved in KeePass before the stick, never shown, an existing entry used, a
   refusing database stops the run; §14c: `check_backup.py` against a pretend server), `tools/test_ts_reach.sh` §6 (the route's
   step only looks: joined → it passes and sends no key; refused → why, and the line that joins with a new key; the key still on
   the disk → it does not pass), `tools/test_duckdns_look.sh` (the Direct IPv6 step after a stick that carried the DuckDNS token
   only reads the updater's file: ok passes; refused, given up or silent fails; no IPv6 at the start waits a round), backend
   `tests/server_layout.sh` (the two
   first-start units wait for the stick's files; the DuckDNS updater runs when the stick left its token), backend
   `tests/duckdns_updater.sh` (no VM: a stand-in DuckDNS — the token reaches it, never a command line; OK, KO, no answer, no IPv6,
   not a DuckDNS name), `tools/test_backup_vm.sh` (KVM: steps 5–6 below) and `tools/test_usb_vm.sh
   --creds` (VirtualBox: a whole stick install with made-up Tailscale and Backblaze keys).
   **Verified 2026-12-17:** the unit tests — `tools/test_sp_install.sh` (113 ok, *all good*), `tools/test_install_args.py`,
   `tools/test_ts_reach.sh`, `tools/test_cf_reach.sh`, `tools/test_duckdns_look.sh` (*all good*), `tools/test_backup.py` (*total
   problems: 0*), backend `tests/server_layout.sh` (*server_layout: all ok*) and `tests/duckdns_updater.sh` (*all ok*); KVM
   `tools/test_backup_vm.sh` against the stand-in Backblaze (`tools/b2_standin.py`), steps 5–6: a server key Backblaze refuses →
   *state=failed … Backblaze refuses the server's key*, then *stick new on server3: the server switched its backups on by itself,
   encrypted with the key from the stick* (the API holds exactly that key; every day; a first snapshot, seen at the bucket from this
   computer), and *stick attach on server1: refused while it backs up elsewhere; a wrong key refused; with the right one it joined*
   (automatic backups left off), the file with the keys gone each time — *all good*.
   VirtualBox `tools/test_usb_vm.sh --firmware efi --creds` (a whole stick install; made-up keys for Tailscale, Backblaze and DuckDNS,
   the API token made by dash). Run 1, with Tor, from the backend before its last rebase: every check of the stick's keys passed; this
   computer's Tor did not get into the Tor network that night (two Tor checks from here failed) and the hour ran out before the last
   section. Run 2, `--no-tor`, from the backend as pushed: 49 ok, 0 FAIL, *all good (efi)* — *the app's API token is the one from the
   stick (made on this computer), root only*; *at its first start it tried to join the tailnet BY ITSELF with the stick's auth key —
   Tailscale refused the made-up key: state=rejected* (Tailscale's own answer), the key's file gone; *… switch its backups on BY ITSELF
   with the stick's keys — Backblaze refused the made-up key, said at once* (Backblaze's own answer), the file gone; the DuckDNS token
   on its disk, root only, its updater ran (the name is no DuckDNS name: it sent nothing); *none of the stick's keys is in its journal
   or on a command line*, none in the chain's output; API_TOKEN, TAILSCALE_AUTHKEY, B2_SERVER_KEY, SP_BACKUP_SECRET and DUCKDNS_TOKEN
   each *was on it before the install, and is no longer*; the used stick in another computer erases nothing.
   **Not verified:** a real computer installed from a stick that carries these names; a real join to a tailnet from the stick (only
   a made-up key, which Tailscale refuses), real Backblaze (the account is blocked: the stand-in, and made-up keys Backblaze refuses),
   a real DuckDNS name (the stand-in DuckDNS of `tests/duckdns_updater.sh`); the words on the server's screen after a refused
   Tailscale key or failed backups (written to its console; not looked at in a run).

194. **A run shows its steps in colour, and a long step as ONE progress bar — not a thousand lines.**
   *Asked 2026-12-04, after the first real install: "make step 4/6 just a progress bar instead of a copy of the whole [nixos-install
   output] … so that the installation stays insightful. Also highlight/colour the steps."*
   - **The steps stand out.** The chain's steps (`== 5. the stick installs … ==`) are bold cyan; of what the stick prints, its steps
     (`-- 4/6 …`) are cyan, `== installed: …` green, the countdown / the question / *pull the stick* yellow, a failure red; what YOU
     do now (`>>> Put the stick into the SERVER …`, *pull the cable*) is yellow, a step's good news green. Colour only where it can
     show: the chain colours when it writes to a terminal itself, or when dash says so (`SP_COLOR=1` — dash relays its lines, so the
     chain sees a pipe); `NO_COLOR` and `SP_COLOR=0` switch it off; a file, a test and CI get plain text. **A run's log never holds
     colour codes** (dash strips them from the copy it logs).
   - **Step 4/6 of the stick's install is a progress bar.** nixos-install announces its work (*these 276 derivations will be built*,
     *these 698 paths will be fetched (293 MiB download …)*, each with its list) and then prints a line per part: about 2000 lines for
     one install. Shown instead: `276 parts to build, 698 to fetch (292.94 MiB download, …)`, then ONE bar — parts done of parts
     announced, and the part at hand (`[████████░░░░] 37%  358 of 974  building systemd-boot`) — then `974 parts fetched and built in
     9m12s`. Every other line the stick prints shows as before (its steps, a warning, an error and the lines after it, the boot loader's
     lines). **Nothing is lost:** every line goes into a file of this computer (`~/.cache/selfprivacy-usb/install-logs/<date-time>.log`,
     readable by you only, the newest ten kept; its path is printed, and again when an install fails — with the part it was at).
   - **Writing the stick is a bar too** (dd's running count, of the image's size) — it was one line per second before.
   - **How it is drawn.** dash relays a run's output line by line, so the chain cannot redraw a line through it: it reports
     `[sp-progress] <percent> <done> <total> <what>` lines (as it reports `[dash-found] …`), and dash draws them — on a terminal one
     line redrawn in place, cut to the terminal's width, which gives way to every other line; without a terminal a plain line at
     every tenth. The log gets a line at every tenth as well. Run without dash, the chain draws the bar itself on a terminal.
     So a log now holds the whole run (the flood used to push its first steps out of the 600 lines a log keeps).
   - **The server's own screen** gets the same colours for the same lines (backend `installer/sp-install.sh`, the `console` it shows
     on tty1); it still shows every line of nixos-install — the one place to read when no other computer watches. Two things the
     screenshots of that screen showed are put right with it: the installer's banner said *SSH enabled - root with no password*, which
     is false on a stick written by dash (its key module gives root a random password before SSH starts) — it now says *A stick written
     by dash: no password works here, SSH takes that install's key only*; and the console's font has no long dash (every "—" showed as
     a block) — on the screen a short one stands in. The log, which dash reads, is untouched by both.
   Code: `tools/install_lib.sh` (`sp_show_init`, `sp_progress`, `sp_progress_end`, `sp_dd_bar`, `sp_stick_line`), `tools/e2e_install_usb.sh`
   (steps 2, 3, 5, 6, 9), `dash` (`progress_mark`, `ProgressBar`, `strip_ansi`, the relay in `run_entry`). Tests:
   `tools/test_install_lib.sh` (a sample of the stick's lines → the steps, the reports, the summary; the detail file; colour on and
   off; the in-place bar; dd's count and dd's error), `tools/test_install_args.py` (the report line, the bar on a terminal and
   without one, its width, the log's lines, no colour code in a log). `tools/test_sp_install.sh` (the server's screen: each kind of line in its
   colour, also a line with a long dash; nothing changed where colour cannot show).
   **Verified 2026-12-04** (VirtualBox 7.2.6, the real chain, example.org, the image built from the changed backend): on the final
   files a complete UEFI run — two disks, a fake tunnel token, the stick written for one disk's serial number — all 32 checks good;
   four complete runs earlier that evening on the files as they then stood (two UEFI, 32 checks each; two BIOS, 26 each), all good.
   The chain's own log of an install is 196 to 211 lines (it was about 2000) and holds no colour code; the progress went 0 → 100 %
   over the 974 (UEFI) / 981 (BIOS) announced parts and ended in *974 parts fetched and built in 4m03s*; the detail file held every line. The
   server's screen was photographed every 10 s (`VBoxManage controlvm … screenshotpng`): the banner, the yellow countdown, the cyan
   steps, the green end, short dashes. Those pictures also caught a fault of the first version (a step line with a long dash lost
   its colour — sed's `t` took the dash's replacement for "coloured already"), fixed and now in the test. dash's drawing of the bar
   was tried with its own classes and the recorded lines of a real install on a pseudo-terminal (one line redrawn 506 times, 25
   screen lines in all). **NOT verified:** a whole `./dash run install …` on a terminal with the bar (the VM runs call the chain,
   whose output goes to a file — the first real run after this shows it); the colours on a real computer's screen.
   *Changed by req 216:* under dash the stick's lines go into the run's one log (`run-logs/<start>.log`), `install-logs/` only when
   the chain runs by itself; the steps' headings are numbered n/N.

195. **dash checks before it asks; the same files are the same code; a server's stamp always says what was installed.**
   *From the first real install, 2026-12-04: its first try asked for the drive and the wifi's password and was then refused
   (uncommitted changes); its good run installed for 13 minutes and then had its next step refused (pin-mismatch). Asked the user:
   "run all its checks first, for the install and for the step after it, before it asks anything?" — yes.*
   - **Checks first.** Before `dash run` asks anything (a KeePass password, the drive to erase, a wifi password, a tunnel token),
     makes anything (the install's key pair) or starts a long step, it works out from the arguments alone what the line is going to
     run — an install line: `install.<setup>`, then with `--reach` the make-reachable entry — and puts each through the checks that
     only need this computer's checkouts: behind its upstream, uncommitted changes / submodule drift, a pin that is not the checkout.
     Every reason of every step is printed at once, with *checked before anything was asked: nothing was typed, written or erased*.
     The same checks still run when each entry starts (`run_entry`; one place decides their words: `state_refusals`). What cannot be
     known before the install — the server's own identity — is still checked when its step starts. `--allow-dirty` skips the early
     check as it forces those gates. A repo is fetched at most once a minute, so checking early costs no second round of fetches.
   - **The very same files are the same code.** The pin gate refused `flake.lock pins selfprivacy-api @ 5d8117d0 but the local api
     checkout is @ bf2b18ae` — three merge commits that changed no file (the lock's narHash for both is the same). A pinned commit and
     a checkout whose trees are identical now correspond (`same_tree`: `git rev-parse <commit>^{tree}`); so do a server's API pin and
     this computer's. A commit that is in no checkout here, or any changed file, is still a mismatch; nixpkgs is compared strictly.
   - **A server's stamp says what was installed.** A USB-stick install run by dash wrote its stamp with `"pins": {}`: dash hands the
     chain its own view of the pins, an image from the public repo has no lock on this computer, and the chain let that empty set
     win over the pins of the image's flake. Every later step on such a server would be refused as *installed from other code*.
     The chain now stamps the pins of the flake the image came from (dash's own only when the flake cannot be read), also at the
     stamp's top level, where the check reads them. **A server stamped before this** still names the flake revision it was installed
     from: its pins are read from that revision's `flake.lock` in the local checkout that holds the commit (`stamp_pins`; nothing is
     fetched, the server is not touched — a stamp is never repaired by hand).
   Code: `dash` (`checks_first`, `run_plan`, `entry_state`, `state_refusals`, `same_tree`, `stamp_pins`, `box_pin_diffs` *(deleted 2026-12-17: unused, `_pin_diff` does it)*),
   `tools/e2e_install_usb.sh` (`stamp_json`). Tests: `tools/test_install_args.py` (the plan of an install line; a refused step after
   the install stops the run before any question; every reason at once; `--allow-dirty`; the gates' order and words; two commits with
   the same files — a real throwaway git repo; a stamp without pins, with pins, with neither; the API pin by its files, nixpkgs
   strictly). **Tried 2026-12-04 on the real thing, reading only:** the API checkout and its pin hold the same files, so the pin gate
   passes; the stamp of the server installed that evening (`"pins": {}`, its flake revision) gives the pins of this computer's lock —
   no difference left; the plan of the user's own line is `install.usb-0d`, then `reach.cloudflare-buy`, both free to run.
   **NOT verified:** a whole `reach.cloudflare-buy` run on that server (it needs the domain on Cloudflare first); a stamp written by
   a new dash-run install (the VM runs call the chain without dash; the function is tried with dash's own empty view).
   *Changed by req 212:* for a step against an installed server, Manager's and the API's checkouts are a note, not a refusal.

196. **A route over Cloudflare with your own domain: the settings at Cloudflare and at your registrar are looked at before anything is asked — and so before a stick is written.**
   *From the third real install, 2026-12-08: the install passed in 6 minutes, then `reach.cloudflare-buy` printed "address not
   published yet (DNS)" 23 times and failed after 10 minutes. Nothing on the server was wrong. At the registrar a DNSSEC record of
   the provider before Cloudflare was still there (every checking resolver answers "server failure" for the whole domain), four
   address records of that provider stood in the way of the names, and the tunnel had no routes yet. Asked: "If this cloudflare
   option is chosen, can you perform a thorough verification of the cloudflare and registrar settings before flashing the usb?"*
   - **What is looked at** (`tools/cf_check.py --domain <YOUR_DOMAIN>`; it only LOOKS, at what anyone on the internet can see — no
     Cloudflare login, no token, nothing changed anywhere; about a second), each point with ✓ or ✗ and, under a ✗, where to click
     and what to fill in (the dashboard's labels of 2026-12, links without an account number):
     1. *your registrar* — the registry of the domain's ending is asked where it sends the domain: Cloudflare's nameservers, the
        two Cloudflare gave this domain, and no others next to them;
     2. *DNSSEC* — the registry's DNSSEC record must match the key the domain is signed with, or not be there;
     3. *Cloudflare* — its nameservers answer for the domain, and for each name of the route (api, cloud, git, matrix, meet) with
        Cloudflare's own addresses. The tunnel's own name instead = the domain is still "Pending" at Cloudflare, or the record is
        "DNS only" — which of the two, Cloudflare's edge says: it hands out a certificate for the name only once the domain is
        active there (none → *Pending Nameserver Update*: activated by itself within a day, the Overview page's button asks for a
        look now, nothing to change in the records; one → "DNS only": which names to switch to Proxied, where; not reached → the
        Overview page tells, with what to do for each). While a point at the registrar is open, this one is a note that follows
        from it, not a second point to put right; an address of someone else = a record of an earlier provider is in the way (which, and where to delete it);
        nothing = no route yet (the exact fields of *Routes ▸ Add route ▸ Published application*);
     4. *the world* — three public resolvers must answer for the domain; when all is set right and they still hold an old DNSSEC
        record, it says for how many more minutes, and until about what time;
     5. *the way in* — each name is asked over HTTPS at Cloudflare's own address: a certificate for the name, and Cloudflare's
        answer — "no server on this tunnel yet" (error 1033) before the install, the API's own answer after it;
     6. *the routes* (after the install) — what Cloudflare sent the server's tunnel, read from the server's own cloudflared: every
        name → `https://localhost:443`, certificate verification off.
     Exit 0 everything right · 1 something to put right · 2 everything set right, the world's resolvers not yet · 3 it could not
     look (no way to the nameservers from this network — a VPN that answers DNS itself; or a fault of the look itself).
   - **Before anything is asked.** `dash run` makes this look right after the checkouts' check (req 195) — before the KeePass
     password, the drive to erase, the wifi's password and the tunnel token — for every entry of the run whose catalog entry names a
     `look_first` tool (`reach.cloudflare-buy`; the install line's `--reach cloudflare --name buy` and the make-reachable step by
     itself). Something to put right **stops the run**: what was not done yet (*nothing asked, <the stick> not written, no disk
     erased* — or, for the make-reachable step, *nothing sent to the server*), the very line to run again once the ✗ is done, then
     the line that installs without the route, written out, and the line that makes the server reachable later.
     Exit 2 and 3 let the run go on, with a note. `SP_CF_CHECK=0` in front of the line skips the look.
     *Changed by this: the routes are wanted BEFORE the install* (the setup-map story still shows them after it, as step cf3 —
     with them in place the server answers from the internet the moment its tunnel connects). *(Changed by req 206: on a line that
     sets Cloudflare up through its API (`api_setup`), dash makes the look with `--api`: what dash makes next — no route, a name
     still "DNS only", a record of an earlier provider in the way, another Cloudflare answer — is a note, not a stop; what only you
     can put right (the registrar, DNSSEC, a Pending domain) still stops the run.)*
   - **After the install, the same look instead of a blind wait.** `tools/add-cloudflare.sh` (named tunnel), once the server's
     tunnel is connected, reads the routes from the server (`tools/cf_lib.sh`: the newest "Updated to new configuration" line of
     this run of the tunnel's service; when the server's log no longer reaches back to that service's start, the routes are left
     out of the look instead of being called missing) and makes the look with `--server`. Something to put right is looked at
     again for a minute (a server that has just connected), then **fails the step with the report** — the ten minutes of "address
     not published yet" are not waited. Exit 2: the wait as before, and if it runs out, what to wait for. Exit 3: the routes said
     by hand, then the wait. The by-hand text now uses Cloudflare's current labels (it said "Public Hostnames" and "No TLS Verify").
   - **What it cannot see before the install** (no login, no token used): whether the token is valid, and the routes' own values
     (Service URL, certificate verification) — both are seen the moment the server's tunnel connects (step 9 of the install; point
     6 above). Of the token only the tunnel's id is ever read (`--token-env`, after the install: a name that points to another
     tunnel than the token's is said).
   Code: `tools/cf_check.py`, `tools/cf_lib.sh`, `tools/add-cloudflare.sh`, `dash` (`cloudflare_first`), `catalog.json`
   (`look_first`). Tests, all without the internet, a domain or a server: `python3 tools/test_cf_check.py ./dash` (the DNS questions
   over the wire against a nameserver on this computer; every state of a domain on a pretend internet — the three states of
   2026-12-08 among them; the routes line; the screen; dash's wiring), `bash tools/test_cf_reach.sh` (what is read from the server,
   what the look is given, what the step does with each answer), `python3 tools/test_install_args.py ./dash` (a run: the look
   before any question; a look that finds something stops it). **Tried 2026-12-08 on the real thing, reading only:** the real
   domain, with its registrar's DNSSEC switch-off not yet through at the registry → exit 1 in one second: registrar ✓, DNSSEC ✗
   (the record's key), Cloudflare not proxying ✗ (expected until then), the three resolvers ✗; the same from the installed
   server's side: the routes ✓ (five names, configuration no. 5). **NOT verified:** a whole run that passes (it needs the registry
   to drop the record first); the "DNS only" and "no certificate yet" answers against a real domain (pretend internet only).
   - **2026-12-08, later — asked:** the closing lines (*1 point to put right — put right from the top down: a later one often
     follows from an earlier one* · *looked at before anything was asked: nothing was typed, written or erased* · *Put the points
     above right — from the top down — and run the same line again*) "Is vague, be concrete on what the user should do where. (Or
     be silent if that is already said)." — while the user's records page showed the five names Proxied and the look still said
     "Pending, or DNS only", and the page's three TXT records stood at "DNS only" with no word on whether that was right. Now each
     ✗ says what to do where, and the look tells Pending from "DNS only" itself (point 3: Cloudflare's edge, asked for the name's
     certificate; Cloudflare's docs read 2026-12-08: a Pending domain answers every name, also a Proxied one, with the record's
     own value); a TXT or MX record is said to stay "DNS only"; the count line only counts (the order advice only for several
     points); dash says what was not done yet and writes out the line to run again. **Tried on the real domain, reading only:**
     registrar ✓, DNSSEC ✓ (off), Cloudflare's edge without a certificate → *not activated yet: Pending Nameserver Update*, the
     resolvers ✓ → exit 1. The edge's certificate answer was first tried by hand: one Cloudflare address hands out the
     certificate of any active domain (five unrelated ones), and none for a domain not active there.
   - *Changed by req 207:* six names (`auth` too). *Changed by req 216:* on an install line Cloudflare's part shows under
     *Configuring Cloudflare for the <domain> tunnel*, above the token's question; what is right shows short, the closing words go to
     the run's log. The look's own heading *Cloudflare: is <domain> ready for the tunnel?* still shows when its Cloudflare part has a
     point to put right, and on the make-reachable step run by itself.
197. **The settings at your registrar get a look of their own — read at the registry, where every one of them that plays a part ends up.**
   - **Asked 2026-12-08**, with the registrar's own DNSSEC page (*not active · this domain uses external nameservers · no DNSSEC
     keys*) next to a look (req 196) that still stopped at its Cloudflare point: "Can you make a separate check on the registrar
     whether the dnssec is off setting and other required settings from the registrar are configured correctly? (I think a lot on
     this is already done and I think it is not possible but I thought I'd at least ask)."
   - **What is not possible:** reading the registrar's own pages — they are behind the user's login, and every registrar has its
     own. **What is, and says more:** a setting at a registrar plays a part in the route only through what the registrar passes on
     to the registry of the domain's ending, and the registry shows that to anyone, in two places: its **database** (RDAP; IANA's
     list says which registry answers for which ending — .nl, .com, .net, .org, .uk have one; .de, .eu, .be not: then the
     nameservers alone decide, and the look says so) and its **nameservers**, every one of which is asked. The two can differ for a
     while, and that difference is the answer to "I switched it off an hour ago": *still in the database* = the registrar has not
     passed it on (to put right there); *gone from the database, still published by some nameserver* = only to wait for.
   - **`python3 tools/registrar_check.py --domain <YOUR_DOMAIN> [--json]`** — it only reads; four points:
     1. *registered* — in the registry and active; the registrar by the name the registry has for it (and the reseller), the time
        of the last change there. A domain the registry publishes nothing for is said with its status and what to do: on hold at
        the registrar (unpaid bill, the holder's email address never confirmed), on hold at the registry, no nameservers set,
        ended (still to restore, or about to be given up), not registered at all. A registration that ends within 30 days is a
        note (where the registry shows the date — .nl does not); so is a move to another registrar under way.
     2. *nameservers* — the database names Cloudflare's nameservers and no others; all the registry's nameservers publish them
        (one that lags: which, and *nothing to do but wait*); and they are the two Cloudflare gave THIS domain (Cloudflare's own
        nameservers are asked: another account's pair, or a domain removed from Cloudflare, is said).
     3. *DNSSEC* — off (no key in the database, no record at any nameserver of the registry), or on with the very key the domain
        is signed with. A key the domain is not signed with: *switch DNSSEC off at your registrar*, and *done that already? your
        registrar has not passed it on*. Off in the database but still published by some nameserver: to wait for. Nameservers not
        at Cloudflare yet and DNSSEC on: the warning to switch it off BEFORE the nameservers go over.
     4. *the world* — three public resolvers: whether they go to Cloudflare's nameservers yet (if not: for how many more
        minutes, until about what time) and whether they answer; a "server failure" that follows from a point above is a note,
        not a second point.
     Something to put right on a domain the registry shows as locked against changes names the lock: it has to come off first.
     Exit 0 everything right · 1 something to put right at the registrar · 2 set right, not everywhere yet · 3 it could not look.
     Under the points it says where this was read, and what was left out because it plays no part while the nameservers are
     Cloudflare's (glue records, the registrar's own DNS records, DynDNS); automatic renewal is the one setting that shows only at
     the registrar.
   - **In `dash run`, as the first part of the look of req 196** (asked the same evening, on seeing the install line still show
     the old two lines: "It looks like your checks are not yet in. Why not?" — they had been left in a worktree, uncommitted and
     not wired in). `tools/cf_check.py` now takes its registrar part from this look — one place decides it — and shows two
     parts, each under its own heading and with its own count: *Your registrar: are the settings of <domain> right for
     Cloudflare?* (the four points above), then *Cloudflare: is <domain> ready for the tunnel?* (each name's record, the way in,
     the routes; *N points to put right at Cloudflare*, or *nothing to put right at Cloudflare itself — first the point at your
     registrar, above*). A point at Cloudflare that follows from an open point at the registrar — also one that is only waited
     for — stays a note. A domain the registry does not publish shows the registrar's part only. Nothing changed in `dash` or the
     catalog for this: `cloudflare_first` runs `tools/cf_check.py` as before, and so does the look after the install.
     *Changed by this in req 196:* its points 1, 2 and 4 (the registrar, DNSSEC, the world) are this look's, with this look's
     wording; a "server failure" of the resolvers that follows from a DNSSEC point is a note, no longer a second ✗.
   Code: `tools/registrar_check.py`, `tools/cf_check.py`, `tools/dns_wire.py` (the DNS questions as they go over the wire and
   the walk from the root, moved out of `cf_check.py` so both looks use them). Tests, without the internet, a domain or a
   registrar (run with the network cut off as well): `python3 tools/test_registrar_check.py` (the database over a real
   connection to a web server on this computer and every shape of its answer; every state of a domain on a pretend internet with
   a three-nameserver registry; the screen; the exit codes), `python3 tools/test_cf_check.py ./dash` (the two parts in order, the
   registrar's findings steering Cloudflare's, the two headings and counts). **Tried 2026-12-08 on the real domain, reading
   only:** by itself — registered ✓ (the registrar's name, the last change that evening: the DNSSEC switch-off), nameservers ✓
   (the database, all 3 nameservers of the registry, Cloudflare's own word), DNSSEC ✓ (off in both places), the world ✓ → exit 0:
   nothing left to do at the registrar; as part of the look, an hour later — the same four ✓, then Cloudflare: the five names
   proxied ✓ (the domain had become active), no certificate for them yet ✗ → exit 1. **NOT verified against a real domain:**
   every registrar state other than "everything right" (pretend internet only), and a registry without a database.
   *Changed by req 216:* on an install line dash says *Checking if your registrar settings for <domain> work for Cloudflare* before
   the look, and this part's own heading goes to the run's log; a point that is right is one short line; the closing words and the
   *(Read from the registry …)* note go to the log — the note still shows when a point is to be put right at the registrar.
198. **The Tailscale route on a USB stick: one line installs and makes the server reachable — Tailscale is looked at, and the auth key asked, before the stick is written.**
   - **Asked 2026-12-08**, on step 1 of `setup-map;method=usb;net=0d;reach=tailscale;scenario=first`: "That does not show the
     command I need to run to install tailscale over usb. Ensure it does, then ensure the tailscale usb command also performs
     any necessary checks it needs to do a-priori like the cloudflare usb installation option does" — with their Cloudflare line
     (`./dash run install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> --wifi <SSID> --reach cloudflare --name buy`).
   - **What was wrong.** The story showed no command (flow_requirements.md FR164). And the line that did exist — `--reach
     tailscale` on an install — checked nothing of its own: the make-reachable entry had no `asks`, so the auth key was never
     asked; the install ran its full length and the step after it stopped on a missing `TAILSCALE_AUTHKEY`. The one documented
     way to give the key was `--env TAILSCALE_AUTHKEY=…` — a secret on a command line, against req 192.
   - **The line:** `./dash run install --to-usb <USB_STICK_PATH> --domain selfprivacy.box [--wifi <SSID>] --reach tailscale`
     (`selfprivacy.box`: the placeholder name the server is built with, as for the quick tunnel — its public name comes from
     Tailscale; dash says so, and no longer warns that the name "does not resolve, a typo?"). Before the stick is written, in
     this order:
     1. *the checkouts* (req 195) — for the install and for `reach.tailscale`.
     2. *the look at Tailscale* — `tailscale_first` runs the catalog entry's `look_first` tool, `python3 tools/ts_check.py
        --fresh` (`--fresh` = the server is not installed yet). It only looks. (a) Tailscale's control server answers from this
        network — the server dials it from the same one; no answer while another site answers = blocked here (✗), no answer from
        anywhere = this computer is offline (?). (b) Where the Tailscale app runs on this computer, logged in to your tailnet
        (`tailscale status --json`, nothing is changed): MagicDNS on, HTTPS certificates on, Funnel allowed, and no machine
        named `selfprivacy` or `selfprivacy-N` left from an earlier install — each ✗ with the page and the button (Machines ▸
        the machine's ⋯ menu; DNS ▸ Enable MagicDNS, Enable HTTPS; Access controls ▸ Funnel ▸ Add Funnel to policy). Where the
        app is not there, not running or logged out: a `?` that says so and lists those three pages with what to look for on
        each. Exit 0 = all seen and right · 1 = something to put right: the run stops — nothing asked, the stick not written —
        with the same line to run again, and the way to install now and make the server reachable later (the line without
        `--reach`, then `./dash run reach.tailscale --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY>`) · 3 = not everything could
        be seen from this computer: said, and the run goes on (the step on the server checks it). Nothing of the tailnet is kept
        or printed — not its name, not an address, not who is logged in. `SP_TS_CHECK=0` skips the look (the app here is logged
        in to another tailnet than the key's).
     3. *the auth key* — asked hidden (the catalog's `asks`, check `ts_authkey`), or read from the KeePass database (`--keepass
        <FILE.kdbx>`, the entry titled *Tailscale auth key*) with the warning that a key works once, so an entry kept from an
        earlier install is spent. Before the question: that it must be a NEW key, and where one is made (the Keys page ▸
        Generate auth key ▸ Generate key). Checked by its shape only: the whole command Tailscale shows is cut down to its key;
        an API access token, an OAuth client's secret, a cut-off paste are refused with what they are — what was pasted is never
        repeated. On an install a blank answer aborts: nothing is written.
     4. the drive's overview and confirmation, the wifi's password — as before (reqs 190, 193).
   - **What cannot be checked beforehand, and what is done instead.** The route runs on a single-use auth key alone (reqs 155,
     156: no API key in the flow, no stored identity). So nobody but Tailscale can say whether a key is still good — it says so
     when a machine joins with it, which uses the key up — and without the app on this computer no setting of the tailnet can be
     seen (they are not public). For those the look names the page and the action, and **the step after the install stops with
     what the next run needs**: a key Tailscale rejects → *a NEW key; the install is not repeated*; the name was taken (req 157)
     → *delete the old machines, then a NEW key*; Funnel never switched on for the tailnet (req 158) → *the one-click link; no
     new key — leave the question blank*; a tailnet that approves every new machine (new: the state `NeedsMachineAuth`) →
     *approve it on the Machines page; no new key*. No key and a server that never joined: stopped at once, with where a new key
     comes from.
   - *Changed since:* req 193 (2026-12-17, every credential on the stick) — the server's one-time key now rides on the stick and the
     server joins by itself at its first start (`selfprivacy-tailscale-join`); the route's step after the install only looks. The
     paragraph below is how it was.
   - **The key does not ride on the stick** (the catalog ask's `"stick": false` — decided without the user: the server's system
     has no Tailscale service of its own to hand a key to, and req 193 left every route but Cloudflare's to be set up over SSH
     after the install; nothing is typed on the server either way). It stays in the run's memory — dash says so, and that the
     window stays open till the run ends — and once the server is installed it goes over SSH on stdin into a file only root
     reads, `tailscale up --auth-key=file:…`, and the file is removed: the key is on no command line — not ssh's on this
     computer, not tailscale's on the server — and is redacted wherever it could show (`tskey-…`, `AUTHKEY=`;
     `TAILSCALE_AUTHKEY` is in `SECRET_ENV`). A run that ends before that step asks it again.
   - **The step on its own** — `./dash run reach.tailscale --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY>`, after any install:
     the same look (without `--fresh`: a machine named like the server may be this server — a note), the same question, which
     may be left blank when the server is in your tailnet already (the step run again after a stop: no key is spent on it).
     Without a terminal it runs without a key and says itself when it turns out to need one.
   - *Changed by this:* req 192's "a route's secrets are asked before the stick is written" now holds for the Tailscale route;
     the catalog's `reach.tailscale` lost `--env TAILSCALE_AUTHKEY=<…>` from its command and from its line in the matrix;
     `--reach <route>` on a cable install is refused with the route's own line (no `--env DOMAIN=` where the route takes none);
     `cloudflare_first` (req 196) leaves a Tailscale line alone.
   Code: `tools/ts_check.py` (new), `dash` (`tailscale_first`, `ts_authkey`, `ask_secrets`' `blank` / `once` / `fresh`, the
   `stick` mark in `cmd_run`, `PLACEHOLDER_DOMAIN`, the redaction), `catalog.json` (`reach.tailscale`: `look_first`, `asks`),
   `tools/add-cloudflare.sh` (`--method tailscale`: the key from the environment, into a file; `ts_approval`; the stops'
   wording). Tests, without the internet, a tailnet, a stick or a server: `python3 tools/test_ts_check.py ./dash` (the control
   server reachable / blocked / offline; the app absent, not running, logged out, and logged in to a made-up tailnet in each
   state that matters; what is said and where to click; nothing of the tailnet kept or printed; the exit codes; the wiring in
   dash — the look before any question, `--fresh` only for an install, a Cloudflare line not looked at here and a Tailscale line
   not at Cloudflare), `python3 tools/test_install_args.py ./dash` (the catalog entry, the key's shape, the question on an
   install and on the step alone, KeePass with its warning, the whole run: the install's chain WITHOUT the key, the route WITH
   it, the key nowhere in what is printed or recorded), `bash tools/test_ts_reach.sh` (the real `add-cloudflare.sh --method
   tailscale` against a stand-in server: a good key, a rejected one, the name taken, Funnel off, a machine to approve, the
   question left blank; the key on no command line and its file gone again — 12 of its 19 checks fail on the script as it was).
   **Tried 2026-12-08, for real:** the look on this computer (Tailscale answers ✓; no app here → the `?` with the three pages,
   exit 3); the real Tailscale program 1.104.7, started without logging in, answers the way the look reads it (*not logged in*);
   the whole line with a drive path that does not exist: the look, then the drive refused, nothing written. **NOT verified:**
   anything against a real tailnet or a real server — no install was run with this line, no key was used, and the app's answer
   when logged in (MagicDNS, HTTPS, Funnel, the machines) was read from made-up answers only. *Limits that stay:* the tailnet's
   settings are seen beforehand only where the Tailscale app runs on this computer; `tailscaled-sp` on the server is started
   from `/run` and is gone after a restart of the server (as before this requirement; *changed by req 203*: a service of the installed
   system, which starts with the server).
   *Changed by req 202:* no auth key is asked — the Tailscale API access token is (`TAILSCALE_API_TOKEN`, KeePass *Tailscale API
   access token*); dash makes the server's one-time key itself. The look on an install line is `ts_check.py --fresh --net-only`.
199. **`./dash app` starts the app from a Linux build dir configured with this computer's compiler — like the L3 run does with its shell's (req 180).**
   - **Hit 2026-12-08**, right after a USB install with `--reach cloudflare --name buy` passed: the `./dash app …` line that
     install printed stopped before the app built — `CMake Error in …/flutter_secure_storage_linux/linux/CMakeLists.txt:
     Imported target "PkgConfig::LIBSECRET" includes non-existent path "/nix/store/…-libsecret-0.21.7-dev/include/libsecret-1"`
     → `Error: Unable to generate build files`. **Asked 2026-12-09**: build the fix into dash, and commit it.
   - **What was wrong.** The app's gitignored `build/linux` is shared by two toolchains: dash's L3 run (the app flake's
     `.#linux` shell, req 180) and `./dash app` (the system Flutter, which takes the `clang++` on PATH). CMake keeps the
     compiler and every library path it found in its cache for good. Req 180 made the L3 run discard a dir another
     compiler configured; `./dash app` did not, so after an L3 run it reused a cache that named Nix's compiler,
     pkg-config and libsecret — store paths Nix had collected since.
   - **Built.** One function, `clear_stale_linux_build(app, cxx, whose)`: a `build/linux/*/*/CMakeCache.txt` whose
     `CMAKE_CXX_COMPILER` is not `cxx` (or any cache when `cxx` is not known) → `build/linux` is removed and it says which
     cache, both compilers and whose. The L3 run calls it with the `.#linux` shell's `clang++` (the code it replaces, moved
     here unchanged — except that a cache naming no compiler no longer crashes it); `./dash app` calls it with this
     computer's, before `flutter run`. The command `./dash app` runs is unchanged.
   - **Tests.** `python3 tools/test_linux_build_dir.py ./dash` (no app, Flutter, Nix or box: made-up app dirs and caches;
     kept when the compiler is the same, removed when the other toolchain configured it — both ways —, the whole
     `build/linux` when one mode's cache is stale, no compiler known, a cache naming none; `./dash app` with `flutter`
     stood in for: removed before Flutter starts, the same arguments, the token not printed; the L3 run calls the same
     function). **Tried 2026-12-08/09, for real:** the stale dir removed by hand, then `flutter build linux --debug` with the
     system Flutter 3.44.8 → `✓ Built build/linux/x64/debug/bundle/selfprivacy` (29 s), and the app ran against the
     installed server through Cloudflare; with the fix, the real app dir (configured with this computer's `clang++`) is
     kept. **NOT verified:** a whole `./dash app` after a real L3 run, nor an L3 run after `./dash app`.
201. **A USB install that makes the server reachable ENDS with the app's two commands: open it on this computer, then build it for an Android phone (.apk) — both for the server just installed.**
   - **Asked 2026-12-09**: "Ensure the command to run the flutter app (on this ubuntu device) such that it connects to the usb
     (cloudflare or tailscale) setup that was just installed is given at the end of the installation. Follow it with the command to
     build the .apk file that can be installed on a phone to also make that selfprivacy app connect to the same server that was
     just installed."
   - **What was wrong.** The `./dash app …` line came from the make-reachable step (`tools/add-cloudflare.sh` `print_app_cmd`), in the
     middle of the run's output: the step's integration-test line, its result, `Done.` and the View line followed it. There was no
     command for a phone at all.
   - **Built.** Run by dash (`SP_APP_AT_END=1`), the step names the app's address in one line for dash — `[dash-app] host=… apex=1
     ip=… key=…` — instead of printing the commands; dash takes that line (`app_marks`), shows it nowhere and writes it in no log
     or record (a Tailscale name is your tailnet's), and when that step passed, the run's LAST lines are (`app_lines`): **1.**
     `./dash app --domain <host> --apex --token "$(ssh … secrets.json …)"` — this computer; **2.** `./dash apk --domain <host> --apex
     --token "$(ssh …)"` — a phone. The token is read over SSH as before (`token_read_cmd` = `token_cmd` in `tools/net_lib.sh`, word
     for word), never printed. The same for the Cloudflare route with your own domain (`api.<domain>`) and the Tailscale route (the
     Funnel name), on an install line and on the make-reachable step run alone. Run by hand, the step prints both commands itself.
   - **`./dash apk --domain … --token … --apex|--no-apex`** (every argument required, as for `./dash app`): builds the app in the app
     flake's `.#android` shell (its pinned Flutter, JDK 21, Android SDK) — `flutter build apk --debug --flavor nightly`. A **debug**
     build because the app sets itself up from the values it was built with only in a debug build (`lib/main.dart`, `kDebugMode`).
     Flavor **nightly** because its app id (`org.selfprivacy.app.nightly`) is its own: `production` is Google Play's
     `org.selfprivacy.app` and `fdroid` F-Droid's `pro.kherel.selfprivacy` — a phone with the store's app refuses an app with the
     same id and another signature. The values reach Flutter in a file only you can read (`--dart-define-from-file`, mode 600,
     never on a command line), in a temporary folder of the build on disk (`~/.cache/sp-apk/<pid>`, not the in-memory /tmp), both
     removed afterwards. It then says where the .apk is and how to put it on the phone: `adb install -r <apk>` over a USB cable
     with USB debugging on, or copy the file to the phone and open it. **The .apk carries the server's API token**: your own
     phone only — said by the run's end and by `./dash apk`.
   - **Tests.** `python3 tools/test_app_at_end.py ./dash` (no server, Flutter, Nix or phone: the line for dash read; the commands,
     this computer's then the phone's, the token read word for word as the step's; the REAL step relay with a stand-in step — the
     line shown nowhere, in no log, in no record, handed on; the run's end — after `Done.` and the View line, only when the route
     passed; `./dash apk` with Flutter stood in for — the `.#android` shell, debug, nightly, the values' file 600 and gone, a failed
     build or no new .apk is no .apk, an empty token refused) and `bash tools/test_ts_reach.sh` section 4 (the real
     `add-cloudflare.sh` against a stand-in server: by hand it prints both commands, run by dash only the line for dash and where
     the commands are). **Tried 2026-12-09, for real:** `./dash apk`'s own code with made-up values (`api.example.org`, a made-up
     token): `assembleNightlyDebug` in 55 s (Gradle's parts already fetched), a 174 MB .apk, `org.selfprivacy.app.nightly`
     `nightly-35`, Android 7 (SDK 24) and up; the address and the token are in the app's code (`kernel_blob.bin`), so it sets itself
     up; the app's checkout stayed clean; the values' file and the build's folder were gone. **NOT verified:** the .apk on a phone,
     and a whole USB install line ending with the two commands (no install was run for this requirement).
   - *Changed by req 217 (and 216, 220):* *Commands for this server* reads the token once into `TOKEN`, and both commands take
     `--token "$TOKEN"`; the Tor section and *Your KeePass database* follow them, the latter last.
   - **The app's first request goes to the server on the command line** (asked 2026-12-09, after the app first asked the day
     before's server: *"the app should reach out to the device specified in the CLI and not to some old server that may or may not be
     running"* — *"fix it."*). A debug build that `./dash app` / `./dash apk` sets up for a server starts no connection before it is
     set up for it (app `lib/main.dart`: `getItSetup(startConnections: false)`, then `ForkDevSetup.run()`, then the connections; app
     37f84134, kept through the 0.14.0 merge in `lib/config/fork_dev_setup.dart`). Before, its start-up asked the server saved by an
     earlier build first.
     *Changed since (2026-12-17, verify item 55):* `--token` may be left out: dash asks it hidden (req 154).
202. **The Tailscale route with ONE thing from you — an API access token: dash sets your tailnet up through Tailscale's API and makes the server's key itself.**
   - **Asked 2026-12-09**, after the how-to pictures of the Tailscale step (flow_requirements.md FR166) and the answer that
     Tailscale has an API for all of it but the sign-up: "Yes just build the api so that it is configured automatically for
     tailscale from CLI."
   - **What stays by hand:** the account (Tailscale has no sign-up API: a browser, with Google / Microsoft / GitHub / Apple /
     OIDC) and, once, an **API access token** for it — console.tailscale.com/admin/settings/keys ▸ *API access tokens* ▸
     *Generate access token* (Description *selfprivacy*; 1 day is enough for an install; Tailscale allows 1–90). It starts with
     `tskey-api-` and is kept in KeePass. The how-tos say so (`ts-account-key` v1 redrawn, `ts-api-token` new; `ts-auth-key` gone).
   - **The line is the same:** `./dash run install --to-usb <USB_STICK_PATH> --domain selfprivacy.box [--wifi <SSID>] --reach
     tailscale`. What dash asks is no longer the auth key but the token (the catalog's `asks`: `TAILSCALE_API_TOKEN`, check
     `ts_apitoken`, KeePass title *Tailscale API access token*, `"stick": false`, never blank). An auth key pasted there is
     refused with "dash makes the server's auth key itself"; other kinds and cut-off pastes as before.
   - **Before the stick is written**, after the checkouts (req 195) and the look at Tailscale's control server (req 198; now
     `ts_check.py --fresh --net-only`: the tailnet is seen through the API, not through the app on this computer), dash
     (`tailscale_setup`) runs the entry's `api_setup` tool, `tools/ts_api.py setup --fresh`, with the token in its environment:
     1. *the token:* accepted (else ✗: mistyped, run out, revoked), allowed to change the tailnet's settings (an Owner or Admin;
        else ✗), valid for at least 2 more hours (else ✗: too soon to see an install through). Any ✗ here: nothing is changed.
     2. *MagicDNS* on, *HTTPS certificates* on — switched on where they are off, and said (✓ set): the server's name goes into the
        public certificate log, as every HTTPS certificate's does.
     3. *Funnel* in the policy file: where its line is missing, the line the admin console's *Add Funnel to policy* adds
        (`{"target": ["autogroup:member"], "attr": ["funnel"]}` in `nodeAttrs`) is put in as TEXT — your own lines and comments
        are kept, the result is checked to be the file before plus that one line — and saved only if the file is still the one
        read (`If-Match`; else ✗ "changed while it was being read", nothing changed). A policy that gives Funnel to some machines
        only (a group, a tag, a user) is never widened: ✗ with the page.
     4. *a machine left from an earlier install* (named `selfprivacy` or `selfprivacy-N`): listed, and deleted **only once you say
        yes** (asked on the terminal; `SP_TS_DELETE_OLD=yes|no` where there is none; no terminal and no answer = no). Declined:
        ✗ — the new server would be named `selfprivacy-1` — and the run stops. On the step run alone (not `--fresh`) such a
        machine may be this very server: a note, never deleted. *This reverses reqs 156–157 on purpose:* deleting needed the
        token new users did not have; with the token asked on every run (never stored), a new user's account still has no such
        machine and sees no question.
     5. *the server's one-time auth key* — `ts_api.py mint`: not reusable, not ephemeral, pre-approved, valid 6 hours,
        description *selfprivacy server install*. It takes the token's place in the run's environment (`TAILSCALE_AUTHKEY`); the
        step after the install hands it to the server over SSH exactly as in req 198 (stdin → a root-only file → `tailscale up
        --auth-key=file:` → removed). *Changed since:* req 193 (2026-12-17) — on an install line the stick carries the key and the
        server joins with it by itself at its first start; the step after the install only looks. The step on its own still hands
        it over SSH. **The token never leaves this computer** and is never on the stick. When the run ends —
        however it ends — dash withdraws the key (`ts_drop_minted`, `ts_api.py drop <id>`): an unused key is no key at all.
     Exit 1 from the setup stops the run with "(set up first: <stick> not written, no disk erased)" and the same line to run
     again; exit 3 (the API not reached) stops it as well — the server would not get a key.
   - **On the server, nothing new:** `tools/add-cloudflare.sh --method tailscale` keeps its stops as the last safety net (a key
     refused, the name taken, Funnel not live), now worded for this route ("Run this step again through dash: with your API
     access token it makes the server's one-time key itself"); because the policy line is set seconds before, it gives Funnel
     three more tries (`SP_TS_POLL` seconds apart) before it calls Funnel not enabled.
   - **The step on its own** (`./dash run reach.tailscale --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY>`) asks the token too, sets
     the tailnet up the same way without deleting anything, and makes a key; if the server is in the tailnet already the key
     goes unused and is withdrawn at the end.
   - *Changed by this:* req 155 (the credential is the API access token, asked on every run, never stored; the key is made from
     it per install), reqs 156–157 (the old machine is deleted by dash after your yes, not by hand), req 158 (HTTPS and Funnel
     are switched on beforehand; the step's check stays), req 198 (the asked secret, the look's `--net-only`; its auth key
     question and its "no API key in the flow" are gone). Not used: OAuth clients (their keys need tags — more setup for a new
     user, and a tagged server is not yours in the app).
   Code: `tools/ts_api.py` (new: `look` / `setup` / `mint` / `drop`, the HuJSON text edit), `dash` (`ts_apitoken`,
   `tailscale_setup`, `ts_drop_minted`, `TAILSCALE_API_TOKEN` in `SECRET_ENV` and kept out of the recorded command, the wiring in
   `cmd_run`), `catalog.json` (`reach.tailscale`: `asks`, `api_setup`), `tools/ts_check.py` (`--net-only`),
   `tools/add-cloudflare.sh` (wording, Funnel's tries), `docs/howto/howto.json` + pictures, the fr124 / fr139 scripts (the
   steps' captions, `tsr0` → *A token that is still valid*). Tests, without the internet, a tailnet or a server: `python3
   tools/test_ts_api.py ./dash` (a stand-in Tailscale API: a fresh tailnet set up and the old machine deleted on yes, kept on no;
   a token refused, not an admin, about to run out — nothing written; a policy with comments and other lines kept, a narrow
   Funnel rule not widened, a policy saved in between (412), MagicDNS refused; all set already; not fresh = no delete; the key
   minted with the right switches and withdrawn; the tool's command line; and dash's own `tailscale_setup` + `ts_drop_minted`
   against it), `python3 tools/test_install_args.py ./dash`, `python3 tools/test_ts_check.py ./dash`, `bash
   tools/test_ts_reach.sh`. **NOT verified:** anything against Tailscale's real API — no token was made or used for this
   requirement; the API's answers in the test are written after Tailscale's API docs (read 2026-12-09), not recorded.
   *Since:* the user's own Tailscale USB install line of 2026-12-10 ran it against Tailscale's real API (the server's key made,
   *valid 6 hours, withdrawn when this run ends*); the test's API answers are still not recorded ones.
203. **The Tailscale route survives a restart of the server: Tailscale is a service of the installed system, like the Cloudflare tunnel.**
   *Changed since:* req 193 (2026-12-17) — on a stick install the marker `/etc/selfprivacy/tailscale` is written by the installer
   (with the key from the stick), and the first join is the installed system's own `selfprivacy-tailscale-join`.
   - **Asked 2026-12-09**, after the user held the server's power button, started it again and the app no longer connected
     (`HandshakeException: Connection terminated during handshake`, every 10 s): "I think that is indeed true and causing
     problems. Fix it." — about `selfprivacy-private/feedback/answers1.md`'s *reboot* row ("Tailscale ❌ its service is in
     `/run`, emptied at boot"). Then, on a first fix that kept the unit in another writable folder so that existing servers
     would keep it: "the backend is thrown away continuously … just use it to fix the installation methods" — every server
     is a fresh install (req 159), so the fix belongs in what an install puts on the server, not in a server that exists.
   - **What was wrong** (seen on the server after that start): `tools/add-cloudflare.sh` installed `nixpkgs#tailscale` into
     root's nix profile (unpinned) and wrote a unit `tailscaled-sp` of its own into `/run/systemd/system` (NixOS's
     `/etc/systemd/system` is read-only). `/run` is emptied at every start: the unit was gone, while the server's identity
     and its Funnel setting were still in `/var/lib/tailscale/tailscaled.state`.
   - **Built.**
     - **The installed system has the service** — the backend's `nixos/sp-tailscale.nix`, in `nixosConfigurations.selfprivacy-https`
       next to `sp-box.nix` (since req 207: imported by `nixos/sp-server.nix`): `selfprivacy-tailscaled` (tailscaled in userspace networking, state in `/var/lib/tailscale`,
       socket `/run/tailscale/tailscaled.sock`, `Restart=always`), wanted by `multi-user.target`, started only where
       `/etc/selfprivacy/tailscale` exists — like `selfprivacy-cloudflared` and its token file. The `tailscale` command is
       the system's: the version the image's flake pins (1.90.9 on nixos-25.11; 1.104.5 since the backend moved to nixos-26.05,
       Manager efdc484, 2026-12-10), no install on the server.
     - **The step switches it on**: it writes `/etc/selfprivacy/tailscale` (no key in it), starts the service, joins as
       before (the one-time key over SSH, req 198/202) and says "a service of its system, which starts whenever the server
       starts". A server without the service (installed from an image before this): stopped at once — install again from
       a stick made now.
     - **The image is looked at before the stick is written**: the catalog's `reach.tailscale` lists `"image_needs":
       ["nixos/sp-tailscale.nix"]`; on an install line dash hands it to the chain (`SP_IMAGE_NEEDS`, `SP_IMAGE_NEEDS_FOR`),
       which refuses an image that lacks it (`sp_image_lacks` in `tools/install_lib.sh`), next to its self-installer check
       — not a 30-minute install that fails at its last step.
   - **A change in the backend reaches a stick only once it is on the public repo's `main`** (the image is built from
     `github:…?dir=backend`): until then a Tailscale install line is refused before the stick is written.
   - *Changed by this:* req 198's reason for keeping the auth key off the stick ("the server's system has no Tailscale service
     of its own") no longer holds; the key still goes over SSH, where the step sees the name the server got and Funnel come up.
   Code: backend `nixos/sp-tailscale.nix` (new), `flake.nix`; dev-dashboard `tools/add-cloudflare.sh` (the Tailscale route),
   `catalog.json`, `dash` (`SP_IMAGE_NEEDS`), `tools/e2e_install_usb.sh`, `tools/install_lib.sh`. Tests: `bash
   tools/test_ts_reach.sh` (the system's service switched on, nothing installed, no unit in `/run`, the system's `tailscale`,
   no key in the file; a server from an older image stopped; the stand-in server refuses `nix`, which would install on this
   computer), `python3 tools/test_install_args.py ./dash` (the chain told what the image must carry on a Tailscale line,
   not on a Cloudflare one), `bash tools/test_sp_install.sh` (`sp_image_lacks`), `bash tools/test_ts_reboot_vm.sh --flake
   <backend dir>` (a NixOS VM with the backend's module on the server's nixpkgs: off without the route's file; switched on;
   on through `switch-to-configuration`; back by itself after a restart and after a hard power-off; off again without the
   file — passed 2026-12-10); the whole `selfprivacy-https` system evaluates with it. **NOT verified:** a real install with
   it (it needs the backend on the public `main` first) — the test that counts is a fresh install, the app, a restart, the
   app again (req 159).
   *Since:* a real Tailscale install with it passed on 2026-12-10 (Manager 467536b); a restart of the real server, then the app: not
   tried.

205. **The server's backups go to Backblaze B2, every day — set up by dash from your master application key; a new server joins them again, and you restore in the app.**
   - **Asked 2026-12-10:** "According to answers1.md prepare the backups to Backblaze (I do not yet have an account, prep
     everything so that when I give it/set it up, it works)." answers1 (step 6, table B): `backup` = a daily backup to Backblaze,
     passed when *a snapshot appears in the Backblaze bucket*; `restore` = a new computer → the install line → restore from
     Backblaze in the app.
   - **What stays by hand:** the Backblaze account (a browser — B2 has no sign-up API) and, once, its **master application key**
     (secure.backblaze.com ▸ B2 Cloud Storage ▸ Application Keys ▸ *Generate New Master Application Key*: a keyID of 12 characters and
     an applicationKey, shown once), pasted into dash once (below). The how-to says so (`b2-master-key` v1, checked against
     Backblaze's own docs on 2026-12-10, schematic picture). A key made with *Add a New Application Key* is refused: it cannot make
     keys.
   - **Asked 2026-12-10 ~11:20:** "ensure the token gets asked in the CLI if user selects --backblaze and then ensure it gets into
     the keepass database automatically without the user having to make one." So **`--keepass <FILE.kdbx>` is required** on any
     line that sets up backups (`--backup …` or `backup.*`; refused before anything is asked — the path is written out, as every
     value of a line); a file that is not there yet is **made** by dash (`KeePass.create`: keepassxc-cli `db-create`, the file
     0600, a new password of at least 12 characters asked twice, hidden — *63 since 2026-12-12, asked once, req 216*) — never inside a git checkout (checkouts are thrown
     away and cloned again, memory `feedback-nothing-lasting-on-the-laptop`; and a file there can end up in a commit): it would
     hold the only key that opens the backups. The master key is read from the database, or — not in it
     yet — asked in the terminal (hidden, "dash puts it there itself") and **saved as soon as Backblaze accepts it**
     (`b2_keep_master`: the catalog's `asks` items marked `keep`, as NEW entries *Backblaze keyID* / *Backblaze applicationKey*; a
     refused key is never saved; an entry that holds another value is said, never changed). The next run asks nothing.
   - **The lines:** `./dash run install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> [--reach …] --backup backblaze --keepass
     <FILE.kdbx>` — the backups switched on at the very end of the install run — and, for a server that is installed, `./dash run
     backup.backblaze --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY> --env DOMAIN=<YOUR_DOMAIN> --keepass <FILE.kdbx>` (the domain is
     a required value: the step checks it is the server's own). `--backup` without `--to-usb` is refused with that second line.
   - *Changed since:* req 193 (2026-12-17) — on an install line the stick carries the bucket, the server's key and the backups'
     encryption key (made by dash and saved in KeePass before the stick is written, or an earlier server's from there); the server
     switches its backups on by itself at its first start (`selfprivacy-backup-setup`) and the step at the end only looks
     (`tools/check_backup.py`). The step on its own (`./dash run backup.backblaze …`) still works over SSH, as below.
   - **Before anything is asked:** `tools/b2_api.py look` — does Backblaze's API answer from this network (a sign-in without a key; the
     server needs it every day too)? Then the keyID and applicationKey are asked hidden (shape checks `b2_key_id`, `b2_app_key`: the
     one pasted for the other is said so, and a refusal never repeats what was pasted) or read from KeePass; they never go on the stick.
   - **Before the stick is written** (`backblaze_setup`, `b2_api.py setup --domain …`): the key accepted, a master key (else ✗ and
     where to make one) · the server's bucket found by its bucket info `selfprivacy-domain`, or made: private, named
     `sp-<domain>-<8 hex digits>` (bucket names are unique across Backblaze), a deleted (hidden) file kept 30 days as the app sets it;
     two buckets for one domain, or a public one, ✗ · whether it holds restic's repository, and how many snapshots. Then `b2_api.py mint`
     makes the **server's key**: that bucket only, with the app's rights (list buckets, list / read / write files — not delete: a server
     in the wrong hands can hide files, which Backblaze keeps 30 days, but not destroy them). It replaces the master key in the run's
     env: **the master key never leaves this computer**. A key no server took (the run stopped) is deleted when the run ends.
   - **The step** `backup.backblaze` (`tools/add_backup.py`, over SSH with the install's key; `tools/sp_backup_server.py` is the
     program of `python3 -`, its settings in that stream only) talks to the server's own API (GraphQL on 127.0.0.1:5050, its token
     from `/etc/selfprivacy/secrets.json`): the domain is the server's, restic and rclone are on the API's units, the server backs up
     nowhere else (dash never moves a server's backups). **New backups** (an empty bucket): `initializeRepository` (provider
     BACKBLAZE, the bucket, the server's key) — the API makes the encryption key, restic's password —, automatic backups every day
     (`setAutobackupPeriod` 1440) keeping the last 3 by hand, 7 daily, 4 weekly, 12 monthly, 2 yearly (`setAutobackupQuotas`; the app
     can change both), a first backup of the server's own settings (`startBackup` `selfprivacy-api`: userdata.json, secrets.json,
     the DKIM keys), its job followed to the end. The encryption key is read back from the API and written for dash to a file only
     you can read (`~/.config/selfprivacy/backup-keys/<bucket>.key`, 0600, never over an existing one) — never shown, never in a log.
     **Backups that are there** (a new server for the same domain): the encryption key from KeePass (*SelfPrivacy backups
     <bucket>*), else that file, else asked hidden; `initializeRepository` with it as `localSecret` joins the repository without
     making one. The API does not refuse a wrong key, so the step does: the snapshots reloaded, `isInitialized`, and as many listed as
     this computer counts at Backblaze — else ✗ "the encryption key given does not open the backups", nothing changed. A joined server's
     automatic backups stay off until you have restored (in the app: Backups ▸ a snapshot ▸ Restore; then switch them on there) — a
     new server's first backups would otherwise push the old ones out by the quotas.
   - **Passed when** (answers1's test), from THIS computer with the server's own key: the bucket holds the repository and at least
     one snapshot (`b2_api.py count`). Then (`backblaze_after`) a new encryption key goes into your KeePass database as a NEW entry,
     *SelfPrivacy backups <bucket>* (user name: the domain; a note on what it opens) — `KeePass.add`: an entry that is there is
     never changed; read back before the file is removed; should KeePass refuse it, the file stays and dash says where. The keys an earlier server had for the bucket are deleted (`b2_api.py prune`).
   - **The image carries restic and rclone** — the backend's `nixos/sp-backup.nix` (new): both on the PATH of the API and its worker,
     and `/var/dkim`; the image's API service had neither, so a backup failed on the server. The catalog's `image_needs` makes the
     install line refuse an image without it before the stick is written (as req 203). A server installed before it is refused by the
     step ("Install it again from a new stick"); a change in the backend reaches a stick only once it is on the public `main`.
   Code: dev-dashboard `tools/b2_api.py`, `tools/add_backup.py`, `tools/sp_backup_server.py`, `tools/b2_standin.py` (new),
   `catalog.json` (`backups`: `backup.backblaze`; install.usb's text), `dash` (`--backup`, `backblaze_first`, `backblaze_setup`,
   `backblaze_after`, `KeePass.add`, the shape checks), `app_matrix.js`, `docs/howto/howto.json` + `docs/howto/b2-master-key/`;
   backend `nixos/sp-backup.nix`, `flake.nix`. Tests: `python3 tools/test_backup.py ./dash` (a stand-in for B2's API; no account, no
   server), `bash tools/test_backup_vm.sh --flake <backend dir>` (NixOS VMs with the real API 3.9.2, restic 0.18 and rclone 1.76
   against the stand-in: new backups made, the key kept, daily on; a second server finds them, a wrong key refused, the right one joins
   with autobackup off; the first server's key pruned; a file the first server backed up restored on the second). **NOT verified:** a
   run against a real Backblaze account (none yet; only `b2_api.py look` was run against Backblaze), the app's restore screen (the
   VM test restores through the API the app calls), and a real install with the new image (the backend must be on the public `main`).
   - **2026-12-23, the first real Backblaze account** ("This chat is to ensure you fix the backblaze backup and restore functionality.
     I have a backblaze-b2-cloud-storage master application key"): Backblaze accepted the key, and `b2_api.py setup` refused it as
     lacking every right. Backblaze tells a key's rights in three shapes by API version — v1/v2 `allowed.bucketId`, v4
     `allowed.buckets` (a list), and **v3, what the tool asks, in `storageApi` itself** (`capabilities`, `bucketId`, `bucketName`,
     `namePrefix`), while the tool and the stand-in both expected `allowed` on v3 (guessed the same way, so the tests agreed with
     each other and not with Backblaze). Fixed in both; `test_backup.py` §2b now pins the three shapes as Backblaze sent them.
     Second: on the Tailscale route the server's `userdata.json` holds your tailnet's domain (req 234), so `sp_backup_server.py`
     refused the server as "for tail….ts.net, not for <yours>"; it now also takes the domain the stick's installer wrote to
     `/etc/nixos/domain`. **Verified against the real account** with a throwaway domain (made and deleted again; the account holds
     0 buckets and 0 keys after): `look`, `setup` (made: private, the domain in its info, hidden files 30 days; run again: found),
     `mint` (list, read, write; delete and other buckets refused by Backblaze), `count`, `prune`, `drop`; and restic 0.20 through
     rclone 1.76 exactly as the API runs them, with the server's limited key: init, two backups, a restore, `forget --prune` (restic's
     deletes become hidden files — the key may not delete, and need not), `check`, a wrong encryption key refused. The VM test
     (`test_backup_vm.sh`, stand-in) passed with the fixes. **Then run against the user's real server** (01:40, over the tailnet —
     the laptop was on another network; `--ip <the server's tailnet address>`, `--env DOMAIN=<the --domain of its install>`, not the
     ts.net one): the master key asked once and saved in KeePass, the bucket made, the server's key made, the repository made, the
     encryption key saved as "SelfPrivacy backups <bucket>", daily backups on, the first snapshot counted at Backblaze — **pass**.
     The req 212 gate stopped the first attempt (the server had rebuilt itself since its install, req 215) AFTER the key had been
     asked and the bucket made; `--allow-dirty` ran it. Then a restore through the API, as the app does it: a marker file in
     `/var/dkim`, a backup, the file deleted, `restoreBackup` of that snapshot — the file back, the API and nginx still up.
     Open: the gate should look before the Backblaze questions; the app's restore screen was read, not clicked.

206. **The Cloudflare route with ONE thing from you at Cloudflare — an API token: the install line makes the tunnel, its routes and the five names itself.**
   - **Asked 2026-12-10**, step 5 of the user's answers (`selfprivacy-private/feedback/answers1.md`): "Let the install line do the
     Cloudflare clicks, with an API token." Until then a new user made the tunnel on Cloudflare's Tunnels page, added its five
     routes (*Routes ▸ Add route ▸ Published application*, ten fields and a TLS switch each) and pasted the tunnel's `eyJ…` token
     into dash (reqs 192, 196).
   - **What stays by hand:** the Cloudflare account; the domain at Cloudflare (bought there, or added there with its nameservers set
     at the registrar — req 196/197 look at that); and, once, ONE **API token** — dash.cloudflare.com/profile/api-tokens ▸ *Create
     token* ▸ *Start from scratch* (name *selfprivacy*), an Account policy with *Cloudflare Tunnel · Edit* and a Zone policy for
     your one domain with *DNS · Edit* and *Zone · Read*. It starts with `cfut_` (an account token, `cfat_`, made under *Manage
     account ▸ Account API tokens*, works too; older tokens are 40 characters without a prefix) and is kept in KeePass, entry
     *Cloudflare API token*. The how-to says so: `cf-api-token` v1 (new, checked 2026-12-10 against Cloudflare's docs, a schematic
     of 12 frames); `cf-tunnel-create` stays in the manifest as the old version of the step.
   - **The line is the same:** `./dash run install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> --reach cloudflare --name buy`
     (and the step alone, `./dash run reach.cloudflare-buy --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY> --env
     DOMAIN=<YOUR_DOMAIN>`). What dash asks is the API token (the catalog's `asks`: `CF_API_TOKEN`, check `cf_apitoken`, `"stick":
     false`, KeePass title *Cloudflare API token*). A tunnel token pasted there is refused with "dash makes the tunnel and its token
     itself now"; a Global API Key (`cfk_…`, or 37–45 hex characters) and an Origin CA key (`v1.0-…`) are refused by name; two
     tokens in one paste, or none whole, are refused. `cfut_` / `cfat_` / `cfk_` words are redacted from every record, log and
     recorded command, like `eyJ…`.
   - **Before the stick is written**, after the checkouts (req 195) and the look at the registrar and Cloudflare's public DNS (req
     196, now with `--api`: what dash is about to make is a note there, not a ✗), dash (`cloudflare_setup`, through
     `route_api_setup`) runs the entry's `api_setup` tool, `tools/cf_api.py setup --domain <YOUR_DOMAIN> --fresh`, with the token in
     its environment only:
     1. *the token:* accepted (else ✗: mistyped, cut off, run out, deleted), active; *the domain:* among the zones the token may see
        (else ✗ with the token page), the zone is exactly the domain (a name inside a bigger zone is refused: its names would be two
        levels down), active at Cloudflare (Pending ✗ with its nameservers and the Overview page; paused ✗). The token may read the
        records and the tunnels (else ✗ naming the permission). Any ✗ here: nothing is changed.
     2. *one question*, only where something would be lost: a server connected right now to a tunnel that has to go (it would lose
        its way in), a tunnel dash did not make (made by hand) to be deleted, a record of an earlier provider in a name's way. All of
        it is listed and asked ONCE (`SP_CF_REPLACE_OLD=yes|no` where there is no terminal; no terminal and no answer = no). No = ✗,
        nothing changed.
     3. *a NEW tunnel* on every install, named `selfprivacy-<your domain>-<date>-<time>` and managed by Cloudflare (`config_src`
        cloudflare): an earlier install's tunnel token stops working, as an install makes a fresh SSH key (req 190). On the step
        alone the tunnel the names point at is kept, so the server's token stays good.
     4. *its five routes:* api cloud git matrix meet `.<domain>` → `https://localhost:443`, certificate verification off (the
        server's certificate is its own), then `http_status:404`; routes the tunnel has for other names are kept; nothing is
        written when they are right already. (The check stays off on purpose: with it on, the tunnel would stop when the
        server's self-signed certificate runs out after 397 days, and the server does not make a new one yet — that comes
        first; then the API can set *Origin Server Name* and *CA Pool* on these same routes.)
     5. *the five names:* `CNAME <name> → <tunnel id>.cfargotunnel.com`, Proxied, with the comment *SelfPrivacy server: made by dash
        (req 206)* — a record of another tunnel changed in place, a record in the way deleted (after the yes).
     6. *earlier tunnels:* an earlier install's tunnel is deleted; one that also routes names that are not the server's only loses
        the server's names. A tunnel with a server still connected first gets a new secret (its server can no longer reconnect),
        then its connections are dropped, then it is deleted.
     Then `cf_api.py token` fetches the token of the tunnel all five names point at; it takes the API token's place in the run's
     environment (`CF_TUNNEL_TOKEN`) and the stick carries it to the server as before (req 193). **The API token never leaves this
     computer** and is never on the stick. Then the look of req 196 once more, on the new tunnel (up to four looks, 10, 20 and 30 s
     apart, while Cloudflare publishes). Exit 1 from the setup stops the run with "(set up first: <stick> not written, no disk erased)" and the
     same line to run again; exit 3 (the API not reached) stops it as well — the server would have no tunnel.
   - **On the server, nothing new:** `tools/add-cloudflare.sh` gets the tunnel token from the stick (or over SSH on the step alone)
     and keeps every check of req 196 after the tunnel connects (the routes it was sent, the way in). Run by hand without dash it
     still asks a tunnel token, and says that dash makes it with an API token.
   - **The story** (setup-map, Cloudflare ▸ bought domain): cf1 *Make one API token, keep it* (the how-to `cf-api-token`), cf2 *One
     line: dash makes the tunnel and the names* (it carries the command), cf3 *The same line installs; the tunnel dials out*;
     reinstall and restore make a new tunnel and keep the addresses. The item the user keeps is labelled *API token*, the one on the
     server *tunnel token*. cf5's gap "after a reboot the tunnel is gone" was out of date (the tunnel is a service of the server
     since req 193) and is gone.
   - *Changed by this:* req 192 (the asked secret), req 196 (`--api`: notes for what dash makes; the routes now come before the
     install), FR162's `cf-tunnel-create` (superseded by `cf-api-token`).
   Code: `tools/cf_api.py` (new: `look` / `setup` / `token`), `dash` (`cf_apitoken`, `cloudflare_setup`, `route_api_setup`,
   `CF_API_TOKEN` in `SECRET_ENV`, the `cfut_`/`cfat_`/`cfk_` redaction, `api_makes` on the stick), `catalog.json`
   (`reach.cloudflare-buy`: `asks`, `api_setup`, `api_makes`), `tools/cf_check.py` (`--api`), `tools/add-cloudflare.sh` (one line),
   `docs/howto/howto.json` + picture, `checks/fr145_cloudflare_steps_apply.py`, `checks/ui_howto.py`, `checks/howto_check.py` (a
   profile page has no account in its address). Tests, without the internet, a Cloudflare account or a server: `python3
   tools/test_cf_api.py ./dash` (a stand-in Cloudflare API: a new account set up; a hand-made tunnel with a server connected —
   no / yes; another name's route kept; an earlier provider's record — no / yes; a reinstall with the old server off and on; the
   step alone; the token kinds; Pending, not visible, inside a bigger zone; the command line; and dash's own `cloudflare_setup`
   against it), `python3 tools/test_cf_check.py ./dash` (`--api`), `python3 tools/test_install_args.py ./dash` (the ask, the shapes,
   a whole run: the setup once before anything, the chain gets the tunnel token and never the API token, a failing setup stops
   it), `python3 tools/test_app_at_end.py ./dash`, `python3 tools/test_ts_check.py ./dash`, `bash tools/test_cf_reach.sh`.
   **NOT verified:** anything against Cloudflare's real API — no API token was made or used for this requirement; the stand-in's
   answers are written after Cloudflare's OpenAPI schema and docs (read 2026-12-10), not recorded. The first real run is the
   user's next install (req 159): its hand-made tunnel is then replaced by a new one, after a yes.
   *Changed by req 207:* six names and routes — `auth` too (Kanidm, Nextcloud's login).

207. **The server the stick installs is upstream SelfPrivacy's own server configuration, and Nextcloud runs on it from the start.**
   - **Asked 2026-12-10**: "do step 4" — step 4 of `selfprivacy-private/feedback/answers1.md`: "Make one service really run on the
     installed server: Nextcloud. Not Jitsi. With upstream's Nextcloud module (your choice, 2026-12-10): its 'latest' is Nextcloud
     34." Before this, the installed server (`nixosConfigurations.selfprivacy-https`, the backend's `nixos/sp-box.nix`) had the names
     in nginx and "enabled" in its settings file, but nothing ran behind `cloud.`, `git.`, `matrix.`, `meet.`; and the app's switch
     for a service started `sp-nixos-rebuild.service`, which that server did not have.
   - **Built.**
     - **One install path**: the stick lays `/etc/nixos` out as on every upstream SelfPrivacy server and installs
       `nixosConfigurations.default` from it — the backend's `server/` (upstream's `flake.nix` template, with OUR API fork as the
       API input; its `flake.lock`; `deployment.nix`), the backend's `nixos/` as `altnet/`, and, never in git, `userdata.json`
       (the domain, the boot loader — systemd-boot on UEFI, GRUB on the disk's by-id name on BIOS —, Nextcloud on),
       `authorized_keys`, `domain`, `hardware-configuration.nix` (`installer/sp-install.sh`: `lay_out_config`, `userdata_file`).
       `nixosConfigurations.selfprivacy-https` and `nixos/sp-box.nix` are gone; what the stick adds to upstream's configuration is
       `nixos/sp-server.nix` (+ `sp-install-key.nix`, `sp-cloudflared.nix`, `sp-tailscale.nix`, `sp-backup.nix`). The app's switches now work as
       upstream's do: the API rewrites the same `flake.nix` and rebuilds.
     - **Nextcloud 34** (upstream's module, its `latest`), with **Kanidm** for the logins: a user made in the app (the API) is a
       person in Kanidm, in `sp.full_users` and through it in `sp.nextcloud.users`; Nextcloud's login button sends the browser to
       `auth.<domain>`. The API fork keeps its users in Kanidm, as upstream does (API `repositories/users/__init__.py`;
       `SELFPRIVACY_USERS=json` only on Manager's Tor VM and HTTPS test modules, which have no Kanidm).
     - **Certificates**: no DNS provider's token is given, so no certificate is ordered (the order and its timer are off); the ACME
       module's own self-signed ones serve. Where the server calls itself over HTTPS (the API → Kanidm; Nextcloud → Kanidm's OpenID
       settings) that certificate is accepted: a CA file of the system's authorities plus the ACME module's CA for the API,
       `user_oidc` `httpclient.allowselfsigned` for Nextcloud — `auth.<domain>` is 127.0.0.1 on the server itself.
     - **Six names**: Nextcloud's login goes to `auth.`, so every route needs `api`, `auth`, `cloud`, `git`, `matrix`, `meet`
       (`tools/cf_check.py`, `tools/cf_api.py`, `tools/add-cloudflare.sh`, `tools/finish_box_setup.sh`, the stories,
       `network_explanations.md`). With the API token (req 206) the install line makes all six itself; a tunnel made before has
       five, and the install line's look says `auth` is missing.
     - **The Tailscale route** keeps working: Funnel gives ONE name and hands nginx that name; upstream's nginx sends unknown names
       to a 404 server, so the API's vhost also answers for `*.ts.net`. Nextcloud and Kanidm are not reached from outside there
       (until req 234: on a stick install each is a machine of its own in your tailnet).
     - **Nothing goes to SelfPrivacy's own machines because of a setting of ours**: the server's binary cache is cache.nixos.org only
       (upstream's `cache.selfprivacy.org` forced out), and the image carries the sources the server's `flake.lock` names (the same
       store paths as the backend's inputs — `checks.server-pins` compares revisions and content hashes), so `nixos-install` fetches
       nothing from git.selfprivacy.org — checked with no network at all. **Still upstream's behaviour:** the API asks
       git.selfprivacy.org every 12 hours for upstream's suggested services; when the app turns on ANOTHER service, the API adds that
       service's module to `flake.nix` and nix fetches it from git.selfprivacy.org; and a rebuild after a garbage collection
       removed the sources fetches them again from there.
   - **The check**: `./dash run L2.server` (catalog; repo the Manager, run in `backend/`) — `nix build .#checks.x86_64-linux.server`
     starts the configuration for a made-up example.org in a throwaway VM: the API answers through nginx; a made-up `*.ts.net` name
     reaches the API and a name nobody set up gets 404; Nextcloud is installed (34.0.6) and the API lists it enabled and ACTIVE; a
     user made through the API is in Kanidm and in `sp.nextcloud.users`; Nextcloud's login button answers 303 to
     `https://auth.example.org/ui/oauth2?client_id=nextcloud…`; then the plug is pulled with every certificate file emptied (as a
     power cut right after the first start can leave them) and the server comes back with new ones — the API and Nextcloud answer
     (`selfprivacy-acme-ca-check`: the ACME module remakes its certificates at every start, its own CA only when the key is
     missing — an empty one is removed first); no unit failed. Then `checks.server-pins` and
     `tests/server_layout.sh` (the installer's own functions lay `/etc/nixos` out for a UEFI and a BIOS computer, and that
     evaluates: domain, boot loader, Nextcloud at cloud., SSH by the key only, the route services' conditions, no certificate order).
     `tools/test_usb_vm.sh` also asks the installed server's `status.php`.
   - **Verified 2026-12-10**: the VM check passed (API 0930f0d6, the plug pull included; 201 s); the API's whole suite on
     0930f0d6 (1016 passed, its PAM VM test too); `server_layout.sh` all ok for both firmwares; a VirtualBox USB install of the
     new image (`tools/test_usb_vm.sh --firmware efi --nvme --token`): 35 ok — after a power cycle without the stick the API
     answers and Nextcloud answers ("versionstring":"34.0.6"), and the used stick erases nothing; `./dash run L2.backend
     --net tor` and `--net https` pass on the new Manager and API (tor-tests 8b07f19);
     `test_cf_check.py`, `test_cf_api.py`, `test_cf_reach.sh`, `test_sp_install.sh`, `test_install_args.sh` and the four parity
     checks pass. **NOT verified:** a real install, a login with a password through Kanidm in a browser, Nextcloud through
     Cloudflare or from the app — the test that counts is a fresh install, the app, Nextcloud in a browser (req 159).
   - **Seen on the real server, 2026-12-11** (the user; installs of 2026-12-10 and 2026-12-11): Nextcloud through Cloudflare streams
     a full-HD film to a phone in another house, on another network. Jitsi, switched on in the app, fails as soon as a second person
     joins (a tunnel carries no UDP 10000: parked). Nextcloud is 34 — upstream's module's latest; asked *"for nextcloud also pick the
     newest version"*, the user then chose upstream's module (*"For 5 yes use upstream"*), while nixos-26.05 offers 35.
   - **The test VM's two gaps, put right** (asked 2026-12-10: *"it has no hostname in its settings, and its Kanidm admin reset fails
     … Can we fix that?"*): its `userdata.json` names `hostname` (`selfprivacy`, as the installer writes); with
     `SELFPRIVACY_USERS=json` the API never calls Kanidm — credential type `any`, no groups, the start-up users migration skipped (API
     c9c3f4ea + 4f750469, Manager 24c710f). A fresh VM: L3 over https 8/8, none of those errors in the API's journal.
   Code: backend `nixos/sp-server.nix` (new), `nixos/sp-cloudflared.nix` (new, out of `sp-box.nix`), `server/` (new),
   `installer/sp-install.sh`, `flake.nix` (`checks.server`, `checks.server-pins`, `nixosConfigurations.sp-server-example`, the
   image's `storeContents`), `tests/server.py`, `tests/server_layout.sh`; API `repositories/users/__init__.py`; dev-dashboard
   `catalog.json` (`L2.server`), the files named above, `tools/e2e_install_usb.sh` and `tools/test_sp_install.sh` (an image must
   carry `nixos/sp-server.nix` and `server/flake.nix`), `tools/test_usb_vm.sh`.
     - **Changed since (2026-12-16):** the matrix's L2 section showed `L2.server`'s runs nowhere — its columns are the nets of the L2 rows'
       `reach_rows`, and this row has none. A row with no net of its own now gets ONE cell per env across the net columns (`renderL2`); its
       command is `./dash run L2.server` (`cellCmd0`, no `--net`).

208. **What a USB install line prints, tidied: the busy stick's "close it" line red, the placeholder name not looked up, the
   installer image built as ONE progress bar, both commands named, no ZFS warning.**
   - **Asked 2026-12-10** (~01:30, while the user's Tailscale install ran; the whole message a paste of its output, then "Fix those
     small issues"): *Your file manager shows the stick in a window: close that window … — make that line red (if it occurs).* The
     rest of the paste showed: `warning: selfprivacy.box does not resolve yet — fine before its records are written, wrong if it is a
     typo` on a Tailscale line (where that name is the placeholder the route replaces — dash itself had stopped looking it up in req
     198, the chain had not); `Running 1 command(s)` before a line that runs two (the install, then `reach.tailscale` on the server
     it installs); `evaluation warning: boot.zfs.forceImportRoot is using the default value …`; and 55 raw lines of the image's build
     log (`nixos-minimal> Parallel mksquashfs …`, xorriso's notes) — req 194 makes long output a progress bar.
   - **Built.** `tools/install_lib.sh`: the busy stick's two lines that say what YOU must do (*Your file manager shows the stick …*
     and *Close what has it open …*) are red when colours are on (`C_BAD`; never in a file). `sp_domain_look` — the chain's look at
     the name, as dash's `domain_check`: `selfprivacy.box` (any case) is said to be the placeholder and never looked up; a known name ✓;
     an unclaimed DuckDNS name stops the run; another name that does not resolve is a warning. `sp_build_reset` / `sp_build_line` /
     `sp_build_end` — `nix build -L` of the installer image as one bar: what nix announces and starts (`these N derivations will be
     built`, `these N paths will be fetched (…)`, `copying path`, `building`) are the bar's parts, the build's own log (`<name>> …`) only
     in the file with its newest line riding on the bar, the flake's own source being unpacked says nothing, a warning or an error shows
     as it is; at the end *N parts fetched and built in 2m20s*, or *nothing to fetch or build: this image was made before*.
     `tools/e2e_install_usb.sh` step 1 keeps the build's whole log in `~/.cache/selfprivacy-usb/image-logs/<moment>.log` (the newest
     ten, owner-only), prints its path, and on a failed build its last 30 lines; the loop runs in the chain's own shell, so the summary
     is said only after nix succeeded. `dash`: *Running install.usb-0d, then reach.tailscale on the server it installs* on an install
     line with `--reach`. The backend (Manager `backend/flake.nix`, the installer image only): `boot.zfs.forceImportRoot = false` —
     the live installer never imports a ZFS pool as its root, so the coming default (26.11) changes nothing there; the server's own
     system never had the warning.
   - **Tests.** `bash tools/test_install_lib.sh`: both lines red with colours on and plain without; the placeholder said and never
     looked up (a stand-in `getent` records every lookup), in capitals too; a known, an unclaimed DuckDNS and a not-yet name; a made-up
     `nix build -L` output → exactly the expected progress reports and lines (no `nixos-minimal>` on the screen, the warning shown), the
     detail file = every line, and an image made before → one line. For real (2026-12-10): the installer image of the backend with the
     change built through the very loop the chain uses — on the screen *2 parts to fetch and build*, 58 progress reports, *2 parts
     fetched and built in 2m20s*; the 64 lines of nix's output in the file; `nix eval` of the image: the ZFS warning gone (main: 1, the
     change: 0). A VirtualBox USB install with that image (`tools/test_usb_vm.sh --firmware efi --nvme`) did not get past the
     installer's start — the VM process itself hung (spinning, deaf to power-off) while the host was loaded by other chats' builds —
     so it proves nothing either way; instead `nix-diff` of the image against main's: the backend's copied source is the ONLY
     difference — the system, its initrd and the squashfs are the same derivations, so the line changes nothing but the warning.
   - *Changed by req 216:* the *Running install.usb-0d, then reach.tailscale on the server it installs* line is in the run's log only.

209. **The second way in: every installed server is also an onion service — Tor, next to its first way in (Cloudflare or Tailscale), or as its only one.**
   *Changed by req 214: Tor is a setting (on from our sticks unless `--no-tor`; the app switches it), the module is upstream's
   configuration's own in our fork of it (`tor/tor.nix`), the onion in `/var/lib/tor/onion/selfprivacy-api`; `nixos/sp-onion.nix` and
   `tools/test_onion_vm.sh` below are gone. Nextcloud's own onion and the diagram's Tor toggle are built (req 214); the app's commands
   at the end changed (req 214, then req 217); on 2026-12-10 the user's real install line passed step 10 through the real Tor network.*
   - **Asked 2026-12-10** (~01:45): "Regarding answers1.md step 6, set up tor as the second way in." The answers (step 6 and their
     *Tor* part): every route is a way *in* and all open routes work at the same time — the server does not choose, the *client*
     does, by the address it was given (the app talks to an address that ends in `.onion` through Tor, to any other over https:
     `graphql_api_map.dart`); but the installed server had no onion service (Tor was only in the Tor VM's build), so Tor as a
     second way in means the Tor module in the real server's configuration. Until then a server whose first way in went away (a
     Cloudflare account closed, a domain not renewed, a tailnet gone) could no longer be reached or managed from outside.
   - **Built.**
     - **The server** — the backend's `nixos/sp-onion.nix`, imported by `nixos/sp-server.nix` (req 207: our part of upstream's
       server configuration) next to `sp-tailscale.nix` and `sp-backup.nix`, and copied into `/etc/nixos/altnet/`, always on: Tor (nixpkgs' 0.4.9) as an onion service only — no SOCKS port, no relay; it only calls out,
       like the tunnel. The onion's key is made on the server when Tor first starts (as the API's token is), in
       `/var/lib/tor/hidden_service` (the Tor VM's folder: one path for every tool); the address stays across restarts, a new install
       makes a new one. Tor hands the onion's port 443 to a web server of its own on `127.0.0.1:7443` (loopback, not in the firewall:
       the onion shares no door with the public names) with what the app uses over Tor — `/graphql` with its websocket, `/api` — and
       a page at `/` (Tor Browser). Its certificate is self-signed for the onion address (an onion needs no authority: the address is
       the key), made after Tor wrote the address, made again when the address changed or within 30 days of its end — at every start
       and by a daily timer, which hands it to the running nginx. Tor can never take the first way in down: without an address the
       certificate is made for `*.onion` after a minute and nginx starts anyway (nginx `wants`, never `requires`, the certificate).
       Its proxy headers are nixpkgs' own, set on each location (`recommendedProxySettings`): upstream SelfPrivacy's server
       configuration, which step 4 installs, turns them on for all of nginx, and headers written by hand would reach the API twice.
       Its port is not 8443: upstream's OpenConnect VPN (ocserv, a service the app can switch on) listens there on every address, and
       nginx — the first way in with it — could then not start.
     - **The install line's last step** (`tools/e2e_install_usb.sh`, step 10, after the tunnel's): `tools/onion_lib.sh`
       `sp_onion_way` — on the server (Tor runs, the address is there, the onion's web server answers for it), then through Tor from
       this computer: a Tor client at `127.0.0.1:9050` (the port the app uses), the running one or one started for you (no sudo, its
       files in `~/.cache/dash-tor`, it keeps running for the app); until the new address answers `/api/version` (10 min at most),
       then `verify_install_native_ethernet.py --transport onion` — the token taken, and a request without it refused (a failure now,
       not a warning: the onion can be reached from anywhere). The address shows only shortened in the run (first 8 … last 6, as dash's
       published records); in full only in a `[dash-app] onion=…` line, which dash takes out of the output and shows only with the
       app's commands at the end — never recorded (req 201's way, as a Tailscale name). No Tor here, or a network that keeps Tor out:
       "NOT checked from this computer" — not a failure; the address is still named. A tunnel that did not connect (step 9) no longer
       ends the run before this step: that is when the second way in counts. Exit 5 = installed and verified, only the second way in
       does not answer: dash records the install as failed and still runs the route after it (`--reach`) — the second way in never
       stands in the way of the first; the backups after it (`--backup`, req 205) run then too. An installer image without
       `nixos/sp-onion.nix` is refused before the stick is written (as req 203's `image_needs`): its server would have no second way in.
     - **The onion route** (`reach.onion`, `tools/add-cloudflare.sh --method none`): the same look; on an install line
       `--domain selfprivacy.box --reach onion` = a server with Tor as its ONLY way in (no domain of yours: the onion is its name).
     - **The app's commands at the end of a run** (`dash` `app_lines`): the public address's two (req 201), then the onion's —
       `./dash app --domain <onion> --token …` (dash starts Tor here when none runs; refuses when Tor here gets nowhere) and
       `./dash apk --domain <onion> --token …` (the phone needs Orbot, Tor for Android, running) — "keep that address with the server's
       other details: it reaches the server from anywhere, also when the first way in does not". The install's mark and the route's
       are merged (an onion from an install that failed is not offered). `./dash app` / `./dash apk` take an onion address as
       `ONION_DOMAIN` and no `--apex`/`--no-apex` (still required for an https address).
   - **Decided alone** (the user was asleep; each one easy to turn): Tor on every install, not behind a flag — a second way in has to
     be there before the first one fails, and it costs a small daemon that only calls out; the key made on the server, not on this
     computer or the stick — nothing new to keep secret here, as the API's token; a loopback port of its own instead of a name rule
     on 443; the full address only at the end of the run.
   - **Verified 2026-12-10** (after step 4, on upstream's server configuration): the backend's server VM
     (`checks.x86_64-linux.server`, Nextcloud 34) — the onion made, 700:tor, the API through 127.0.0.1:7443 (`/api/version`, an
     authorised `/graphql`), its certificate, no SOCKS port, the same address after the pulled plug, no unit failed;
     `tests/server_layout.sh` (UEFI and BIOS) and `tools/test_sp_install.sh` with the real image; `tools/test_onion_vm.sh` — each
     header handed on once with nixpkgs' proxy headers on for all of nginx, the same address and certificate after a restart and a
     power cut, an emptied key, a certificate cut short and a key of another pair each made again at the next start, the daily look,
     nginx and the first way in without Tor; `tools/test_usb_vm.sh --firmware efi --nvme` (VirtualBox, the whole install from the
     stick): the chain's step 10 reached the new onion address **through the real Tor network** from this computer — the token
     taken, a request without it refused —, Tor on the server as an onion service only, 7443 on loopback, and after a power cycle
     without the stick the same address answering over Tor again (and Nextcloud at cloud.). Not tried: a real computer, the app
     itself over Tor against this server (L3), a phone with Orbot.
   - **NOT built:** the app keeping the second address and switching to it by itself when the first fails (the answers: "small app
     change, later"); the services' onion paths (Nextcloud …) — with step 4, once they run on the server; a "second way in" in the
     setup diagram and the matrix; the onion address on the server's screen.
   Code: backend `nixos/sp-onion.nix` (new), `nixos/sp-server.nix` (imports, screen text), `installer/sp-install.sh`
   (`SERVER_MODULES`), `tests/server.py` + `tests/server_layout.sh`, `flake.nix` (openssl in the server test); dev-dashboard
   `tools/onion_lib.sh` (new), `tools/e2e_install_usb.sh`, `tools/test_sp_install.sh`, `tools/add-cloudflare.sh`, `tools/verify_install_native_ethernet.py`, `dash`, `catalog.json`.
   Tests: the backend's `nix build .#checks.x86_64-linux.server` (the real server on upstream's configuration in a VM: the onion
   made, the API through 127.0.0.1:7443 — `/api/version` and an authorised `/graphql` —, its certificate, no SOCKS port, the same
   address after the power cut) and `bash tests/server_layout.sh` (the onion in the evaluated `/etc/nixos`, UEFI and BIOS);
   `bash tools/test_onion_vm.sh --flake <backend dir>` (KVM, VirtualBox stopped; a NixOS VM on the server's nixpkgs with the
   module, a stand-in API and a stand-in first way in: the onion made on the server, no SOCKS port, 7443 on loopback only, the
   certificate for the address and its key's rights, `/api/version`, `/graphql` with the websocket's headers, the page; the same
   address and certificate after a restart and a power cut; a certificate near its end made again by the daily look and served
   without a restart; Tor not starting — nginx still starts, the first way in answers, the certificate is `*.onion`; Tor back with
   a new address — the daily look makes its certificate), `bash tools/test_onion_reach.sh` (the library and the route against a
   stand-in server, Tor network and Tor here: every case above, the address and the token never shown), `python3
   tools/test_app_at_end.py ./dash` (section 6), `bash tools/test_usb_vm.sh …` (the chain's step 10 through the real Tor network;
   Tor on the installed server; the same address answering through Tor after a power cycle).

210. **One KeePass database per server, and a dated copy of it after every run that writes to it.**
   - **Asked 2026-12-10** (~14:30), on `… --backup backblaze --keepass ~/Documents/selfprivacy.kdbx`: "Can you add a timestamp to
     the selfprivacy.kdbx filename? (… when I do multiple runs … I want to be able to see what the latest was, and if I make a
     mistake and actually need an old password from a previous run …, I want to be able to inspect that). Also, at some point I
     want to be able to set up multiple different selfprivacy devices with different credentials, and then if I rerun the install
     command I would lose the credentials given to a different older setup. If you think it is better I name the databases based on
     the target device name I type, do that. (If you have a better suggestion share it with me)."
   - **Decided (Claude, said to the user):** the database is named per SERVER — `--keepass ~/Documents/selfprivacy-<YOUR_DOMAIN>.kdbx`,
     typed by the user as every target is (the explicit-commands rule) — and the timestamp goes on COPIES, not on the database a run
     uses. A new file per run would lose what the next run of the same server needs: the backups' encryption key (a new server
     JOINS its backups with it, req 205) and the account keys; a shared file mixes servers: the entries *Backblaze keyID* /
     *applicationKey*, *Cloudflare API token*, *Tailscale API access token* have one title each, so a second server would read the
     first one's keys, and its own could not be kept (dash never changes an entry).
   - **Built (dash `KeePass`):**
     - a database dash makes, or first writes to, names its server: the entry *SelfPrivacy server*, its user name the run's domain
       (`--domain`, or `--env DOMAIN=`), its notes saying so. A run for another server stops when it opens the database — before
       anything is read or written — and says the file to use (`selfprivacy-<that domain>.kdbx` in the same folder; made when it is
       not there). A database from before names nobody: the first write names that run's server.
     - after every write of a run (the database made, an entry added) the database as the run left it is copied to
       `<folder>/<name>-runs/<name>-<the run's start, YYYY-MM-DD_HH-MM-SS>.kdbx` (0600, the same password; one copy per run, said
       once): the newest copy is the latest run, and an earlier run's values stay readable in its copy whatever happens to the
       database later. A run that only reads makes no copy; a database inside a git checkout gets none (said).
     - every entry dash writes says, in its notes, the run (its start) and the server.
     - unchanged: entries are only ever added, never changed or deleted (an old value stays in the database too); the backups' line
       still requires `--keepass` and makes the file when it is not there — its message now names the per-server file.
   - **Verified 2026-12-10:** `python3 tools/test_backup.py ./dash` section 16b with the real keepassxc-cli (the server named, the
     copy and its contents, the notes, another server refused with nothing read or written, the same server's next run, a read-only
     run without a copy, a second writing run's own copy beside the first, a database from before, a database in a checkout);
     `tools/test_install_args.py`, `tools/test_app_at_end.py`, `tools/test_ts_api.py`, `tools/test_cf_api.py` unchanged and passing.
     Not tried: a real install line with it.
   - **Limit:** the Tailscale and Tor-only routes use the placeholder `selfprivacy.box` as their domain, so two such servers would
     share one name — as they would share the machine name `selfprivacy` in one tailnet today.
   Code: dev-dashboard `dash` (`KeePass`: `server`, `stamp`, `server_of`, `_mark`, `copy_path`, `_keep_copy`; `git_checkout_of`;
   `cmd_run`). Tests: `tools/test_backup.py` (section 16b).
   *Changed by req 216 (2026-12-12):* a new database is named `selfprivacy_<domain, dots as _>_<date>_<yourname>.kdbx` (the user's
   format), asked for when the line has no `--keepass`; a run for another server is pointed at a file of that form; the dated copies
   per run are unchanged.

211. **The Cloudflare API token in one form, filled in: dash shows a link that opens Cloudflare's token form with the three permissions already chosen — you choose your domain and create it.**
   - **Asked 2026-12-10**, after the first real install line with req 206 stopped at *<YOUR_DOMAIN> is not among the domains
     this token may see*: the user had made the token from scratch and put every permission in the token's Account policy (*DNS
     Settings*, *Registrar* …) — the Zone part was missing. "Is there an easier way to make the api token?" — "yes build the
     prefilled token link."
   - **The link** (`tools/cf_api.py` `token_link`, `link --domain <YOUR_DOMAIN>`): Cloudflare's *template URL* for an ACCOUNT token
     (developers.cloudflare.com, *API token template URLs*, read 2026-12-10) —
     `https://dash.cloudflare.com/?to=/:account/api-tokens&permissionGroupKeys=<the JSON, URL-encoded>&name=SelfPrivacy%20<domain>`.
     The JSON: Cloudflare Tunnel · Edit by its permission group ID `c07321b023e944ff818fec44d8203567` (only an account token's form
     takes an ID, and Cloudflare Tunnel has no short key; the ID is the one Cloudflare's Terraform list gives the group under its old
     name *Argo Tunnel Write* — a group keeps its ID through a rename), DNS · Edit and Zone · Read by their short keys `dns` / `zone`.
     No account ID (`:account` is filled in by the dashboard; with several accounts it asks which). On the form you choose the
     domains' scope — *Specified Domains ▸ your domain* — then *Review token ▸ Create token*; the token starts with `cfat_`. A key
     the form cannot place is named in a notice on the form (Cloudflare's docs); then *Cloudflare Tunnel · Edit* is added by hand
     under *Entire Account* — dash says so, and the look after the paste names what a token lacks. A user token (`cfut_`, req 206's
     way) still works the same.
   - **Where it shows:** above dash's question for the token (the catalog's ask item `"link": "tools/cf_api.py"`: dash runs
     `link --how --domain <DOMAIN>` and prints its lines — the link on a line of its own, the choice left, what to do on a notice;
     the question says `cfat_…`); in every fix of the look that needs a new token (refused, run out, the domain not seen, no DNS,
     no tunnels) instead of the profile page; in the how-to `cf-api-token` **v2** (checked 2026-12-10 against the template-URL page,
     *Account API tokens* and the tunnel-API page; a schematic of 8 frames; v1 stays); in story step cf1's caption (FR169).
   - **An account token's account:** `verify` found it only in `/accounts`, which a token with only these three permissions may
     not list; it now also takes the account the domain's zone names (Zone · Read is in the token).
   - **NOT verified:** the link has not been opened in a real Cloudflare account here (no login from this computer): that the form
     takes the Tunnel group's ID, and what it looks like, is the user's first click.
   Code: `tools/cf_api.py` (`TUNNEL_EDIT_ID`, `TOKEN_FORM`, `TOKEN_KEYS`, `token_link`, `make_token`, `link`, `verify(token, domain)`),
   `dash` (`ask_link`, `cf_apitoken`'s words), `catalog.json` (`reach.cloudflare-buy`'s ask: `link`, `why`, `prompt`),
   `docs/howto/howto.json` + `docs/howto/cf-api-token/cf-api-token.v2.2026-12-10.gif`, `checks/fr145_cloudflare_steps_apply.py` +
   `docs/diagrams/setup-map.json` (cf1's caption). Tests: `python3 tools/test_cf_api.py ./dash` (section 7: the form in every fix,
   an account token that may list no account; 9b: the link — Cloudflare's address, the three keys, the name, no ID of the account —,
   `link`, `link --how`, the how-to's link = dash's; 10: dash's question with the link above it), `checks/ui_howto.py` (the deep link
   is the form; no 32-hex string in the caption but the Tunnel group's public ID), `tools/howto_docs_check.py` (v2's 13 texts on
   Cloudflare's live pages).
   *Changed by req 216:* on an install line the screen shows *Paste your Cloudflare API token below (cfat_…).*, *No token yet? Log
   in and make it at:* and the link; the other lines go to the run's log.

212. **A step against an installed server looks three ways — the server, GitHub, this computer — and only "the server changed since it was installed" stops it.**
   - **Asked 2026-12-10**, after the user's install line passed and its Cloudflare step was refused with *stale-box … selfprivacy-api:
     box=c9c3f4ea vs code=4f750469*: the stick had installed API c9c3f4ea (what the public repo pinned when it was built), and another
     chat moved this computer's Manager pin to 4f750469 during the install. The server was exactly what was installed; only the
     reference had moved. "Can you distinguish … 'It is what you installed, but it is not what is on github'?" — "should it be 3
     checks? What you just said it should install, what the current local state is, what the github state is?" — "yes."
   - **The three looks** (dash `box_three_checks`, printed under the step by `print_box_checks`):
     1. **the server** — its running system (`/run/current-system`) against the one written when it was installed (its stamp,
        req 84): the same = ✓; **changed since it was installed** (rebuilt or edited on the server) = ✗, the run is refused as
        `server-changed` (`--allow-dirty` forces it: flagged, `box_stale`, the matrix's *⚠ server changed*). A stamp without a
        running system, or one that cannot be read: a note.
     2. **GitHub** — the pins the server was installed with against what a NEW install would put on it now: the lock file of
        Manager's `origin/main` (`github_side`: the checkout's fetch, once a minute at most; offline = the last fetched state, said
        so) — the stick is built from the public repo's default branch. Newer there = a note: *API 4f750469 since the server was
        installed (it has API c9c3f4ea) — a new install takes it; this run tests what the server has*.
     3. **this computer** — Manager's checkout against GitHub (behind: `git pull`; ahead: on no server a stick installs; changes not
        committed: on no server either), and the API checkout (behind, uncommitted, not what Manager pins): a note.
     Without GitHub (no `origin/main`, no lock), look 2 says why and look 3 compares the server with this computer's checkout.
   - **Which checkouts no longer stop such a step** (`server_side`): for a step against an installed server (an entry that needs a
     box, `--on` a box setup: the reach.* and backup.* steps, an L3 run against a box), Manager's and the API's checkouts are not
     what runs — the server carries that code — so their behind / uncommitted / pin state is look 3's note, not a refusal, both in
     `checks_first` (req 195; `entry_state(…, setup)`) and when the step starts (`run_entry`); the run's `config_label` /
     `behind_upstream` / `pin_mismatch` are about the other checkouts only. The app's checkout (an L3 run) still stops a run: the
     app is what such a run tests. An install keeps every check of reqs 88 / 195.
   - **Recorded:** `box_newer` (`github`: [{pin, server, github}], `github_ref`, `github_why`, `local`: the notes) next to `box_stamp`
     / `box_live`; a result on older code than GitHub's is a pass of the code the server has. `./dash verify-box` prints the same
     three looks (exit 1 only when the server changed since it was installed).
   - **Changes:** req 88 (a checkout behind its upstream blocks the run) no longer applies to Manager's and the API's checkouts for a
     step against an installed server; the old *stale-box* refusal (the server's pins against this computer's lock) is gone.
   Code: `dash` (`_api_same`, `_pin_diff`, `_lock_pins`, `server_side`, `github_side`, `box_three_checks`, `print_box_checks`,
   `entry_state`, `checks_first`, `run_entry`, `cmd_verify_box`), `app_matrix.js` (the flag's words). Tests: `python3
   tools/test_install_args.py ./dash` (req 212 section: the case of 2026-12-10 not refused, a changed server refused, no running
   system / not readable, the same as GitHub, same files, behind / ahead / uncommitted, GitHub as last fetched, no GitHub, the
   printed lines, `server_side`, `entry_state` / `checks_first` of a step against a server, `github_side` on a real checkout with a
   local "origin").

213. **A new house: when the server cannot get online by itself, its screen asks for a wifi — the one thing ever typed on the server.**
   - **Asked 2026-12-10**, after the user restarted their server in another place, without its wifi and without a cable: *"it
     rebooted but does not ask what the wifi is … Can you ensure it does prompt that if it cannot find the network"* — the design of
     answers1.md ("Wifi in a new house"; next_steps1.md B.1). The exception to req 193's rule (nothing typed on the target) is the
     user's own, of 2026-12-09: the wifi, *"ONLY IF IT CANNOT FIND IT AUTOMATICALLY"*. It closes the table's `move-wifi` row.
   - **Where:** the server's own configuration — Manager's `backend/nixos/sp-wifi-prompt.nix` and its script `sp-wifi-prompt.sh`,
     imported by `sp-server.nix`, copied by the installer into `/etc/nixos/altnet/` (its `SERVER_MODULES`). Nothing of upstream's
     changes, nothing on the stick, no dash step: a server installed from a stick built after this has it.
   - **When:** `selfprivacy-online-watch` runs all the time. Online = a default route AND cache.nixos.org's port 443 answers a
     connection (the place the server takes its software from: no request, no third party it does not use already; online, the
     routes are looked at every 30 s, and the connection made again when they changed — a wifi gone — or after 10 minutes).
     Without internet it asks NetworkManager to look for wifis every minute (a saved one is joined by itself as soon as it shows
     up) and after **2 minutes** starts `selfprivacy-wifi-prompt` on tty1 in place of the login text (`chvt 1`; getty@tty1 comes
     back when it ends).
   - **The screen:** *SelfPrivacy has no internet.* — the cable in words (none / plugged in, getting an address / plugged in, but
     no internet through it) and every saved wifi (not found / in range, but not joined / joined, but no internet through it); the
     wifis in range by number, strongest first, with bars (`█`: the console's own font has it; no ✓ or ✗ there, so the words carry
     the meaning, in colour) and *(no password)* for an open one; `0` a wifi not in the list (by its name: a hidden one); Enter
     alone looks again. A number's password is asked *Password of wifi "X", the one on your router.* (so it does not contradict
     the console's *No password works here*, which now also says that the screen asks for a wifi after 2 minutes), with *Alt+S
     shows or hides it as you type* under it (see the follow-up).
   - **Joining:** nmcli makes the connection (it writes the wifi's name the way NetworkManager reads it), autoconnect off; the
     password is then written into that connection's own file under `/etc/NetworkManager/system-connections/` (root only; spaces,
     tabs and backslashes escaped as a key file wants them), as the installer writes the stick's wifi, and `nmcli connection load`
     reads it — never on a command line, and **no secret agent**: after a wrong password NetworkManager asks an agent again for a
     new one (`wifi_secrets_get_secrets` with *request new*, which `auth-retries` does not count), so an agent that knows the
     password (`nmcli … passwd-file`) hands back the same wrong one until nmcli's wait runs out — the first VM runs showed *Timeout
     expired (90 seconds)*, also with `auth-retries 1`; without an agent it gives up at once: *Secrets were required*. Joined:
     autoconnect on, joined by itself after every start; an older saved connection of that wifi (an old password) is removed.
     WPA2/WPA1 = wpa-psk, WPA3 only = sae, OWE, open; a company's wifi (802.1X) and WEP are refused in words. A wrong password:
     *That password did not work for "X". Try again, or pick another number. (This screen reads the keyboard as a US one.)*, its
     connection removed; no answer within a minute: *"X" did not let this server in within a minute (a wrong password, or too far
     away?)*. Joined: *Connected to "X". It is saved …*, then *Online by wifi "X".* and the screen goes back to its normal text
     after 10 seconds.
   - **By itself:** the prompt looks at the network every 5 seconds while it waits for a number (a number half typed is kept): a
     cable or a known wifi that works closes it — *Online by cable.* Ctrl-C does not end it. No wifi device: it says so and asks for
     a cable. A prompt that ended for any other reason is started again by the watch within seconds. What it does goes to the
     journal (`journalctl -u selfprivacy-wifi-prompt`), never a password and never onto the screen.
   - **Follow-up, 2026-12-10 ~21:00 (the first real try):** in a new house the user typed the wifi's password six times, sure it
     was right, and the screen kept saying *no internet* — *"Can there be something wrong with how you try to make it connect?
     Give me the option to show the password when I type it."* Which answer the screen gave is not known yet. What changed:
     - **The password can show — Alt+S** (the user, 2026-12-16: *"make alt+s toggle show and unshow password"*): it is read key
       by key; hidden it shows as one `*` per character (its length, never itself), **Alt+S** shows it as it is typed — what was
       typed so far too — and Alt+S again hides it; kept until the prompt closes. Backspace takes the last character back, Enter
       ends it; arrows, function keys and Alt with another letter do nothing. The terminal stays "no echo, key by key" for the
       whole password, between two keys too (a fast typist's keys never show), and is put back after it — also when the prompt
       is ended meanwhile (the installer ends its menu once it is online). Alt+S on the console is Esc then `s` (the US keymap's
       `alt_is_meta`, the kernel's default meta mode); `s` + 128 (a console whose Alt sets the 8th bit) counts too. The stick's
       installer shows this same menu (req 216), so the same keys work there. The screen is drawn again after a try, so a shown
       password does not stay there. (First built 2026-12-10 ~21:00 with *type only `s` and Enter*, VM-tested but left
       uncommitted in a worktree; on main since 2026-12-16 with Alt+S.)
     - **The look at the internet, in two:** the check's NAME is looked up (20 s allowed: upstream's configuration puts 1.1.1.1
       and 1.0.0.1 before the router's resolver) and each address is tried on its own, IPv4 first, 5 s each. Before, ONE
       connection to the name took 8 s in all: a network whose IPv6 swallows packets (an address and a route, but nothing gets
       through) — or a slow first resolver — made a working wifi look like *no internet*. The VM test's "internet" was an IP
       address, so it never looked a name up; now it is a name with both addresses, the access point hands out IPv6 and
       swallows port 443 over it, and the old look is shown to fail there.
     - **What the server sees, on the screen:** for every cable or wifi that is connected but has no internet, one line: its
       address, whether the router answers (ping), whether the name was found, IPv4 and IPv6 each *it answers* / *no answer*.
     - **Why a join failed, on the screen:** NetworkManager's own error and up to three lines of what it and the wifi chip
       (wpa_supplicant) logged during that try (*4-Way Handshake failed - pre-shared key may be incorrect*, *timed out*,
       *ASSOC-REJECT*, *-> failed (reason …)*), so a photo of the screen tells a wrong password from a radio that does not get
       through.
   - **Not done:** the keyboard is read as a US one (the console's keymap: a password with characters that sit elsewhere on another
     layout must be typed as on a US keyboard); a cable into a router without internet keeps the default route on the cable while a
     wifi with internet is joined (NetworkManager prefers the cable) — the server then still counts as offline. (Since req 216 the
     stick's installer shows this same wifi menu after 3 minutes without internet.)
   Code: Manager `backend/nixos/sp-wifi-prompt.nix`, `backend/nixos/sp-wifi-prompt.sh`, `backend/nixos/sp-server.nix` (import, the
   console's text), `backend/installer/sp-install.sh` (`SERVER_MODULES`). Tests: `bash tools/test_wifi_prompt_vm.sh --flake <backend
   dir>` — a NixOS VM on the server's nixpkgs with simulated wifi: mac80211_hwsim, an access point in a network namespace of its own
   with two wifis and a hidden one, DHCP and IPv6 (RA), "the internet" a name with an IPv4 and an IPv6 address whose port 443
   answers over IPv4 only; QEMU's own network card as a cable without internet; the stick's wifi of the old house saved. Checked:
   the prompt after the set time and not before, the screen's words, a wrong password shown as one `*` per character and refused
   within 75 s with NetworkManager's and the wifi's own words and nothing saved, a number typed slowly, the right password with spaces — saved 600 root, read back
   through NetworkManager —, the password on no screen and in no journal, the prompt's own lines in the journal and not on the
   screen, the wifi gone and back (closed by itself), a restart (joined by itself, no prompt; the old one-connection look fails in
   this network), `0` and a hidden wifi by its name — its password hidden as stars, shown with Alt+S (QEMU's `alt-s`: the console's
   own keymap), hidden again, shown again, a character taken back with Backspace —, joined while the internet is down (said so,
   with the line of what the server sees) and closed by itself once it is back, an older connection removed, no wifi device.
   Manager's `bash backend/tests/server_layout.sh`: the installed layout carries it (the watch on, 120 s, tty1).

214. **Tor, a switch: on by default from the stick, `--no-tor` leaves it out, the app turns it on and off — and each service can have an onion address of its own.**
   - **Asked 2026-12-10** (~21:00), after the answers to `tor_questions.md` (the user's four issues: a `--no-tor`; the app choosing
     Internet or Tor; switching Tor off on the server, kept; per service Tor and/or https): *"Build the full solution. Don't stop untill
     you are done and have verified that it works."* — the answers' build steps 1–4 (step 5, later: the app falling back by itself, a
     Kanidm onion, Tor-only services). Weighed against what the two maintainers said in the forum (threads 104 and 110): Tor is a
     setting, off unless switched on, as kirill's "simple checkbox"; upstream's own mechanisms (userdata.json, a module option with a
     `meta` block, the API's settings pattern); nothing sent upstream.
   - **The server** — upstream's server configuration's own option, in OUR fork of it
     (`selfprivacy-over-alternative-nets/selfprivacy-nixos-config`, branch `flakes` = upstream's 827123b + one commit; its `FORK.md`):
     `tor/tor.nix`, `selfprivacy.tor.enable` = userdata.json `"tor": {"enable": …}` (off unless set, as upstream would want it). While
     on: the API at an onion address of its own (`/var/lib/tor/onion/selfprivacy-api`, NixOS's own folder for an onion: before this
     `/var/lib/tor/hidden_service`; every tool reads both), each service that asks at one of its own — each a copy of the service's
     own nginx block (taken as data, nothing written twice) on a loopback port (the API 7443, then 7444 …), with a self-signed
     certificate for that address, answering only for it (421 for any other name); no SOCKS port, never a relay. **Nextcloud's**
     module has the setting `onion` ("Also reachable over Tor"), shown by the app with its other settings without a line of app
     code; on, Nextcloud has its own onion and takes `*.onion` names. Switching Tor off keeps the keys: on again = the same addresses.
     Manager's `nixos/sp-onion.nix` is gone; the server's flake (`backend/server/flake.nix`) and the backend's pin the fork and its
     Nextcloud module, and the stick carries their source (nothing fetched during the install). A service the app installs later comes
     from the same fork (the API builds its address from the configuration's).
   - **The install line**: `--no-tor` (with `--to-usb` only; refused with `--reach onion`, where Tor is the only way in; `--env TOR=off`
     is written down as `--no-tor`). The stick's `/sp/tor` tells the installer: Tor and Nextcloud's onion on, or both off. Step 10 with
     Tor off: no Tor on the server, as asked (exit 5 if Tor runs anyway). An image whose server is not on the fork, or whose installer
     writes no Tor setting, is refused before the stick is written. Fixed on the way: step 10 under `set -e` ended the run before it
     could tell its cases apart (req 209's).
   - **The API** (our fork, `tor-support`): `system.settings.tor { enable onionAddress }`, `changeTorSettings(settings: {enable})` (into
     userdata.json; the app's rebuild applies it), `Service.onionUrl`. An address is shown only while Tor is on, the running system has
     Tor, the service's `onion` setting is on (the API always has one) and Tor has made it — a configuration without the Tor module
     (upstream's update channel, picked in the app) shows none. The old Tor-only VM's paths (`services/onion_routing.py`) stay: that VM
     still uses them.
   - **The app** (our fork): it learns a server's onion address, and its services' onion links, from the server (every 10 minutes; an
     API without Tor = nothing of this shows). **Server ▸ Settings ▸ Onion service (Tor)**, under SSH: a switch, the address with a copy
     button; like SSH it queues a change, the rebuild applies it. It never cuts the way the app is on without a word: a server whose
     name IS its onion keeps Tor on ("Tor is this server's only way in"); switching off while this device goes over Tor asks first.
     **Top right**, only while the server has an onion next to its name: one icon (a globe / a lock) → "Reach this server over:
     Internet · Tor", with whether Tor runs on this device (its SOCKS port, Orbot on a phone); the choice is per device and kept; over
     Tor a service's page shows its onion link (or its public one with "internet only"). The server switching Tor off = back to the
     internet by itself.
   - **dash's last lines** (`app_lines`): ONE pair of commands (the public address), the onion named as the second way in ("the app
     learns it from the server by itself"), and in grey `./dash app --domain <onion> …` for when the first way in does not work at all.
   - **The setup diagram**: a look-only toggle **Tor: On · Off** (not in the matrix key), last in the bar, for a USB install with a
     public route; Off adds `--no-tor` to the install line in every USB story (`checks/req214_tor_apply.py`, the eighth script; `says`
     now reword commands too — `flow.js`, `docs/gen_flow_svg.py`).
   - **Decided alone** (each easy to turn): Tor stays ON by default on OUR sticks (a second way in has to be there before the first
     fails; `--no-tor` to leave it out) while the fork's option is off by default (upstream's servers do not change); Nextcloud's onion
     goes with it from the stick; the fork's branch is `flakes` (the branch the servers follow, upstream's name), not `tor`; the old
     subpath routing stays in the API for the Tor-only VM (the answers said out); the app's "Stable channel" stays upstream's — the
     fork shows as a custom channel.
   - **NOT built:** the answers' step 5. Until the fork is on GitHub, a real server cannot rebuild (a rebuild fetches the
     configuration by its address; the stick's install needs nothing). *(Changed by req 215: the fork is on GitHub since
     2026-12-10, 23:40 — public, default branch `flakes` —, and the stick's lock pins every input a rebuild needs.)*
   - **Verified** (2026-12-10, 21:00 to 23:20; this laptop; nothing pushed, so every run used the local commits):
     - **The fork**: `checks.tor` (the module alone: both onions' web servers from the copied blocks, their certificates, 421
       for any other name, the keys kept from off to on), `checks.first-boot-tor` (a whole server: the API and Nextcloud at their
       onions) and `fmt-check` pass on the committed tree.
     - **The API**: the whole suite, 1035 passed and 1 xfailed (the Tor tests among them; black clean).
     - **Manager**, with the locks on the fork and the API: `checks.server-pins`; `tests/server_layout.sh` (27 checks, also with
       the stick's nix 2.34.9 and no network at all: the stick needs nothing from GitHub); `checks.server` (both onion addresses,
       the API tells the app both, Nextcloud's login page over its onion, so `*.onion` is a trusted domain); `checks.server-no-tor`
       (a server without Tor; the API switches it on and off; the keys stay; no address while the running system has no Tor).
     - **The app**: the whole suite, 2686 passed and 3 skipped. The 351 failures are main's own: the same 347 Widgetbook catalogue
       goldens and 4 behaviour tests, by name. `flutter analyze` adds nothing; the format is clean.
     - **dev-dashboard**: `test_install_args`, `test_app_at_end`, `test_onion_reach`; the eight diagram scripts leave
       `setup-map.json` as it is; in the browser `ui_tor`, `ui_backup`, `parity_cmds`, `ui_na_help` and `ui_controls`, with 0
       problems. The matrix checks need the git-ignored `testresults/` folder: in a worktree, which has none, the matrix page
       never reaches "networkidle" and they time out, so main's folder was linked in for them.
     - **Two whole USB installs** in VirtualBox (EFI, from a new ISO; `tools/test_usb_vm.sh`):
       - Tor on (`--keep`): both onion addresses made on the server, no SOCKS port, 7443 and 7444 on loopback only; https and
         Nextcloud 34.0.6 after a power cycle, with the same onion address. The run was stopped after that: what followed needed the
         Tor network (below), and the used-stick checks ran in the second install;
       - `--no-tor`: every check ok, none failed. The stick said Tor off, step 10 found no Tor, and userdata.json says Tor off with
         no onion for Nextcloud. There is no Tor service, no onion key and nothing on 7443 or 9050, still none after a power cycle.
         The used stick erases nothing in a second computer.
     - **The app's switch, server side**, on that server (`tools/test_tor_switch_server.sh`: what the app does on Apply, i.e.
       `changeTorSettings` and then a rebuild job, polled):
       - off: no Tor unit, nothing on 7443/7444, the API says off with no address and no onion links, https answers, the keys stay;
       - on again: Tor runs with the same two addresses, the API shows them, both onion web servers answer.
       The first rebuild needed one thing first, see "Found on the way".
     - **The app itself** on that server: `tools/test_app_tor_route.sh … --tor-standin 19050` (headless, the real API, a private
       /etc/hosts; screenshots looked at):
       - "choose": the app learns the onion address, the icon top right appears, the sheet takes this device over Tor, and Nextcloud's
         page shows Nextcloud's own onion;
       - "tor-only" (example.org leads nowhere): the app comes back on Tor and loads the server's details over the onion alone,
         including the resource charts and "General information" below them.
   - **NOT verified**:
     - **The Tor network**. That evening this laptop's network let https through but no Tor relay (all twelve probed; its Tor stayed at
       "Bootstrapped 5%"), as on 2026-11-04. So step 10 says "NOT checked from this computer", and the app ran with
       `--tor-standin`: a SOCKS port (`tools/onion_socks_standin.py`) that hands the two onion names to the server's onion web servers
       over SSH, as Tor hands an onion connection to its target. It is NOT the Tor network. (The app's SOCKS library sends the name with
       a NUL at its end; Tor reads it as a C string, and so does the stand-in.)
     - A real computer, a phone (Orbot), the `--no-tor` install on hardware.
   - **Found on the way**: upstream's API adds the monitoring module to the server's flake at its first start
     (`migrations/add_monitoring.py`), at the configuration's own address. So the server's FIRST rebuild locks it from GitHub, and
     with the fork not yet on GitHub every rebuild fails ("could not read Username for 'https://github.com'"). The test locks it as
     nix would from GitHub (with `--copy`). Also: a KVM test and a VirtualBox VM cannot run at the same time on this laptop (the KVM
     guest dies with "KVM: entry failed, hardware error 0x0"). *(Changed by req 215: the stick pins the monitoring module from the
     start, and `--copy` is gone — a run that writes the server's lock by hand proves nothing, req 159.)*
   Code: the fork (`tor/tor.nix`, `sp-modules/nextcloud/module.nix`, `configuration.nix`, `checks/tor.nix`, `flake.nix`, `FORK.md`);
   Manager `backend/flake.nix` (+ lock), `backend/server/flake.nix` (+ lock), `backend/nixos/sp-server.nix`, `backend/installer/
   sp-install.sh`, `backend/tests/` (`server.py`, `server-no-tor.py`, `server_lib.py`, `server_layout.sh`), `nixos/sp-onion.nix` removed;
   the API (`actions/tor.py`, `graphql/queries/system.py`, `graphql/mutations/system_mutations.py`, `graphql/common_types/service.py`,
   `graphql/queries/backup.py`, `services/service.py`, `tests/test_graphql/test_tor.py`); the app (`fork_routes.dart`, `tor_repository.dart`,
   `tor_api.dart`, `tor.graphql`, `tor_settings.dart`, `server_settings_*`, `tor_setting_tile.dart`, `server_route_choice.dart`,
   `route_choice_button.dart`, `route_choice_sheet.dart`, `service.dart`, translations, tests and catalogue cases); dev-dashboard `dash`,
   `tools/e2e_install_usb.sh`, `tools/onion_lib.sh`, `tools/install_lib.sh` (`sp_iso_cat`), `tools/add-cloudflare.sh`,
   `tools/make_keepass_db.sh`, `tools/e2e_install_native_ethernet.sh`, `catalog.json`, `flow.js`, `docs/gen_flow_svg.py`,
   `docs/diagrams/setup-map.json`, `checks/req214_tor_apply.py`; `tools/test_onion_vm.sh` removed (the fork's `checks.tor` tests the module
   where it lives). Tests: `tools/test_usb_vm.sh` (`--no-tor`; Nextcloud's onion), `tools/test_tor_switch_server.sh` (the switch, server
   side), `tools/test_app_tor_route.sh` + `flutter/torroute_flow_test.dart` (the app; `--tor-standin` = `tools/onion_socks_standin.py`),
   `checks/ui_tor.py` (the diagram's toggle), `tools/test_install_args.py`, `tools/test_app_at_end.py`, `tools/test_onion_reach.sh`,
   `tools/test_sp_install.sh`.

215. **A server installed from a stick rebuilds with nothing done by hand: its lock pins every input from the start — the monitoring module too — and the fork it fetches is on GitHub.**
   - **Asked 2026-12-11**, quoting req 214's *Found on the way*: *"Also fix: Until the fork is published, no server installed from a
     stick can rebuild, so the app's Tor switch can't take effect on a real server. On the test VM I wrote the missing entry into the
     server's lock file by hand, the way nix would after fetching from GitHub; with that, the off/on test passed."* A run that works
     around a bug by hand proves nothing (req 159).
   - **Two causes:**
     - *The fork was not on GitHub.* A rebuild fetches the configuration (our fork of upstream's selfprivacy-nixos-config) and the API
       by the commits the server's `flake.lock` names, from their addresses — as upstream's servers fetch theirs from
       git.selfprivacy.org: the stick carries them for the install only, and the server's nightly clean-up (`nix-gc.service`, 03:15)
       takes them out of its store. Fixed by req 214's push (2026-12-10, 23:40): `selfprivacy-over-alternative-nets/
       selfprivacy-nixos-config` is public (default branch `flakes`), as is the API's `tor-support`; both fetch without a login.
     - *The monitoring module was not pinned.* Upstream's API adds `sp-module-monitoring` to `/etc/nixos/flake.nix` at its first start
       when the file lacks it (`migrations/add_monitoring.py`: the configuration's own address with `dir=sp-modules/monitoring`) and
       turns monitoring on in `userdata.json`. Nothing locked it, so the server's first rebuild locked it from GitHub — at whatever the
       fork's branch held by then, next to a configuration of the stick's commit: two commits of one repository in one system.
   - **Fixed in the stick (Manager `backend/server/flake.nix` + `flake.lock`):** the server's flake names the monitoring module from the
     start, with the very text the API would write, and its lock pins it like Nextcloud's: the configuration's own commit and content
     hash, `dir=sp-modules/monitoring` (the same source the stick carries: the install fetches nothing). The API's migration then finds
     it and adds no input; it still turns monitoring on, which the next rebuild does, as on every upstream server. The module does
     nothing while it is off (all of it under `mkIf cfg.enable`). *(Changed by req 218: the installer turns monitoring on itself, so it
     runs from the first start; the migration then finds nothing to do.)*
   - **Checks that keep it so (Manager):**
     - `checks.server-pins`: `server/flake.lock` pins every input of `server/flake.nix`; each `sp-module-<name>` sits at the
       configuration's own address with `dir=sp-modules/<name>` and its commit; monitoring and Nextcloud are there. Three broken copies
       are refused, each with its reason (no lock entry; another folder; no monitoring input).
     - `tests/server_layout.sh`: the laid-out `/etc/nixos` (UEFI and BIOS) pins every input of its `flake.nix` — also with no network
       and an empty fetch cache.
     - `checks.server` (the server in a VM): after the API's first start, add_monitoring ran (monitoring on in `userdata.json`, no error
       in the API's journal) and every input of `/etc/nixos/flake.nix` is one the stick's lock pins (`SERVER_FLAKE_LOCK_INPUTS`, put in
       front of the test script by the flake). The VM's server gets the modules a real one gets (`spServerParts`: monitoring and Nextcloud).
   - **The switch test, without help** (`tools/test_tor_switch_server.sh`): `--copy` is gone (it copied sources onto the server and wrote
     its lock: by hand). Before the switch: `flake.lock` pins every input of `flake.nix`; then the server's own nightly clean-up
     (`nix-gc.service`), so the rebuilds work from what a server keeps. After: `flake.lock` as it was (nothing locked from GitHub), the
     configuration's source in the store, and the server reaches its configuration's address on GitHub (`nix flake metadata --refresh`,
     asked only after the rebuilds).
   - **Verified** (2026-12-11, 00:00 to 01:45; this laptop; the Manager and dev-dashboard changes uncommitted in worktrees):
     - **Manager:** `checks.server-pins`, and three broken copies refused, each with its reason; `tests/server_layout.sh` (29 checks,
       also with no network and an empty fetch cache); `checks.server` and `checks.server-no-tor` pass. `checks.server` with main's
       `server/flake.nix` and `flake.lock` stops at the new step: *the API's first start added inputs the stick's flake.lock does not
       pin: ['sp-module-monitoring']*.
     - **A whole USB install in VirtualBox** (UEFI, an NVMe disk, an image built from this change; `tools/test_usb_vm.sh --keep`;
       started again from nothing after the first run died at 00:24 with VS Code's extension host): the chain ended with exit 0 after
       9 minutes; the server's `flake.lock` pins `selfprivacy-nixos-config`, `sp-module-monitoring` and `sp-module-nextcloud`; the API's
       first start turned monitoring on. All its other checks pass (35 ok): the used stick (marked, no credential on it,
       its image intact; in another computer it erases nothing), the server without the stick after a power cycle (https, Nextcloud
       34.0.6, the same onion address). Its 4 failures are the Tor network's: step 10 *NOT checked from this computer*, and after the
       power cycle the API's and Nextcloud's onions through Tor.
     - **The switch on that server** (`tools/test_tor_switch_server.sh`, twice — the second time with the final script, its git
       progress output kept off the screen): *tor switch: all ok*. The clean-up kept the configuration's source (something the running
       system keeps names it); both rebuilds locked nothing and fetched nothing from GitHub (the rebuild's journal); after the first one
       monitoring runs (prometheus, node-exporter, cadvisor); the server reaches its configuration on GitHub by itself (2726c72).
   - **NOT verified:** the Tor network (this network still keeps Tor out: Tor here stays at "Bootstrapped 5%"); a real computer.
   Code: Manager `backend/server/flake.nix` (+ lock), `backend/flake.nix` (`spServerParts`, `checks.server-pins`, `serverCheck`),
   `backend/tests/server_lib.py` (`first_start_adds_no_input`), `backend/tests/server.py`, `backend/tests/server_layout.sh`;
   dev-dashboard `tools/test_tor_switch_server.sh`, `CLAUDE.md`, req 214's text.

216. **An install line's screen says less; one log of the run keeps everything (the short version on the screen, the whole in the log).**
   - **Asked 2026-12-11**, after a real install line's output: *"Fix the CLI with the improvements.md and the original.md change towards
     proposal.md … Less is more. (The logs may still be more detailed because they will be used for debugging.)"* — up to the
     `====` line (before step 8, VERIFY); from step 8 on nothing changes here.
   - **One log per run:** a run that writes a stick, asks a secret or sets up a company's side opens `~/.cache/selfprivacy-usb/run-logs/<start>.log`
     (0600, the newest twenty kept) and names it first (*== Log output at: ==*). dash's own screen goes into it as plain text; the tools it
     starts get its name as `SP_RUN_LOG` and show the short version (`tools/runlog.py`: `brief` / `say` / `keep` / `detail`); the chain marks
     a line for the log only `[sp-detail] ` (`sp_detail` in `tools/install_lib.sh`) and dash puts it there. Without a run log (the chain or a
     tool run by itself, the tests) every line is shown, as before. A test that runs `cmd_run` gives `RUN_LOGS` (or `SP_RUN_LOGS_DIR`) a folder
     of its own — never the real one.
   - **Before anything is written:** the registrar's look as one short line per point that is right (*DNSSEC: off*; a point to put right shows
     whole, and only then the note *(Read from the registry … Automatic renewal shows only there.)*); *USB drive preparation* (the path in
     *(You gave: …):*, a blank line, the ▶ drive, then *Type ERASE to delete all its data and prepare the USB stick (blank = abort)*; three
     other answers: nothing written);
     *Configuring Cloudflare for the X tunnel* with the token's question, then the API's ✓ lines and the look's, short (the look's own heading
     *Cloudflare: is X ready for the tunnel?* shows only when Cloudflare has a ✗); *Wifi*: the password is
     compared with the one this computer is connected to that wifi with (the key both make, PBKDF2; `nmcli -s` as you) — a wrong one is asked
     again, a computer on another wifi says *not checked*. **New:** the wifi named by `--wifi` is looked for in a scan before any question
     (2026-12-11: a typing mistake stopped the run at the chain's step 0 — after the questions, after the tunnel was made anew).
   - **The chain:** steps 0, 1, 6, 6b and 7 only in the log when they pass (a failure and what you do stay on the screen); step 2 asks sudo's
     password as *to ERASE the USB stick* and ends *✓ done — you may REMOVE the USB from this device*; step 3 is three `>>>` lines; step 4
     greys the disks that are never erased; the `====` line before step 8.
   - **The stick (Manager `backend/installer/sp-install.sh`):** its log marks a detail `~ ` (nixos-install's own lines too), a heading `## `,
     a count `[sp-progress] …`. The countdown's ✓ lines, then *✓ countdown over — <disk> is erased once the internet is there* (it is erased
     at step 1/6, not before). The countdown line shows twice: under the chain's *The server's disk* step and under the stick's step.
     *✓ checked: what the server waits for at its start (/ and /boot) is on this disk, under those IDs*; 4/6 shows one line above its bar,
     *reading the configuration and working out what this server needs (minutes without news are normal) …*. Log only: an *EXTRA CHECK:*
     label on the registrar line and the Cloudflare block's last line *<domain> exists in DNS ✓*.
     *(This section as it is, accepted 2026-12-17. The user's proposal had: "Type ERASE delete all its data (and prepare the usb)", the
     registry note gone, the heading "Configuring cloudflare for the <domain> tunnel" only, "✓ Erasing completed.", the countdown once,
     "✓ checked: startup procedure and IDs", 4/6 the bar only, and the two log-only lines on the screen.)* **Getting internet access:** a cable at once; else the stick's wifi, tried in the background and counted down
     for 3 minutes (`SP_WIFI_WAIT`); then, on a computer with wifi, the state `wifi` and the installed server's own wifi menu
     (`nixos/sp-wifi-prompt.sh prompt`) on its screen — a wifi picked there goes onto the server's disk too (the stick's own then only when it
     is another wifi); 60 minutes in all with a wifi device, 10 without. Then *Installing SelfPrivacy for X on DISK*, steps 1/6 to 4/6,
     *✓ installation finished*, **5/6 verification** — each ✓ on a line of its own, *starts with the server* only once the installed system
     wants the unit (looked at in it). **6/6:** the state `remove-stick`, *TAKE THE STICK OUT NOW*; the computer restarts as soon as the
     stick is out (*>>> Great — the stick is out. Restarting now.*, 3 s), so its firmware cannot start the stick again; not out within 10
     minutes (`SP_STICK_OUT_WAIT`): it restarts anyway. Once the stick is out nothing on it can be started: the wait, the restart, `follow`
     and the screen use bash alone (`nap`: a read on a pipe nobody writes to). The screen shows ✓ as *ok* (its font has none).
   - **Verified** (2026-12-11, this laptop, the changes uncommitted in worktrees): `test_install_args.py`, `test_cf_api.py`, `test_cf_check.py`,
     `test_registrar_check.py`, `test_ts_check.py`, `test_app_at_end.py`, `test_backup.py`, `test_sp_install.sh` (with the Manager worktree's
     installer), `test_install_lib.sh` (all but *pins dir*, which looks for Manager next to the checkout: a worktree has none there).
   - **NOT verified:** a USB install in VirtualBox (`tools/test_usb_vm.sh`, updated: it takes the stick out at *TAKE THE STICK OUT NOW*) and a
     real computer; the wifi menu during an install; a stick taken out of a real computer.
   - **Asked 2026-12-12, while the user runs the line itself** (no VM test: *"I just keep running the CLI and telling you what should be
     better"*): what is checked said BEFORE its results (*== Checking if your registrar settings for X work for Cloudflare ==*); the drive
     overview laid out as the user wrote it (*USB drive to write — it will be ERASED.* / *(You gave: <path>):* / blank / the drive /
     the others); a grey line of what dash does during a silent wait (`doing`, never in the log); Cloudflare's question headed *Configuring
     Cloudflare for the X tunnel*; *== Building the USB stick ==* before the image; step 3 — the first line yellow, in the boot lines only
     the keys and the words to look for (*boot menu*, *F12*, *F11*, *F9*, *Esc*, *Secure Boot*, *UEFI*).
     *"Number all the blue == steps/headers with == 1/324, == 2/324 etc."*: a USB install line numbers every blue heading **n/N** — dash's
     own, the chain's and the stick's (relayed, `number_heading`), the looks' (`call_shown`) and the end's; a step's own number (*2.*, *6/6*,
     *10.*) gives way to it. N is `heading_plan` — what the line shows when every step passes (21 for Cloudflare + a wifi + Tor); a step that
     fails or has more to say shows more, and N grows with it. `CHAIN_HEADS` lists the chain's and the stick's, held against both files by
     `test_install_args.py`.
     After *>>> Great — the stick is out. Restarting now.* the screen *"hangs on that quite long"*: the chain stops following the stick at
     once (it waited up to a minute for the dead connection, then up to another), and counts down — *Waiting for the system to come online
     (5 min max). 4:12* — until the installed server answers (*✓ online after 1m42s*); after 5 minutes it says what to look at and goes on
     looking (30 minutes in all, as before: a computer that tries another disk first). Step 10's waits the same, the time on the line itself:
     *10.a Verify this device runs Tor 2:41:*, *10.b Verify the server runs Tor 9:12:* (its *… not yet* lines now for the log). The chain's
     countdown (`sp_countdown` / `sp_countdown_end`, `tools/install_lib.sh`) is `[sp-wait] <left> <most> <text>` lines that dash draws in
     place like the bar (`progress_mark`, `ProgressBar`), the line itself on a terminal of the chain's own, nothing in a pipe. Found on the
     way: in bash 5.3 a plain `wait` inside `$(…)` spins for ever while the script has a background job — the network sweep
     (`sp_sweep_by_key`) now waits for its own pings by number.
     *"checking this computer's checkouts against GitHub … Make that a proper check and give its 3 outputs (local, committed and
     github)"*: *== Checking this computer's checkouts against GitHub ==* and a row per checkout the line is checked on (Manager, the
     API): *local* (✓ no changes / ✗ N files changed), *committed* (its commit), *GitHub* (✓ the same commit / ✗ newer — git pull / ·
     yours has more, not pushed) — `checkout_row`, `checkout_table`, `checks_first(table=True)`; the reasons that stop the run below it, as
     before. Elsewhere a clean state stays silent.
     *"Wouldn't it be better if the command just says: Your keepass database for this setup is over here: <folder> (with filename
     separate so I can go to the folder directly)? Then I have to do less manual work."*: an install line with `--keepass <FILE.kdbx>`
     opens it before the stick is written (*== KeePass database ==*; made when it is not there: its password asked twice) and, at the end,
     dash puts the server's API token (read over SSH) and its onion address there itself — new entries *SelfPrivacy API token (install of
     <date> <time>)*, *SelfPrivacy onion address (…)*, read back (`keep_in_keepass`) — so nothing is stored or typed back by hand; the last
     section, *== Your KeePass database ==*, says *✓ The server's API token and its onion address are saved in it.* and *Your KeePass
     database for this setup is here:*, the folder (a link that opens it) and the file's name on lines of their own.
     *"Just pick a relative position where the keepass is stored by default (or better forcefully ask user where to save it) Ideally you
     trigger the default file save window … fall back to: give path (and verify it exists). Dictate the format like:
     selfprivacy_<date>_<allow user to give it manual tag/name>… Do you think I should allow a default? (I don't ever want the keepass
     database to accidentally pushed)"* — **Decided (Claude, said to the user): no default place**; a USB install line without `--keepass`
     always asks (`choose_keepass`): your name for it (letters, digits, - and _), then where — the desktop's save window (`save_dialog`:
     zenity, else kdialog) with `~/Documents/selfprivacy_<today>_<name>.kdbx` filled in; without a desktop the folder is typed (it must
     exist). A file that is there is your database (opened, never made again or replaced); a new one must keep the format and today's date
     (`KDBX_NAME`; `KeePass.create` refuses any other name for a new one, `--keepass` too) and lie outside every git checkout. The chosen
     path goes into the written-out line (`--keepass …`). Without a terminal the line stops there (add `--keepass`). Never pushed:
     `.githooks/pre-push` refuses a commit holding a KeePass database — by its name (`.kdbx`, `.kdb`) or its first bytes (03 d9 a2 9a),
     not skipped by `SP_PUSH_SCAN=0` — and `.gitignore` names `*.kdbx`, `*.kdb`. Tests that run an install line set `SP_KEEPASS_ASK=0`
     (no database, never a window on the screen).
     Verified (2026-12-12, worktree `cli-cleanup`): `test_install_args.py` (with `SP_INSTALL_SH` = the installer), `test_short_end.py`,
     `test_cf_check.py`, `test_cf_api.py`, `test_ts_check.py`, `test_app_at_end.py`, `test_backup.py`, `test_verify_lan.py`,
     `test_linux_build_dir.py`, `test_onion_reach.sh`, `test_cf_reach.sh`, `test_ts_reach.sh`, `test_install_lib.sh` (all but *pins dir*);
     `test_ts_api.py`'s 3 failures are the same on main before this; `test_app_at_end.py` §8 (a real throwaway KeePass database);
     the name and place asked with stand-ins for the terminal and the window, the pre-push hook on a throwaway repository
     (`test_install_args.py`). NOT tried: the real save window (no window was opened on the user's screen by a test).
     NOT verified: a real install line with these changes.
   - **Changed 2026-12-12, later** (the user, with the question on the screen of their install line): *"Make that: All the servers'
     passwords (its API token, its onion address, the keys this line asks) go into a KeePass database — never inside a git checkout, so it
     can never be pushed. You can give a tag for that database filename (letters, digits, - or _;) it becomes:
     selfprivacy_<domain>_2026-12-12_<yourname>.kdbx … And let the user just type "yourname" in that name format."* — the domain is in
     a new database's name, its dots as _: **selfprivacy_<domain, dots as _>_<date>_<yourname>.kdbx** (`kdbx_dom`, `kdbx_name`,
     `kdbx_name_ok`: this domain, today's date in `choose_keepass`; `KeePass.create` and `--keepass`: the run's domain, any date). The
     question is the user's three lines (*"All the server's passwords …"* — *server's*: one server's, as *its* says; *"You can give a
     tag …; it becomes:"*; the name with `<yourname>` on a line of its own), then the name's start, `selfprivacy_<domain>_<date>_`, as the
     prompt: the user types only the tag after it. Still required (blank: nothing written — req 216's *no default*). A database that is
     there, under any name (the earlier `selfprivacy_<date>_<name>.kdbx` too), is opened as before.
     Tests: `test_install_args.py` (the three lines, the prompt = the name's start, another domain / the name without its domain refused),
     `test_backup.py`, `test_app_at_end.py`, `test_short_end.py`.
   - **Changed 2026-12-12, later still** (the user, after a blank answer to *Password for the NEW KeePass database … (hidden; blank =
     stop)* ended their install line): *"Don't stop on blank here, just tell user: please enter valid password. (Suggest user stores password
     for that keepass database in its original database, require at least 63 characters in length)."* — `KeePass.create`: before the
     question *Store this new database's password in your original KeePass database (the one you already use). At least 63 characters: let
     that KeePass generate it (its password generator), then paste it here.*; the question says *(hidden; at least 63 characters)*; blank or
     shorter: *please enter a valid password: at least 63 characters (that one has N)*, asked again — 10 tries at most (`KDBX_PW_TRIES`: a
     stand-in that answers blank for ever must not loop for ever), Ctrl-C stops. `SP_KEEPASS_PASSWORD` for a new database must be 63+ too
     (`KDBX_MIN_PW`). Opening a database that is there is unchanged (any password; blank there still stops).
     Tests: `test_backup.py` §16 (the real keepassxc-cli: blank, short, two that differ, then made; blank for ever: 10 tries, nothing made;
     a 62-character SP_KEEPASS_PASSWORD refused), `test_app_at_end.py`, `test_install_args.py`.
   - **Changed 2026-12-12, once more** (the user, with that section of their install line on the screen): *"Way to verbose"* — wanted:
     *"All the server's passwords (its API token, its onion address, the keys this line asks) go into a KeePass database. /
     selfprivacy_<domain>_2026-12-12_<something>.kdbx / Specify Password for that Selfprivacy Keepass file (& store it in your own keepass
     database)(min 63 chars): / V saved. That's it. And don't type the filename twice, just let the user the name/tag in that format in
     that one line. First ask the user the folder before it saves the filename or anything … Don't open the file browser, just let user
     paste path in cli (The gui annoyed me)."* — `choose_keepass`: that one line, then *Folder for it (paste its path):* (it must exist, be
     writable, lie outside every git checkout; `~` understood; the path of a `.kdbx` that is there = that database, no tag asked — *changed
     since 2026-12-17 (req 228)*: an install never opens one that is there: said, asked again; that one is for `--reinstall`), then the
     name's start `selfprivacy_<domain>_<date>_` as the prompt — the tag typed after it (`.kdbx` typed too is fine); blank or wrong: said,
     asked again (3 tries). The earlier line *Store this new database's password in your original KeePass database …* is gone (the
     question says it); blank or shorter: *please enter a valid password (min 63 chars) — that one has N*, asked again, 10 tries at most.
     **No save window any more** (`save_dialog`, zenity / kdialog: gone). `KeePass.create`: the question in the
     user's words, *(min 63 chars)*, **asked once** (pasted from the user's own KeePass, where it is kept — no second time), then *✓ saved.*;
     *there is no KeePass database at …*, *made ✓ …* and the run's copy (*a copy of the database as this run leaves it …*) go to the run's
     log only (`detail`; on the screen where there is no run log).
     Tests: `test_install_args.py` (the questions and their order, the one line, no window in dash, `~`, blank / no folder / a checkout / a
     bad tag asked again, three tries, a database that is there), `test_backup.py` §16 (the real keepassxc-cli; the screen = the question
     and *✓ saved.*, the rest in a run log), `test_app_at_end.py`, `test_short_end.py`.
   - **The internet wait's line, changed 2026-12-12** (the user, from the server's screen: *"Waiting for a network cable 170 s , then a wifi
     menu (5%) — Make it: Connecting through a network cable or wifi (whichever is quicker) (170s remaining)"*): Manager
     `installer/sp-install.sh` `wait_online` counts down with that one line the whole wait (before and after the stick's wifi is tried);
     without a wifi to join — no stick wifi, or no wifi device — *Connecting through a network cable (Ns remaining)*. The server's
     screen (`paint`) shows the line as it is, without *(N%)*; dash's bar on this computer keeps its own percent. The log lines around
     it (*waiting for the internet — …*, *no internet over a cable — joining the wifi …*) are unchanged.
     Tests: `test_sp_install.sh` (the waits, the painter), `test_install_lib.sh`'s sample (its *pins dir* fails on main as well).
   Code: `dash` (`RunLog`, `open_run_log`, `detail`, `heading`, `child_env`, `ask_secrets`, `wifi_check_here`, `wifi_first`, `install_run_prep`,
   `run_entry`), `tools/runlog.py`, `tools/registrar_check.py`, `tools/cf_check.py`, `tools/cf_api.py`, `tools/install_lib.sh`,
   `tools/e2e_install_usb.sh`, `catalog.json` (the asks' `heading` / `say` / `link_say` / `verify`); Manager `backend/installer/sp-install.sh`.

217. **An install line's screen from step 8 on: each check short, the commands at the end as the user wrote them (proposal2 + proposal3).**
   - **Asked 2026-12-11**, after req 216 (which ends at the `====` line before step 8): *"Just fix the remainder of CLI output that is not yet
     fixed"* — the user's `cli_cleanup/propoasal2.md` (steps 8–11) and `cli_cleanup/proposal3.md` (from the route to the end), *"per thing that
     you write, be concise"*: no check, test or command dropped, each one said short; what only repeats an earlier step goes into the run's log.
   - **Step 8** *VERIFY https works for: X* — *=== 2./3./4. Verify … ===*, the first check (*SelfPrivacy API token=<64 chars>*) right under it;
     `# transport`, the first heading and the summary of a run that passed only in the log (`tools/verify_install_native_ethernet.py`, `runlog`).
     **Step 9** *Verify Cloudflare tunnel runs from server*: *✓ Pass*. **Step 10** *Verify second way in: Tor — … (max 15 minutes)*: *10.a Verify
     this device runs Tor* (Pass, or orange *NOT checked from this computer …*), *10.b Verify the server runs Tor* (*Pass: <short> reachable over
     Tor from this computer*, or *… reachable* + orange *(according to the server's own output)*) — `tools/onion_lib.sh` `sp_onion_way [step]`.
   - **Step 11** *Checking what actually was installed* (req 212's three looks): the install line runs its route with `run_entry(step=11)` —
     short as the install (SP_RUN_LOG), its *▶*, *pass*, *then — make it reachable* lines in the log. **Step 12** (`SP_STEP`) *Verify X is
     reachable from the internet (max 10 minutes)* — *✓ check #1 (0s): https://api.X is live*. The route's headings without news (*public
     reachability*, *0/4*, *3/4*), *box ok*, the stick's tunnel token and tunnel lines (step 9 said it), the registrar's and Cloudflare's looks
     when right (shown before the stick was written: `cf_settings`) and *4/4 done* only in the log; ssh's *Warning: Permanently added* gone
     (`LogLevel=ERROR`). An install line where everything passed keeps *Done. N/N pass* and *View:* for the log.
   - **The end** (`app_sections` / `app_end`): *== Commands for this server (run from this folder) ==* — *Get the server's SelfPrivacy API token
     (the app logs in with it) over ssh with: TOKEN="$(ssh …)"*, *And store it in KeePass (echo "$TOKEN" shows it).*, on a terminal *Now enter
     the SelfPrivacy API token for verification* (hidden; compared with the server's, read over SSH: *✓ valid* / *✗ invalid*, again; Enter skips;
     5 times at most); *Build & run the app on this computer*, *Build the Android app (.apk)* and the integration test (the step's `[dash-app]`
     line carries `setup= l3=run|report reach= name= net=`), all with `--token "$TOKEN"`; orange *The .apk holds your token: put it on your OWN
     phone only.* Then *== Second way in: Tor ==* — *onion:*, the address, *Save it in KeePass.*, typed back for verification, *Build & run the
     SelfPrivacy app on this computer, over Tor*.
   - **The token is checked** before anything is built or run: `./dash app` / `./dash apk` ask the server the app talks to (`api_token_accepted`:
     GraphQL with the token in curl's stdin; an onion through Tor here) — not taken: refused; not reachable: said, goes on; `./dash run … --token`
     compares it with the server's at `--ip` over SSH; an empty one (the TOKEN line not run in this terminal) is refused with what to do.
   - **`./dash app` builds, then starts:** `flutter build linux --debug` (the values in a 0600 file, never on a command line — before, the token
     was on `flutter run`'s), *✓ the app has been built at:* and its path, a link to its folder (OSC 8) on a terminal; `./dash apk` the same
     for the .apk.
   - **Not done** (the user's question in proposal3, left open by them): an .apk without the token in it.
   - **Verified** (2026-12-12, this laptop, uncommitted in worktree `cli-cleanup-p2` on top of req 216's): `test_short_end.py` (new),
     `test_app_at_end.py`, `test_verify_lan.py`, `test_linux_build_dir.py`, `test_onion_reach.sh`, `test_ts_reach.sh`, `test_cf_reach.sh`, and
     req 216's list. **NOT verified:** a real install line, the VirtualBox test (`tools/test_usb_vm.sh`, its strings updated), `./dash app`'s
     build-then-start with a real Flutter, the questions at the end on a real terminal.
   Code: `dash` (`run_entry` `step`, `print_box_checks`, `cmd_run`, `INSTALL_LAST_STEP`, `app_sections`, `app_lines`, `app_end`, `typed_back`,
   `read_box_token`, `api_token_accepted`, `check_token`, `run_token_check`, `link`, `app_binary`, `cmd_app`, `cmd_apk`),
   `tools/verify_install_native_ethernet.py`, `tools/onion_lib.sh`, `tools/e2e_install_usb.sh` (steps 8–10), `tools/add-cloudflare.sh`,
   `tools/cf_lib.sh`.
   *(As it is, accepted 2026-12-17: "public reachability — how will the box be reached …", "0/4 checking the box @ <ip>" and "box ok —
   internal domain …" are in the log only, with the other headings that carry no news; the user's proposal2 had kept them on the screen.)*
218. **A server installed from a stick shows its resource usage in the app from its first start: monitoring is on from the install.**
   - **Asked 2026-12-12**, after *"Why can't I see the Resource usage in the flutter app?"* (answer: the stick installed the server with only
     Nextcloud in `userdata.json`; the API's first start turned monitoring on there — upstream's migration `add_monitoring` — but nothing
     rebuilt the server, so Prometheus never ran, the API answered *Prometheus is not running*, and the app, with no hosting provider to fall
     back on (`server.provider` = `OTHER`), said *Could not load resource usage data.*): *"Yes make the monitoring work from the start. Don't do
     vm now I am still manually testing."*
   - **The installer** (Manager `backend/installer/sp-install.sh`, `userdata_file`) writes `"monitoring": { "enable": true, "location": <the
     system's partition> }` next to Nextcloud — the location the migration would write (the root device's own name, as Nextcloud's); its log
     line says *monitoring on*. The server then runs Prometheus (127.0.0.1:9001), node-exporter and cAdvisor from its first start; the module was
     already pinned on the stick (req 215). The install downloads those three from cache.nixos.org as it does the rest of the system.
     `backend/flake.nix` `spExampleUserdata` (the server VM tests, `nixosConfigurations.sp-server-example`) and `checks.server-no-tor` carry it
     too. A server installed before this keeps monitoring off until its next rebuild (`systemctl start sp-nixos-rebuild`, or the app's
     *Upgrade server*, which also updates every input).
   - **The install line looks** (step 8, `tools/verify_install_native_ethernet.py` `--transport https-lan`): *=== 5. Verify the app's Resource
     usage: the server's monitoring answers ===* — with the token, once the server takes it, it asks what the app's Server ▸ Resource usage asks
     first (its `GetOverallCpuAndNetworkMetrics`, the CPU half). Values → *PASS*. *Prometheus is not running* (looked at for 30 s) or no values
     in 150 s (until Prometheus has two samples, about a minute, the API's CPU query ends in its own error, *list index out of range* — looked at
     again) → *FAIL* with what the app then shows, exit 4. `tools/e2e_install_usb.sh` then names where to look on the server, goes on with steps
     9 and 10, and ends with exit 5 — as when only the second way in fails: dash records the install as failed and still runs the route.
   - **Checks:** Manager `backend/tests/server_layout.sh` (the installer's own `lay_out_config`, evaluated, UEFI and BIOS): *monitoring on from the
     start: Prometheus (127.0.0.1:9001), node-exporter, cAdvisor* — and with main's installer (before this) it FAILS there (*userdata.json None
     None, the server [false, 9090, false, false]*). `backend/tests/server.py` (`checks.server`, a VM) gains *monitoring runs from the first start
     and answers the app's Resource usage* (`server_lib.py` `monitoring_answers`: the three units, then the app's query until values, 4 minutes at
     most) — **written, not run yet**: no VM while the user tests by hand (2026-12-12). `tools/test_verify_lan.py`: the stand-in's monitoring
     answers (PASS), is off (exit 4, the app's words), has no data and then values (PASS), never has data (exit 4); a wrong token never asks it.
   - **Not done yet:** `checks.server` and a whole VirtualBox install with a stick from this; the user's real server (installed before this) still
     needs one rebuild for its charts.
   Code: Manager `backend/installer/sp-install.sh`, `backend/flake.nix`, `backend/tests/{server_layout.sh,server.py,server_lib.py}`;
   `tools/verify_install_native_ethernet.py`, `tools/e2e_install_usb.sh`, `dash` (comments on exit 5), `tools/test_verify_lan.py`.
220. **An install line with `--keepass` also saves the install's SSH key and what you typed during the run.** (Asked 2026-12-15,
     after "Does it also save the tailscale api key …?": *yes save the ssh key and typed tokens in keepass.*) Until now the one way
     into the server as root — `~/.ssh/selfprivacy-<domain>-<when>_ed25519`, made by the run, no passphrase — lived only in that
     folder (a lost laptop = a lost server), and a token typed because the database lacked it was typed again next run.
   - *Changed since:* req 193 (2026-12-17) — the API token saved at the end is the one dash made and the stick carried (read back
     off the server as before); with `--backup backblaze` the backups' encryption key is saved BEFORE the stick is written.
   - **The SSH key:** `keep_in_keepass` adds the entry *SelfPrivacy SSH key (install of …)* — its password the public key's one
     line, its notes where the files live and that `ssh -i` opens the server as root — and fastens the key pair to it
     (`KeePass.attach`: `keepassxc-cli attachment-import`, read back with `attachment-export` into a folder of this run only
     before it counts as saved).
   - **What was typed:** an ask answered by hand while `--keepass` gave a database (the Tailscale API access token, the Cloudflare
     API token, a wifi's password — any ask with a `keepass` title and no `keep` of its own) is remembered in this run's memory
     (`TYPED_KEEPS`) and saved by `keep_in_keepass` once the run made its server — under the ask's own `keepass` title, so the
     next run reads it instead of asking. The ask's "not in KeePass" line says so. Nothing is saved by a run that fails or is cut
     short; what could not be saved is named, with the entry title to use by hand.
   - **The end** (`app_sections`, its *Your KeePass database* part) lists the SSH key and the typed values among what is saved.
   - **Checks:** `tools/test_app_at_end.py` §9 (the real keepassxc-cli on a throwaway database: the entry, the fastened pair byte
     for byte, the typed title, the end's lines, no secret on the screen), `tools/test_install_args.py` (what typing with a
     database records, once per title).

225. **Our forks follow upstream, with upstream's history — the API, the app, the server configuration (req 214) — and nothing is
     sent upstream.** (Recorded 2026-12-16 from the chats of 2026-12-09/10; built then.)
   - **Asked:** *"Bring the API fork up to upstream"*; *"Why can't we update our repos to also use 26.05, if upstream does it why
     cant we?"*; for the app *"make it a clean fork (Ensure upstream doesn't get any pr or noise from me)"*, *"The test servers
     (server*.py, hello_world.py) and the throwaway cert.pem/key.pem are still in the app. Can they be removed"*, *"just name it the
     same as the upstream repo is named"*, *"see what my commit and file changes are w.r.t. upstream and how far behind upstream it is
     (in commits)"*, *"Catch the app up with upstream's 334 commits … on a side branch, then a build and a real run, then main"*,
     *"yes change flutter version"*, and of a daily job on this laptop: *"Make it a weekly CI job on github if that is necessary. Or
     just check it before the push, or trigger it when I/you push"*.
   - **The API** (`main` = `tor-support`): upstream's master merged in on 2026-12-10 (79 commits; a merge, not a rebase — Manager pins
     the API by commit), plus the fixes upstream's own checks asked for; `L1.api-suite` (req 204) runs upstream's CI on it. The
     backend, the stick and the server moved to nixos-26.05 with it, as upstream did (Manager efdc484).
   - **The app** (`selfprivacy-over-alternative-nets/selfprivacy.org.app`, upstream's name): our commits replayed onto upstream
     8b0aa795, the copy it began as (the old history on `pre-fork-history-2026-12-10`); the test servers and the throwaway TLS key
     removed; upstream 0.14.0 (334 commits) merged on the side branch `sync-upstream-2026-12-10`, then main after a build and VM runs
     (L3 over https and Tor — the user's real server was off then). The branch `upstream-master` holds SelfPrivacy's master, copied by
     `.github/workflows/upstream-master.yml` on every push to main, weekly and on demand (nothing runs on this computer); the README
     shows ahead / behind and links both comparisons. Not in upstream's fork network (*"a fork is not the right time now"*). Manager's
     old GitHub address replaced. Manager's GitHub app builds use the app's Flutter 3.44.4 (they pinned 3.32.2 and failed at
     `flutter pub get`; Manager ff78664) — ours is newer than upstream's (3.35.7).
   - **Nothing goes upstream:** the app's `upstream` remote has no push address (`NO_PUSH_TO_UPSTREAM_the_users_rule`); the prepared
     `upstream-pr/*` branches live on our GitHub only.
228. **A first install makes a NEW KeePass database; `--reinstall` reads the old one and asks nothing.** (Asked 2026-12-17,
     `~/selfprivacy-private/feedback/issues/tough0.md` "Next" 0.)
   - **Asked:** *"For the reinstall: The keepass dataset should be available. Perhaps a simple command for: `--reinstall` could be used
     that just takes in the args and keepass database without asking the questions about the secrets in that install CLI script
     (because they are already in the keepass database …). So a diff should be made between store vs read the keepass db. … I think it
     would be best to make the CLI block if a keepass database name is entered that already exists, to ensure old valuable databases are
     not overwritten and to enforce the user to manually delete an unused/archived keepass database, and not just letting the CLI do that.
     That also resolves the issue of the diff because if the install cli stops if the keepass database file already exists, the reinstall
     could do the exact oposite, block if the file does not yet exist."*
   - **A first install** (`./dash run install --to-usb … --domain …`): its database is new. `--keepass <file>` that is there stops the
     line at once — before the run log, the checkouts' look and every question — with what to do: delete or move it yourself, or add
     `--reinstall` (`keepass_line_refusal`). Without `--keepass` the line asks where it goes (`choose_keepass`, req 216): a pasted `.kdbx`
     that is there is no longer opened — said (*… --reinstall --keepass <it>*), asked again; a tag whose name is there already: another
     tag. dash never deletes a database. (Lines that work on an installed server — `backup.*`, `reach.*`, the L3 lines — read a database
     that is there, as before.)
   - **A reinstall** (the same line + `--reinstall --keepass <the first install's file>`): it goes with `--to-usb` only, needs
     `--keepass`, and that file must be there. Once its password opened it, `reinstall_check` looks up every key the line needs —
     `reinstall_needs`: the catalog `asks` of the install (the wifi's password, with `--wifi`), of `--reach` and of `--backup`, their
     titles filled in (*Wifi <SSID>*) — each shown ✓ with its entry, or ✗ with why; one missing stops the line before anything is asked
     or written, naming the title(s), where they go (KeePassXC: an entry with that title, the key as its password) and the way back to a
     fresh install. **Nothing is asked** (`REINSTALL`): a key that is there but fails its check (`ask_secrets`), or the backups'
     encryption key a bucket needs and the database lacks (`_ask_hidden`), stops the line too, never a question. Still asked, as on every
     line: the database's own password, *ERASE* for the stick, and the yes / no of a company's side (Tailscale: delete the earlier
     install's machine; Cloudflare: go ahead with the changes) — those decide what is deleted in your account, they are not keys.
     The written-out line (`cmd_full`) keeps `--reinstall`. What the run adds (the new token, onion address, SSH key) are new entries
     with the run's date, as ever (req 216 / 220), and the run's copy of the database is made (req 210).
   - **The diagram and the matrix:** the setup diagram's Reinstall steps on a USB stick (`tsr1`, `cfr1`, `tcr0`, `v6dr1`, `v6br1`) show
     `… --domain … --reinstall --keepass <FILE.kdbx> --reach …`; the first install's steps never do. Built from the catalog
     (`install.usb` `reinstall_args`) by `checks/ts_step_cmds.py`, `cf_step_cmds.py`, `v6_step_cmds.py`; the matrix's install cell in a
     Reinstall view (`app.js` `cellCmd0`) adds the same, and `checks/parity_cmds.py` compares the two per scenario.
   - **Checks:** `tools/test_reinstall.py` (which database a line may name; `choose_keepass`; what a reinstall reads; the look before
     anything is asked; no question on a reinstall; the written-out line; the real line stopping at once and leaving the file as it was;
     the real keepassxc-cli on a throwaway database), `tools/test_install_args.py` (a pasted database that is there is asked again),
     `./dash setups --check`, `checks/parity_cmds.py`. Not tried: a real reinstall from a stick.

231. **The LAN-cable and wifi install lines are the stick's line without a stick: the same installer, started over the network.**
     (Verify item 58, 2026-12-17: req 190 held for the USB-stick line only — the cable and wifi lines took `--ip`, `--key`, the MAC,
     a local flake path and the wifi's password on the line. The user: *"the question is should you also have correct install
     commands for lan and wifi installs (instead of only for usb installs) right? If yes, then yes."*)
   - **The lines** (catalog `install.cable` / `install.wifi`, their `cmd_template`; the diagram's step commands from the step scripts):
     `./dash run install --over-cable <NETWORK_PORT> --domain <YOUR_DOMAIN>` (a cable from this computer's port straight to the
     server; `--wifi <SSID>` → cable-0d, `--on cable-0b|cable-0c --wifi <SSID>`) and `./dash run install --over-wifi <WIFI_PORT>
     --domain <YOUR_DOMAIN>` (this computer on the router's wifi, the server's cable in the router; `--wifi <SSID>` → wifi-0d).
     `--disk`, `--keepass`, `--reinstall`, `--reach`, `--name`, `--backup` and `--no-tor` work as on the stick's line, and the run is
     the stick's chain (`tools/e2e_install_usb.sh`, `INSTALL_VIA=cable|router`, `NETBOOT_PORT`). dash shows the port with this
     computer's other ports (as the USB drive with the other drives) and refuses a cable line on a wifi port, on the port that is the
     way to the internet, or without any way to the internet; a wifi line on a port without an address. One sudo password.
   - **The installer** (Manager backend): `packages.x86_64-linux.netboot` — the ISO's installer, ONE module list for both (the ISO's
     system is unchanged by it), as a kernel + initrd (about 700 MB: without wifi and graphics firmware, without a channel) and iPXE
     (`ipxe.efi`, `undionly.kpxe`) with a built-in script that asks this computer for the boot script (`installer/netboot-embed.ipxe`).
     The install's public key rides on the kernel's command line (`sp.key=`, `nixos/sp-netboot.nix`): SSH takes that key only.
     It erases nothing until dash has handed it `/sp` and the credentials over SSH — into its memory, the file `/iso/sp/block` (the
     stick's block as a file); `installer/sp-install.sh` reads it there and words everything without a stick (`/iso/netboot`).
   - **The boot server** (`tools/netboot_serve.py`, as root, one install): cable — DHCP, DNS and NAT through this computer's own way
     out on that port (a free private network, the port taken from NetworkManager while it runs); router — proxy DHCP next to the
     router's own DHCP (a PXE menu for the network card's firmware, the boot script's address for iPXE; nothing to set on the router).
     One computer only: the first that loads the installer whole; any other is sent back to its own disk, and once dash has found
     the installer every start does. Its firewall rules go in at the top and come out by the same text; the stop file, the chain
     ending, a TERM or HUP: everything it set is put back. On the wifi line dash shows the computer that started (make, MAC, disks)
     and asks `yes` before it hands anything over (another computer on that network may start from the network too).
   - **Afterwards** the boot server stops, and the chain says where the server's cable goes (into the router; out for cable-0d); from
     there it is the stick's chain: the server found by its key on your network, stamped, verified, the route, Tor.
   - **Tests:** `tools/test_netboot_serve.py` (no root: scripts, dnsmasq configs, rules added and deleted alike, one computer only,
     refusals), `tools/test_install_args.py` (the lines, the setups, the port check, the run plan, the headings, the catalog),
     `tools/test_sp_install.sh` §7 (the installer started over the network), and `tools/test_netboot_vm.sh --flake <backend>` (NixOS
     VMs: cable + UEFI with the firmware's own network boot, router + UEFI, router + BIOS; and the chain itself over a cable up to the
     installer's disk question, everything put back after). Not tried: a real computer and a real router (that needs your sudo).

## The installer's own command, the repos' names (2026-12-17)
232. **The installer is `./selfprivacy`, typed in its own repo, selfprivacy-installer; the tests' repo is selfprivacy-tests.**
    (Asked 2026-12-17, after the repo split (req 230): "Do the github renames" and "Why would the install command be a dash
    command? Isn't another command more sensible?" — the choices: selfprivacy-installer + selfprivacy-tests, `./selfprivacy
    install`.)
    - **The command.** `./selfprivacy install --to-usb <USB_STICK_PATH> --domain <YOUR_DOMAIN> [--reach …] [--backup …]` (and
      `--over-cable` / `--over-wifi`, `--reinstall --keepass …`) is the install line; `./selfprivacy app …`, `apk …`,
      `verify-box …`, `find-target …`, `list`, `spec`, `run reach.* / backup.* …` the rest. `install …` is `run install …`
      (that still works). Where a requirement before this one says `./dash run install …`, `./dash app …` and so on of the
      installer, it reads `./selfprivacy install …`, `./selfprivacy app …` now. A `./dash` typed in the installer's clone says
      what to type instead and does nothing else. The tests keep `./dash` (`./dash run L3…`, `record`, `publish`), the site too
      (`./dash serve`, `setups`, `sync`).
    - **Its hints name the program that runs.** The re-run lines, a run's recorded command and a moved command's pointer say
      `./selfprivacy …` in the installer and `./dash …` in the tests, which load it as their engine.
    - **The names.** GitHub: Manager-Ubuntu-SelfPrivacy-over-alternative-nets → selfprivacy-installer, selfprivacy-tor-tests →
      selfprivacy-tests (GitHub forwards the old addresses); the folders beside each other have the same names. dev-dashboard
      keeps its name and its web address. Every place that names them was changed with them: the programs, the catalogs, the
      CI, the flake references, `bootstrap.sh`.
    - **A run going on is seen under the new name.** `./dash publish` (the tests) waits for an install from the installer's clone
      too (`selfprivacy install`, which writes into the tests' results).
    - **A build made before the rename is started anew.** CMake keeps the folder it made the app's Linux build in
      (`CMAKE_CACHEFILE_DIR`) and refuses to build elsewhere ("Unable to generate build files" — the user's first
      `./selfprivacy app` after the rename, 2026-12-17): `./selfprivacy app` (and the L3 run) remove a `build/linux` made in
      another folder before Flutter builds, as they remove one another compiler configured (req 199).
    - **Not changed:** the recordings made before 2026-12-17 show `./dash run install …` being typed; they show the new line once
      they are made again (`cd selfprivacy-tests && ./dash record all`).

## The Tailscale question's screen (2026-12-17)
233. **The Tailscale API access token is asked in a section of its own, the Keys page on a line of its own.**
    (Asked 2026-12-17, the install line's screen pasted: "Ensure there is a newline between the erase and tailscale bit (and a
    new header). Give a deeplink to the page. … That url is not clickable. Put the hyperlink on a separate line so it stands
    out.")
    - **Its section.** After the drive's ERASE: a blank line and the heading `Configuring Tailscale for the server` (as Cloudflare's
      question has `Configuring Cloudflare for the <domain> tunnel`); under it the KeePass line, what the token does, the link,
      then the question.
    - **The link.** `No token yet? Log in and make it at:`, then `https://console.tailscale.com/admin/settings/keys` on a line by
      itself (with https://, so that a terminal makes it a link), then `▸ API access tokens ▸ Generate access token — 1 day is
      enough; it starts with tskey-api-`. That page is the deepest link there is: Tailscale's docs (kb/1101 and kb/1085, read
      2026-12-17) give the Keys page, and no address for the token form or its section. `tools/ts_api.py link --how` says it, as
      `tools/cf_api.py link --how` says Cloudflare's; it needs no domain, so `./selfprivacy run reach.tailscale …` (no
      `--domain`) shows it too.
    - **Every Tailscale address on the screen starts with https://**: the refusals of a pasted auth key or API token, and the
      hint to withdraw a key by hand.
    - The long text, the link in it, goes to the run's log, as Cloudflare's does (req 216).

## Every web address on the Tailscale route (2026-12-17)
234. **On Tailscale the server takes your tailnet's domain, and each of its web addresses is a machine of its own there.**
    (Asked 2026-12-17: "https://<the server's name>.ts.net/login/ Loads but when I click login it doesnt load at …/login/oauth
    … when I request password reset: https://auth.<domain>/ui/reset?token=… It doesnt load"; then "why are there no ports left
    for git matrtix and jitsi?", and "make sure it is compeletely done, also the support for git matrix etc. Use your best guess
    to make it work. (Keep this change for tailscale as a clear separate functionality as I feel like you are making a lot of
    changes to the upstream repo which increases the size of the pull request, which is undesirable.")")
    - **Why it did not load.** Funnel gives a machine ONE name, `<machine>.<tailnet>.ts.net`, and only the API was behind it
      (`selfprivacy.<tailnet>.ts.net`). The server's other addresses — `auth.<domain>` (Kanidm: the logins, the reset links),
      `cloud.<domain>` (Nextcloud) … — existed only on the server: its domain was a made-up one.
    - **First tried, and dropped:** that one name's three Funnel ports (443 the API, 8443 Kanidm, 10000 Nextcloud). It needed
      changes in our API and nixos-config forks (the links, the LDAP base), and left Git, Matrix and every other service out —
      each needs an address of its own. Never pushed.
    - **The server takes your tailnet's domain.** The live installer joins the tailnet with the stick's key as `selfprivacy`
      (`installer/sp-install.sh`: tailscaled in userspace, in RAM), reads `selfprivacy.<tailnet>.ts.net`, and writes
      `"domain": "<tailnet>.ts.net"` into userdata.json — before the first start, as Kanidm keeps its domain for good. Tailscale's
      state goes onto the server's disk: the installed server is that machine.
    - **Each web address is a machine of its own** (`backend/nixos/sp-tailscale.nix`): for each nginx virtual host
      `<label>.<tailnet>.ts.net` — whatever service made it, at the install or when the app switches a service on — a tailscaled
      of its own on the server (`selfprivacy-tailscaled@<label>`), joined as `<label>`, Funnel on its 443 to the server's nginx,
      which knows the name. At the install: api, auth, cloud; Git adds git; Matrix synapse, element and mas. Upstream's names,
      links, logins and LDAP base are then right as they are: **nothing in the API or nixos-config forks changes**. Two lines of
      ours: Kanidm also takes the API's login coming back to the app's address (`selfprivacy.<tailnet>.ts.net/login`), and the
      server reaches its own addresses on itself (/etc/hosts).
    - **The key.** selfprivacy's auth key (`tools/ts_api.py mint`: pre-approved, valid 6 hours, withdrawn when the run ends) is now
      reusable: the server joins with it, then its machines. The installer puts it on the server's disk for root only; the
      server's `selfprivacy-tailscale-join` joins the machines at its first start, switches Funnel on for each, deletes the key,
      and writes how each went (`machine.<label>=on | needs-key | name-taken … | funnel-off …`) into
      /var/lib/selfprivacy/tailscale-join. A machine whose address is gone (its service switched off) is stopped.
    - **A service switched on later** gets its machine at that rebuild if a key is on the disk; else it needs one: the install
      line's Tailscale step (`./selfprivacy run reach.tailscale --on <SETUP> --ip <IP> --key <SSH_KEY> --env SP_TS_ON_STICK=1
      --allow-dirty`) puts the key selfprivacy makes on the server and starts the join again, then checks each address from the
      internet (a line each). (`--allow-dirty`: the app's rebuild made the server other than what was installed on it, and a step
      against such a server is refused without it — req 212; its result is marked *server-changed*.)
    - **Before a fresh install** `tools/ts_api.py setup --fresh` offers to delete machines left from an earlier install named
      selfprivacy, api, auth or cloud (Tailscale would name the new ones auth-1 …, which their addresses would not reach).
    - **Not through Funnel:** mail (Funnel carries HTTPS only), and a Jitsi call's sound and picture (UDP): Jitsi's page loads,
      a call does not connect from outside. Matrix works for its apps at `https://synapse.<tailnet>.ts.net`; servers elsewhere
      cannot reach it (federation looks at `<tailnet>.ts.net` itself, which is no machine).
    - **Where the server was not installed from a stick** (`--method tailscale` over SSH) its domain is not the tailnet's: the app
      only, as before; the step says so.
    - Checked: `nix build .#checks.x86_64-linux.server-tailnet` (a VM on a made-up `example-tailnet.ts.net`, curl standing in for
      Funnel: the machines named, the API at the app's address and at api., Kanidm, Nextcloud, the three login requests and
      Kanidm taking them (and no other way back), the reset link and page, Nextcloud's link, the LDAP base, Tor beside it);
      `checks.tailnet-machines` (Git and Matrix switched on: git, synapse, element, mas named); `backend/tests/tailscale_join.sh`
      (the server's join, with stand-ins for tailscale and systemctl).
    - **The first real stick install (2026-12-17, late)** found two things the VM could not:
      - the machines joined and turned Funnel on, but every visit to `api.`, `auth.`, `cloud.` ended in a TLS error: their
        tailscaled had no folder for an HTTPS certificate (its log: *no TailscaleVarRoot*). Each now starts with
        `--statedir=/var/lib/tailscale-machines/<label>` (the server's own with `--statedir=/var/lib/tailscale`, which it had only
        by its default path); `server-tailnet` checks both. Tried on that server first: then the three addresses answer through
        Funnel, the API's web login at both addresses and Nextcloud's go to Kanidm's login page at `auth.`, its reset page loads.
      - the install line's step *VERIFY https works for* checked `--domain` (*its certificate is for \*.<tailnet>.ts.net, not
        <domain>*), so the install failed and the route after it was not run. On the Tailscale route it now checks the domain
        the server was built for, read in its `userdata.json` (a `….ts.net` name, or the step fails). Tried against that server:
        verified.
    - **Git switched on, on that server (2026-12-18)** found one more, on every route (not Tailscale's alone): Forgejo never
      started — its start waits until Kanidm's OpenID page answers at `auth.<domain>`, which is this server (`/etc/hosts`), and
      refused nginx's certificate there, made by the ACME module's own CA (no DNS provider's token: sp-server.nix). Until then
      only the API (`SSL_CERT_FILE`) and Nextcloud (`allowselfsigned`) were told to take it. Now the system's CA file is this
      server's (`/etc/ssl/certs/ca-certificates.crt` and its two other names → `/var/lib/selfprivacy/ca-bundle.pem`: the system's
      authorities, plus that CA once it is made; never missing — each activation fills it before any service starts), and every
      service is pointed at it (`systemd.globalEnvironment`: `SSL_CERT_FILE` for Go and curl, `NIX_SSL_CERT_FILE` for Python's
      certifi, `NODE_EXTRA_CA_CERTS` for Node) — for the services the app switches on later too: Matrix, Roundcube, Vikunja,
      HedgeDoc … all log in at `auth.`. `server-tailnet` now switches Git on: Forgejo starts, its login goes to Kanidm and back
      to `git.`, Kanidm takes it, a plain curl takes the certificate, a service has the three variables.
      And the key for `git.`: the app's rebuild had made the server other than what was installed on it, so the Tailscale step
      is refused without `--allow-dirty` (req 212) — the line above says so now.
      Not tried yet: a login in a browser to the end (a user's password), Matrix switched on.
    - **The first login to Git, on the reinstalled server (2026-12-18)**: Kanidm's account worked, the callback answered 500, a
      reload was logged in. Forgejo makes the first account it sees an admin, and upstream's module takes admin from Kanidm's
      `groups` claim (`admins` for members of `sp.gitea.admins`, which holds `sp.admins`); the user was a Full user — a Git
      user, not a Git admin —, so Forgejo tried to take admin from its only admin and refused (*can not delete the last admin
      user*). Not a bug of ours: the app's Users ▸ the user ▸ Git's admin permission (or the Admin group) makes both agree. Asked
      the same day: *"Can't the git forejo just use the selfprivacy account (with pwd and 2fa) like nextcloud?"* — it does; no
      separate admin user is made at the install. Found on the way: upstream's module logged at Trace unless debug was on
      (`LEVEL = if cfg.debug then "Warn" else "Trace"`) — every request and Kanidm's login tokens in the journal. Our
      selfprivacy-nixos-config fork has it the right way round (`765a120`, `flakes`), pinned here; a service switched on later
      takes the fork's head anyway. `server-tailnet` checks that Forgejo's journal holds no request or token line.

## The server makes the keys for its own machines (2026-12-18)

235. **A service switched on later in the app gets its web address by itself — nothing to do on your computer.**
    - Asked 2026-12-18 (after Git switched on in the app left `git.` without a machine): *"Server makes its own keys"* — chosen
      over keeping the laptop step (*"after each service you switch on, you run the Tailscale step from the laptop"*).
    - **The key-maker.** Before the stick is written, `tools/ts_api.py client` makes the server's key-maker through your API token:
      an OAuth client (`keyType: client`, described *selfprivacy server*) whose only scope is `auth_keys` and only tag
      `tag:selfprivacy` — it can make keys for machines with that tag, nothing else. It takes the auth key's place on the stick
      (`TAILSCALE_AUTHKEY`); the server keeps it (`/etc/selfprivacy/tailscale-authkey`, root only). The live installer and the
      server's join service join with it (`--auth-key=file:` holding the secret plus `?ephemeral=false&preauthorized=true`, and
      `--advertise-tags=tag:selfprivacy` — Tailscale's CLI then makes a one-machine key; a copy with those settings is made for each
      join and removed after). The join service runs at every rebuild that adds an address, so Git's, Matrix's … machines join at
      the rebuild the app makes; its result says `key=client`. A key-maker Tailscale refuses (deleted at Tailscale) is deleted on
      the server too.
    - **Your policy file** gets, before a fresh install, what the tag needs and nothing more: `tagOwners` `tag:selfprivacy` →
      `autogroup:admin` (the tailnet's admins), and a Funnel line for that tag alone — no line of yours is widened, and your
      machines' own Funnel line (`autogroup:member`, req 202) is no longer added on an install (a server installed otherwise still
      gets it). The server's machines are tagged devices: owned by the tag, not by you — their keys do not run out.
    - **What it can do if the server is broken into**: add machines with the tag `tag:selfprivacy` to your tailnet. The server is a
      machine of your tailnet already; your policy file decides what tagged machines may reach (the default lets every machine reach
      every other).
    - **A fresh install** offers, in the one question, to delete the machines of an earlier install — named like the server or its
      addresses, or with the tag — and its key-makers (OAuth clients described *selfprivacy server*); your own OAuth clients and
      machines are not touched. A run that stops before the installed server was found deletes the key-maker it made; once the chain
      found the server (`ts_taken`), the key-maker is the server's and is kept.
      The addresses' names are upstream's default subdomains — at the install api, auth, cloud; later git, synapse, element, mas,
      meet, password, social, gts … (`LATER_MACHINES` in `tools/ts_api.py`, read in our nixos-config fork 2026-12-18): a req 234
      server made the later ones without the tag, and left in they would take the new server's names (`git-1`). A name changed in
      the app is found only by the tag.
    - **An installed server's Tailscale step** (not an install line) makes an auth key as before (req 202).
    - Checked: `tools/test_ts_api.py` (the stand-in API: the tag's lines, the key-maker — refused while the tag is not in the policy
      —, an earlier install's tagged machines and key-maker deleted on yes, yours kept, the key-maker deleted or kept at the run's end),
      `backend/tests/tailscale_join.sh` (each machine joins with the key-maker, tagged, pre-approved, not ephemeral; kept; Git
      switched on later joins by itself; a refused one deleted), `tools/test_ts_reach.sh` (the step passes with the key-maker on the
      server's disk). Tailscale's own: the API's `POST /tailnet/-/keys` with `keyType: client` (its OpenAPI, read 2026-12-18), and the
      CLI (1.104.5, `cmd/tailscale/cli/up.go`, `feature/oauthkey`): `--auth-key=file:` read first, a `tskey-client-` secret turned into
      a key with the tags given. Not tried yet: a real tailnet.

## A reinstall keeps the HTTPS certificates (2026-12-18)

236. **A reinstall on the Tailscale route keeps the earlier install's HTTPS certificates: Let's Encrypt is not asked again.**
    - Asked 2026-12-18 (step 21 of a reinstall waited 10 minutes for `https://selfprivacy.<tailnet>.ts.net`; the server's log said
      `429 … rateLimited: too many certificates (5) … retry after …`): *"I am developing so I like to simulate the actual
      installation process the client goes through, however I expect I will need another 5 reinstalls of tailscale upcoming
      week."* — chosen: keep the certificates on the server's own disk across reinstalls, and say Let's Encrypt's refusal plainly.
    - **Why it happened**: Let's Encrypt gives one name at most 5 certificates a week. Each install is a new machine in the tailnet
      with the same names (the old one deleted, req 235), and each new machine asked for a new certificate for each name.
    - **On the stick** (`backend/installer/sp-install.sh`), the Tailscale route only: right before the erase, after the disk is
      looked at once more, the partition labelled `selfprivacy` on the chosen disk is opened read-only (`ro,noload`: not even its
      journal replayed). From the earlier system it copies each folder's certificate, key and ACME account key —
      `/var/lib/tailscale/certs` and `/var/lib/tailscale-machines/<label>/certs` — into the stick's memory: files only (no links),
      at most 64 KiB each, named `<name>.<tailnet>.ts.net.crt|key` or `acme-account.key.pem`, no folder outside the earlier system.
      Nothing else of the earlier system is read; its machine state is not (the new install is a new machine). An earlier system
      that cannot be opened is said, and the install goes on.
    - **Onto the new disk**, once the live installer joined the tailnet (its domain known): the certificates of THIS tailnet's
      names, each only with its key, in the same folders (keys root only, the folders 700, `/var/lib/tailscale-machines` 755 as
      systemd makes it), and the log names them. Another tailnet's are left behind; not joined on the stick (the server joins at
      its first start) → none kept. The copy in memory is dropped either way. Whatever fails here leaves that certificate out:
      Tailscale then asks Let's Encrypt for it.
    - **Tailscale uses them**: `tailscaled` (1.104.5, `feature/acme/certstore.go`) reads `<statedir>/certs/<name>.crt|key`, checks
      the key pair, the chain, the expiry and the DNS name — not which machine asked — and renews it there, ahead of its end.
    - **The run says Let's Encrypt's refusal** (`tools/add-cloudflare.sh`): while step 21 waits for an address it reads the
      server's Tailscale log (`journalctl -u selfprivacy-tailscaled[@<label>]`, the last 12 hours); a `rateLimited … retry after`
      for that name still ahead stops the wait at once (*no use waiting*) and says: Let's Encrypt refused its certificate — 5 a week
      for one name, each install was a new machine that asked again —, when it gives one again (your time and UTC), that the address
      then comes live by itself and that a reinstall would only ask again. The same for each later address (`api.`, `auth.` …).
      When only the server's own name is refused and `api.<tailnet>` is live, the app's command uses that (`--no-apex`): the same
      API. A refusal whose time is over is not blamed.
    - Checked: `tools/test_sp_install.sh` (what is read and what not — state, a stray file, a bad name, a link out, a link, a file
      too big, a certificate without its key, another tailnet's —, where it goes with which modes, nothing without the tailnet's
      domain, read-only and only on the Tailscale route, an unopenable partition, before the erase), `tools/test_ts_reach.sh` (the
      refusal stops the wait and is said with its time; the app's command on `api.`; an expired refusal not blamed),
      `tools/test_usb_vm.sh --used-disk --creds` (the earlier system on a real disk holds made-up certificates: read before the
      erase, none put without the tailnet). Not tried yet: a reinstall in a real tailnet.
    - **Found by that VM test (since req 234)**: the stick's own join (`tailscale_join_here`) stopped the install — after the erase,
      nothing on the disk — whenever `tailscale up` failed (a key Tailscale refuses, no answer), and whenever the stopped
      `tailscaled` ended with a non-zero status: `set -e` took the failed `$(…)` for the install's own failure. Now a join that fails
      is said and the install goes on: the server joins at its first start with the key, as before req 234
      (`tools/test_sp_install.sh`: a refused key, and a join that works with a `tailscaled` that ends with 143; both stopped the
      install before the fix). With the made-up key the chain then stops, as it must, at the tailnet's domain (the server is built
      for example.org, not a `.ts.net` name): `test_usb_vm.sh --creds` expects that stop, as `--token` expects the tunnel's.
    - **2026-12-23 — the printed ssh hints after a reinstall**: a hint such as *what it says: ssh -i ~/.ssh/… root@… journalctl -u tor*
      failed after a reinstall (found with the two server computers, 2026-12-18): a new install gives the server a new host key, and
      the old one in `~/.ssh/known_hosts` makes ssh refuse (*REMOTE HOST IDENTIFICATION HAS CHANGED*). Every hint the installer prints
      now goes through `ssh_hint` (`tools/net_lib.sh`): the install's key and the two options the chain itself uses,
      `-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no` (`tools/e2e_install_usb.sh`, `tools/onion_lib.sh`,
      `tools/add-cloudflare.sh` — the route hints that said `ssh root@…` without the key too —, `tools/check_backup.py`; the test VM's
      hints in `backend/build-and-run.sh` carry its `SSH_OPTS`). Checked: `tools/test_ssh_hints.sh` (the helper's text; the sources hold
      no printed `ssh … root@…` without the options), `tools/test_onion_reach.sh` (the three hints of step 10 in full).

## The app among this computer's programs (2026-12-18)

237. **`./selfprivacy app … --desktop`: the app among this computer's programs, like VLC or Calculator.**
    - Asked 2026-12-18: *"Can you give me a desktop app with the build for Ubuntu (if the --desktop arg is added to that build
      command), like it is a program installed like vlc or calculator? So that if I press start and type selfprivacy that that
      comes up?"*
    - **What it does.** After the build (and only after one that made an app), the whole bundle — the binary needs its `lib/` and
      `data/` beside it — is copied to `~/.local/share/selfprivacy-app` (`$XDG_DATA_HOME` when set), a folder only you can open: the
      build holds the server's API token. A copy, because a new build deletes its bundle first and you may re-clone at any time.
      Its entry `~/.local/share/applications/org.selfprivacy.app.desktop` (name *SelfPrivacy*, the app's logo, the server it talks
      to as its comment) puts it in GNOME's search: the Super key, type SelfPrivacy. Then the copy is started. Per user — no sudo.
    - **One installed app.** `--desktop` again replaces it whole (a build for another server too); the screen says the `rm -r` line
      that removes it. Without `--desktop` nothing is installed. The app's own data (`~/.local/share/selfprivacy`) is not touched.
    - **Its window finds its icon.** The entry is named after the app's GTK application id (`org.selfprivacy.app`, the app's
      `linux/CMakeLists.txt`): on Wayland GNOME matches the window by it; `StartupWMClass=selfprivacy` does it on X11.
    - Checked: `tools/test_app_at_end.py` section 6b (the copy whole and private, the entry valid by `desktop-file-validate`, a path
      with a space, a second `--desktop` replaces, none without it or after a failed build, the copy started). The real build of
      2026-12-18 installed into a scratch folder and started off-screen (Xvfb): it runs from the copy; its window says
      `WM_CLASS "selfprivacy"` and `_GTK_APPLICATION_ID "org.selfprivacy.app"`. Not tried: a real `--desktop` run on the desktop.

## A server on another network than this computer (2026-12-18)

238. **With `--wifi` the stick joins that wifi before it installs, a cable or not; the computer looks 30 minutes for the server, and
     a server it finds only after the stick installed it is taken up, the rest of the run in orange.**
    - Asked 2026-12-18, during a real install with `--wifi` that never found the server: *"I specified wifi however I also plugged
      in an ethernet cable … Could it be that my installer cannot find it because it is over ethernet connected even though wifi
      was specified, and that the target does not say I don't have wifi internet … because it has ethernet?"* — to the two
      proposals (the stick joins the wifi beside a cable; the computer also takes up a server that has already installed): *"yes
      to both (But if it carries on without finding it, make the output orange to indicate the follow up answers were not
      perfect)."* — and then: *"Basically I want you to enforce it asks /connects with wifi if wifi is specified, even if it may
      already have lan access. Also make the waiit of 20 minutes to 30 minutes in the installer."*
    - **What happened**: the cable went into another router than the one making the wifi, so the server got an address on another
      network than this computer's. The stick took the internet from the cable (a cable first, req 216), never joined the wifi, and
      installed by itself in 8 minutes. This computer looks only on its own networks, so it never saw the stick's installer. The
      installed server joined the wifi at its first start, but the line's step 11 looked only for the stick's installer and gave up
      after 20 minutes. The install itself was fine; the run's later steps (checks, KeePass, the app's commands) never ran.
    - **On the stick** (`backend/installer/sp-install.sh`): with a wifi on the stick (`--wifi`) and a wifi device, that wifi is
      joined right after the stick's credentials are read, before the disk's countdown (`wifi_early`), and the install goes on only
      once a wifi is joined: a cable that gives the internet is not enough (`ready`). The install line checked that this wifi is
      this computer's own (step 7), so this computer finds the server there while it installs, and can answer the disk question.
      The wifi is tried for 3 minutes (*Joining the wifi '…'*, counted down); not joined by then, the screen shows the wifi menu,
      as without any internet: *the wifi '…' was not joined: pick a wifi on this computer's screen (a cable is not enough: the
      install line asked for a wifi)*. The menu (`nixos/sp-wifi-prompt.sh`, `SP_WIFI_NEED=wifi`, set by the screen when the run
      asked for a wifi) then ends once a wifi is joined, not once there is internet; it says *Pick a wifi (a cable is not enough
      here)*. No wifi joined after an hour: the install stops before anything is erased. A cable stays the way to the internet
      (NetworkManager prefers it); the internet line says both (`✓ online by cable (and on the wifi '…')`). Without `--wifi`,
      without a wifi device, or over the network (req 231) nothing changes. The installed server's own menu (req 213) is unchanged:
      there the internet by cable is enough.
    - **On this computer** (`tools/e2e_install_usb.sh`, `tools/install_lib.sh`): step 11 looks 30 minutes (it was 20), for the
      stick's installer **or** the server it has installed (`sp_sweep_by_key … started` answers `IP MAC live|installed`). A server
      found already installed: it says so (found only after the stick had installed it; it was on another network than this
      computer while it installed; take the stick out), leaves out steps 4 and 5 (they need the stick's installer), reads the disk
      and the firmware on the server, records `SEEN=after-install` with the run, and goes on with the installed server (the
      chain's step 6 on) as after a watched install. Never found: it names the networks it looked on (`192.0.2.x …`) and that a
      cable into another router puts the server on another network.
    - **Orange** (`sp_late_tint`; `selfprivacy`, `tinted`): from that line on, the rest of the whole run is orange on the screen:
      the chain's steps, the route, KeePass, the app's commands. Every colour becomes orange (bold stays bold) except red: a failure
      stays red. The run's end says why it was orange. The run's log stays plain text and notes where the orange began. No orange
      without colours (not a terminal, `NO_COLOR`).
    - Checked: `tools/test_sp_install.sh` (the wifi joined early beside a cable that answers at once, and tried on after a late
      cable — a stick that stops trying once the cable answers fails it; not joined twice; the internet by cable but the wifi not
      joined: it waits, the menu with its words, then on once joined; the screen told a wifi is needed; the menu with
      `SP_WIFI_NEED=wifi` stays until a wifi is joined, without it a cable is enough; none of it over the network, without a wifi
      device or without a wifi on the stick; joined before the countdown), `tools/test_install_lib.sh` (`started`: live,
      installed, neither, an address to try first; `live` / `installed` answer as before; the chain's colours),
      `tools/test_late_find.sh` (new: the real chain, a stand-in image written to a file, a fake ssh as the server — found already
      installed: orange, steps 4–5 left out, the server not asked for the stick's installer, `SEEN=after-install`, stamped; never
      found: the networks named; the stick's installer found: step 4 as before), `tools/test_short_end.py` section 9 (the orange
      screen, red kept, the end note, the plain log, the next run not orange, none without a terminal or with `NO_COLOR`). Not
      tried yet: a VirtualBox run (`test_usb_vm.sh` needs about 18 GB free; the laptop had 17 — its VMs have no wifi either) and a
      real computer with a cable on another network.
    - **A connection that drops while it installs** (the same evening, the next real run: this computer found the stick's installer
      on the wifi, lost it a moment later and stopped — *"It said that even though it was still installing. (I think the wifi
      module on the target is flaky, I cannot replace it right now)"*). Two causes, both fixed. **On the stick**: the wifi was
      tried by `nmcli connection up` every 10 seconds until one try said it had worked — but a slow wifi comes up after nmcli has
      stopped waiting, and `connection up` on a connection that is up (or coming up) drops it and starts again. Now the stick
      watches the wifi for as long as it installs: it asks for it only when it is neither joined nor being joined, at two looks
      in a row, so a wifi that comes up slowly is left alone and one that drops (a flaky one) is joined again. **On this
      computer**: one dropped connection (6 tries, about a minute) ended the following, and step 6 then took the installer
      that was still installing for a stick that *"does not find its install"* and stopped. Now a dropped connection is looked
      for again, at its address and on every network of this computer, for 10 minutes (`SP_LOST_WAIT`); found again, the
      install's lines go on from where they stopped (*the installer answers again, after …*). Not found by then: step 6 looks for
      the server, and an installer that shows up there still installing is followed on in the same way. An install that ended
      while this computer could not reach it: the run goes on with the installed server, in orange (`[sp-tint] orange lost`; the
      run's end says the end of the install was not watched). Checked: `tools/test_sp_install.sh` (the watcher asks only for a wifi
      that is down twice in a row, never for one that is up or coming up, and again after it drops — the old loop fails it),
      `tools/test_late_find.sh` (a connection that drops for seconds: followed on, no line twice, not orange; longer than 10
      minutes: step 6 follows the installer on; the install ended meanwhile: orange — each fails when its change is taken out),
      `tools/test_short_end.py` section 9 (`orange lost`: its end note). Not tried yet on a real computer.

## This computer's Tor after a change of network; a run you stop (2026-12-18)

239. **The Tor selfprivacy started on this computer is restarted once, and given its time again, when this computer's network changes
     or its 3 minutes run out; the countdown shows how far it is; a run you stop with Ctrl-C says so.**
    - Asked 2026-12-18, after a real install (`--wifi`) whose step "Verify this device runs Tor" counted down 3 minutes on a network
      that keeps Tor out: *"when the 3 minutes for tor started counting, I enabled mullvad, but it seemed like it was just waiting to
      bootstrap tor, would it make sense retry tor somewhere after 3 minutes (for another 3 mintues in case the user switched internet
      connection/vpn for this?"* — to the proposal (restart the Tor it started, also one left from an earlier run, when the network
      changes or the 3 minutes run out, once; Tor's progress on the countdown line; Ctrl-C said as such): *"Yes"* — the installer,
      this computer's Tor; the server's Tor is not part of it (*"I don't care about the servers tor"*).
    - **What happened**: this computer's Tor (started by selfprivacy at 20:57:00) stayed at "5% connecting to a relay"; Mullvad was
      connected at 20:57:11; Tor got in at 20:59:01–05 — almost two minutes later, inside the 3 minutes, because Tor does not notice a
      new network and waits between its tries (the longer it fails, the longer it waits: after an hour, 2 to 10 minutes). The screen
      showed only the time going down. The run ended at 20:57:47 with exit 130 — Ctrl-C — and the screen said `fail`.
    - **The restart** (`tools/onion_lib.sh`, `sp_tor_here`): the Tor selfprivacy started — the one whose folder (`--DataDirectory`) is
      `~/.cache/dash-tor`, in this run or an earlier one — is stopped and started again (a new Tor tries at once), and the countdown
      starts again from its full time (*10.a Verify this device runs Tor, once more …*), when this computer's network is not the one it
      started on (`sp_net_mark`: its addresses but those of containers and VMs, its routing rules, its default routes — a VPN or
      another network changes them; kept as `sp-net` beside Tor's files) or when its time ran out. Once: a second change or a second
      time-out does not restart it again. Said under 10.a: *restarted it once: this computer's network changed (a VPN, another
      network — Tor does not notice that by itself)* or *restarted it once: it was not in after 3 minutes*; not in after the restart:
      *… does not get into the Tor network, also after the restart …*. A Tor that selfprivacy did not start (another program's on
      127.0.0.1:9050) is never restarted; it is waited for as before, and when it does not get in that is said (*not restarted: the
      Tor at … was not started by selfprivacy*). An earlier run's Tor that started on another network is restarted at the first look.
    - **The countdown** (`tools/install_lib.sh` `sp_countdown`, `{n}` and `SP_COUNTDOWN_NOTE`): the line says how far the Tor selfprivacy
      started is, from its log since its last start (*… Verify this device runs Tor 2:24: Tor 5%, connecting to a relay*). selfprivacy
      cuts a countdown's line to the terminal's width (else `\r` redraws only its last row), the time kept; the run's log has
      *… 2:24 left: Tor 5%, …*. That Tor is fetched through only once its log says 100% (before, each try waited 20 s for nothing, and
      a change of network went unseen meanwhile). Step 10's heading counts the second round: *max 18 minutes* (it was 15).
    - **Ctrl-C** (`selfprivacy`, `run_entry`, `not_passed`): a run that ends with exit 130 shows *stopped (Ctrl-C)* in orange instead of
      a red `fail`; an install line says *the install was stopped (Ctrl-C) — … was not run* and *Done. 0/1 pass, 1 stopped (Ctrl-C)*.
      The record is as before: status `fail`, `exit_code` 130.
    - Checked: `tools/test_onion_reach.sh` section 5b (Tor's progress from its own log lines, `Stuck at` too, since its last start; a
      network change: restarted at once, then in, one fetch only once its log said 100%, the countdown's `[sp-wait]` lines with the
      progress and "once more"; the time out: restarted once and not twice, "also after the restart"; a Tor without a log: fetched
      through as before; an earlier run's Tor started on another network: restarted at the first look) and section 5 (a Tor not
      selfprivacy's: not restarted, said), `tools/test_install_args.py` (`{n}`; the line cut to the terminal, the time kept; the log's
      `left`), `tools/test_short_end.py` sections 1 and 3 (*stopped (Ctrl-C)*; *was stopped* and *Done. 0/1 pass, 1 stopped*; a failed
      install still *did not pass*). Not tried yet: a real run with a VPN switched on during the wait, and `tools/test_usb_vm.sh`.
    - **2026-12-23 — step 10.b's wait, checked against Tor itself (no change)**: Test A (2026-12-22) raised the suspicion that the wait
      (`sp_onion_wait`, a try every 5 s for 10 min) could not see an address published after its first tries, because Tor asks ONE of an
      address's ~6 directories per try and the same one again only after 15 minutes (`hs_pick_hsdir`, `REND_HID_SERV_DIR_REQUERY_PERIOD`).
      Read in Tor 0.4.9's source: a directory's "not found" goes straight on to the next (`dirclient.c` → `hs_client_refetch_hsdesc`), and
      when none is left — *No more HSDir available to query* — `hs_client_refetch_hsdesc` **forgets them all again at once**
      (`purge_hid_serv_request`: "so that we can retry later"), as does a connection that succeeds. So every try is a whole sweep of the
      directories (3 to 5 s), never a 15-minute pause; `SIGNAL NEWNYM` would purge the same memory and nothing more. Tried on the real
      Tor network: a throw-away onion service on this computer, its address swept by two throw-away Tors before anything was published
      (*No more HSDir* each time, each sweep 3.5 s), then its Tor started for real — the wait as it is found the address 12 s later; a
      version that sent NEWNYM between the tries, 15 s later. What Test A saw was true: the desktop's Tor never published its address
      (stuck at 5 %, its own log). Left as it is; a false *did not answer through Tor* needs another cause.
      **Later that day — req 241 on the real home server** (in by obfs4 bridges after 46 min by the direct way + 9 min): a server the
      network keeps out publishes its onion only once its ladder got it in, an hour or more after the install, so step 10.b's *did not
      answer* right after such an install is expected. Step 10.b now says so when the server has the ladder (its
      `selfprivacy-tor-way.timer`): the ladder's own status line read from the server, and the command that looks again —
      `./selfprivacy run reach.onion --on <SETUP> --ip <BOX_LAN_IP> --key <SSH_KEY>`. The step's answer stays a failure (exit 1): the
      install's record says the truth of that moment. Test: `tools/test_onion_reach.sh` section 4 (with and without the ladder).

240. **An install line saves what it makes and what you type in its KeePass database as soon as it is there — not only at the end of
     a run that passed.**
    - Asked 2026-12-18, after a real install (Tailscale route, `--keepass`) whose install failed at the second way in (the server's
      Tor kept out by the network) and whose route waited for Let's Encrypt (5 certificates a week per name): the server was installed
      and working, yet the database held nothing of the run — not the server's API token the app logs in with, not the Tailscale API
      token and the wifi's password typed during it (*"selfprivacy saves what you type there itself, at the end of a run that
      succeeds"*). To *"The installer saves to KeePass only at the end of a run that succeeds … Can you fix that?"*: *"With fix that, I
      mean save the data you get as soon as you can right?"*
    - **When each is saved** (`keep_in_keepass`, each once — `KeePass.saved` —, `kp_now` says what it saved just now in one line,
      *✓ saved in your KeePass database now: …*):
      - **before the stick is written** (`cmd_run`, right before the install's `run_entry`): the server's API token — selfprivacy
        makes it there (req 193), the stick carries it, and the chain checks the server has that one —, the install's SSH key, and
        what was typed because the database lacked it (by then each was accepted: its checks, and Tailscale's / Cloudflare's API);
      - **when the install names the onion address**: `tools/onion_lib.sh` `sp_onion_way` now says the `[dash-app] onion=…` line as
        soon as the address is read and looked at on the server — before this device's Tor and the wait for the address to be
        published —, and `run_entry` hands it to `KP_NOW` at once (a run stopped during those waits has it too); the app's commands
        with it still come at the end of the whole run (req 201);
      - **at the end of the run, passed or not** (`end_marks`: what every step named, else the server the install found with the
        install's key): what is left — the token read over SSH only where none was made here. With no step passed there are no app
        commands: the database's part comes alone, *A step did not pass — what this run made and what you typed was saved in it as
        soon as it was there.*
    - **Found and fixed with it**: the steps name the key as `~/.ssh/…`; `keep_in_keepass` looked for that path without expanding
      `~`, so a real run never saved the install's SSH key (req 220) — the tests used a whole path.
    - The ask's note says *"selfprivacy saves what you type there itself, at the end of a run that installed the server"*.
    - Checked: `tools/test_app_at_end.py` section 10 (end_marks; run_entry hands a `[dash-app]` line to `KP_NOW` and shows its line;
      before the stick: the token, the key named `~/…`, the wifi's password, said in one line, once; the onion when named; the end of a
      run no step of which passed: the database's part alone, one entry each, no secret on the screen; a run that made nothing: the
      database not even opened), `tools/test_short_end.py` section 3 (an install line with a real throwaway database: the token there
      before the install runs, the one handed to it; the onion while the install runs; the end), `tools/test_onion_reach.sh` (the
      address in full only in the `[dash-app]` line, now before "Verify this device runs Tor"). Not tried yet: a real install.

## The server's Tor finds its own way in (2026-12-23)

241. **When a network keeps the server's Tor out, the server tries Tor Browser's ways past a block by itself — obfs4 bridges, then
     Snowflake, then meek — one rung every 46 minutes, keeps the way that got it in, and says each step in its log.**
    - Asked 2026-12-23, after the server's own log (fetched over the API: `tor.service` "Bootstrapped 5% (conn): Connecting to a relay"
      and 300 failed tries in four days, 0 visitors) showed the server installed on 2026-12-19 never got into the Tor network at the
      user's home: *"would it be difficult to make the code verify if tor works and if not escalate the method with which it tries to
      access tor?"* (https://support.torproject.org/tor-browser/circumvention/unblocking-tor/), and to the proposal (a small service
      that moves up a ladder after a wait, remembers what worked, writes each step to the server's log): *"It is ok to make an
      escalation step after 46 minutes. (Sometimes it just takes a bit longer to connect if a user tried tested and retried a few
      times after eachother)"* — taken as 46 minutes per rung.
    - **Where**: our nixos-config fork (`selfprivacy-over-alternative-nets/selfprivacy-nixos-config`, branch `flakes`; `FORK.md`):
      `tor/way.py`, run every minute by the unit `selfprivacy-tor-way` (its timer) while Tor is on (`selfprivacy.tor.enable`).
      Settings: `selfprivacy.tor.way.patience` (minutes, 46) and `selfprivacy.tor.way.ladder` (`direct obfs4 snowflake meek`).
    - **The ladder**: Tor is asked over its control socket (`/run/tor/control`, a unix socket for root and the tor group, with Tor's
      cookie) how far it is (`status/bootstrap-phase`) and whether its network is up (`network-liveness`). In (100 % and up): said
      once — *Tor is in the Tor network by obfs4 bridges, after 3 min — this server keeps that way* — and the way is kept
      (`/var/lib/selfprivacy-tor-way/state.json`). Not in for the whole patience: the next way is set with `SETCONF` (`UseBridges`,
      `ClientTransportPlugin`, the `Bridge` lines) — *Tor is not in after 46 min by the direct way (stuck at 5%: Connecting to a
      relay): this network keeps it out. Trying: obfs4 bridges (7 lines, the list of 2026-12-23)* — nothing is restarted and the
      onion addresses stay. After meek, the direct way again (*Trying again: the direct way*). A Tor started again (a reboot, a
      rebuild) gets the kept way set again at the next look (*Tor started again: set again, as it got in that way before: …*). A
      way Tor refuses is said once and counts as tried. Lost after being in: said, and the patience runs again.
    - **The transports**: obfs4 and meek through Tor's lyrebird (nixpkgs' `obfs4`), Snowflake through its client, all running inside
      Tor's own sandbox (its chroot sees the Nix store). WebTunnel is not on the ladder: Tor Browser has no built-in WebTunnel
      bridges (they are asked for by hand).
    - **The bridges**: Tor's built-in ones, as Tor Browser gets them (`POST https://bridges.torproject.org/moat/circumvention/builtin`,
      fetched when a bridge way is set and kept beside the state), else the copy shipped with the fork (`tor/builtin-bridges.json`,
      2026-12-23: 7 obfs4, 2 Snowflake, 1 meek).
    - `selfprivacy-tor-way status` on the server: the ladder, the way, how long since, the ways it got in by, and what Tor says.
    - Checked: the fork's `checks.tor-way-unit` (`tor/test_way.py` against a stand-in Tor control socket: in the direct way; every
      rung with the shipped bridges and the direct way again; in by obfs4 then Tor restarted and obfs4 set again; the network lost;
      a refused way said once and not asked again every minute; a fetched list kept and preferred, a failed fetch said; Tor not
      running said once) and `checks.tor-way` (a VM without internet: the control socket and cookie, no TCP port; the ladder said
      at the first look; obfs4 after the patience with lyrebird running inside Tor's sandbox and Tor talking to it; Tor restarted
      and obfs4 set again; Snowflake's client running, meek, the direct way again with the transports gone; the onion address the
      same throughout), plus `checks.tor` and `fmt-check` as before.
    - Tried on the installed home server, 2026-12-23: upgraded through the API (the app's Upgrade, from a private script that then
      read the ladder's lines through the API's log query, the laptop being off the server's network). After four days stuck at
      5%, the ladder's lines: at 46 min *"Tor is not in after 46 min by the direct way (stuck at 5%: Connecting to a relay): this
      network keeps it out. Trying: obfs4 bridges (7 lines, fetched today)"*, nine minutes later *"Tor is in the Tor network by
      obfs4 bridges, after 9 min — this server keeps that way."* So that network blocks Tor's relays but not its built-in obfs4
      bridges, and the bridge list is fetched fine from there. Not tried: the onion reached from outside after that (its address
      is in KeePass and the app only).

## The DuckDNS route's own certificate (2026-12-23)

242. **On the Direct IPv6 + DuckDNS route the server gets its certificate from Let's Encrypt by itself — DNS-01 at DuckDNS with the
     token already on its disk — and the step reads what it did; the address the router is opened for is the lasting one.**
    - Asked 2026-12-23 (*"ensure and verify that the duckdns setup works correctly"*, with the decisions left to Claude). Found: on this
      route a friend's browser and the app reach nginx on the server itself — no company's certificate in between as on the Cloudflare
      and Tailscale routes —, and every stick install left the server with the ACME module's self-signed certificates (`nixos/sp-server.nix`:
      no DNS provider's token, no order). So the route's own check (`https://api.<name>.duckdns.org/api/version` from this computer,
      which checks the certificate) could never pass, and the stories' *"no automatic certificate"* was true. Also: the step told you to
      open the router's fire wall for the FIRST global IPv6 address of the server (`tools/net_lib.sh`, `box_global_ipv6`) — on a server
      that makes privacy addresses that is a temporary one, changed every day, while the updater publishes the lasting one.
    - **The certificate.** A server whose domain is a DuckDNS name (`backend/nixos/sp-duckdns.nix`, `lib.hasSuffix ".duckdns.org"`)
      orders its two certificates the way upstream orders the wildcard one at a DNS provider: `*.<name>.duckdns.org` by DNS-01 with
      lego's `duckdns` provider, which reads `DUCKDNS_TOKEN` from the same `/etc/selfprivacy/duckdns.env` the updater reads (it is
      the unit's `EnvironmentFile`, read by systemd as root: the file stays root-only); DuckDNS keeps one TXT record a name and
      answers it for `_acme-challenge.<name>.duckdns.org` too — made for this. The bare name's certificate (`root-<name>.duckdns.org`,
      upstream: HTTP-01 over port 80) comes by DNS-01 as well, ordered after the wildcard one (`after`: one TXT record at a time) —
      nothing to open on the router but TCP 443. Both order units and their renewal timers are switched on again (`sp-server.nix`
      switches every order off; `lib.mkForce`) and wait for the token's file (`ConditionPathExists`): a DuckDNS name installed
      without one keeps the self-signed certificates and never fails an order at every start. Upstream's `acme-secrets` stays off.
      Renewal: the module's own timer, every day, 30 days before the end. Let's Encrypt gives a name 5 duplicate certificates a week:
      `duckdns.org` is on the public suffix list, so each `<name>.duckdns.org` counts on its own; a reinstall orders new ones
      (not kept across reinstalls as the Tailscale route's are, req 236).
    - **The step** (`tools/add-cloudflare.sh --method ipv6`, `duckdns_look`): after the updater's file (`state=ok`, as before) it
      reads the order's unit over SSH (`systemctl show … acme-order-renew-<name>.duckdns.org`, up to 5 minutes: `SP_CERT_WAIT`) —
      done (`inactive`, `Result=success`, run once), failed (`Result=exit-code`: said, with the `journalctl -u acme-order-renew-…`
      line, the server tries again in 15 minutes), never run (its condition: no token's file), not there (an image from before this
      requirement), or still at it — and whose certificate the server holds (`/var/lib/acme/<name>/cert.pem`, read with python's
      `ssl` on the server: *✓ certificate for \*.<name>.duckdns.org from Let's Encrypt … until <date>*). Then, as before, it looks at
      `https://api.<name>.duckdns.org/api/version` from this computer, which checks the certificate like a friend's browser would;
      a computer without an IPv6 route says so at once and the step fails (instead of ten minutes of *address not published yet*).
      The printed `ssh … journalctl` lines carry `-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no` (a reinstalled server's
      host key differs: req 236). The look's wait for the updater and the messages of a refused token are as before (req 193).
    - **After another install** (no stick: `./selfprivacy run reach.ipv6-duckdns …`, or the token not on the stick): on a server
      that has the updater's unit the token — asked hidden, or from the KeePass database, as before — goes over SSH on its input
      into the same root-only file (`duckdns_token_to_server`; the result file of an earlier token is removed), the updater is
      restarted and the order started with it, and the same look follows; a server from an image before req 193 still gets the
      `/run` updater, which now reads the token from a root-only file for curl's input (it was in its command line). The bought-domain
      half of the route (`reach.ipv6-buy`) is unchanged — the server's certificate stays self-signed there until a DNS provider's
      token rides on the stick (not built) — and the step says so.
    - **The address.** `box_global_ipv6` picks the server's lasting global address (not `temporary`, not `deprecated`), as the
      updater does, so the router is opened for the address the name points at.
    - **Verified 2026-12-23 (no DuckDNS account: the stand-ins and the real services where a token is not needed):** the real
      DuckDNS answered the updater's own request — `backend/nixos/sp-duckdns.sh` run here against `https://www.duckdns.org` with a
      made-up token — with a plain `KO` (*state=refused*, HTTP 200): the request's shape is right, the refusal path real; DuckDNS's
      specification read (`ipv6=` sets the AAAA record and switches the IPv4 detection off; a TXT record per name; `OK` / `KO`);
      an unclaimed DuckDNS name is NXDOMAIN in the real DNS (the install line's refusal, `sp_domain_look`); `www.duckdns.org` has
      no AAAA record (the updater and lego reach it over IPv4). Tests: backend `tests/server_layout.sh` (a third layout,
      `myserver.duckdns.org`: both certificates by DNS-01 at DuckDNS with the token's file, the orders and timers on, only with the
      file, the bare name's after the wildcard's, `acme-secrets` off; a bought domain still orders nothing; nginx listens on IPv6
      and the fire wall lets 80 and 443 in — the stories' *"the web server listens on IPv4 only"* was no longer true — *all ok*),
      `tools/test_duckdns_look.sh` (the look: ok + done → passes with the issuer; refused, failed order, no token's file, an older
      image, still at it, a self-signed certificate: each fails and says why, with the journal line; the token over SSH on its
      input, lower-cased, never in a command line; a wrong token refused before SSH — *all good*), backend `tests/duckdns_updater.sh`
      (*all ok*), `tools/test_sp_install.sh`, `tools/test_install_args.py`. **Not verified:** a real DuckDNS name and token (no
      account here) — the first real install on this route shows whether Let's Encrypt issues through DuckDNS; a VirtualBox stick
      install (another chat's KVM test held the machine all night).

## A laptop as the server, its lid closed (2026-12-23)

243. **A laptop installed from the stick keeps running with its lid closed — on battery, on power and docked.**
    - Asked 2026-12-22 (before Test B: the server away from home, the laptop that is the server closed and carried): a laptop's
      lid closed makes logind suspend it (its default, `HandleLidSwitch=suspend`), and a suspended server answers nothing — not on the
      network, not through Tor, not for the app.
    - **The server's configuration** (`backend/nixos/sp-server.nix`, our module on every installed server — not the forks):
      `services.logind.settings.Login.HandleLidSwitch`, `HandleLidSwitchExternalPower` and `HandleLidSwitchDocked` = `ignore` (the
      names of our nixpkgs 26.05; the older `services.logind.lidSwitch*` are renamed to them there). The screen stays as it is;
      nothing else of logind changes (the power button still works).
    - Checked: `backend/tests/server_layout.sh` (the evaluated server, UEFI and BIOS: the three settings `ignore`). Not tried yet: a
      real laptop installed from a stick made after this, its lid closed for an hour, reached through the app.
