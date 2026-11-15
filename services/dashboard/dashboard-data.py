"""Собирает данные для панели Glance: Hydra, Patchouli и обновления flake-входов.

Пишет небольшие JSON-файлы ({"items": [...], ...}) в каталог public/, который
nginx отдаёт на 127.0.0.1. Glance рисует их виджетами custom-api.

Запуск: dashboard-data.py <config.json>
"""

import json
import os
import re
import subprocess
import sys
import time
import urllib.request
from datetime import datetime, timedelta, timezone

CONFIG = json.load(open(sys.argv[1]))
STATE = CONFIG["stateDir"]
PUBLIC = os.path.join(STATE, "public")
UPSTREAM_CACHE = os.path.join(STATE, "upstream-cache.json")
DOMAIN_CACHE = os.path.join(STATE, "domain-cache.json")
GIT_CACHE = os.path.join(STATE, "git-cache.json")
NOW = time.time()

BUILD_STATUS = {
    0: "ok",
    1: "failed",
    2: "dep-failed",
    3: "aborted",
    4: "cancelled",
    6: "failed",
    7: "timeout",
    10: "log-limit",
    11: "output-limit",
}


def ago(ts):
    """Человекочитаемое «N назад» для unix-времени."""
    if not ts:
        return ""
    d = max(0, int(NOW - ts))
    if d < 90:
        return "только что"
    if d < 3600:
        return f"{d // 60} мин назад"
    if d < 86400 * 2:
        return f"{d // 3600} ч назад"
    return f"{d // 86400} дн назад"


def split_name(nixname):
    """myapp-1.2.3 -> (myapp, 1.2.3), по правилам parseDrvName."""
    m = re.match(r"^(.*?)-(\d.*)$", nixname or "")
    return (m.group(1), m.group(2)) if m else (nixname or "", "")


def write(name, data):
    os.makedirs(PUBLIC, exist_ok=True)
    tmp = os.path.join(PUBLIC, f".{name}.tmp")
    with open(tmp, "w") as f:
        json.dump(data, f, ensure_ascii=False)
    os.chmod(tmp, 0o644)
    os.replace(tmp, os.path.join(PUBLIC, name))


def http_json(url, timeout=20):
    req = urllib.request.Request(url, headers={"Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def guarded(name, fn):
    """Ошибка одного источника не должна ломать остальные виджеты."""
    try:
        write(name, fn())
    except Exception as e:  # noqa: BLE001
        write(name, {"items": [], "error": f"{type(e).__name__}: {e}"})


# --- Hydra -----------------------------------------------------------------

HYDRA = CONFIG["hydra"]["internalUrl"]
HYDRA_PUBLIC = CONFIG["hydra"]["publicUrl"]


def build_item(b):
    finished = bool(b.get("finished"))
    status = BUILD_STATUS.get(b.get("buildstatus"), "failed") if finished else "queued"
    name, version = split_name(b.get("nixname"))
    return {
        "job": f'{b.get("project")}/{b.get("jobset")}/{b.get("job")}',
        "name": name,
        "version": version,
        "status": status,
        "ok": "yes" if status == "ok" else "no",
        "when": ago(b.get("stoptime") or b.get("timestamp")),
        "url": f'{HYDRA_PUBLIC}/build/{b.get("id")}',
    }


def hydra_binaries():
    builds = http_json(f"{HYDRA}/api/latestbuilds?nr=300")
    latest, last_ok = {}, {}
    for b in builds:  # самые новые первыми
        key = (b.get("project"), b.get("jobset"), b.get("job"))
        if b.get("finished") and key not in latest:
            latest[key] = b
        if b.get("finished") and b.get("buildstatus") == 0 and key not in last_ok:
            last_ok[key] = b
    items = []
    for key in sorted(latest, key=lambda k: "/".join(map(str, k))):
        item = build_item(latest[key])
        ok = last_ok.get(key)
        # Если последняя сборка упала, показываем, какая версия есть в кэше.
        item["cached"] = split_name(ok.get("nixname"))[1] if ok and ok is not latest[key] else ""
        items.append(item)
    failed = sum(1 for i in items if i["ok"] == "no")
    return {"items": items, "summary": f"{len(items)} jobs, {failed} failed"}


def hydra_queue():
    queue = http_json(f"{HYDRA}/api/queue?nr=50")
    items = [build_item(b) for b in queue]
    for i in items:
        i["status"] = "queued"
    return {"items": items, "summary": f"{len(items)} в очереди"}


def hydra_jobsets():
    items = []
    for project in http_json(f"{HYDRA}/"):
        pname = project.get("name")
        for js in http_json(f"{HYDRA}/api/jobsets?project={pname}"):
            err = bool(js.get("haserrormsg") or js.get("errormsg"))
            items.append({
                "name": f'{pname}/{js.get("name")}',
                "ok": "no" if err or js.get("nrfailed") else "yes",
                "eval_error": "yes" if err else "no",
                "succeeded": str(js.get("nrsucceeded", 0)),
                "failed": str(js.get("nrfailed", 0)),
                "scheduled": str(js.get("nrscheduled", 0)),
                "url": f'{HYDRA_PUBLIC}/jobset/{pname}/{js.get("name")}',
            })
    return {"items": items}


# --- Patchouli -------------------------------------------------------------


def systemctl_show(unit, props):
    out = subprocess.run(
        ["systemctl", "show", "--timestamp=unix", unit, *[f"--property={p}" for p in props]],
        capture_output=True, text=True, check=False,
    ).stdout
    return dict(line.split("=", 1) for line in out.splitlines() if "=" in line)


def unix_ts(v):
    """systemctl --timestamp=unix отдаёт '@1700000000'."""
    try:
        return float(v.lstrip("@"))
    except (AttributeError, ValueError):
        return 0


def patchouli():
    items = []
    for inst in CONFIG["patchouli"]:
        svc = systemctl_show(
            f'patchouli-{inst["name"]}.service',
            ["ActiveState", "Result", "ExecMainExitTimestamp"],
        )
        timer = systemctl_show(f'patchouli-{inst["name"]}.timer', ["LastTriggerUSec"])
        state = svc.get("ActiveState", "unknown")
        result = svc.get("Result", "")
        last_ts = unix_ts(svc.get("ExecMainExitTimestamp")) or unix_ts(timer.get("LastTriggerUSec"))
        if state == "activating":
            status = "running"
        elif state == "failed" or (result and result != "success"):
            status = "failed"
        else:
            status = "ok"
        items.append({
            "name": inst["name"],
            "inputs": ", ".join(inst["inputs"]),
            "status": status,
            "ok": "yes" if status == "ok" else "no",
            "last": ago(last_ts) if last_ts else "ещё не запускался",
        })
    return {"items": items}


# --- Обновления flake-входов ---------------------------------------------

def load_lock(src):
    if "path" in src:
        with open(src["path"]) as f:
            return json.load(f)
    req = urllib.request.Request(src["url"])
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)


def remote_of(locked, original):
    """(git-url, ref) или None, если вход нельзя проверить без ключей."""
    t = locked.get("type")
    ref = original.get("ref") or "HEAD"
    if t == "github":
        return f'https://github.com/{locked["owner"]}/{locked["repo"]}', ref
    if t == "gitlab":
        return f'https://gitlab.com/{locked["owner"]}/{locked["repo"]}', ref
    if t == "git":
        url = locked.get("url", "")
        if url.startswith("http"):
            return url, ref
    return None


def ls_remote(url, ref, cache):
    key = f"{url} {ref}"
    hit = cache.get(key)
    if hit and NOW - hit["t"] < CONFIG["upstreamTtl"]:
        return hit["rev"]
    out = subprocess.run(
        ["git", "ls-remote", url, ref],
        capture_output=True, text=True, timeout=30, check=False,
        env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
    ).stdout.split()
    rev = out[0] if out else None
    cache[key] = {"rev": rev, "t": NOW}
    return rev


def updates():
    try:
        cache = json.load(open(UPSTREAM_CACHE))
    except (OSError, ValueError):
        cache = {}
    items = []
    for src in CONFIG["locks"]:
        try:
            lock = load_lock(src)
        except Exception as e:  # noqa: BLE001
            items.append({"flake": src["name"], "input": "flake.lock", "state": "error", "detail": str(e)})
            continue
        nodes = lock["nodes"]
        for name, ref in sorted(nodes[lock.get("root", "root")].get("inputs", {}).items()):
            if not isinstance(ref, str):
                continue  # follows
            node = nodes.get(ref, {})
            locked, original = node.get("locked", {}), node.get("original", {})
            item = {
                "flake": src["name"],
                "input": name,
                "locked": ago(locked.get("lastModified")),
                "rev": (locked.get("rev") or "")[:8],
            }
            remote = remote_of(locked, original)
            if original.get("rev"):
                item.update(state="pinned", detail="закреплён на коммите")
            elif re.match(r"^v?\d+(\.\d+)+$", original.get("ref", "")):
                item.update(state="pinned", detail=f'тег {original["ref"]}')
            elif remote is None:
                item.update(state="skip", detail=locked.get("type", "?"))
            else:
                try:
                    upstream = ls_remote(*remote, cache)
                except Exception as e:  # noqa: BLE001
                    upstream, item["detail"] = None, str(e)
                if not upstream:
                    item.setdefault("detail", "нет доступа")
                    item["state"] = "skip"
                elif upstream == locked.get("rev"):
                    item.update(state="current", detail="")
                else:
                    item.update(state="outdated", detail=f"→ {upstream[:8]}")
            items.append(item)
    with open(UPSTREAM_CACHE, "w") as f:
        json.dump(cache, f)
    order = {"outdated": 0, "error": 1, "current": 2, "pinned": 3, "skip": 4}
    items.sort(key=lambda i: (order.get(i["state"], 9), i["flake"], i["input"]))
    outdated = [i for i in items if i["state"] == "outdated"]
    return {
        "items": items,
        "outdated": outdated,
        "summary": f"{len(outdated)} входов можно обновить",
    }


# --- Счётчики дней ---------------------------------------------------------


def parse_date(text):
    return datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=timezone.utc)


def plural(n, one, few, many):
    n = abs(n)
    if n % 10 == 1 and n % 100 != 11:
        return one
    if 2 <= n % 10 <= 4 and not 12 <= n % 100 <= 14:
        return few
    return many


def counters():
    today = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
    items = []
    for c in CONFIG["counters"]:
        if "since" in c:
            days = (today - parse_date(c["since"])).days
        else:
            days = (parse_date(c["until"]) - today).days
        word = plural(days, "день", "дня", "дней")
        text = c["text"].replace("{days}", str(days)).replace("{word}", word)
        items.append({"text": text, "days": str(days), "past": "yes" if days < 0 else "no"})
    return {"items": items}


# --- Оплаты и домены -------------------------------------------------------


def add_period(d, every):
    num, unit = int(every[:-1]), every[-1]
    if unit == "d":
        return d + timedelta(days=num)
    months = num * (12 if unit == "y" else 1)
    m = d.month - 1 + months
    year, month = d.year + m // 12, m % 12 + 1
    day = min(d.day, [31, 29 if year % 4 == 0 and (year % 100 or year % 400 == 0) else 28,
                      31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1])
    return d.replace(year=year, month=month, day=day)


def next_due(start, every, today):
    d = start
    while d < today:
        d = add_period(d, every)
    return d


def domain_expiry(domain, cache):
    hit = cache.get(domain)
    if hit and NOW - hit["t"] < CONFIG["domainTtl"]:
        return hit["expires"]
    expires = None
    try:
        req = urllib.request.Request(f"https://rdap.org/domain/{domain}", headers={"Accept": "application/rdap+json"})
        with urllib.request.urlopen(req, timeout=20) as r:
            for e in json.load(r).get("events", []):
                if e.get("eventAction") == "expiration":
                    expires = e["eventDate"][:10]
    except Exception:  # noqa: BLE001
        pass
    if not expires:
        try:
            out = subprocess.run(["whois", domain], capture_output=True, text=True, timeout=30, check=False).stdout
        except (OSError, subprocess.TimeoutExpired):
            out = ""
        m = re.search(r"(?im)^\s*(?:registry expiry date|registrar registration expiration date|expiry date|expires|paid-till|expiration date)\s*:\s*(\d{4}-\d{2}-\d{2})", out)
        expires = m.group(1) if m else None
    cache[domain] = {"expires": expires, "t": NOW if expires else NOW - CONFIG["domainTtl"] + 3600}
    return expires


def payments():
    today = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
    try:
        cache = json.load(open(DOMAIN_CACHE))
    except (OSError, ValueError):
        cache = {}
    items = []
    for p in CONFIG["payments"]:
        due = next_due(parse_date(p["from"]), p["every"], today)
        items.append({"name": p["name"], "due": due, "amount": f'{p["amount"]} {p["currency"]}' if p.get("amount") else "", "kind": "оплата"})
    for d in CONFIG["domains"]:
        exp = domain_expiry(d, cache)
        price = CONFIG["domainPrices"].get(d, "")
        if exp:
            items.append({"name": d, "due": parse_date(exp), "amount": price, "kind": "домен"})
        else:
            items.append({"name": d, "due": None, "amount": price, "kind": "домен"})
    with open(DOMAIN_CACHE, "w") as f:
        json.dump(cache, f)
    out = []
    for i in sorted(items, key=lambda i: i["due"] or datetime.max.replace(tzinfo=timezone.utc)):
        if i["due"] is None:
            out.append({**i, "due": "?", "days": "?", "state": "unknown"})
            continue
        days = (i["due"] - today).days
        state = "late" if days < 0 else "urgent" if days <= CONFIG["payUrgentDays"] else "soon" if days <= CONFIG["paySoonDays"] else "ok"
        out.append({**i, "due": i["due"].strftime("%d.%m.%Y"), "days": str(days),
                    "when": "сегодня" if days == 0 else f"через {days} {plural(days, 'день', 'дня', 'дней')}" if days > 0 else f"просрочено на {-days} дн",
                    "state": state})
    totals = {}
    for p in CONFIG["payments"]:
        if not p.get("amount"):
            continue
        num, unit = int(p["every"][:-1]), p["every"][-1]
        per_month = p["amount"] / num if unit == "m" else p["amount"] / (12 * num) if unit == "y" else p["amount"] * 30 / num
        totals[p["currency"]] = totals.get(p["currency"], 0) + per_month
    summary = " · ".join(f"{v:.2f} {k}/мес" for k, v in totals.items())
    return {"items": out, "summary": summary}


# --- Коммиты Codeberg / GitHub --------------------------------------------


def repo_commits(spec, limit):
    host, rest = spec.split(":", 1)
    repo, _, branch = rest.partition("@")
    if host == "codeberg":
        url = f"https://codeberg.org/api/v1/repos/{repo}/commits?limit={limit}&stat=false&verification=false&files=false"
        if branch:
            url += f"&sha={branch}"
        web = f"https://codeberg.org/{repo}/commit/"
    else:
        url = f"https://api.github.com/repos/{repo}/commits?per_page={limit}"
        if branch:
            url += f"&sha={branch}"
        web = f"https://github.com/{repo}/commit/"
    req = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "pussy-dashboard"})
    with urllib.request.urlopen(req, timeout=20) as r:
        data = json.load(r)
    out = []
    for c in data:
        date = c["commit"]["author"]["date"]
        ts = datetime.fromisoformat(date.replace("Z", "+00:00")).timestamp()
        out.append({
            "repo": repo.split("/")[-1],
            "host": host,
            "sha": c["sha"][:7],
            "msg": c["commit"]["message"].splitlines()[0][:90],
            "author": c["commit"]["author"]["name"],
            "ts": ts,
            "url": web + c["sha"],
        })
    return out


def commits():
    try:
        cache = json.load(open(GIT_CACHE))
    except (OSError, ValueError):
        cache = {}
    if NOW - cache.get("t", 0) > CONFIG["gitTtl"]:
        found, errors = [], []
        for spec in CONFIG["gitRepos"]:
            try:
                found += repo_commits(spec, CONFIG["gitPerRepo"])
            except Exception as e:  # noqa: BLE001
                errors.append(f"{spec}: {e}")
        cache = {"t": NOW, "commits": found, "errors": errors}
        with open(GIT_CACHE, "w") as f:
            json.dump(cache, f)
    items = sorted(cache["commits"], key=lambda c: -c["ts"])[: CONFIG["gitTotal"]]
    for c in items:
        c["when"] = ago(c["ts"])
    data = {"items": items}
    if cache.get("errors"):
        data["error"] = "; ".join(cache["errors"])[:300]
    return data


def cache_info():
    try:
        key = open(CONFIG["cachePublicKey"]).read().strip()
    except OSError:
        key = ""
    return {"items": [], "publicKey": key, "url": CONFIG["cacheUrl"]}


if __name__ == "__main__":
    guarded("binaries.json", hydra_binaries)
    guarded("queue.json", hydra_queue)
    guarded("jobsets.json", hydra_jobsets)
    guarded("patchouli.json", patchouli)
    guarded("updates.json", updates)
    guarded("cache.json", cache_info)
    guarded("counters.json", counters)
    guarded("commits.json", commits)
    guarded("payments.json", payments)
