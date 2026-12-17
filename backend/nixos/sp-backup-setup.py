"""selfprivacy-backup-setup (sp-backup.nix): the first start of a server whose USB stick carried the keys of its backups to
Backblaze B2 (dev-dashboard req 193 + req 205: nothing typed on the server, every credential on the stick).

selfprivacy, on your computer, found or made the server's bucket and a key limited to it (list, read, write — not delete), and has the
backups' encryption key in your KeePass database: one it made for new backups, or the one of an earlier server's backups in that
bucket. The installer put them, for root only, in /etc/selfprivacy/backup-setup.env (KEY=value lines: SP_BACKUP_MODE new|attach,
B2_BUCKET_ID, B2_BUCKET_NAME, B2_SERVER_KEY_ID, B2_SERVER_KEY, SP_BACKUP_SECRET). This program hands them to the server's API
(127.0.0.1:5050, with the API's own token, as the app would) and deletes the file:

  1. initializeRepository with the bucket, the key and the encryption key (`localSecret`): the API keeps all three
  2. new backups: the bucket holds no repository yet — initializeRepository again, without `localSecret`: the API makes the
     repository with the encryption key it now holds (ours: selfprivacy has it). Automatic backups every day, with how many to keep; a
     first backup of the server's own settings (the API's `selfprivacy-api`), waited for; the snapshot listed
     an earlier server's backups (attach): the key must open them (the repository checks out, its snapshots are listed).
     Automatic backups stay off until you have restored what you need (in the app), so the new server's backups do not push the
     old ones out of what is kept
  3. either way: the encryption key the API holds is the one from the stick (the one in your KeePass database)
What it did goes into /var/lib/selfprivacy/backup-setup, one `key=value` a line, never a secret: state (working | ok | failed),
mode, snapshots, why. dev-dashboard's backup step on the install line reads it over SSH, and counts the snapshots at Backblaze
from your computer. Standard library only.
"""
import base64, json, os, re, subprocess, sys, time, urllib.error, urllib.request

API = os.environ.get("SP_API", "http://127.0.0.1:5050")
SETUP = os.environ.get("SP_BACKUP_SETUP", "/etc/selfprivacy/backup-setup.env")
SECRETS = os.environ.get("SP_SECRETS", "/etc/selfprivacy/secrets.json")
OUT = os.environ.get("SP_BACKUP_SETUP_OUT", "/var/lib/selfprivacy/backup-setup")
WAIT_S = int(os.environ.get("SP_BACKUP_WAIT", "1800"))          # the API, the internet: given this long at the first start
BACKUP_WAIT_S = int(os.environ.get("SP_BACKUP_FIRST_WAIT", "1800"))
B2_API = (os.environ.get("SP_B2_API") or "https://api.backblazeb2.com").rstrip("/")   # (the test's stand-in: SP_B2_API)
PERIOD_MIN = 1440                                                # every day (dev-dashboard req 205)
QUOTAS = {"last": 3, "daily": 7, "weekly": 4, "monthly": 12, "yearly": 2}
FINAL = re.compile(r"wrong password|no key found|already exists|already initiali[sz]ed", re.I)   # tried again, it would say the same
REFUSED = re.compile(r"bad_auth_token|\bunauthorized\b", re.I)   # Backblaze refuses the server's key (deleted, or not this bucket's)
NEEDS = ("SP_BACKUP_MODE", "B2_BUCKET_ID", "B2_BUCKET_NAME", "B2_SERVER_KEY_ID", "B2_SERVER_KEY", "SP_BACKUP_SECRET")

CONFIG_Q = "query { backup { configuration { provider isInitialized locationId locationName } } }"
INIT_M = """mutation($r: InitializeRepositoryInput!) { backup { initializeRepository(repository: $r) {
  success message code configuration { isInitialized locationName } } } }"""
SNAPS_Q = "query { backup { allSnapshots { id createdAt service { id } } } }"


class Fail(Exception):
    """It cannot be done: said in the result, nothing tried again."""


class Later(Exception):
    """Not now (the API starting, no internet yet): tried again while there is time."""


def say(m):
    print(m, flush=True)


def result(**kw):
    os.makedirs(os.path.dirname(OUT), mode=0o755, exist_ok=True)
    text = "".join(f"{k}={' '.join(str(v).split())[:400]}\n" for k, v in kw.items())
    with open(OUT + ".tmp", "w") as f:
        f.write(text)
    os.replace(OUT + ".tmp", OUT)
    say(" ".join(f"{k}={v}" for k, v in kw.items()))


def screen(why):
    """A failure is said on the server's screen too (below the login text), with what to do — unless the wifi question has the
    screen (no internet: req 213)."""
    try:
        if subprocess.run(["systemctl", "is-active", "--quiet", "selfprivacy-wifi-prompt"]).returncode == 0:
            return
        r = subprocess.run(["ip", "-4", "route", "get", "1.1.1.1"], capture_output=True, text=True)
        ip = (re.search(r" src ([0-9.]+)", r.stdout or "") or [None, "<BOX_LAN_IP>"])[1]
        with open("/dev/console", "w") as c:
            c.write(f"\nSelfPrivacy: the backups to Backblaze could not be switched on: {why}\n"
                    f"From the computer that wrote the stick: ./selfprivacy run backup.backblaze --on <SETUP> --ip {ip} --key <SSH_KEY> "
                    "--env DOMAIN=<YOUR_DOMAIN> --keepass <FILE.kdbx>\n\n")
    except (OSError, subprocess.SubprocessError):
        pass


def read_setup():
    cfg = {}
    with open(SETUP) as f:
        for line in f:
            k, sep, v = line.rstrip("\n").partition("=")
            if sep:
                cfg[k] = v
    lacks = [k for k in NEEDS if not cfg.get(k)]
    if lacks:
        raise Fail(f"{SETUP} lacks {', '.join(lacks)}")
    if cfg["SP_BACKUP_MODE"] not in ("new", "attach"):
        raise Fail(f"SP_BACKUP_MODE is {cfg['SP_BACKUP_MODE']!r}: new or attach")
    return cfg


def token():
    try:
        return json.load(open(SECRETS))["api"]["token"]
    except (OSError, ValueError, KeyError):
        raise Later(f"the API's token is not in {SECRETS} yet") from None


def gql(query, variables=None, timeout=900):
    """The data, or Fail with the API's own message (its errors) — Later when the API does not answer or refuses the token yet."""
    req = urllib.request.Request(API + "/graphql", data=json.dumps({"query": query, "variables": variables or {}}).encode(),
                                 headers={"Content-Type": "application/json", "Authorization": "Bearer " + token()}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            out = json.loads(r.read())
    except urllib.error.HTTPError as e:
        raise Later(f"the server's API answered {e.code}") from None
    except (urllib.error.URLError, OSError, ValueError) as e:
        raise Later(f"the server's API did not answer ({getattr(e, 'reason', e)})") from None
    if out.get("errors"):
        raise Fail("the server's API: " + "; ".join(str(e.get("message", e))[:400] for e in out["errors"]))
    return out["data"]


def api_up():
    try:
        with urllib.request.urlopen(API + "/api/version", timeout=20) as r:
            return json.loads(r.read()).get("version", "?")
    except (urllib.error.URLError, OSError, ValueError) as e:
        raise Later(f"the server's API does not answer on {API} yet ({getattr(e, 'reason', e)})") from None


def init(repo, enc_key=None):
    """initializeRepository — with `enc_key`: the API keeps it as the encryption key (and reads the snapshots, when there are
    any); without: the API makes the repository with the key it holds. Its own error is returned, not raised."""
    r = dict(repo, **({"localSecret": enc_key} if enc_key else {}))
    try:
        got = gql(INIT_M, {"r": r})["backup"]["initializeRepository"]
    except Fail as e:
        return str(e)
    return None if got["success"] else f"initializeRepository: {got['code']} {got['message']}"


def b2_call(url, auth, body=None):
    req = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(), method="GET" if body is None else "POST",
                                 headers={"Authorization": auth, **({} if body is None else {"Content-Type": "application/json"})})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read() or b"{}")


def bucket_holds_repo(cfg):
    """From this server, with its own key, at Backblaze itself: does the bucket hold a restic repository (its `config`)?
    The API cannot say: a key that does not open a repository reads to it as "no snapshots" (restic's error, in JSON, is taken
    for an empty list). Fail when Backblaze refuses the key; Later when it cannot be reached."""
    auth = "Basic " + base64.b64encode(f"{cfg['B2_SERVER_KEY_ID']}:{cfg['B2_SERVER_KEY']}".encode()).decode()
    try:
        a = b2_call(B2_API + "/b2api/v3/b2_authorize_account", auth)
        api = ((a.get("apiInfo") or {}).get("storageApi") or a)["apiUrl"].rstrip("/")
        r = b2_call(api + "/b2api/v3/b2_list_file_names", a["authorizationToken"],
                    {"bucketId": cfg["B2_BUCKET_ID"], "prefix": "config", "maxFileCount": 1})
    except urllib.error.HTTPError as e:
        if e.code in (400, 401):
            refused(f"{e.code} bad_auth_token (Backblaze, at sign-in)", cfg)
        raise Later(f"Backblaze answered {e.code} to this server") from None
    except (urllib.error.URLError, OSError, ValueError, KeyError) as e:
        raise Later(f"Backblaze cannot be reached from this server yet ({getattr(e, 'reason', e)})") from None
    f = r.get("files") or []
    return bool(f) and f[0].get("fileName") == "config"


def refused(err, cfg):
    """Backblaze refused the server's key: tried again, it would refuse it again."""
    if err and REFUSED.search(err):
        raise Fail(f"Backblaze refuses the server's key for {cfg['B2_BUCKET_NAME']} (deleted? selfprivacy deletes a key no server took when "
                   f"its run ends): {err}")


def run(cfg):
    say(f"the server's API answers (version {api_up()})")
    c = gql(CONFIG_Q)["backup"]["configuration"]
    same = c["provider"] == "BACKBLAZE" and c["locationId"] == cfg["B2_BUCKET_ID"]
    if c["isInitialized"] and not same:
        raise Fail(f"this server backs up to {c['provider']} {c['locationName'] or ''} already — not moved")
    repo = {"provider": "BACKBLAZE", "locationId": cfg["B2_BUCKET_ID"], "locationName": cfg["B2_BUCKET_NAME"],
            "login": cfg["B2_SERVER_KEY_ID"], "password": cfg["B2_SERVER_KEY"]}
    mode, enc_key = cfg["SP_BACKUP_MODE"], cfg["SP_BACKUP_SECRET"]
    err = init(repo, enc_key)   # 1. the bucket, its key and the encryption key: kept by the API
    refused(err, cfg)
    if err and FINAL.search(err):
        raise Fail(f"the encryption key from the stick does not open the backups in {cfg['B2_BUCKET_NAME']}: {err}")
    ok = gql(CONFIG_Q)["backup"]["configuration"]["isInitialized"]   # (the API checks the repository with that key)
    if not ok and mode == "attach":   # (a wrong key: initializeRepository itself may not say so — restic's answer is read again)
        try:
            gql("mutation { backup { forceSnapshotsReload { success } } }")
        except Fail as e:
            err = str(e)
        refused(err, cfg)
        if err and FINAL.search(err):
            raise Fail(f"the encryption key from the stick does not open the backups in {cfg['B2_BUCKET_NAME']}: {err}")
        if err:   # (the API could not read the bucket: the internet, most likely)
            raise Later(f"the backups in {cfg['B2_BUCKET_NAME']} cannot be read yet (the internet?): {err}")
        if bucket_holds_repo(cfg):   # Backblaze answers, the repository is there — and the API reads no snapshot with this key
            raise Fail(f"the encryption key from the stick does not open the backups in {cfg['B2_BUCKET_NAME']} (the repository is "
                       "there; restic: wrong password) — selfprivacy takes the key from your KeePass database: is that entry the bucket's?")
        raise Fail(f"the bucket {cfg['B2_BUCKET_NAME']} holds no backups (any more) — nothing to join")
    if not ok:   # 2. new backups: the repository made with the key the API now holds
        err = init(repo)
        refused(err, cfg)
        if err:
            raise (Fail if FINAL.search(err) else Later)(f"the repository could not be made in {cfg['B2_BUCKET_NAME']}: {err}")
        if not gql(CONFIG_Q)["backup"]["configuration"]["isInitialized"]:
            raise Later(f"the repository in {cfg['B2_BUCKET_NAME']} is not there after initializeRepository")
        say(f"the repository is made in {cfg['B2_BUCKET_NAME']}, encrypted on this server")
    held = gql("query { backup { configuration { encryptionKey } } }")["backup"]["configuration"]["encryptionKey"]
    if held != enc_key:   # 3. what your KeePass database holds is what opens these backups
        raise Fail("the API holds another encryption key than the one from the stick — the one in your KeePass database would not "
                   "open these backups")
    say("the backups' encryption key is the one from the stick (the one in your KeePass database)")
    if mode == "attach":
        snaps = gql(SNAPS_Q)["backup"]["allSnapshots"]
        say(f"joined the backups in {cfg['B2_BUCKET_NAME']}: {len(snaps)} snapshot(s); automatic backups stay off until you have "
            "restored what you need (the app: Backups)")
        return {"mode": "attach", "snapshots": len(snaps)}
    gql("mutation($p: Int) { backup { setAutobackupPeriod(period: $p) { success } } }", {"p": PERIOD_MIN})
    r = gql("""mutation($q: AutobackupQuotasInput!) { backup { setAutobackupQuotas(quotas: $q) { success message } } }""",
            {"q": QUOTAS})["backup"]["setAutobackupQuotas"]
    if not r["success"]:
        raise Fail(f"setAutobackupQuotas: {r['message']}")
    say(f"automatic backups every {PERIOD_MIN} minutes")
    have = [s for s in gql(SNAPS_Q)["backup"]["allSnapshots"] if s["service"]["id"] == "selfprivacy-api"]
    if not have:   # (started again after a first backup was made: not a second one)
        r = gql("""mutation { backup { startBackup(serviceId: "selfprivacy-api") { success message code job { uid } } } }""")
        r = r["backup"]["startBackup"]
        if not r["success"] or not r.get("job"):
            raise Later(f"startBackup: {r['code']} {r['message']}")
        uid, t0, last = r["job"]["uid"], time.time(), None
        while True:
            jobs = gql("query { jobs { getJobs { uid status statusText progress error } } }")["jobs"]["getJobs"]
            j = next((x for x in jobs if x["uid"] == uid), None)
            if j and j["status"] == "FINISHED":
                break
            if j and j["status"] == "ERROR":
                raise Later(f"the first backup failed: {j['error'] or j['statusText']}")
            if j and (j["statusText"], j["progress"]) != last:
                last = (j["statusText"], j["progress"])
                say(f"first backup: {j['statusText'] or j['status']} {j['progress'] or 0}%")
            if time.time() - t0 > BACKUP_WAIT_S:
                raise Later(f"the first backup did not finish within {BACKUP_WAIT_S // 60} minutes (last: {last})")
            time.sleep(3)
        have = [s for s in gql(SNAPS_Q)["backup"]["allSnapshots"] if s["service"]["id"] == "selfprivacy-api"]
        if not have:
            raise Later("the first backup finished, but the server lists no snapshot of its settings")
    say(f"first backup of the server's settings (selfprivacy-api): snapshot {have[-1]['id']}")
    return {"mode": "new", "snapshots": len(have)}


def main():
    if not os.path.exists(SETUP):
        return 0
    t0, why = time.time(), ""
    try:
        cfg = read_setup()
        result(state="working", mode=cfg["SP_BACKUP_MODE"], bucket=cfg["B2_BUCKET_NAME"])
        while True:
            try:
                got = run(cfg)
                result(state="ok", bucket=cfg["B2_BUCKET_NAME"], **got)
                return 0
            except Later as e:
                why = str(e)
                if time.time() - t0 > WAIT_S:
                    raise Fail(f"not done within {WAIT_S // 60} minutes: {why}") from None
                result(state="working", mode=cfg["SP_BACKUP_MODE"], bucket=cfg["B2_BUCKET_NAME"], why=why)
                time.sleep(15)
    except Fail as e:
        result(state="failed", why=str(e))
        if not os.environ.get("SP_NO_SCREEN"):
            screen(str(e)[:300])
        return 1
    finally:
        try:   # used, or of no use: the keys are in the API's database now (or the failure says why), and in your KeePass
            os.remove(SETUP)
        except OSError:
            pass


if __name__ == "__main__":
    sys.exit(main())
