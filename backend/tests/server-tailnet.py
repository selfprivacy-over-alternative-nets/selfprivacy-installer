# The Tailscale route on your tailnet's domain (backend flake: checks.x86_64-linux.server-tailnet, req 234): userdata.json
# "domain": "example-tailnet.ts.net" (made up), as the live installer writes it after it joined the tailnet as `selfprivacy`. Each
# web address <label>.<domain> is a machine of its own in the tailnet, Funnel on its 443 to this server's nginx
# (nixos/sp-tailscale.nix). A VM has no tailnet: curl stands in for Funnel — TLS ended before nginx, the visitor's Host handed on
# to https://localhost:443, as each machine's Funnel does. Tor is on beside it. Helpers: tests/server_lib.py.
import urllib.parse   # (re, json: tests/server_lib.py's)

DOMAIN = "example-tailnet.ts.net"
APP = f"selfprivacy.{DOMAIN}"      # the app's address: the server's own machine
BASE_DN = "dc=example-tailnet,dc=ts,dc=net"
API_HOST = f"api.{DOMAIN}"         # (server_lib.graphql)


def funnel(host: str, path: str) -> str:
    """curl's arguments for what Funnel hands over for https://<host><path>: to https://localhost:443, the Host kept."""
    return f"--header 'Host: {host}' 'https://localhost{path}'"


def redirect(args: str) -> tuple:
    out = machine.succeed(f"curl --silent --insecure --output /dev/null --write-out '%{{http_code}} %{{redirect_url}}' {args}").strip()
    code, _, where = out.partition(" ")
    return code, where


def query_of(url: str) -> dict:
    return urllib.parse.parse_qs(urllib.parse.urlparse(url).query)


def at(url: str) -> str:
    """curl's arguments for a browser opening that address (one of the server's)."""
    u = urllib.parse.urlparse(url)
    return funnel(u.netloc, f"{u.path}?{u.query}" if u.query else u.path)


def kanidm_takes(url: str) -> bool:
    """The browser at Kanidm with a login request (url: https://auth.<domain>/ui/oauth2?…). Kanidm (1.11:
    server/lib/src/idm/oauth2.rs) checks the client and the way back BEFORE it asks who you are; a request it takes gets its
    login form and is kept in the cookie o2-authreq, one it refuses gets an error page and no such cookie."""
    assert urllib.parse.urlparse(url).netloc == f"auth.{DOMAIN}", url
    head = machine.succeed(f"curl --silent --insecure --output /dev/null --dump-header - {at(url)}")
    print("  Kanidm answered:", head.splitlines()[0] if head else "(nothing)")
    return re.search(r"(?im)^set-cookie:\s*o2-authreq=", head) is not None


def way_back(url: str, back: str) -> str:
    """The same login request, going back somewhere else."""
    u = urllib.parse.urlparse(url)
    q = query_of(url)
    q["redirect_uri"] = [back]
    return urllib.parse.urlunparse(u._replace(query=urllib.parse.urlencode(q, doseq=True)))


machine.start()
machine.wait_for_unit("multi-user.target", timeout=900)
machine.wait_for_unit("nginx.service")
machine.wait_for_unit("kanidm.service")
machine.wait_for_unit("selfprivacy-api.service")

with subtest("each web address is named a machine of the tailnet, and the server reaches them itself"):
    named = machine.succeed("cat /etc/selfprivacy/tailscale-machines").split()
    print("the machines:", named)
    assert {"api", "auth", "cloud"} <= set(named) and "selfprivacy" not in named, named
    env = machine.succeed("systemctl show -p Environment --value selfprivacy-tailscale-join.service")
    assert f"SP_TS_DOMAIN={DOMAIN}" in env and "SP_TS_MACHINES=" in env, env
    machine.succeed("systemctl cat selfprivacy-tailscaled@api.service | grep -q 'tailscale-machines/%i/tailscaled.state'")
    # each one has a folder for its HTTPS certificate: without --statedir Funnel ends every visit in a TLS error ("no TailscaleVarRoot" —
    # the first real install; this VM has no real tailnet to fetch one from)
    machine.succeed("systemctl cat selfprivacy-tailscaled@api.service | grep -q -- '--statedir=/var/lib/tailscale-machines/%i '")
    machine.succeed("systemctl cat selfprivacy-tailscaled.service | grep -q -- '--statedir=/var/lib/tailscale '")
    for label in ("api", "auth", "cloud"):
        machine.succeed(f"getent hosts {label}.{DOMAIN} | grep -q '^127[.]0[.]0[.]1[[:space:]]'")

with subtest("the API at the app's address and at api."):
    for host in (APP, API_HOST):
        machine.wait_until_succeeds(f"curl --fail --silent --show-error --insecure {funnel(host, '/api/version')}", timeout=300)

with subtest("Kanidm at auth., its address the tailnet's"):
    machine.wait_until_succeeds(f"curl --fail --silent --show-error --insecure {funnel(f'auth.{DOMAIN}', '/status')}", timeout=300)
    conf = json.loads(machine.wait_until_succeeds(
        "curl --fail --silent --show-error --insecure "
        f"https://auth.{DOMAIN}/oauth2/openid/nextcloud/.well-known/openid-configuration", timeout=300))
    print("Kanidm's OpenID settings for Nextcloud:", conf.get("issuer"), conf.get("authorization_endpoint"))
    assert conf["issuer"].startswith(f"https://auth.{DOMAIN}/"), conf["issuer"]

with subtest("Kanidm's LDAP base is the tailnet's domain's, and Nextcloud reads users there"):
    machine.wait_until_succeeds(
        "[ \"$(systemctl show -p ExecMainExitTimestampMonotonic --value nextcloud-setup.service)\" != 0 ]"
        " && [ \"$(systemctl show -p Result --value nextcloud-setup.service)\" = success ]"
        " && [ \"$(systemctl show -p ActiveState --value nextcloud-setup.service)\" != activating ]", timeout=900)
    bases = machine.succeed("nextcloud-occ ldap:show-config --output=json"
                            " | jq -r '.[] | .ldapBase | if type == \"array\" then .[] else . end'").split()   # (a list in Nextcloud 34)
    assert bases and all(b == BASE_DN for b in bases), bases
    # Kanidm takes no anonymous LDAP search, and none on an unindexed filter: a name is asked for — the account Nextcloud logs in
    # as, which can always read itself
    found = machine.succeed(
        "pw=$(nextcloud-occ ldap:show-config --show-password --output=json"
        " | jq -r 'first(.[]) | .ldapAgentPassword | if type == \"array\" then .[0] else . end'); "
        "LDAPTLS_REQCERT=never ldapsearch -LLL -o ldif-wrap=no -H ldaps://127.0.0.1:3636 -x -D dn=token -w \"$pw\" "
        f"-b '{BASE_DN}' '(name=sp.nextcloud.service-account)' dn 2>&1")
    print("Kanidm's LDAP:", found)
    assert f"{BASE_DN}" in found and "dn: " in found, found

with subtest("Nextcloud at cloud.: it sends its login to Kanidm at auth., and back to cloud."):
    status = json.loads(machine.wait_until_succeeds(
        f"curl --fail --silent --show-error --insecure {funnel(f'cloud.{DOMAIN}', '/status.php')}", timeout=300))
    assert status.get("installed") is True, status
    code, NC_LOGIN = redirect(funnel(f"cloud.{DOMAIN}", "/apps/user_oidc/login/1"))
    print("Nextcloud's login button:", code, NC_LOGIN)
    assert code in ("302", "303") and NC_LOGIN.startswith(f"https://auth.{DOMAIN}/ui/oauth2"), (code, NC_LOGIN)
    q = query_of(NC_LOGIN)
    assert q.get("client_id") == ["nextcloud"] and q.get("redirect_uri") == [f"https://cloud.{DOMAIN}/apps/user_oidc/code"], q

with subtest("the API's own web login, at api. and at the app's address: to Kanidm at auth., and back where it began"):
    LOGINS: dict = {}
    for host in (API_HOST, APP):
        code, where = redirect(funnel(host, "/login/oauth"))
        print(f"the API's web login at {host}:", code, where)
        assert code in ("302", "303", "307") and where.startswith(f"https://auth.{DOMAIN}/ui/oauth2"), (code, where)
        q = query_of(where)
        assert q.get("client_id") == ["selfprivacy-api"] and q.get("redirect_uri") == [f"https://{host}/login/callback"], q
        LOGINS[host] = where

with subtest("Kanidm takes the three login requests (their ways back are registered), and no other way back"):
    for who, url in (("the API at api.", LOGINS[API_HOST]), ("the API at the app's address", LOGINS[APP]), ("Nextcloud", NC_LOGIN)):
        print(f"Kanidm, {who}'s login request:")
        assert kanidm_takes(url), f"Kanidm refused {who}'s login request: {url}"
        print(f"Kanidm, {who}'s login request going back elsewhere:")
        assert not kanidm_takes(way_back(url, f"https://cloud.{DOMAIN}/not-a-way-back")), f"Kanidm took {who}'s request going elsewhere"

with subtest("the API's links: a password reset at auth., Nextcloud's at cloud."):
    made = graphql('mutation { users { createUser(user: {username: "alice"}) { success code message } } }')
    assert made["users"]["createUser"]["success"] is True, made
    link = graphql('mutation { users { generatePasswordResetLink(username: "alice") { success passwordResetLink } } }')
    link = link["users"]["generatePasswordResetLink"]
    print("the reset link:", link)
    assert link["success"] is True and link["passwordResetLink"].startswith(f"https://auth.{DOMAIN}/ui/reset?token="), link
    code, where = redirect(at(link["passwordResetLink"]))
    print("the reset page:", code, where)
    assert code == "200", (code, where)
    urls = {s["id"]: s["url"] for s in graphql("query { services { allServices { id url } } }")["services"]["allServices"]}
    print("the services' links:", urls)
    assert urls.get("nextcloud") == f"https://cloud.{DOMAIN}", urls

with subtest("this server's own certificate is the system's: every service takes it (not only the API and Nextcloud)"):
    # a plain curl checks the certificate against the system's CA file — auth.<domain> is this machine (/etc/hosts)
    machine.succeed(f"curl --fail --silent --show-error --output /dev/null https://auth.{DOMAIN}/oauth2/openid/forgejo/.well-known/openid-configuration")
    # … and every service NixOS defines is pointed at that file (systemd.globalEnvironment is put into each one's environment)
    env = machine.succeed("systemctl show -p Environment --value forgejo.service").split()
    print("Forgejo's environment:", env)
    for v in ("SSL_CERT_FILE", "NIX_SSL_CERT_FILE", "NODE_EXTRA_CA_CERTS"):
        assert f"{v}=/etc/ssl/certs/ca-certificates.crt" in env, (v, env)

with subtest("Git (Forgejo) at git.: it starts, its login goes to Kanidm at auth. and back to git., and Kanidm takes it"):
    # Forgejo's start waits until Kanidm's OpenID page answers at auth.<domain> — over this server's own certificate (2026-12-18:
    # on the first real server it waited for ever)
    machine.wait_for_unit("forgejo.service", timeout=300)
    code, where = redirect(funnel(f"git.{DOMAIN}", "/user/login"))
    print("Forgejo's login:", code, where)
    assert code in ("302", "303", "307") and where.startswith(f"https://auth.{DOMAIN}/ui/oauth2"), (code, where)
    q = query_of(where)
    assert q.get("client_id") == ["forgejo"] and (q.get("redirect_uri") or [""])[0].startswith(f"https://git.{DOMAIN}/user/oauth2/"), q
    assert kanidm_takes(where), f"Kanidm refused Forgejo's login request: {where}"
    assert "git" in machine.succeed("cat /etc/selfprivacy/tailscale-machines").split()
    # 2026-12-18: upstream's module logged at Trace unless debug was on — every request and Kanidm's login tokens (the ID
    # token, the callback's code) in the journal; our fork's fixes it the right way round: Warn, Trace only with debug
    trace = machine.succeed("journalctl -u forgejo --no-pager | grep -cE 'router: started|IDToken|gothUser' || true").strip()
    assert trace == "0", f"Forgejo logs at Trace: {trace} request/token lines in its journal"

with subtest("Tor beside it: Nextcloud's onion still answers"):
    status = json.loads(onion_answers("nextcloud", "/status.php"))
    assert status.get("installed") is True, status

with subtest("no unit failed"):
    no_failed_units()
