#!/usr/bin/env python3
"""Tests req 201 without a server, a stick, Flutter, Nix or a phone: a run that makes a server reachable ENDS with the app's two
commands — `./selfprivacy app …` (this computer) and then `./selfprivacy apk …` (an Android phone) — for the address the make-reachable step
named; that address is shown nowhere else and recorded nowhere; and `./selfprivacy apk` builds the phone's app the way it should
(the app flake's `.#android` shell, a debug build of the `nightly` flavor, the values in a file only you can read, removed
afterwards, the token never printed). The step's own side (tools/add-cloudflare.sh printing the line for selfprivacy) is tested in
tools/test_ts_reach.sh. Writes only in temporary folders of its own.
req 209: the server's onion address (the second way in, Tor) in the same commands, and ./selfprivacy app / ./selfprivacy apk over Tor (section 6).
  python3 tools/test_app_at_end.py ./selfprivacy"""
import contextlib, importlib.machinery, importlib.util, io, json, os, re, shutil, stat, subprocess, sys, tempfile, time, types

sys.dont_write_bytecode = True   # no __pycache__ next to selfprivacy
path = sys.argv[1] if len(sys.argv) > 1 else "./selfprivacy"
loader = importlib.machinery.SourceFileLoader("selfprivacy", path)
spec = importlib.util.spec_from_loader("selfprivacy", loader)
d = importlib.util.module_from_spec(spec)
loader.exec_module(d)
# (the repo split of 2026-12-17) checks below run the tests' entries (L1 / L3) as the step beside an install: the tests' catalog
# (selfprivacy-tests beside this clone; SP_TESTS_DIR: elsewhere) on top, as when the tests run this engine
_tc = os.path.join(os.environ.get("SP_TESTS_DIR") or os.path.join(os.path.dirname(d.ENGINE_ROOT), "selfprivacy-tests"), "catalog.json")
if getattr(d, "TESTS_CATALOG", None) is None:
    if not os.path.isfile(_tc):
        print(f"skipped: these checks run the tests' entries too — no {_tc} (clone selfprivacy-tests beside this one)")
        sys.exit(0)
    d.TESTS_CATALOG = _tc
os.environ["SP_KEEPASS_ASK"] = "0"   # (req 216: an install line here chooses no KeePass database — never its questions on the screen)
import tempfile as _tf, atexit as _ax, shutil as _sh; d.RUN_LOGS = _tf.mkdtemp(prefix="dash-run-logs-"); _ax.register(_sh.rmtree, d.RUN_LOGS, True)   # (req 216: never the real run logs)

ok = True
HOST = "selfprivacy.tail0000.ts.net"   # made up
TOKEN = "0123456789abcdef" * 4         # made up: the shape of a token
KEY = "~/.ssh/selfprivacy-example.org-20260101-0000_ed25519"
MARK = f"[dash-app] host={HOST} apex=1 ip=192.0.2.10 key={KEY}"


def check(name, cond, extra=""):
    global ok
    ok &= bool(cond)
    print(("PASS " if cond else "FAIL ") + name + ("" if cond or not extra else f"  [{extra}]"))


def plain(s):
    return d.strip_ansi(s)


print("== 1. the line a make-reachable step writes for selfprivacy")
check("read: the address, apex, the server's IP and the key", d.app_marks(MARK + "\n") == {"host": HOST, "apex": "1", "ip": "192.0.2.10", "key": KEY})
check("any other line is not one", d.app_marks("[dash-found] IP=192.0.2.10") is None and d.app_marks("host=x") is None)
here = os.path.dirname(os.path.abspath(path))
sh = subprocess.run(["bash", "-c", f'. "{here}/tools/net_lib.sh" >/dev/null 2>&1; token_cmd "{KEY}" 192.0.2.10'], capture_output=True, text=True).stdout
check("the token's read over SSH is word for word the one the step prints (tools/net_lib.sh token_cmd)", sh and d.token_read_cmd(KEY, "192.0.2.10") == sh, sh)
check("…and as a shell word it runs ssh on the server for /etc/selfprivacy/secrets.json",
      re.fullmatch(r'"\$\(ssh -i \S+ .* root@192\.0\.2\.10 "python3 -c .*secrets\.json.*"\)"', d.token_read_cmd(KEY, "192.0.2.10")))

print("== 2. the app's commands: this computer, then the phone")
L = [plain(x) for x in d.app_lines(d.app_marks(MARK))]
tok = d.token_read_cmd(KEY, "192.0.2.10")
it = next((i for i, x in enumerate(L) if x.strip() == f"TOKEN={tok}"), None)
ia = next((i for i, x in enumerate(L) if x.strip() == f'./selfprivacy app --domain {HOST} --apex --token "$TOKEN"'), None)
ip_ = next((i for i, x in enumerate(L) if x.strip() == f'./selfprivacy apk --domain {HOST} --apex --token "$TOKEN"'), None)
check("req 217: the server's token read over SSH ONCE, into TOKEN — first", it is not None and sum(tok in x for x in L) == 1, "\n".join(L))
check("the command that builds and opens the app on this computer, whole, with \"$TOKEN\"", ia is not None and ia > it, "\n".join(L))
check("…followed by the one that builds the .apk for a phone, whole", ip_ is not None and ia is not None and ip_ > ia)
check("…said to run from this folder, the token to keep in KeePass, and the .apk for your OWN phone only",
      "(run from this folder)" in " ".join(L) and "store it in KeePass" in " ".join(L) and "OWN phone only" in " ".join(L))
check("no integration test without the step's flags for it", not any("L3.connect" in x for x in L))
L = [plain(x) for x in d.app_lines(dict(d.app_marks(MARK), setup="usb-0d", l3="run", reach="cloudflare", name="buy", net="https"))]
check("req 217: the integration test at the end, with \"$TOKEN\" (the step names its flags: setup= l3= reach= name= net=)",
      f'./dash run L3.connect.desktop --on usb-0d --reach cloudflare --name buy --net https --ip 192.0.2.10 --key {KEY} --token "$TOKEN"'
      in [x.strip() for x in L], "\n".join(L))
L = [plain(x) for x in d.app_lines(dict(d.app_marks(MARK), setup="usb-0d", l3="report", reach="tailscale", net="https"))]
check("…a route without an automated one: the line that logs it by hand",
      any(x.strip().startswith("./dash report L3.connect.desktop --status <pass|fail> --duration <seconds> --on usb-0d --reach tailscale --net https")
          for x in L), "\n".join(L))
check("the step's longer line is read whole", d.app_marks(MARK + " setup=usb-0d l3=run reach=cloudflare name=buy net=https")
      == dict(d.app_marks(MARK), setup="usb-0d", l3="run", reach="cloudflare", name="buy", net="https"))
check("apex=0 → --no-apex in both", sum("--no-apex" in x for x in d.app_lines(dict(d.app_marks(MARK), apex="0"))) == 2)
check("a line without the address, the IP or the key gives no commands", all(d.app_lines({k: v for k, v in d.app_marks(MARK).items() if k != drop}) == []
                                                                                for drop in ("host", "ip", "key")))

print("== 3. the real step relay: the line is taken, shown nowhere, written in no log or record")
tmp = tempfile.mkdtemp(prefix="sp-app-end.")
saved = {n: getattr(d, n) for n in ("DATA", "LOGS", "MEDIA", "repos_behind_upstream")}
d.DATA, d.LOGS, d.MEDIA = os.path.join(tmp, "results.jsonl"), os.path.join(tmp, "logs"), os.path.join(tmp, "media")
os.makedirs(d.LOGS)
d.repos_behind_upstream = (lambda *a, **k: [])
said = os.path.join(tmp, "step-says")   # the step's lines come from a file: its command line (shown, logged) holds no address, as a real step's
open(said, "w").write(f"== 4/4  done (tailscale)\n{MARK}\nthe step goes on\n")
step = f"cat '{said}'; echo \"SP_APP_AT_END=$SP_APP_AT_END\""
entry = {"id": "reach.test-app-end", "name": "stand-in step", "category": "reach", "needs_box": False, "cmd": step, "cwd": "."}
out = io.StringIO()
try:
    with contextlib.redirect_stdout(out):
        rec = d.run_entry(entry)
finally:
    for n, v in saved.items():
        setattr(d, n, v)
o = out.getvalue()
check("the step ran and passed", rec and rec.get("status") == "pass", o[-300:])
check("selfprivacy told the step it says the app's commands at the end (SP_APP_AT_END=1)", "SP_APP_AT_END=1" in o)
check("the line is not shown", "[dash-app]" not in o and HOST not in o, o)
check("…the lines around it are", "done (tailscale)" in o and "the step goes on" in o)
logs = "".join(open(os.path.join(tmp, "logs", f)).read() for f in os.listdir(os.path.join(tmp, "logs")))
check("not in the run's log", HOST not in logs and "dash-app" not in logs and "the step goes on" in logs)
recorded = open(os.path.join(tmp, "results.jsonl")).read()
check("not in the record", HOST not in recorded and "_app" not in recorded and '"reach.test-app-end"' in recorded)
check("…but handed on, for the end of this run", (rec or {}).get("_app") == d.app_marks(MARK))

print("== 4. the end of the run: after Done, the app's commands — only when the route passed")


class R:
    pass


class TTY(io.StringIO):
    def isatty(self):
        return True


def run_ids(results, ids=("reach.cloudflare-buy",)):
    a = R()
    a.__dict__.update(dict(ids=list(ids), on="usb-0d", env=["DOMAIN=example.org"], key=KEY, token=None, to_usb=None,
                           domain=None, wifi=None, reach=None, name=None, config=None, net=None, record=False, server_log=None,
                           ip="192.0.2.10", allow_dirty=False, vpn=None, all=False, level=None, category=None, tag=None, keepass=None))
    it = iter(results)
    keep = {n: getattr(d, n) for n in ("run_entry", "checks_first", "cloudflare_first", "tailscale_first", "ask_secrets",
                                       "route_api_setup") if hasattr(d, n)}
    d.run_entry = lambda *x, **k: next(it)
    for n in ("checks_first", "cloudflare_first", "tailscale_first"):
        if n in keep:
            setattr(d, n, lambda *x, **k: True)
    if "route_api_setup" in keep:   # req 206: the clicks through Cloudflare's API (tools/test_cf_api.py tests them): the tunnel token comes back
        d.route_api_setup = lambda args, e, env, fresh: [kv for kv in env if not kv.startswith("CF_API_TOKEN=")] + [f"CF_TUNNEL_TOKEN={CF_FAKE}"]
    o, stdin = io.StringIO(), sys.stdin
    sys.stdin = TTY()   # the route's secret is asked (hidden, stood in for) only on a terminal
    try:
        with contextlib.redirect_stdout(o), contextlib.redirect_stderr(io.StringIO()):
            try:
                d.cmd_run(a)
            except SystemExit:
                pass
    finally:
        sys.stdin = stdin
        for n, v in keep.items():
            setattr(d, n, v)
    return plain(o.getvalue())


import base64, getpass
CF_FAKE = base64.b64encode(json.dumps({"a": "0" * 32, "t": "00000000-0000-4000-8000-000000000000",   # made up: a tunnel token's shape
                                       "s": base64.b64encode(b"x" * 32).decode()}).encode()).decode()
CF_API = "cfut_" + "TESTtokenAbCdEfGhIjKlMnOpQrStUvWxYz012345" + "a1B2c3"   # made up: an API token's shape (req 206), in halves
_gp = getpass.getpass


class AskedTooOften(BaseException):   # (not an Exception: no `except Exception` in selfprivacy may swallow it and ask again)
    pass


def asks(value, most=20):
    """getpass, stood in for: the same answer, at most `most` times. selfprivacy asks again whenever an answer is refused, for ever
    (a person can press Ctrl-C) — in a test with its output captured, that loop grew to 26 GB and the kernel killed VS Code
    (2026-12-10, an eyJ tunnel token where req 206's API token is asked): a test that asks too often now fails at once."""
    n = [0]
    def ask(p=""):
        n[0] += 1
        if n[0] > most:
            raise AskedTooOften(f"asked {n[0]} times — selfprivacy refuses the stand-in's answer and asks again: {p!r}")
        return value
    return ask


getpass.getpass = asks(CF_API)
try:
    o = run_ids([{"status": "pass", "_app": d.app_marks(MARK)}])
    lines = o.splitlines()
    i_done = next((i for i, x in enumerate(lines) if x.startswith("Done.")), None)
    i_app = next((i for i, x in enumerate(lines) if x.strip().startswith(f"./selfprivacy app --domain {HOST}")), None)
    i_apk = next((i for i, x in enumerate(lines) if x.strip().startswith(f"./selfprivacy apk --domain {HOST}")), None)
    check("a route that passed: the run ends with the app's commands, after Done and the View line",
          None not in (i_done, i_app, i_apk) and i_done < i_app < i_apk and all("./selfprivacy" not in x or "selfprivacy apk" in x or "selfprivacy app" in x
                                                                                   for x in lines[i_app:]), o[-900:])
    check("…the last command is the .apk's (then only the note)", i_apk is not None and all(not x.strip().startswith("./") for x in lines[i_apk + 1:]))
    check("…and no token in it", TOKEN not in o and CF_FAKE not in o and CF_FAKE[:20] not in o and CF_API not in o)
    o = run_ids([{"status": "fail", "_app": d.app_marks(MARK)}])
    check("a route that failed: no app commands", "./selfprivacy app --domain" not in o and "Done." in o, o[-300:])
    o = run_ids([{"status": "pass"}])
    check("a run that named no address (an install alone, a test): no app commands", "./selfprivacy app --domain" not in o and "Done." in o, o[-300:])
finally:
    getpass.getpass = _gp

print("== 5. ./selfprivacy apk — the phone's app")
app = tempfile.mkdtemp(prefix="sp-app.")
open(os.path.join(app, "pubspec.yaml"), "w").write("name: selfprivacy\n")
seen = {}


def fake_run(argv, cwd=None, env=None, **kw):
    dfile = next((a.split("=", 1)[1] for a in argv if a.startswith("--dart-define-from-file=")), "")
    seen.update(argv=argv, cwd=cwd, env=env or {}, dfile=dfile,
                defines=json.load(open(dfile)) if dfile and os.path.exists(dfile) else None,
                mode=stat.S_IMODE(os.stat(dfile).st_mode) if dfile and os.path.exists(dfile) else None)
    if seen.get("make_apk", True):
        os.makedirs(os.path.dirname(d.apk_path(app)), exist_ok=True)
        open(d.apk_path(app), "wb").write(b"PK" + b"\0" * 2_000_000)
    return types.SimpleNamespace(returncode=seen.get("rc", 0))


def apk(apex=True, token=TOKEN, rc=0, make_apk=True, domain=HOST, takes=None):
    seen.clear()
    seen.update(rc=rc, make_apk=make_apk)
    if os.path.exists(d.apk_path(app)):
        os.remove(d.apk_path(app))
    keep = (d._flutter_app_dir, d.subprocess.run, d.api_token_accepted)
    d._flutter_app_dir, d.subprocess.run = (lambda: app), fake_run
    d.api_token_accepted = lambda dom, t, onion=False: seen.update(asked=(dom, t, onion)) or takes   # (req 217: the server, stood in for)
    o, code = io.StringIO(), 0
    try:
        with contextlib.redirect_stdout(o):
            try:
                d.cmd_apk(types.SimpleNamespace(domain=domain, token=token, apex=apex))
            except SystemExit as e:
                code = e.code
    finally:
        d._flutter_app_dir, d.subprocess.run, d.api_token_accepted = keep
    return plain(o.getvalue()), code


o, code = apk()
check("built in the app's folder, in the app flake's .#android shell: a debug build of the nightly flavor",
      seen.get("cwd") == app and seen.get("argv", [])[:10] == ["nix", "develop", ".#android", "-c", "flutter", "build", "apk", "--debug", "--flavor", "nightly"],
      seen.get("argv"))
check("the values reach Flutter in a file: the address, apex, the token", seen.get("defines") == {"HTTPS_DOMAIN": HOST, "API_TOKEN": TOKEN, "HTTPS_APEX": "1"},
      seen.get("defines"))
check("…a file only you can read", seen.get("mode") == 0o600, oct(seen.get("mode") or 0))
check("…that is gone afterwards, with the build's own temporary folder", seen.get("dfile") and not os.path.exists(seen["dfile"])
      and not os.path.exists(os.path.dirname(seen["dfile"])) and seen["env"].get("TMPDIR") == os.path.dirname(seen["dfile"]))
check("the token is on no command line and not printed", all(TOKEN not in a for a in seen.get("argv", [])) and TOKEN not in o)
check("it says where the .apk is and how to put it on the phone (adb install, or copy and open)",
      code == 0 and d.apk_path(app) in o and f"adb install -r {d.apk_path(app)}" in o and "copy the file to the phone" in o, o[-500:])
check("…that it installs next to a SelfPrivacy app from a store, and that it carries the token", "next to a SelfPrivacy app from a store" in o and "OWN phone only" in o)
check("req 217: the .apk's place on a line of its own, under 'has been built at'", "✓ the .apk has been built at:" in o
      and any(x.strip().startswith(d.apk_path(app)) for x in o.splitlines()), o[-500:])
check("req 217: the token looked at with the server the app talks to first — not taken there: not said, the build goes on",
      seen.get("asked") == (HOST, TOKEN, False) and "could not be asked" in o and TOKEN not in o, f"{seen.get('asked')} {o[:300]}")
o, code = apk(takes=True)
check("…taken: ✓ token valid", code in (0, None) and "✓ token valid" in o, o[:300])
o, code = apk(takes=False)
check("…NOT taken (another server's token, an old one): refused before anything is built",
      "does not take this --token" in str(code) and not seen.get("argv"), str(code))
o, code = apk(apex=False)
check("…--no-apex: asked at api.<domain>", seen.get("asked", ("",))[0] == "api." + HOST, seen.get("asked"))
o, code = apk(apex=False)
check("--no-apex: no HTTPS_APEX in the values", seen.get("defines") == {"HTTPS_DOMAIN": HOST, "API_TOKEN": TOKEN}, seen.get("defines"))
o, code = apk(rc=1, make_apk=False)
check("a build that fails: exit not 0, said so, the values' file gone anyway", code not in (0, None) and "no .apk was built" in str(code)
      and not os.path.exists(seen.get("dfile") or "/nonexistent"), str(code))
o, code = apk(make_apk=False)
check("a build that says ok but left no new .apk: not taken for one", code not in (0, None) and "no .apk was built" in str(code), str(code))
o, code = apk(token="  ")
check("an empty --token (the SSH read failed): refused before anything is built", "--token is empty" in str(code) and not seen.get("argv"), str(code))
check("the flavor's app id is its own: org.selfprivacy.app.nightly, not the store's (the app's android/app/build.gradle)",
      d.APK_FLAVOR == "nightly")

print("== 6. the second way in, Tor (req 209, req 214): the onion address in the app's commands, ./selfprivacy app and ./selfprivacy apk over Tor")
ONION = "abcdefgh" * 7 + "." + "onion"   # made up: an onion address's shape (put together, so that the scan for real ones stays quiet)
OMARK = f"[dash-app] onion={ONION} ip=192.0.2.10 key={KEY}"
check("read: the onion, the server's IP and the key", d.app_marks(OMARK) == {"onion": ONION, "ip": "192.0.2.10", "key": KEY})
L = [plain(x) for x in d.app_lines(d.app_marks(OMARK))]
check("a server with the onion only (--reach onion): its app and .apk commands, without --apex",
      f'./selfprivacy app --domain {ONION} --token "$TOKEN"' in [x.strip() for x in L] and f'./selfprivacy apk --domain {ONION} --token "$TOKEN"' in [x.strip() for x in L]
      and "over Tor" in " ".join(L) and "--apex" not in " ".join(L) and "Orbot" in " ".join(L), "\n".join(L))
both = dict(d.app_marks(MARK)); both.update(d.app_marks(OMARK))
L = [x.strip() for x in map(plain, d.app_lines(both))]
want = [f'./selfprivacy app --domain {HOST} --apex --token "$TOKEN"', f'./selfprivacy apk --domain {HOST} --apex --token "$TOKEN"',
        f'./selfprivacy app --domain {ONION} --token "$TOKEN"']
check("req 214/217: the public address AND the onion: the public address's pair, then the app over Tor — the one token for all",
      [x for x in L if x.startswith("./selfprivacy")] == want, "\n".join(L))
io_ = L.index("== Second way in: Tor ==") if "== Second way in: Tor ==" in L else None
check("…the onion under its own heading, whole on a line of its own, to save in KeePass; the app over Tor after it",
      io_ is not None and L[io_ + 2] == ONION and L[io_ + 3] == "Save it in KeePass." and L.index(want[2]) > io_, "\n".join(L))
_gp = getpass.getpass
getpass.getpass = asks(CF_API)   # (req 206: the Cloudflare route asks its API token — never a tunnel token here: see asks())
try:
    o = run_ids([{"status": "pass", "_app": d.app_marks(OMARK)}, {"status": "pass", "_app": d.app_marks(MARK)}],
                ids=("L1.onion-routing", "reach.cloudflare-buy"))
    check("the end of a run: the install's onion and the route's address make ONE set of commands (the onion's as the way back in)",
          f"./selfprivacy app --domain {HOST} --apex" in o and f"./selfprivacy app --domain {ONION} --token" in o, o[-900:])
    o = run_ids([{"status": "fail", "exit_code": 5, "_app": d.app_marks(OMARK)}, {"status": "pass", "_app": d.app_marks(MARK)}],
                ids=("L1.onion-routing", "reach.cloudflare-buy"))
    check("…an onion that did not answer (the install failed with it): not offered; the route's commands are",
          f"./selfprivacy app --domain {HOST} --apex" in o and ONION not in o, o[-900:])
finally:
    getpass.getpass = _gp
src = open(path).read()
check("selfprivacy runs the route after an install that failed only at the second way in (exit 5) — never stands in the way of the first",
      'or _r0.get("exit_code") == 5' in src)
o, code = apk(apex=None, domain=ONION)
check("./selfprivacy apk for the onion: the onion address and the token in the values' file, nothing for https",
      code in (0, None) and seen.get("defines") == {"ONION_DOMAIN": ONION, "API_TOKEN": TOKEN}, f"{code} {seen.get('defines')}")
check("…and it says the phone needs Orbot running", "Orbot" in o and "9050" in o, o[-400:])
o, code = apk(apex=True, domain=ONION)
check("…--apex with an onion address: refused, nothing built", "--apex / --no-apex" in str(code) and not seen.get("argv"), str(code))
o, code = apk(apex=None)
check("an https address without --apex / --no-apex: refused, nothing built", "one of --apex / --no-apex is required" in str(code) and not seen.get("argv"), str(code))
o, code = apk(apex=None, domain="abcdefgh.onion")
check("a name that ends in .onion but is no onion address: refused", "is not an onion address" in str(code) and not seen.get("argv"), str(code))


BIN = os.path.join(app, "build", "linux", "x64", "debug", "bundle", "selfprivacy")


def fake_app_run(argv, cwd=None, **k):
    seen.setdefault("calls", []).append(list(argv))
    if argv[:3] == ["flutter", "build", "linux"]:
        dfile = next((a.split("=", 1)[1] for a in argv if a.startswith("--dart-define-from-file=")), "")
        seen.update(argv=argv, cwd=cwd, dfile=dfile, defines=json.load(open(dfile)) if dfile else None,
                    mode=stat.S_IMODE(os.stat(dfile).st_mode) if dfile else None)
        if seen.get("make_bin", True) in (True, "old"):   # as Flutter's install step: the bundle removed and copied anew (linux/CMakeLists.txt) …
            shutil.rmtree(os.path.dirname(BIN), ignore_errors=True)
            os.makedirs(os.path.dirname(BIN))
            open(BIN, "w").write("#!/bin/sh\n")
            os.chmod(BIN, 0o755)
            for f in ("lib/libapp.so", "data/flutter_assets/kernel_blob.bin"):   # (the rest of a bundle: req 237 copies it whole)
                os.makedirs(os.path.join(os.path.dirname(BIN), os.path.dirname(f)), exist_ok=True)
                open(os.path.join(os.path.dirname(BIN), f), "w").write(f)
            if seen["make_bin"] == "old":   # … but a copied file keeps its own time: the launcher, copied unchanged when only the Dart code changed
                os.utime(BIN, (OLD, OLD))
    return types.SimpleNamespace(returncode=0)


OLD = time.time() - 86400   # a day ago: a launcher last built then, or a whole bundle an earlier build left


def app_run(tor, make_bin=True, desktop=None, data_home=None):
    seen.clear()
    seen["make_bin"] = make_bin
    if os.path.exists(BIN):
        os.remove(BIN)
    if make_bin == "stale":   # an app an earlier build left, and this build writes nothing
        os.makedirs(os.path.dirname(BIN), exist_ok=True)
        open(BIN, "w").write("#!/bin/sh\n")
        os.chmod(BIN, 0o755)
        for top, dirs, files in os.walk(os.path.dirname(BIN)):   # all of it old, as a bundle left from before is
            for f in [top] + [os.path.join(top, x) for x in dirs + files]:
                os.utime(f, (OLD, OLD))
    keep = (d._flutter_app_dir, d.subprocess.run, d._ensure_tor, d.clear_stale_linux_build, d.api_token_accepted, d._tor_port_open)
    d._flutter_app_dir, d._ensure_tor, d.clear_stale_linux_build = (lambda: app), (lambda *a, **k: tor), (lambda *a, **k: None)
    d.api_token_accepted, d._tor_port_open = (lambda *a, **k: True), (lambda *a, **k: True)
    d.subprocess.run = fake_app_run
    o, code = io.StringIO(), 0
    xdg = os.environ.get("XDG_DATA_HOME")
    os.environ["XDG_DATA_HOME"] = data_home or os.path.join(app, "no-data-home")   # (never the real ~/.local/share)
    try:
        with contextlib.redirect_stdout(o):
            try:
                d.cmd_app(types.SimpleNamespace(domain=ONION, token=TOKEN, apex=None, **({} if desktop is None else {"desktop": desktop})))
            except SystemExit as e:
                code = e.code
    finally:
        d._flutter_app_dir, d.subprocess.run, d._ensure_tor, d.clear_stale_linux_build, d.api_token_accepted, d._tor_port_open = keep
        if xdg is None:
            os.environ.pop("XDG_DATA_HOME", None)
        else:
            os.environ["XDG_DATA_HOME"] = xdg
    return plain(o.getvalue()), code


o, code = app_run(tor=True)
check("./selfprivacy app for the onion: built (flutter build linux --debug) with ONION_DOMAIN and the token in a file, no HTTPS_DOMAIN",
      seen.get("argv", [])[:4] == ["flutter", "build", "linux", "--debug"] and seen.get("defines") == {"ONION_DOMAIN": ONION, "API_TOKEN": TOKEN}
      and "over Tor" in o, f"{seen.get('argv')} {seen.get('defines')} {o}")
check("…the file only you can read, gone afterwards; the token on no command line and not printed",
      seen.get("mode") == 0o600 and not os.path.exists(seen.get("dfile") or "/x") and TOKEN not in o
      and all(TOKEN not in a for c in seen.get("calls", []) for a in c), o)
check("req 217: then its place said ('has been built at', the binary's path) and the built app started — nothing else run",
      "✓ the app has been built at:" in o and any(x.strip() == BIN for x in o.splitlines())
      and seen.get("calls", [])[-1:] == [[BIN]] and len(seen.get("calls", [])) == 2, f"{seen.get('calls')} {o}")
o, code = app_run(tor=True, make_bin=False)
check("…a build that left no app: refused, nothing started", "no app was built" in str(code) and len(seen.get("calls", [])) == 1, str(code))
o, code = app_run(tor=True, make_bin="old")
check("2026-12-18: a build that changed only the Dart code (the bundle new, its launcher copied with the time it was last built): "
      "built, said, started", "✓ the app has been built at:" in o and seen.get("calls", [])[-1:] == [[BIN]] and code in (0, None), f"{code} {o}")
o, code = app_run(tor=True, make_bin="stale")
check("…an app an earlier build left, this build writing none: refused, nothing started; says the build ended without an error",
      "no app was built" in str(code) and "without an error" in str(code) and len(seen.get("calls", [])) == 1, str(code))
print("== 6b. req 237: ./selfprivacy app … --desktop — the app among this computer's programs, like VLC or Calculator")
os.makedirs(os.path.join(app, "assets", "images", "icon"), exist_ok=True)
open(os.path.join(app, "assets", "images", "icon", "logo.svg"), "w").write("<svg xmlns='http://www.w3.org/2000/svg'/>")


def desktop_entry(path):
    """The [Desktop Entry] keys of a .desktop file: {key: value}."""
    return dict(l.split("=", 1) for l in open(path).read().splitlines() if "=" in l and not l.startswith("#"))


def validates(path):
    """desktop-file-validate's verdict (the freedesktop.org tool GNOME's own entries are checked with); True where it is not installed."""
    if not shutil.which("desktop-file-validate"):
        return True
    r = subprocess.run(["desktop-file-validate", path], capture_output=True, text=True)
    return r.returncode == 0 and not r.stdout.strip()


home = tempfile.mkdtemp(prefix="sp-xdg.")
inst, entry = os.path.join(home, "selfprivacy-app"), os.path.join(home, "applications", "org.selfprivacy.app.desktop")
o, code = app_run(tor=True, desktop=True, data_home=home)
e = desktop_entry(entry) if os.path.isfile(entry) else {}
check("--desktop: the built app copied whole to <XDG_DATA_HOME>/selfprivacy-app (a new build or a fresh clone leaves it as it is)",
      code in (0, None) and all(os.path.isfile(os.path.join(inst, f)) for f in ("selfprivacy", "lib/libapp.so", "data/flutter_assets/kernel_blob.bin"))
      and os.access(os.path.join(inst, "selfprivacy"), os.X_OK), f"{code} {o}")
check("…only you can open it (it holds the server's API token)", stat.S_IMODE(os.stat(inst).st_mode) == 0o700, oct(os.stat(inst).st_mode))
check("…its entry <XDG_DATA_HOME>/applications/org.selfprivacy.app.desktop (the app's id: GNOME on Wayland finds its window by it) — "
      "Name SelfPrivacy, the copy as Exec, the app's logo copied beside it as Icon, the X11 window class",
      e.get("Type") == "Application" and e.get("Name") == "SelfPrivacy" and e.get("Exec") == os.path.join(inst, "selfprivacy")
      and e.get("Icon") == os.path.join(inst, "selfprivacy.svg") and os.path.isfile(e.get("Icon", "/x"))
      and e.get("StartupWMClass") == "selfprivacy" and e.get("Terminal") == "false" and ONION in e.get("Comment", ""), e)
check("…a valid desktop entry (desktop-file-validate)", validates(entry))
check("…the copy started, not the build's; nothing else run", seen.get("calls", [])[-1:] == [[os.path.join(inst, "selfprivacy")]]
      and len(seen.get("calls", [])) == 2, seen.get("calls"))
check("…says where both are, how to find it (the Super key, type SelfPrivacy) and the whole line that removes it",
      "type SelfPrivacy" in o and any(x.strip() == f"rm -r {inst} {entry}" for x in o.splitlines()) and TOKEN not in o, o)
open(os.path.join(inst, "from-the-first-install"), "w").write("x")
o, code = app_run(tor=True, desktop=True, data_home=home)
check("a second --desktop: the copy replaced whole (nothing of the first left, no half-made folder beside it)",
      code in (0, None) and os.path.isfile(os.path.join(inst, "selfprivacy")) and not os.path.exists(os.path.join(inst, "from-the-first-install"))
      and sorted(os.listdir(home)) == ["applications", "selfprivacy-app"] and os.listdir(os.path.join(home, "applications")) == ["org.selfprivacy.app.desktop"],
      f"{code} {os.listdir(home)}")
spaced = os.path.join(tempfile.mkdtemp(prefix="sp-xdg."), "my data")
o, code = app_run(tor=True, desktop=True, data_home=spaced)
se = os.path.join(spaced, "applications", "org.selfprivacy.app.desktop")
check("…a folder with a space in its name: Exec in quotes, still a valid entry",
      os.path.isfile(se) and desktop_entry(se).get("Exec") == '"%s"' % os.path.join(spaced, "selfprivacy-app", "selfprivacy") and validates(se),
      desktop_entry(se) if os.path.isfile(se) else o)
other = tempfile.mkdtemp(prefix="sp-xdg.")
o, code = app_run(tor=True, data_home=other)
o2, code2 = app_run(tor=True, desktop=False, data_home=other)
check("without --desktop: nothing put among the programs; the build's own app started", os.listdir(other) == []
      and seen.get("calls", [])[-1:] == [[BIN]] and "type SelfPrivacy" not in o + o2, os.listdir(other))
o, code = app_run(tor=True, make_bin="stale", desktop=True, data_home=other)
check("…--desktop with a build that wrote no app: refused, nothing put among the programs", "no app was built" in str(code) and os.listdir(other) == [])
for t in (home, os.path.dirname(spaced), other):
    shutil.rmtree(t, ignore_errors=True)
spec_cmds = json.load(open(os.path.join(d.ENGINE_ROOT, "installer-spec.json")))["commands"]
flags = {c: [f for a in spec_cmds[c] for f in a["flags"]] for c in ("app", "apk")}
check("installer-spec.json: ./selfprivacy app has --desktop (./selfprivacy apk not: a phone installs its .apk itself)",
      "--desktop" in flags["app"] and "--desktop" not in flags["apk"], flags)

o, code = app_run(tor=False)
check("…no Tor here that gets into the Tor network: refused before the app starts, and says why", "no Tor on this computer" in str(code)
      and not seen.get("argv"), str(code))

print("== 7. req 217: what you saved, typed back and compared; the token's checks")
said7 = []
seq = iter(["", "x"])
check("typed back: Enter → skipped (None)", d.typed_back("onion address", ONION, lambda: next(seq), out=said7.append) is None and "skipped" in plain(said7[-1]))
said7.clear(); seq = iter(["wrong", ONION.upper()])
check("…a wrong one: ✗ invalid and asked again; then the right one (an onion in capitals too): ✓ valid",
      d.typed_back("onion address", ONION, lambda: next(seq), out=said7.append) is True and "✗ invalid" in plain(said7[0]) and "✓ valid" in plain(said7[-1]), said7)
n7 = [0]
def never():
    n7[0] += 1
    return "wrong"
check("…never right: asked 5 times at most, then False (a test's stand-in cannot loop)", d.typed_back("x", "y", never, out=lambda *a: None) is False and n7[0] == 5)
keep7 = (d.read_box_token, getpass.getpass, __builtins__.input if hasattr(__builtins__, "input") else input)
import builtins
asked7 = []
d.read_box_token = lambda key, ip: TOKEN
getpass.getpass = lambda p="": asked7.append(("token", p)) or TOKEN
builtins.input = lambda p="": asked7.append(("onion", p)) or ONION
o7 = io.StringIO()
try:
    with contextlib.redirect_stdout(o7):
        d.app_end(both, interactive=True)
finally:
    d.read_box_token, getpass.getpass, builtins.input = keep7
L7 = plain(o7.getvalue()).splitlines()
check("on a terminal: the token's line says 'in another terminal', asked hidden after 'store it in KeePass', then the commands",
      [a[0] for a in asked7] == ["token", "onion"] and "in another terminal" in " ".join(L7) and "for verification" in asked7[0][1]
      and L7.index("   ✓ valid") < next(i for i, x in enumerate(L7) if "./selfprivacy app --domain" in x), "\n".join(L7))
check("…the onion asked again after 'Save it in KeePass', before the app over Tor", sum("✓ valid" in x for x in L7) == 2
      and next(i for i, x in enumerate(L7) if x.strip() == "Save it in KeePass.") < len(L7) - 3, "\n".join(L7))
o7 = io.StringIO()
with contextlib.redirect_stdout(o7):
    d.app_end(both, interactive=False)
check("not on a terminal: nothing asked, the lines as app_lines has them", plain(o7.getvalue()) == "".join(plain(x) + "\n" for x in d.app_lines(both)))


class FakeCurl:
    def __init__(self, out):
        self.out = out

    def __call__(self, argv, input=None, **k):
        self.argv, self.input = argv, input
        return types.SimpleNamespace(returncode=0, stdout=self.out)


keep7 = d.subprocess.run
try:
    for out7, want7, what in (('{"data":{"api":{"devices":[]}}}', True, "the server lists its devices: taken"),
                              ('{"data":null,"errors":[{"message":"You must be authenticated to access this resource."}]}', False, "'must be authenticated': not taken"),
                              ("<html>502</html>", None, "no answer from the API (a page of Cloudflare's): not known"), ("", None, "nothing: not known")):
        f7 = FakeCurl(out7)
        d.subprocess.run = f7
        check(f"api_token_accepted — {what}", d.api_token_accepted("api.example.org", TOKEN) is want7)
    check("…the token in curl's stdin, never on its command line", TOKEN not in " ".join(f7.argv) and TOKEN in f7.input and "-K" in f7.argv)
    d.api_token_accepted("x" * 56 + ".onion", TOKEN, onion=True)
    check("…an onion through Tor here", "--socks5-hostname" in d.subprocess.run.argv)
finally:
    d.subprocess.run = keep7


def run_tok(token, ip="192.0.2.10", key=KEY, server=TOKEN):
    keep = d.read_box_token
    d.read_box_token = lambda k, i: server
    o, code = io.StringIO(), 0
    try:
        with contextlib.redirect_stdout(o):
            try:
                d.run_token_check(types.SimpleNamespace(token=token, ip=ip, key=key))
            except SystemExit as e:
                code = e.code
    finally:
        d.read_box_token = keep
    return plain(o.getvalue()), str(code)


check("a run's --token \"$TOKEN\" left empty: refused, with the TOKEN line to run first", "run the TOKEN=" in run_tok("")[1])
check("…the server's: goes on, nothing said", run_tok(TOKEN) == ("", "0"))
check("…another one: refused", "is not the SelfPrivacy API token of the server" in run_tok("f" * 64)[1])
check("…the server not reachable over SSH: goes on, said so", run_tok("f" * 64, server=None)[0].startswith("(the server's token could not be read"))
check("…no --token at all: nothing looked at", run_tok(None, server="never") == ("", "0"))
check("link(): not on a terminal, the path itself (a pipe, a log)", d.link("/a/b/c.apk") == "/a/b/c.apk")

import shutil
print("\n== 8. req 216: an install line with --keepass — selfprivacy saves the token and the onion address there itself, and says where it is")
import random, secrets as _secrets
_kdir = tempfile.mkdtemp(prefix="dash-kp-")
_onion = "".join(random.choice("abcdefghijklmnopqrstuvwxyz234567") for _ in range(56)) + ".onion"   # made up, here and now
_tok = _secrets.token_hex(32)                                                                            # made up, here and now
_mark = {"host": "api.example.org", "apex": "1", "onion": _onion, "ip": "192.0.2.10", "key": KEY}
if shutil.which("keepassxc-cli"):
    os.environ["SP_KEEPASS_PASSWORD"] = _secrets.token_hex(32)   # (a throwaway database's; 64 characters: a new one needs 63+)
    _kp = d.KeePass(os.path.join(_kdir, "selfprivacy_example_org_2026-12-12_home.kdbx"), server="example.org", stamp="2026-12-12_00-26-27")
    with contextlib.redirect_stdout(io.StringIO()):
        _made = _kp.create()
    _orig = d.read_box_token
    d.read_box_token = lambda key, ip: _tok
    o8 = io.StringIO()
    try:
        with contextlib.redirect_stdout(o8):
            d.app_end(_mark, interactive=True, kp=_kp)   # (on a terminal: nothing may be asked — input/getpass would fail here)
    finally:
        d.read_box_token = _orig
        os.environ.pop("SP_KEEPASS_PASSWORD", None)
    t8 = plain(o8.getvalue())
    check("the token and the onion address: new entries of the server's database, named by the run's start, read back the same",
          _made and _kp.get("SelfPrivacy API token (install of 2026-12-12 00:26)")[0] == _tok
          and _kp.get("SelfPrivacy onion address (install of 2026-12-12 00:26)")[0] == _onion, t8)
    check("…nothing to store or type back: no 'store it in KeePass', 'Save it in KeePass', no question, no 'in another terminal'",
          "store it in KeePass" not in t8 and "Save it in KeePass" not in t8 and "for verification" not in t8 and "in another terminal" not in t8, t8)
    check("…the end says where the database is: the folder (a line of its own) and the file's name under it",
          "== Your KeePass database ==" in t8 and "✓ The server's API token and its onion address are saved in it." in t8
          and f"   Your KeePass database for this setup is here:\n      {_kdir}{os.sep}\n      selfprivacy_example_org_2026-12-12_home.kdbx" in t8, t8[-500:])
    check("…the token is not on the screen (the onion address is, as before)", _tok not in o8.getvalue() and _onion in t8)
else:
    print("   (keepassxc-cli is not installed here: the KeePass part is not tried)")

print("\n== 9. req 220: selfprivacy also saves the install's SSH key (the pair fastened to its entry) and what was typed during the run")
if shutil.which("keepassxc-cli"):
    _key9 = os.path.join(_kdir, "selfprivacy-example.org-20261215-0000_ed25519")
    with open(_key9, "w") as f:   # stands in for the key pair: any two files (never a real key in a test)
        f.write("made-up private half " + _secrets.token_hex(8) + "\n")
    with open(_key9 + ".pub", "w") as f:
        f.write("ssh-ed25519 MadeUpPublicHalf selfprivacy test\n")
    _pw9 = os.environ["SP_KEEPASS_PASSWORD"] = _secrets.token_hex(32)
    _kp9 = d.KeePass(os.path.join(_kdir, "selfprivacy_example_org_2026-12-15_home.kdbx"), server="example.org", stamp="2026-12-15_10-00-00")
    with contextlib.redirect_stdout(io.StringIO()):
        _made9 = _kp9.create()
    d.TYPED_KEEPS[:] = [{"title": "Tailscale API access token", "value": "tskey-api-" + _secrets.token_hex(16), "what": "Tailscale API access token"}]
    _tsval9 = d.TYPED_KEEPS[0]["value"]
    _orig = d.read_box_token
    d.read_box_token = lambda key, ip: _tok
    o9 = io.StringIO()
    try:
        with contextlib.redirect_stdout(o9):
            d.app_end({**_mark, "key": _key9}, interactive=True, kp=_kp9)
    finally:
        d.read_box_token = _orig
        os.environ.pop("SP_KEEPASS_PASSWORD", None)
    t9 = plain(o9.getvalue())
    check("the SSH key: a new entry (its password the public key), the key pair fastened to it and read back",
          _made9 and _kp9.get("SelfPrivacy SSH key (install of 2026-12-15 10:00)")[0] == "ssh-ed25519 MadeUpPublicHalf selfprivacy test", t9)
    _back9 = os.path.join(_kdir, "back9")
    _r9 = subprocess.run(["keepassxc-cli", "attachment-export", "-q", _kp9.path,
                          "SelfPrivacy SSH key (install of 2026-12-15 10:00)", os.path.basename(_key9), _back9],
                         input=_pw9 + "\n", capture_output=True, text=True)
    check("…the fastened private half is the file, byte for byte",
          _r9.returncode == 0 and open(_back9).read() == open(_key9).read(), _r9.stderr)
    check("what was typed (TYPED_KEEPS): saved under the ask's own title, and the list emptied",
          _kp9.get("Tailscale API access token")[0] == _tsval9 and d.TYPED_KEEPS == [], t9)
    check("…the end names both", "SSH key (your way in as root)" in t9 and "What you typed in this run (Tailscale API access token) is saved in it too" in t9, t9[-600:])
    check("…no secret on the screen", _tsval9 not in o9.getvalue() and "MadeUpPublicHalf" not in o9.getvalue(), "")
else:
    print("   (keepassxc-cli is not installed here: not tried)")

print("\n== 10. req 240: saved in KeePass as soon as it is there — before the stick, when the install names the onion, the rest at the end, passed or not")
_ON = {"onion": _onion, "ip": "192.0.2.10", "key": KEY}                       # the install's line (step 10, the second way in)
_TS = {"host": HOST, "apex": "1", "ip": "192.0.2.10", "key": KEY}             # the route's line, while Let's Encrypt still refuses
a10, m10 = d.end_marks([{"status": "fail", "exit_code": 5, "_app": _ON, "found": {"IP": "192.0.2.10"}}, {"status": "fail", "_app": _TS}], key=KEY)
check("end_marks: nothing passed — no app commands (app empty), but made = the onion and the route's address on that server",
      a10 == {} and m10.get("onion") == _onion and m10.get("host") == HOST and m10.get("ip") == "192.0.2.10", (a10, m10))
a10, m10 = d.end_marks([{"status": "fail", "exit_code": 5, "_app": _ON}, {"status": "pass", "_app": _TS}], key=KEY)
check("…the route passed, Tor did not: the app's commands for the route's address; the onion in made too",
      a10 == _TS and m10.get("onion") == _onion and m10.get("host") == HOST, (a10, m10))
a10, m10 = d.end_marks([{"status": "fail", "found": {"IP": "192.0.2.11"}}], key=KEY)
check("…an install that found its server and named nothing: made = that server with the install's key",
      a10 == {} and m10 == {"ip": "192.0.2.11", "key": KEY}, m10)
check("…found nothing, named nothing: nothing made", d.end_marks([{"status": "fail"}], key=KEY) == ({}, {}))
check("…no key known: nothing made from the found address", d.end_marks([{"status": "fail", "found": {"IP": "192.0.2.11"}}]) == ({}, {}))
said10 = os.path.join(tmp, "step-says-10")   # (a step of its own: the names of section 3 are taken by then)
open(said10, "w").write(f"== 10. a step\n{MARK}\nthe step goes on\n")
entry10 = {"id": "reach.test-app-end", "name": "stand-in step", "category": "reach", "needs_box": False, "cmd": f"cat '{said10}'", "cwd": "."}
seen10 = []
d.KP_NOW = lambda m: (seen10.append(dict(m)), f"   {d.GREEN}✓{d.OFF} saved in your KeePass database now: its onion address")[1]
_sv = {n: getattr(d, n) for n in ("DATA", "LOGS", "MEDIA", "repos_behind_upstream")}
d.DATA, d.LOGS, d.MEDIA = os.path.join(tmp, "results10.jsonl"), os.path.join(tmp, "logs10"), os.path.join(tmp, "media10")
os.makedirs(d.LOGS)
d.repos_behind_upstream = (lambda *a, **k: [])
out = io.StringIO()
try:
    with contextlib.redirect_stdout(out):
        rec = d.run_entry(entry10)
finally:
    d.KP_NOW = None
    for n, v in _sv.items():
        setattr(d, n, v)
o = plain(out.getvalue())
logs = "".join(open(os.path.join(tmp, "logs10", f)).read() for f in os.listdir(os.path.join(tmp, "logs10")))
check("run_entry: a step's [dash-app] line handed to KP_NOW at once (while the step runs), and the line it gives shown and logged",
      seen10 == [d.app_marks(MARK)] and "✓ saved in your KeePass database now: its onion address" in o
      and "saved in your KeePass database now" in logs, o)
check("…the [dash-app] line itself still shown nowhere", "[dash-app]" not in o and HOST not in o, o)
if shutil.which("keepassxc-cli"):
    _key10 = os.path.join(_kdir, "selfprivacy-example.org-20261218-2157_ed25519")
    with open(_key10, "w") as f:   # stands in for the key pair (never a real key in a test)
        f.write("made-up private half " + _secrets.token_hex(8) + "\n")
    with open(_key10 + ".pub", "w") as f:
        f.write("ssh-ed25519 MadeUpPublicHalfTen selfprivacy test\n")
    _tkey10 = "~/" + os.path.basename(_key10)   # as the steps name it: ~/… (HOME stood in for by the test's folder)
    os.environ["SP_KEEPASS_PASSWORD"] = _secrets.token_hex(32)
    _home, os.environ["HOME"] = os.environ.get("HOME"), _kdir
    _kp10 = d.KeePass(os.path.join(_kdir, "selfprivacy_example_org_2026-12-18_desktop.kdbx"), server="example.org", stamp="2026-12-18_21-57-19")
    with contextlib.redirect_stdout(io.StringIO()):
        _made10 = _kp10.create()
    _wifi10 = _secrets.token_hex(12)
    d.TYPED_KEEPS[:] = [{"title": "Wifi Example", "value": _wifi10, "what": "the wifi's password"}]
    _orig = d.read_box_token
    def _no_ssh(key, ip):
        raise AssertionError("the token read over SSH although it was saved already")
    try:
        d.read_box_token = _no_ssh
        with contextlib.redirect_stdout(io.StringIO()) as o10:
            l0 = d.kp_now(_kp10, {"key": _tkey10}, token=_tok)   # before the stick is written: no server, no IP yet
        l0 = plain(l0 or "")
        check("before the stick: the token made for the server, the install's SSH key (named ~/…) and what was typed — saved at once",
              _made10 and _kp10.get("SelfPrivacy API token (install of 2026-12-18 21:57)")[0] == _tok
              and _kp10.get("SelfPrivacy SSH key (install of 2026-12-18 21:57)")[0] == "ssh-ed25519 MadeUpPublicHalfTen selfprivacy test"
              and _kp10.get("Wifi Example")[0] == _wifi10 and d.TYPED_KEEPS == [], l0 + o10.getvalue())
        check("…said in one line", l0 == "   ✓ saved in your KeePass database now: the server's API token, the install's SSH key, "
                                         "what you typed (the wifi's password)", l0)
        check("…once: nothing new, nothing said", d.kp_now(_kp10, {"key": _tkey10}, token=_tok) is None)
        l1 = plain(d.kp_now(_kp10, dict(_ON, key=_tkey10)) or "")
        check("the install names the onion address (step 10, before its waits): saved at once, said", l1 ==
              "   ✓ saved in your KeePass database now: its onion address"
              and _kp10.get("SelfPrivacy onion address (install of 2026-12-18 21:57)")[0] == _onion, l1)
        o10 = io.StringIO()
        with contextlib.redirect_stdout(o10):
            d.app_end({}, interactive=True, kp=_kp10, made={**_ON, **_TS, "key": _tkey10})   # (on a terminal: nothing may be asked)
    finally:
        d.read_box_token = _orig
        os.environ.pop("SP_KEEPASS_PASSWORD", None)
        os.environ["HOME"] = _home
    t10 = plain(o10.getvalue())
    check("the end of a run no step of which passed: the database's part alone — everything saved, said; no app commands, no question",
          "== Your KeePass database ==" in t10 and "A step did not pass — what this run made and what you typed was saved in it as soon as it was there" in t10
          and "✓ The server's API token and its onion address and its SSH key (your way in as root) are saved in it." in t10
          and "What you typed in this run (the wifi's password) is saved in it too" in t10
          and "./selfprivacy app" not in t10 and "TOKEN=" not in t10 and "for verification" not in t10, t10)
    check("…nothing saved twice (one entry each)", all(len([e for e in _kp10._paths if e.rsplit("/", 1)[-1] == t]) == 1 for t in (
        "SelfPrivacy API token (install of 2026-12-18 21:57)", "SelfPrivacy onion address (install of 2026-12-18 21:57)",
        "SelfPrivacy SSH key (install of 2026-12-18 21:57)", "Wifi Example")), _kp10._paths)
    check("…no secret on the screen", _tok not in o10.getvalue() + l0 + l1 and _wifi10 not in o10.getvalue() + l0
          and "MadeUpPublicHalfTen" not in o10.getvalue() + l0)
    _kp11 = d.KeePass(os.path.join(_kdir, "selfprivacy_example_org_2026-12-18_other.kdbx"), server="example.org", stamp="2026-12-18_23-00-00")
    o11 = io.StringIO()
    with contextlib.redirect_stdout(o11):
        d.app_end({}, interactive=True, kp=_kp11, made={})
    check("a run that made and was typed nothing: nothing said (and the database not even opened)", o11.getvalue() == "" and _kp11._pw is None, o11.getvalue())
else:
    print("   (keepassxc-cli is not installed here: not tried)")
shutil.rmtree(_kdir, ignore_errors=True)

import shutil
shutil.rmtree(tmp, ignore_errors=True)
shutil.rmtree(app, ignore_errors=True)
print("\nALL PASS" if ok else "\nSOME CHECKS FAILED")
sys.exit(0 if ok else 1)
