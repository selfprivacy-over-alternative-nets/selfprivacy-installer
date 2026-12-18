#!/usr/bin/env python3
"""Tests req 217 without a stick, a server or the network — selfprivacy's part of an install line's screen from step 8 on: the route after
the install is a step of the install line (run_entry's `step`): its look at the server is step 11 ("Checking what actually was
installed"), its own checks go on from 12 (SP_STEP), and it shows the short version as the install does (SP_RUN_LOG; its "▶ …" and
"pass …" lines, and "then — make it reachable …", into the run's log); an install line where everything passed keeps "Done. N/N pass"
for the log, one where something failed shows it. The step's side (tools/add-cloudflare.sh) is tested in tools/test_ts_reach.sh and
tools/test_cf_reach.sh, the commands at the end in tools/test_app_at_end.py. Writes only in temporary folders of its own.
  python3 tools/test_short_end.py ./selfprivacy"""
import contextlib, glob, re, importlib.machinery, importlib.util, io, os, sys, tempfile, shutil, atexit, types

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
d.RUN_LOGS = tempfile.mkdtemp(prefix="dash-run-logs-"); atexit.register(shutil.rmtree, d.RUN_LOGS, True)   # (never the real run logs)
bad = 0


def check(name, cond, extra=""):
    global bad
    print(("ok   " if cond else "FAIL ") + name + (f"  [{extra}]" if extra and not cond else ""))
    bad += not cond


def plain(s):
    return d.strip_ansi(s)


def newest_log():
    logs = sorted(glob.glob(os.path.join(d.RUN_LOGS, "*.log")), key=os.path.getmtime)
    return open(logs[-1]).read() if logs else ""


print("== 1. the install line's route: run_entry with its step number")
tmp = tempfile.mkdtemp(prefix="sp-short-end."); atexit.register(shutil.rmtree, tmp, True)
saved = {n: getattr(d, n) for n in ("DATA", "LOGS", "MEDIA", "repos_behind_upstream")}
d.DATA, d.LOGS, d.MEDIA = os.path.join(tmp, "results.jsonl"), os.path.join(tmp, "logs"), os.path.join(tmp, "media")
os.makedirs(d.LOGS)
d.repos_behind_upstream = (lambda *a, **k: [])
STEP_CMD = 'echo "SP_STEP=${SP_STEP:-none} SP_RUN_LOG=${SP_RUN_LOG:+given}"; echo "[sp-detail] only for the log"; echo "a line it shows"; exit ${RC:-0}'


def entry_run(step=None, runlog=True, rc=0):
    entry = {"id": "reach.test-short", "name": "stand-in step", "category": "reach", "needs_box": False, "cmd": STEP_CMD.replace("${RC:-0}", str(rc)), "cwd": "."}
    o = io.StringIO()
    with contextlib.redirect_stdout(o):
        if runlog:
            d.open_run_log()
        try:
            rec = d.run_entry(entry, step=step)
        finally:
            d.close_run_log()
    return rec, plain(o.getvalue()), (newest_log() if runlog else "")


try:
    rec, o, lg = entry_run(step=d.INSTALL_LAST_STEP + 1)
    check("the step ran and passed", rec and rec.get("status") == "pass", o)
    check("it is told the number its own checks go on from (SP_STEP=12) and the run's log (SP_RUN_LOG)", "SP_STEP=12 SP_RUN_LOG=given" in o, o)
    check("…its lines show, a line marked for the log does not", "a line it shows" in o and "only for the log" not in o, o)
    check("the '▶ …' line with its command and the 'pass …' line: in the run's log, not on the screen",
          "▶ reach.test-short" not in o and "pass  reach.test-short" not in o and "▶ reach.test-short" in lg and "pass  reach.test-short" in lg
          and "only for the log" in lg, f"{o}\n--- log:\n{lg}")
    rec, o, lg = entry_run(step=d.INSTALL_LAST_STEP + 1, rc=1)
    check("…a step that failed: its 'fail …' line on the screen", "fail  reach.test-short" in o, o)
    rec, o, lg = entry_run(step=d.INSTALL_LAST_STEP + 1, rc=130)
    check("req 239: a step you stopped (Ctrl-C, exit 130): 'stopped (Ctrl-C) …' on the screen, not 'fail'; recorded as a failure with exit 130",
          "stopped (Ctrl-C)  reach.test-short" in o and "fail  reach.test-short" not in o
          and rec.get("status") == "fail" and rec.get("exit_code") == 130, o)
    rec, o, lg = entry_run(step=None, runlog=True)
    check("a route on its own (no step number), even with a run log: everything shown as before, no SP_STEP",
          "SP_STEP=none SP_RUN_LOG=" in o and "▶ reach.test-short" in o and "pass  reach.test-short" in o and "only for the log" in o, o)
finally:
    for n, v in saved.items():
        setattr(d, n, v)

print("== 2. step 11: what the server runs, against what was installed")
SYS = "/nix/store/" + "0" * 32 + "-nixos-system-selfprivacy-26.05"
bc = {"changed": None, "lines": [("ok", "the server", "runs what was installed on it (API 19be1573, nixpkgs 02c2b5b4)"),
                                 ("ok", "GitHub", "the same as the server — a new install would put the same on it"),
                                 ("ok", "this computer", "the same as GitHub")], "newer": [], "local": []}
lines = []
d.print_box_checks("reach.cloudflare-buy", bc, out=lines.append, step=11)
pl = [plain(x) for x in lines]
check("in an install line: a step of its own, '11. Checking what actually was installed', then the three looks",
      pl[0] == "\n== 11. Checking what actually was installed ==" and len(pl) == 4 and pl[1].split()[:3] == ["the", "server", "✓"], pl)
lines = []
d.print_box_checks("reach.cloudflare-buy", bc, out=lines.append)
check("…on its own: under the step it is for, as before", plain(lines[0]) == "  reach.cloudflare-buy — the server it runs against (req 212):", lines[0])

print("== 3. the install line: the route as step 11 on, 'then …' and 'Done.' for the log when everything passed")
calls = []
REACH = {"id": "reach.cloudflare-buy", "category": "reach"}


INSTALL = None   # (req 239: what the install's run gave, when not a pass)


def fake_run_entry(e, *a, **k):
    calls.append((e["id"], k))
    if e["id"].startswith("install."):
        return INSTALL or {"status": "pass", "found": {"IP": "198.51.100.7"}}
    return {"status": ROUTE, **({"_app": {"host": "api.example.org", "apex": "1", "ip": "198.51.100.7", "key": "~/.ssh/k"}} if ROUTE == "pass" else {})}


keep = {n: getattr(d, n) for n in ("run_entry", "install_run_prep", "install_reach_prep", "route_api_setup", "checks_first",
                                   "cloudflare_first", "tailscale_first", "wifi_first", "backblaze_first", "ask_secrets", "run_token_check")}
d.run_entry = fake_run_entry
d.install_run_prep = lambda args, cat: {"ids": ["install.usb-0a"], "on": "usb-0a", "env": ["DOMAIN=example.org", "KEY=~/.ssh/k"], "cmd_full": "./selfprivacy run …"}
d.install_reach_prep = lambda args, prep, cat, kp=None: {"entry": REACH, "env": ["KEY=~/.ssh/k", "DOMAIN=example.org"]}
d.route_api_setup = lambda args, e, env, fresh: env
for n in ("checks_first", "cloudflare_first", "tailscale_first", "wifi_first", "backblaze_first"):
    setattr(d, n, lambda *a, **k: True)
d.ask_secrets = lambda e, env, kp=None: env


def line_run():
    calls.clear()
    a = types.SimpleNamespace(ids=["install"], on=None, env=[], key=None, token=None, to_usb="/dev/sdz", domain="example.org", wifi=None,
                              reach="cloudflare", name="buy", config=None, net=None, record=False, server_log=None, ip=None, allow_dirty=False,
                              vpn=None, all=False, level=None, category=None, tag=None, keepass=None, backup=None, disk=None)
    o = io.StringIO()
    with contextlib.redirect_stdout(o):
        try:
            d.cmd_run(a)
        except SystemExit:
            pass
    return plain(o.getvalue()), newest_log()


try:
    ROUTE = "pass"
    o, lg = line_run()
    route = next((k for i, k in calls if i == "reach.cloudflare-buy"), {})
    check("the route runs as the install line's step 11 (INSTALL_LAST_STEP + 1)", route.get("step") == 11 and d.INSTALL_LAST_STEP == 10, calls)
    check("'then — make it reachable' and its command: in the run's log, not on the screen",
          "then — make it reachable" not in o and "then — make it reachable" in lg and "./selfprivacy run reach.cloudflare-buy --on usb-0a --ip 198.51.100.7" in lg, o)
    check("everything passed: 'Done. 2/2 pass' and the View line in the run's log only", "Done." not in o and "View:" not in o
          and "Done. 2/2 pass" in lg and "View:  cd ../dev-dashboard && ./dash serve" in lg, o)
    check("…then the commands for this server (req 216: an install line's headings numbered n/N — 21 for this line)",
          re.search(r"== \d+/21 Commands for this server \(run from this folder\) ==", o) and "== 1/21 Log output at: ==" in o
          and './selfprivacy app --domain api.example.org --apex --token "$TOKEN"' in o, o[-600:])
    ROUTE = "fail"
    o, lg = line_run()
    check("the route failed: 'Done. 1/2 pass' on the screen, no commands for the server", "Done. 1/2 pass" in o and "Commands for this server" not in o, o[-400:])
    ROUTE, INSTALL = "pass", {"status": "fail", "exit_code": 130}
    o, lg = line_run()
    check("req 239: the install stopped with Ctrl-C: 'the install was stopped (Ctrl-C) — … was not run', 'Done. 0/1 pass, 1 stopped (Ctrl-C)'",
          "the install was stopped (Ctrl-C) — reach.cloudflare-buy was not run." in o and "did not pass" not in o
          and "Done. 0/1 pass, 1 stopped (Ctrl-C)." in o and "reach.cloudflare-buy" not in [i for i, _ in calls], o[-500:])
    INSTALL = {"status": "fail", "exit_code": 1}
    o, lg = line_run()
    check("…an install that failed: 'did not pass', as before", "the install did not pass — reach.cloudflare-buy was not run." in o
          and "stopped" not in o, o[-500:])
    INSTALL = None
    # req 240 ("save the data you get as soon as you can"): an install line with its KeePass database — the token selfprivacy made for
    # the server is in it BEFORE the install runs (the stick), the onion address the moment the install names it, the end says it all
    if shutil.which("keepassxc-cli"):
        import secrets as _s
        _kd = tempfile.mkdtemp(prefix="dash-kp-240-")
        _home, os.environ["HOME"] = os.environ.get("HOME"), _kd   # (~/.ssh/k: no such key here — only the token and the onion)
        os.environ["SP_KEEPASS_PASSWORD"] = _s.token_hex(32)
        _db = os.path.join(_kd, "selfprivacy_example_org_2026-12-18_home.kdbx")
        _onion = "".join(_s.choice("abcdefghijklmnopqrstuvwxyz234567") for _ in range(56)) + ".onion"   # made up, here and now
        seen = {}
        _run0 = d.run_entry
        def run_kp(e, *a, **k):
            if e["id"].startswith("install."):
                seen["token_env"] = next((kv.split("=", 1)[1] for kv in k.get("extra_env") or [] if kv.startswith("API_TOKEN=")), None)
                with contextlib.redirect_stdout(io.StringIO()):   # (the database as it is when the install starts, read afresh)
                    _r = d.KeePass(_db)
                    _r.open()
                    seen["titles"] = [p.rsplit("/", 1)[-1] for p in _r._paths or []]
                    seen["token_kp"] = next((_r.get(t)[0] for t in seen["titles"] if t.startswith("SelfPrivacy API token (")), None)
                    seen["line"] = d.KP_NOW({"onion": _onion, "ip": "198.51.100.7", "key": "~/.ssh/k"}) if d.KP_NOW else None
                return {"status": "fail", "exit_code": 5, "found": {"IP": "198.51.100.7"},
                        "_app": {"onion": _onion, "ip": "198.51.100.7", "key": "~/.ssh/k"}}
            return {"status": "fail", "_app": {"host": "api.example.org", "apex": "1", "ip": "198.51.100.7", "key": "~/.ssh/k"}}
        d.run_entry = run_kp
        try:
            calls.clear()
            a = types.SimpleNamespace(ids=["install"], on=None, env=[], key=None, token=None, to_usb="/dev/sdz", domain="example.org", wifi=None,
                                      reach="cloudflare", name="buy", config=None, net=None, record=False, server_log=None, ip=None,
                                      allow_dirty=False, vpn=None, all=False, level=None, category=None, tag=None, keepass=_db, backup=None, disk=None)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                try:
                    d.cmd_run(a)
                except SystemExit:
                    pass
            o = plain(out.getvalue())
            _r = d.KeePass(_db)
            with contextlib.redirect_stdout(io.StringIO()):
                _r.open()
            _t = [p.rsplit("/", 1)[-1] for p in _r._paths or []]
            _tok = next((_r.get(t)[0] for t in _t if t.startswith("SelfPrivacy API token (")), None)
            _on = next((_r.get(t)[0] for t in _t if t.startswith("SelfPrivacy onion address (")), None)
        finally:
            d.run_entry = _run0
            os.environ["HOME"] = _home
            os.environ.pop("SP_KEEPASS_PASSWORD", None)
            shutil.rmtree(_kd, ignore_errors=True)
        check("req 240: the token selfprivacy made for the server is in the KeePass database before the install runs — the one it hands the install",
              seen.get("token_env") and seen.get("token_kp") == seen["token_env"], seen)
        check("…said on the screen before the install", "✓ saved in your KeePass database now: the server's API token" in o, o[:1500])
        check("…the onion address: saved the moment the install names it (KP_NOW, while the install runs), said",
              plain(seen.get("line") or "") == "   ✓ saved in your KeePass database now: its onion address" and _on == _onion, seen)
        check("…nothing passed: the end has the database's part alone — the token and the onion in it, said; no app commands",
              _tok == seen.get("token_env") and re.search(r"== \d+/\d+ Your KeePass database ==", o) and "A step did not pass" in o
              and "The server's API token and its onion address are saved in it." in o and "./selfprivacy app --domain" not in o, o[-900:])
        check("…the token on the screen nowhere", seen.get("token_env") and seen["token_env"] not in out.getvalue())
        check("…the hook gone after the run", d.KP_NOW is None)
    else:
        print("   (keepassxc-cli is not installed here: req 240's KeePass part is not tried)")
finally:
    for n, v in keep.items():
        setattr(d, n, v)

print("\n== verify item 55: an L3 run's API token — from KeePass or asked hidden, never on the line; the server's copy only checks it")
TOK, OLD = "a1" * 16 + "Zz" * 8, "b2" * 16 + "Yy" * 8   # made up
L3 = [{"id": "L3.connect.desktop", "level": "L3"}]


class FakeKP:
    def __init__(self, tok, where="SelfPrivacy/SelfPrivacy API token (install of 2026-12-16 14:05)"):
        self.tok, self.where = tok, where
    def open(self):
        return True
    def newest(self, start):
        return (self.tok, self.where) if self.tok else (None, f'no entry whose title starts with "{start}"')


def bat(env=(), entries=L3, on="usb-0a", kp=None, server=TOK, answers=None, tty=True):
    asked, out = [], io.StringIO()
    def ask(prompt):
        asked.append(prompt)
        return answers.pop(0) if answers else ""
    with contextlib.redirect_stdout(out):
        got = d.box_api_token(list(env), entries, on, "198.51.100.7", "/nonexistent/key", kp=kp, read=lambda k, i: server,
                              ask_secret=ask if tty else None, isatty=tty)
    return got, plain(out.getvalue()), asked


g, o, a = bat(env=[f"API_TOKEN={TOK}"])
check("--token given (automation): the env as it is, nothing asked", g == [f"API_TOKEN={TOK}"] and not a, o)
g, o, a = bat(entries=[{"id": "install.usb-0a", "level": "L2"}])
check("no L3 in the run: untouched, nothing asked", g == [] and not a and not o, o)
g, o, a = bat(on="vm")
check("the VM: untouched (its token is the harness's)", g == [] and not a, o)
g, o, a = bat(kp=FakeKP(TOK))
check("--keepass: the newest \"SelfPrivacy API token (install of …)\" entry, checked against the server's — nothing asked, the token never shown",
      g == [f"API_TOKEN={TOK}"] and not a and "from your KeePass database" in o and TOK not in o, o)
g, o, a = bat(kp=FakeKP(OLD), answers=[TOK])
check("…an entry that is not this server's token (an earlier install's): said, then asked hidden", g == [f"API_TOKEN={TOK}"] and len(a) == 1
      and "is not the API token of the server" in o and OLD not in o and TOK not in o, o)
g, o, a = bat(answers=[OLD, TOK])
check("asked hidden: a wrong token re-asks, the right one is kept; neither is printed", g == [f"API_TOKEN={TOK}"] and len(a) == 2
      and "not the API token of the server" in o and OLD not in o and TOK not in o, o)
g, o, a = bat(answers=[""])
check("a blank answer aborts", g is None and "aborted" in o, o)
g, o, a = bat(server=None, answers=[OLD])
check("the server's copy not readable: what you give is taken, and it says so", g == [f"API_TOKEN={OLD}"] and "not compared" in o, o)
g, o, a = bat(tty=False)
check("no terminal, no --keepass: refused, never taken from a command line", g is None and "no terminal" in o and "--keepass" in o, o)
kp = d.KeePass.__new__(d.KeePass)
kp._paths = ["SelfPrivacy/SelfPrivacy API token (install of 2026-12-10 09:00)", "SelfPrivacy/SelfPrivacy API token (install of 2026-12-16 14:05)",
             "Recycle Bin/SelfPrivacy API token (install of 2026-12-20 10:00)", "SelfPrivacy/SelfPrivacy onion address (install of 2026-12-16 14:05)"]
kp.get = lambda title: (title, "x/" + title)
check("KeePass.newest: the newest dated title of that start, never one in the recycle bin",
      kp.newest("SelfPrivacy API token (install of ")[0] == "SelfPrivacy API token (install of 2026-12-16 14:05)", str(kp.newest("SelfPrivacy API token (install of ")))

print("== 9. req 238: the server found only after the stick had installed it — the rest of the run's screen orange")


class TtyOut(io.StringIO):
    """A screen that says it is a terminal (colours on)."""
    def isatty(self):
        return True


TINT_CMD = (r'printf "\033[1;32m✓\033[0m before\n"; echo "[sp-tint] orange"; printf "\033[1;32m✓\033[0m after\n"; '
            r'printf "\033[1;31mbad\033[0m stays red\n"; echo a plain line')


def tint_run(screen):
    entry = {"id": "reach.test-tint", "name": "stand-in chain", "category": "reach", "needs_box": False, "cmd": TINT_CMD, "cwd": "."}
    with contextlib.redirect_stdout(screen):
        d.open_run_log()
        try:
            d.run_entry(entry, step=d.INSTALL_LAST_STEP + 1)
        finally:
            d.close_run_log()
    return screen.getvalue(), newest_log()


saved = {n: getattr(d, n) for n in ("DATA", "LOGS", "MEDIA", "repos_behind_upstream")}
d.DATA, d.LOGS, d.MEDIA = os.path.join(tmp, "results.jsonl"), os.path.join(tmp, "logs"), os.path.join(tmp, "media")
d.repos_behind_upstream = (lambda *a, **k: [])
_nc = os.environ.pop("NO_COLOR", None)
_cast = os.environ.get("SP_CLI_CAST")
os.environ["SP_CLI_CAST"] = "0"   # (a terminal here: no recording of it)
try:
    scr, lg = tint_run(TtyOut())
    before, _, after = scr.partition("before")
    O, OB = d.ORANGE, "\033[1;38;5;208m"
    check("the marker line itself is shown nowhere (the log has it only in the step's command, its '▶' line)",
          "[sp-tint]" not in scr and not any(x.startswith("[sp-tint]") for x in lg.splitlines()), scr)
    check("what came before it keeps its colours", "\033[1;32m✓" in before and O not in before, repr(before))
    check("after it: a colour becomes orange (bold stays bold), a reset goes back to orange",
          OB + "✓" in after and "\033[1;32m" not in after and d.OFF + O + " after" in after, repr(after))
    check("…red stays red", "\033[1;31mbad" in after, repr(after))
    check("…a plain line orange too", O + "a plain line" in after, repr(after))
    check("the end of the run says why it was orange — in orange — and leaves the terminal as it was",
          "found the server only after the stick had installed it" in after and scr.endswith(d.OFF + "\n") or scr.rstrip("\n").endswith(d.OFF), repr(scr[-200:]))
    check("the run's log: plain text, the note where the orange began and the note at the end",
          "\033" not in lg and "(from here on the screen is orange" in lg and "the install itself was not watched" in lg, lg[-600:])
    scr2, _ = tint_run(TtyOut())
    check("the next run is not orange (until its own marker)", O + "a plain line" in scr2 and "\033[1;32m✓\033[0m before" in scr2, repr(scr2[:200]))
    scr3 = io.StringIO()
    s3, lg3 = tint_run(scr3)
    check("no terminal (a file, a pipe): no orange, the end note in plain words",
          "\033[38;5;208m" not in s3 and "\033[1;38;5;208m" not in s3 and "the install itself was not watched" in s3, repr(s3[-300:]))
    TINT_CMD = TINT_CMD.replace('"[sp-tint] orange"', '"[sp-tint] orange lost"')   # (this computer lost the installer before the end)
    s5, lg5 = tint_run(TtyOut())
    check("'[sp-tint] orange lost': orange, and the end note and the log say the installer was lost before the install ended",
          "\033[1;38;5;208m✓" in s5 and "lost the installer before the install ended" in s5 and "found the server only after the stick" not in s5
          and "lost the installer before the install ended" in lg5 and "end of the install was not watched" in lg5, repr(s5[-400:]))
    TINT_CMD = TINT_CMD.replace('"[sp-tint] orange lost"', '"[sp-tint] orange"')
    os.environ["NO_COLOR"] = "1"
    s4, _ = tint_run(TtyOut())
    check("…nor with NO_COLOR", "38;5;208m" not in s4 and "the install itself was not watched" in s4, repr(s4[-300:]))
    check("tinted() with no tint: the text as it is", d.tinted("\033[1;32mx\033[0m") == "\033[1;32mx\033[0m")
finally:
    os.environ.pop("NO_COLOR", None)
    os.environ.pop("SP_CLI_CAST", None)
    if _cast is not None:
        os.environ["SP_CLI_CAST"] = _cast
    if _nc is not None:
        os.environ["NO_COLOR"] = _nc
    for n, v in saved.items():
        setattr(d, n, v)

print(f"\n{'all good' if not bad else str(bad) + ' problem(s)'}")
sys.exit(1 if bad else 0)
