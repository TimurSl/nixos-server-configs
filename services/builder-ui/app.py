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

CACHE = CONFIG["cacheLocalUrl"].rstrip("/")
QUEUE_RUNNER = CONFIG["queueRunnerUrl"].rstrip("/")

MAX_BUILDS = 60
HISTORY = 8
STATE_TTL = 3

DRV_RE = re.compile(r"^[0-9a-z]{32}-[A-Za-z0-9+._?=-]{1,211}\.drv$")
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

    def __init__(self):
        self.jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar))
        self.login_lock = threading.Lock()

    def _request(self, method, path, body=None, timeout=30, text=False):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(HYDRA + path, data=data, method=method)
        req.add_header("Accept", "application/json")
        if data is not None:
            req.add_header("Content-Type", "application/json")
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
        if text:
            return raw.decode(errors="replace")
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

    def call_text(self, path):
        return self._request("GET", path, text=True)

hydra = Hydra()
pool = ThreadPoolExecutor(max_workers=8)
jobset_pool = ThreadPoolExecutor(max_workers=6)

eval_cache = {}
size_cache = {}
first_seen = {}
cache_lock = threading.Lock()

def q(s):
    return urllib.parse.quote(s, safe="")

def store_name(path):
    return (path or "").rsplit("/", 1)[-1]

def fetch(url, timeout=5, limit=1 << 20):
    req = urllib.request.Request(url, headers={"User-Agent": "builder-ui"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read(limit).decode(errors="replace")

def split_name(nixname):
    m = re.match(r"^(.*?)-(\d.*)$", nixname or "")
    return (m.group(1), m.group(2)) if m else (nixname or "", "")

def full_rev(flake):
    m = re.search(r"(?:[?&]rev=|/)([0-9a-f]{40})(?:[?&#]|$)", flake or "")
    return m.group(1) if m else ""

def repo_url(flake):
    """Web page of the repository a flake URL points at, or an empty string."""
    f = (flake or "").split("?")[0].split("#")[0]
    m = re.match(r"^(github|gitlab|sourcehut):([^/]+)/([^/]+)", f)
    if m:
        host = {"github": "github.com", "gitlab": "gitlab.com", "sourcehut": "git.sr.ht"}[m.group(1)]
        return f"https://{host}/{m.group(2)}/{m.group(3)}"
    m = re.match(r"^git\+(https://[^?#]+)", f)
    return re.sub(r"\.git$", "", m.group(1)) if m else ""

# What went wrong, in words. Matched against Hydra's error text, first hit wins.
PROBLEMS = [
    ("no-flake", r"flake\.nix['’]? does not exist",
     "The repository has no flake.nix",
     "Builder can only build flakes. Add a flake.nix with a hydraJobs output to the root of the repository and push it."),
    ("no-jobs", r"does not provide any Hydra jobs|does not provide attribute .*hydraJobs",
     "The flake has no hydraJobs output",
     "The flake was read fine, but it doesn't say what to build. Add hydraJobs next to its other outputs."),
    ("auth", r"Permission denied \(publickey|could not read Username|Authentication failed|HTTP error 40[13]",
     "The server isn't allowed to read this repository",
     "It's private, or the URL is wrong. Give the server's hydra user a deploy key, or make the repository public."),
    ("not-found", r"HTTP error 404|[Rr]epository not found|does not exist or is private",
     "Repository or branch not found",
     "Check the flake URL for typos. A private GitHub repository looks the same as a missing one."),
    ("rate-limit", r"HTTP error 429|rate limit",
     "The Git host is limiting requests",
     "Wait a few minutes and build again."),
    ("insecure", r"is marked as insecure",
     "A package is marked as insecure",
     "Update nixpkgs in the flake, or allow this exact package in permittedInsecurePackages."),
    ("unfree", r"has an unfree license",
     "A package is unfree",
     "Set nixpkgs.config.allowUnfree = true where the flake imports nixpkgs."),
    ("ifd", r"allow-import-from-derivation|import from derivation",
     "The flake builds something while it is being evaluated",
     "Hydra refuses import from derivation. Commit the generated file, or drop the package that needs it."),
    ("memory", r"signal 9|out of memory|Cannot allocate memory",
     "Evaluation ran out of memory",
     "Build fewer things in hydraJobs, or raise evaluator_max_memory_size on the server."),
    ("network", r"Could not resolve host|timed out|unable to download|Connection refused|signal",
     "The server couldn't download the flake",
     "Usually temporary. Build again, and check the server's network if it keeps failing."),
]

def diagnose(text):
    text = (text or "").strip()
    if not text:
        return None
    last = [l.strip() for l in text.splitlines() if re.match(r"\s*error:\s*\S", l)]
    summary = re.sub(r"^error:\s*", "", last[-1]) if last else text.splitlines()[-1].strip()
    jobs = re.findall(r"in job ‘([^’]+)’", text)
    for code, pattern, title, hint in PROBLEMS:
        if re.search(pattern, text):
            break
    else:
        code, title, hint = "eval", "The flake doesn't evaluate", "Nix stopped with the error below."
    if jobs:
        names = ", ".join(jobs[:4]) + (f" and {len(jobs) - 4} more" if len(jobs) > 4 else "")
        title = f"Can't evaluate {names}: {title[0].lower()}{title[1:]}"
    return {"code": code, "title": title, "hint": hint, "summary": summary[:300], "raw": text[-8000:]}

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
        "drv": store_name(b.get("drvpath")),
        "path": out.get("path") or "",
        "isNixos": (b.get("nixname") or "").startswith("nixos-system-"),
        "duration": (stop - start) if finished and start and stop else None,
        "stoptime": stop,
        "url": f"{HYDRA_PUBLIC}/build/{b.get('id')}",
    }

def eval_builds(ev):
    """All builds of an evaluation. Finished evaluations are kept for two minutes."""
    with cache_lock:
        cached = eval_cache.get(ev["id"])
    if cached and time.time() - cached[0] < 120:
        return cached[1]
    ids = sorted(ev.get("builds") or [])
    if len(ids) <= 200:
        raw = hydra.call("GET", f"/eval/{int(ev['id'])}/builds") or []
    else:
        raw = list(pool.map(lambda i: hydra.call("GET", f"/build/{int(i)}"), ids[:MAX_BUILDS]))
    builds = [simplify_build(b) for b in raw]
    with cache_lock:
        if all(b["finished"] for b in builds):
            eval_cache[ev["id"]] = (time.time(), builds)
        else:
            eval_cache.pop(ev["id"], None)
    return builds

def cached_size(path):
    """Size of a store path in the binary cache: bytes, 0 when missing, None when unknown."""
    key = store_name(path)[:32]
    if not key:
        return None
    with cache_lock:
        cached = size_cache.get(key)
    if cached and time.time() - cached[0] < 300:
        return cached[1]
    try:
        m = re.search(r"^NarSize: (\d+)", fetch(f"{CACHE}/{key}.narinfo", timeout=3), re.M)
        size = int(m.group(1)) if m else None
    except urllib.error.HTTPError as e:
        size = 0 if e.code == 404 else None
    except (OSError, ValueError):
        return None
    with cache_lock:
        size_cache[key] = (time.time(), size)
    return size

def tally(builds):
    counts = {"ok": 0, "failed": 0, "pending": 0}
    for b in builds:
        counts[b["status"] if b["status"] in counts else "failed"] += 1
    return counts

def input_state(project, name):
    base = f"/jobset/{q(project)}/{q(name)}"
    # Not `base` itself: Hydra leaves `errormsg` out of that query and answers
    # with an empty string even when the last evaluation failed. The errors
    # page has the same fields with the message filled in.
    js = hydra.call("GET", f"{base}/errors") or {}
    evals = (hydra.call("GET", f"{base}/evals") or {}).get("evals") or []
    ev = evals[0] if evals else None

    builds = eval_builds(ev) if ev else []
    order = {"failed": 0, "pending": 1, "ok": 3}
    shown = sorted(builds, key=lambda b: (order.get(b["status"], 0), b["job"]))[:MAX_BUILDS]
    counts = tally(builds)

    history, expected = [], {}
    for old in evals[:HISTORY]:
        old_builds = builds if old is ev else (eval_builds(old) if len(old.get("builds") or []) <= 60 else [])
        history.append({
            "id": old["id"],
            "time": old.get("timestamp"),
            "rev": full_rev(old.get("flake"))[:7],
            "total": len(old.get("builds") or []),
            "counts": tally(old_builds),
            "url": f"{HYDRA_PUBLIC}/eval/{old['id']}",
        })
        for b in old_builds:
            if b["status"] == "ok" and b["duration"] and b["duration"] > 5:
                expected.setdefault(b["job"], b["duration"])

    shown = [dict(b, expected=expected.get(b["job"])) for b in shown]
    done = [b for b in shown if b["status"] == "ok" and b["path"]]
    for b, size in zip(done, pool.map(lambda b: cached_size(b["path"]), done)):
        b["size"] = size

    problem = diagnose(js.get("fetcherrormsg") or js.get("errormsg"))
    if js.get("starttime"):
        phase = "evaluating"
    elif js.get("triggertime"):
        phase = "waiting"
    elif counts["pending"]:
        phase = "building"
    elif problem and not builds:
        phase = "error"
    elif counts["failed"]:
        phase = "failed"
    elif problem:
        phase = "stale"
    elif not ev:
        phase = "new"
    else:
        phase = "ok"

    flake = js.get("flake") or ""
    repo = repo_url(flake)
    rev = full_rev(ev.get("flake")) if ev else ""
    return {
        "project": project,
        "name": name,
        "flake": flake,
        "isFlake": js.get("type") in (1, "1") or bool(flake),
        "managed": project == PROJECT,
        "auto": int(js.get("checkinterval") or 0) > 0 and int(js.get("enabled") or 0) != 0,
        "phase": phase,
        "problem": problem,
        "evalId": ev.get("id") if ev else None,
        "evalTime": ev.get("timestamp") if ev else None,
        "rev": rev[:7],
        "revUrl": f"{repo}/commit/{rev}" if repo and rev else "",
        "repoUrl": repo,
        "lastChecked": js.get("lastcheckedtime"),
        "builds": shown,
        "totalBuilds": len(builds),
        "counts": counts,
        "history": history,
        "url": f"{HYDRA_PUBLIC}/jobset/{q(project)}/{q(name)}",
    }

def safe_input_state(ref):
    try:
        return input_state(*ref)
    except HydraError as e:
        return {
            "project": ref[0], "name": ref[1], "phase": "error", "flake": "", "builds": [], "history": [],
            "counts": tally([]), "managed": ref[0] == PROJECT,
            "problem": {"code": "hydra", "title": "Hydra didn't answer", "hint": "Its reply is below.",
                        "summary": e.message, "raw": e.message},
        }

def jobsets():
    """Every visible jobset of every project, ours first."""
    found = []
    for p in hydra.call("GET", "/") or []:
        if p.get("hidden") or not p.get("enabled", True):
            continue
        found += [(p["name"], j) for j in p.get("jobsets") or [] if not j.startswith(".")]
    return sorted(found, key=lambda r: (r[0] != PROJECT, r[0].lower(), r[1].lower()))

ANSI_RE = re.compile(r"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07]*\x07|[@-Z\\-_])")

def read_log(drv, tail):
    text = hydra.call_text(f"/log/{q(drv)}?tail={int(tail)}")
    # A carriage return redraws the line, so only what comes after it is visible.
    return "\n".join(l.rstrip("\r").rsplit("\r", 1)[-1] for l in ANSI_RE.sub("", text).split("\n"))

def log_progress(text):
    """Percentage reported by ninja ([12/340]) or make ([ 42%]), if any."""
    for line in reversed(text.splitlines()):
        m = re.match(r"\s*\[\s*(\d+)/(\d+)\]", line)
        if m and int(m.group(2)) > 1:
            done, total = int(m.group(1)), int(m.group(2))
            return {"percent": min(100, round(100 * done / total, 1)), "label": f"{done} of {total}"}
        m = re.match(r"\s*\[\s*(\d+)%\]", line)
        if m:
            return {"percent": min(100, int(m.group(1))), "label": f"{m.group(1)}%"}
    return None

def queue_runner(path):
    return json.loads(fetch(QUEUE_RUNNER + path, timeout=4, limit=1 << 24))

def builder_state():
    """Machines connected to the queue runner and what each is building."""
    disk = os.statvfs("/nix/store")
    out = {
        "online": False,
        "machines": [],
        "slots": 0,
        "busy": 0,
        "diskFree": disk.f_bavail * disk.f_frsize,
        "diskTotal": disk.f_blocks * disk.f_frsize,
        "diskMinimum": CONFIG.get("minimumDiskFree", 0) << 30,
        "problem": "",
    }
    try:
        machines = queue_runner("/status/machines").get("machines") or {}
        steps = {store_name(s.get("drvPath")): s for s in queue_runner("/status/steps").get("steps") or []}
    except (OSError, ValueError) as e:
        low = out["diskMinimum"] and out["diskFree"] < out["diskMinimum"]
        out["problem"] = (
            f"The queue is paused: less than {out['diskMinimum'] >> 30} GB free on the server."
            if low else f"The queue runner isn't answering ({e}). Check hydra-queue-runner.service on the server."
        )
        return out, []

    running, now = [], time.time()
    for m in machines.values():
        stats = m.get("stats") or {}
        why = []
        if stats.get("storeFreePercent") is not None and stats["storeFreePercent"] < (m.get("storeAvailThreshold") or 0):
            why.append(f"only {stats['storeFreePercent']:.0f}% of the disk is free")
        if not m.get("hasDynamicCapacity", True) and not why:
            why.append("the server is too busy right now")
        out["machines"].append({
            "name": m.get("hostname") or "",
            "maxJobs": m.get("maxJobs") or 0,
            "jobs": len(m.get("jobs") or []),
            "load": stats.get("load1"),
            "cpus": m.get("cpuCount"),
            "memUsed": stats.get("memUsage"),
            "memTotal": m.get("totalMem"),
            "blocked": "; ".join(why),
        })
        for path in m.get("jobs") or []:
            drv = store_name(path)
            running.append({
                "drv": drv,
                "name": re.sub(r"^[0-9a-z]{32}-|\.drv$", "", drv),
                "machine": m.get("hostname") or "",
                "buildId": (steps.get(drv) or {}).get("lowestBuildId"),
                "since": int(first_seen.setdefault(drv, now)),
            })
    for drv in set(first_seen) - {r["drv"] for r in running}:
        first_seen.pop(drv, None)

    def with_progress(r):
        try:
            r["progress"] = log_progress(read_log(r["drv"], 40)) if DRV_RE.match(r["drv"]) else None
        except HydraError:
            r["progress"] = None
        return r

    running = list(pool.map(with_progress, running))
    out["online"] = bool(machines)
    out["slots"] = sum(m["maxJobs"] for m in out["machines"])
    out["busy"] = len(running)
    if not machines:
        out["problem"] = "No builder is connected, so nothing can be built. Check hydra-builder.service on the server."
    return out, running

_snapshot = {"time": 0, "data": None}
_snapshot_lock = threading.Lock()

def state(fresh=False):
    with _snapshot_lock:
        if not fresh and _snapshot["data"] and time.time() - _snapshot["time"] < STATE_TTL:
            return _snapshot["data"]
        data = {"project": PROJECT, "hydraUrl": HYDRA_PUBLIC, "now": int(time.time()), "inputs": [], "queue": 0}
        data["builder"], data["running"] = builder_state()
        try:
            data["inputs"] = list(jobset_pool.map(safe_input_state, jobsets()))
            data["queue"] = int(str(hydra.call("GET", "/api/nrqueue")).strip() or 0)
        except (HydraError, ValueError) as e:
            data["error"] = getattr(e, "message", str(e))

        # Tie every running step to the flake it is built for.
        owners = {b["id"]: i for i in data["inputs"] for b in i["builds"] if not b["finished"]}
        by_drv = {b["drv"]: b for i in data["inputs"] for b in i["builds"] if not b["finished"]}
        for r in data["running"]:
            build = by_drv.get(r["drv"])
            owner = owners.get(build["id"] if build else r["buildId"])
            r["input"] = f"{owner['project']}/{owner['name']}" if owner else ""
            r["job"] = build["job"] if build else ""
            r["expected"] = build.get("expected") if build else None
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

RAW_FILE = [
    (r"^github:([\w.-]+)/([\w.-]+)(?:/([\w./-]+))?$", "https://raw.githubusercontent.com/{0}/{1}/{2}/flake.nix"),
    (r"^(?:git\+)?https://github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?/?$", "https://raw.githubusercontent.com/{0}/{1}/{2}/flake.nix"),
    (r"^gitlab:([\w.-]+)/([\w.-]+)(?:/([\w./-]+))?$", "https://gitlab.com/{0}/{1}/-/raw/{2}/flake.nix"),
    (r"^(?:git\+)?https://codeberg\.org/([\w.-]+)/([\w.-]+?)(?:\.git)?/?$", "https://codeberg.org/{0}/{1}/raw/{2}/flake.nix"),
]

def check_flake(flake):
    """Look at flake.nix before anything is added. Only for hosts we can ask for a single file."""
    url, _, query = flake.partition("?")
    params = urllib.parse.parse_qs(query)
    for pattern, template in RAW_FILE:
        m = re.match(pattern, url)
        if not m:
            continue
        ref = (m.group(3) if m.lastindex and m.lastindex >= 3 else None) or (params.get("ref") or params.get("rev") or ["HEAD"])[0]
        folder = (params.get("dir") or [""])[0].strip("/")
        target = template.format(m.group(1), m.group(2), q(ref) if ref != "HEAD" else "HEAD")
        if folder:
            target = target[: -len("flake.nix")] + urllib.parse.quote(folder) + "/flake.nix"
        try:
            text = fetch(target, timeout=6)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return {"ok": False, "message": "No flake.nix here. The repository may be private, or it isn't a flake yet."}
            return {"ok": None, "message": f"Couldn't check: the Git host answered {e.code}."}
        except OSError:
            return {"ok": None, "message": "Couldn't check: the Git host didn't answer."}
        if not re.search(r"\bhydraJobs\b|\bchecks\b", text):
            return {"ok": False, "message": "flake.nix is there, but it has no hydraJobs output, so there is nothing to build."}
        return {"ok": True, "message": "flake.nix with hydraJobs found."}
    return {"ok": None, "message": "Can't check this address in advance. Builder will try it."}

def jobset_body(name, flake, auto):
    return {
        "name": name,
        "description": "",
        "type": 1,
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
        return hydra.call("GET", f"/project/{q(PROJECT)}")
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
    return {"jobsets": []}

def trigger(project, name):
    hydra.call("POST", f"/api/push?jobsets={q(project + ':' + name)}&force=1")

def clean_flake(value):
    flake = str(value or "").strip()
    # A link copied from the browser's address bar.
    m = re.match(r"^https://github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?/?$", flake)
    if m:
        flake = f"github:{m.group(1)}/{m.group(2)}"
    if not FLAKE_RE.match(flake):
        raise HydraError(400, "That doesn't look like a flake URL (e.g. github:owner/repo).")
    return flake

def add_input(body):
    name = str(body.get("name") or "").strip()
    if not NAME_RE.match(name):
        raise HydraError(400, "Name must start with a letter and use only letters, digits, '-', '_' or '.'.")
    flake = clean_flake(body.get("flake"))
    if name in (ensure_project().get("jobsets") or []):
        raise HydraError(409, f"An input called '{name}' already exists.")
    hydra.call("PUT", f"/jobset/{q(PROJECT)}/{q(name)}", jobset_body(name, flake, bool(body.get("auto"))))
    if body.get("build", True):
        trigger(PROJECT, name)

def update_input(project, name, flake=None, auto=None):
    js = hydra.call("GET", f"/jobset/{q(project)}/{q(name)}")
    if not js.get("flake"):
        raise HydraError(400, "Only flake inputs can be changed here. Use Hydra for this one.")
    # Hydra replaces every field, so send back the ones that stay the same.
    body = {k: js.get(k) for k in ("description", "emailoverride", "keepnr", "schedulingshares", "visible", "enableemail",
                                   "enable_dynamic_run_command", "checkinterval", "enabled")}
    body.update(name=name, type=1, flake=flake or js["flake"])
    if auto is not None:
        body["checkinterval"] = CONFIG["autoInterval"] if auto else 0
        body["enabled"] = 1
    hydra.call("PUT", f"/jobset/{q(project)}/{q(name)}", body)

def run_action(project, name, action, body):
    if action == "build":
        trigger(project, name)
    elif action in ("retry", "cancel"):
        evals = (hydra.call("GET", f"/jobset/{q(project)}/{q(name)}/evals") or {}).get("evals") or []
        if not evals:
            raise HydraError(409, "This input hasn't been evaluated yet.")
        hydra.call("POST", f"/eval/{int(evals[0]['id'])}/{'restart-failed' if action == 'retry' else 'cancel'}")
    elif action == "auto":
        update_input(project, name, auto=bool(body.get("auto")))
    elif action == "edit":
        update_input(project, name, flake=clean_flake(body.get("flake")))
        trigger(project, name)
    else:
        raise HydraError(404, "Unknown action.")
    with cache_lock:
        eval_cache.clear()

def build_action(build_id, action):
    if action not in ("restart", "cancel", "bump"):
        raise HydraError(404, "Unknown action.")
    hydra.call("POST", f"/build/{int(build_id)}/{action}")
    with cache_lock:
        eval_cache.clear()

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
            if method == "GET" and path == "/api/log":
                query = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
                drv = (query.get("drv") or [""])[0]
                if not DRV_RE.match(drv):
                    raise HydraError(400, "Invalid derivation name.")
                tail = min(5000, max(1, int((query.get("tail") or ["400"])[0])))
                return self.send(200, {"text": read_log(drv, tail)})
            if method == "POST" and path == "/api/check":
                return self.send(200, check_flake(clean_flake(self.body().get("flake"))))
            if method == "POST" and path == "/api/inputs":
                add_input(self.body())
                return self.send(201, state(fresh=True))
            if method == "POST" and len(parts) == 4 and parts[:2] == ["api", "builds"] and parts[2].isdigit():
                self.body()
                build_action(parts[2], parts[3])
                return self.send(200, state(fresh=True))
            if len(parts) in (4, 5) and parts[:2] == ["api", "inputs"]:
                project, name = parts[2], parts[3]
                if not NAME_RE.match(name) or not NAME_RE.match(project):
                    raise HydraError(400, "Invalid input name.")
                if method == "DELETE" and len(parts) == 4:
                    self.body()
                    if project != PROJECT:
                        raise HydraError(403, "This jobset wasn't added in Builder. Delete it in Hydra.")
                    hydra.call("DELETE", f"/jobset/{q(project)}/{q(name)}")
                    return self.send(200, state(fresh=True))
                if method == "POST" and len(parts) == 5:
                    run_action(project, name, parts[4], self.body())
                    return self.send(200, state(fresh=True))
            self.send(404, {"error": "Not found."})
        except HydraError as e:
            status = e.status if 400 <= e.status < 600 else 502
            self.send(status, {"error": e.message})
        except Exception as e:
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
