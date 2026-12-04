"""Builder UI: a tiny, friendly front-end for Hydra.

One "input" is one flake. Each input is stored as a flake jobset inside a
single Hydra project, so Hydra still does all the real work (evaluation,
building, logs) and Harmonia serves the results as a binary cache.

The UI only knows a handful of actions: add an input, build it, retry
failures, stop it, toggle automatic rebuilds and delete it.

Run: app.py <config.json>
Only the Python standard library is used.
"""

import http.cookiejar
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CONFIG = json.load(open(sys.argv[1]))
HYDRA = CONFIG["hydraUrl"].rstrip("/")
HYDRA_PUBLIC = CONFIG["hydraPublicUrl"].rstrip("/")
PROJECT = CONFIG["project"]
HERE = os.path.dirname(os.path.abspath(__file__))
INDEX_HTML = open(CONFIG.get("indexHtml") or os.path.join(HERE, "index.html"), "rb").read()

MAX_BUILDS = 40  # builds shown per input
STATE_TTL = 3  # seconds a computed snapshot is reused

# https://github.com/NixOS/hydra: $jobsetNameRE / $projectNameRE
NAME_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_.-]{0,63}$")
FLAKE_RE = re.compile(r"^[A-Za-z][^\s\"'<>`]{0,499}$")

BUILD_STATUS = {
    0: "ok",
    1: "failed",
    2: "dep-failed",
    3: "aborted",
    4: "cancelled",
    6: "failed",
    7: "timeout",
    9: "unsupported",
    10: "log-limit",
    11: "output-limit",
    12: "non-deterministic",
}


class HydraError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status
        self.message = message


class Hydra:
    """Minimal Hydra REST client that logs in on demand."""

    def __init__(self):
        self.jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar))
        self.login_lock = threading.Lock()

    def _request(self, method, path, body=None, timeout=30):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(HYDRA + path, data=data, method=method)
        req.add_header("Accept", "application/json")
        if data is not None:
            req.add_header("Content-Type", "application/json")
        # Hydra rejects POSTs whose Referer/Origin is not its own base URL.
        req.add_header("Referer", HYDRA + "/")
        req.add_header("Origin", HYDRA)
        try:
            with self.opener.open(req, timeout=timeout) as r:
                raw = r.read()
        except urllib.error.HTTPError as e:
            raw = e.read()
            message = raw.decode(errors="replace").strip()
            try:
                message = json.loads(raw).get("error") or message
            except (ValueError, AttributeError):
                pass
            raise HydraError(e.code, message[:500] or e.reason) from None
        except urllib.error.URLError as e:
            raise HydraError(502, f"Hydra is unreachable: {e.reason}") from None
        if not raw.strip():
            return None
        try:
            return json.loads(raw)
        except ValueError:
            return raw.decode(errors="replace")

    def login(self):
        with open(CONFIG["passwordFile"]) as f:
            password = f.read().strip()
        self._request("POST", "/login", {"username": CONFIG["hydraUser"], "password": password})

    def call(self, method, path, body=None):
        try:
            return self._request(method, path, body)
        except HydraError as e:
            if e.status not in (401, 403):
                raise
        with self.login_lock:
            self.login()
        return self._request(method, path, body)


hydra = Hydra()
# Finished builds rarely change (only when restarted), so cache them briefly.
build_cache = {}  # id -> (fetched_at, simplified build)
BUILD_CACHE_TTL = 60
build_cache_lock = threading.Lock()
# Separate pools: input lookups fan out into build lookups, and sharing one
# pool between the two levels could deadlock.
input_pool = ThreadPoolExecutor(max_workers=6)
build_pool = ThreadPoolExecutor(max_workers=8)


def q(s):
    return urllib.parse.quote(s, safe="")


def split_name(nixname):
    """myapp-1.2.3 -> (myapp, 1.2.3), like builtins.parseDrvName."""
    m = re.match(r"^(.*?)-(\d.*)$", nixname or "")
    return (m.group(1), m.group(2)) if m else (nixname or "", "")


def short_rev(flake):
    """Pull a short commit id out of a locked flake URL, if there is one."""
    m = re.search(r"(?:[?&]rev=|/)([0-9a-f]{40})(?:[?&#]|$)", flake or "")
    return m.group(1)[:7] if m else ""


# --- reading state ---------------------------------------------------------


def simplify_build(b):
    outputs = b.get("buildoutputs") or {}
    out = outputs.get("out") or next(iter(outputs.values()), {}) or {}
    finished = bool(b.get("finished"))
    status = BUILD_STATUS.get(b.get("buildstatus"), "failed") if finished else "pending"
    name, version = split_name(b.get("nixname"))
    start, stop = b.get("starttime"), b.get("stoptime")
    return {
        "id": b.get("id"),
        "job": b.get("job") or "",
        "name": name,
        "version": version,
        "system": b.get("system") or "",
        "status": status,
        "finished": finished,
        "path": out.get("path") or "",
        "isNixos": (b.get("nixname") or "").startswith("nixos-system-"),
        "duration": (stop - start) if finished and start and stop else None,
        "stoptime": stop,
        "url": f"{HYDRA_PUBLIC}/build/{b.get('id')}",
    }


def get_build(build_id):
    with build_cache_lock:
        cached = build_cache.get(build_id)
    if cached and time.time() - cached[0] < BUILD_CACHE_TTL:
        return cached[1]
    b = simplify_build(hydra.call("GET", f"/build/{int(build_id)}"))
    with build_cache_lock:
        if b["finished"]:
            build_cache[build_id] = (time.time(), b)
        else:
            build_cache.pop(build_id, None)
    return b


def jobset_names():
    try:
        project = hydra.call("GET", f"/project/{q(PROJECT)}")
    except HydraError as e:
        if e.status == 404:
            return []
        raise
    return sorted(project.get("jobsets") or [], key=str.lower)


def input_state(name):
    base = f"/jobset/{q(PROJECT)}/{q(name)}"
    js = hydra.call("GET", base) or {}
    evals = (hydra.call("GET", f"{base}/evals") or {}).get("evals") or []
    ev = evals[0] if evals else None

    builds, total = [], 0
    if ev:
        ids = sorted(ev.get("builds") or [])
        total = len(ids)
        builds = list(build_pool.map(get_build, ids[:MAX_BUILDS]))
        builds.sort(key=lambda b: (b["status"] == "ok", b["status"] != "pending", b["job"]))

    counts = {"ok": 0, "failed": 0, "pending": 0}
    for b in builds:
        key = b["status"] if b["status"] in ("ok", "pending") else "failed"
        counts[key] += 1

    error = (js.get("fetcherrormsg") or "").strip() or (js.get("errormsg") or "").strip()
    if js.get("starttime"):
        phase = "evaluating"
    elif js.get("triggertime"):
        phase = "waiting"
    elif error and not builds:
        phase = "error"
    elif not ev:
        phase = "new"
    elif counts["pending"]:
        phase = "building"
    elif counts["failed"]:
        phase = "failed"
    else:
        phase = "ok"

    return {
        "name": name,
        "flake": js.get("flake") or "",
        "auto": int(js.get("checkinterval") or 0) > 0,
        "enabled": int(js.get("enabled") or 0) != 0,
        "phase": phase,
        "error": error[-4000:],
        "evalId": ev.get("id") if ev else None,
        "evalTime": ev.get("timestamp") if ev else None,
        "rev": short_rev(ev.get("flake")) if ev else "",
        "lastChecked": js.get("lastcheckedtime"),
        "builds": builds,
        "totalBuilds": total,
        "counts": counts,
        "url": f"{HYDRA_PUBLIC}/jobset/{q(PROJECT)}/{q(name)}",
    }


def safe_input_state(name):
    try:
        return input_state(name)
    except HydraError as e:
        return {"name": name, "phase": "error", "error": e.message, "builds": [], "counts": {}}


_snapshot = {"time": 0, "data": None}
_snapshot_lock = threading.Lock()


def state(fresh=False):
    with _snapshot_lock:
        if not fresh and _snapshot["data"] and time.time() - _snapshot["time"] < STATE_TTL:
            return _snapshot["data"]
        data = {"project": PROJECT, "hydraUrl": HYDRA_PUBLIC, "now": int(time.time())}
        try:
            data["inputs"] = list(input_pool.map(safe_input_state, jobset_names()))
            queue = hydra.call("GET", "/api/nrqueue")
            data["queue"] = int(str(queue).strip() or 0)
        except (HydraError, ValueError) as e:
            data["inputs"] = data.get("inputs", [])
            data["error"] = getattr(e, "message", str(e))
        _snapshot.update(time=time.time(), data=data)
        return data


def setup_info():
    try:
        with open(CONFIG["cachePublicKeyFile"]) as f:
            key = f.read().strip()
    except OSError:
        key = ""
    return {
        "cacheUrl": CONFIG["cacheUrl"],
        "publicKey": key,
        "builder": CONFIG["builder"],
        "hydraUrl": HYDRA_PUBLIC,
        "autoInterval": CONFIG["autoInterval"],
    }


# --- changing state ----------------------------------------------------------


def jobset_body(name, flake, auto, description=""):
    return {
        "name": name,
        "description": description,
        "type": 1,  # flake
        "flake": flake,
        "enabled": 1,
        "visible": True,
        "checkinterval": CONFIG["autoInterval"] if auto else 0,
        "schedulingshares": 100,
        "keepnr": CONFIG["keepEvaluations"],
        "emailoverride": "",
    }


def ensure_project():
    try:
        hydra.call("GET", f"/project/{q(PROJECT)}")
    except HydraError as e:
        if e.status != 404:
            raise
        hydra.call(
            "PUT",
            f"/project/{q(PROJECT)}",
            {
                "name": PROJECT,
                "displayname": CONFIG["projectDisplayName"],
                "description": "Managed by Builder UI",
                "enabled": True,
                "visible": True,
            },
        )


def trigger(name):
    hydra.call("POST", f"/api/push?jobsets={q(PROJECT + ':' + name)}&force=1")


def add_input(body):
    name = str(body.get("name") or "").strip()
    flake = str(body.get("flake") or "").strip()
    if not NAME_RE.match(name):
        raise HydraError(400, "Name must start with a letter and use only letters, digits, '-', '_' or '.'.")
    if not FLAKE_RE.match(flake):
        raise HydraError(400, "That doesn't look like a flake URL (e.g. github:owner/repo).")
    ensure_project()
    if name in jobset_names():
        raise HydraError(409, f"An input called '{name}' already exists.")
    hydra.call("PUT", f"/jobset/{q(PROJECT)}/{q(name)}", jobset_body(name, flake, bool(body.get("auto"))))
    if body.get("build", True):
        trigger(name)


def latest_eval(name):
    evals = (hydra.call("GET", f"/jobset/{q(PROJECT)}/{q(name)}/evals") or {}).get("evals") or []
    if not evals:
        raise HydraError(409, "This input hasn't been evaluated yet.")
    return evals[0]["id"]


def set_auto(name, auto):
    js = hydra.call("GET", f"/jobset/{q(PROJECT)}/{q(name)}")
    hydra.call(
        "PUT",
        f"/jobset/{q(PROJECT)}/{q(name)}",
        jobset_body(name, js["flake"], auto, js.get("description") or ""),
    )


def run_action(name, action, body):
    if action == "build":
        trigger(name)
    elif action in ("retry", "cancel"):
        endpoint = "restart-failed" if action == "retry" else "cancel"
        hydra.call("POST", f"/eval/{int(latest_eval(name))}/{endpoint}")
        with build_cache_lock:
            build_cache.clear()
    elif action == "auto":
        set_auto(name, bool(body.get("auto")))
    else:
        raise HydraError(404, "Unknown action.")


# --- HTTP --------------------------------------------------------------------


class Handler(BaseHTTPRequestHandler):
    server_version = "builder-ui"

    def log_message(self, fmt, *args):
        if os.environ.get("BUILDER_UI_DEBUG"):
            super().log_message(fmt, *args)

    def send(self, status, payload, content_type="application/json"):
        body = payload if isinstance(payload, bytes) else json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(body)

    def body(self):
        # Cross-site forms can't send application/json without a CORS
        # preflight, which we never answer: a cheap CSRF guard.
        if not (self.headers.get("Content-Type") or "").startswith("application/json"):
            raise HydraError(415, "Expected application/json.")
        length = int(self.headers.get("Content-Length") or 0)
        if length > 65536:
            raise HydraError(413, "Request too large.")
        try:
            data = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            raise HydraError(400, "Invalid JSON.") from None
        if not isinstance(data, dict):
            raise HydraError(400, "Expected a JSON object.")
        return data

    def route(self, method):
        path = urllib.parse.urlparse(self.path).path.rstrip("/") or "/"
        parts = [urllib.parse.unquote(p) for p in path.strip("/").split("/")] if path != "/" else []
        try:
            if method == "GET" and path in ("/", "/index.html"):
                return self.send(200, INDEX_HTML, "text/html; charset=utf-8")
            if method == "GET" and path == "/api/state":
                return self.send(200, state())
            if method == "GET" and path == "/api/setup":
                return self.send(200, setup_info())
            if method == "POST" and path == "/api/inputs":
                add_input(self.body())
                return self.send(201, state(fresh=True))
            if len(parts) in (3, 4) and parts[:2] == ["api", "inputs"]:
                name = parts[2]
                if not NAME_RE.match(name):
                    raise HydraError(400, "Invalid input name.")
                if method == "DELETE" and len(parts) == 3:
                    self.body()
                    hydra.call("DELETE", f"/jobset/{q(PROJECT)}/{q(name)}")
                    return self.send(200, state(fresh=True))
                if method == "POST" and len(parts) == 4:
                    run_action(name, parts[3], self.body())
                    return self.send(200, state(fresh=True))
            self.send(404, {"error": "Not found."})
        except HydraError as e:
            status = e.status if 400 <= e.status < 600 else 502
            self.send(status, {"error": e.message})
        except Exception as e:  # noqa: BLE001
            self.send(500, {"error": f"{type(e).__name__}: {e}"})

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def do_DELETE(self):
        self.route("DELETE")


def main():
    server = ThreadingHTTPServer((CONFIG.get("listenAddress", "0.0.0.0"), int(CONFIG["port"])), Handler)
    server.daemon_threads = True
    print(f"builder-ui listening on {server.server_address}, Hydra at {HYDRA}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
