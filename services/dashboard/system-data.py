"""Системные данные для панели: упавшие юниты, боты, диск, сертификаты, Docker, почта, fail2ban.

Работает от root (journalctl, fail2ban-client, сертификаты ACME, сокет Docker),
пишет JSON в public/ рядом с dashboard-data.py. Glance сам root-доступа не получает.

Запуск: system-data.py <config.json>
"""

import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime, timezone

CONFIG = json.load(open(sys.argv[1]))
STATE = CONFIG["stateDir"]
PUBLIC = os.path.join(STATE, "public")
DISK_CACHE = os.path.join(STATE, "disk-cache.json")
NOW = time.time()
GiB = 1024**3


def run(*cmd, timeout=60):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False).stdout


def ago(ts):
    if not ts:
        return ""
    d = max(0, int(NOW - ts))
    if d < 90:
        return "только что"
    if d < 3600:
        return f"{d // 60} мин"
    if d < 86400 * 2:
        return f"{d // 3600} ч"
    return f"{d // 86400} дн"


def write(name, data):
    os.makedirs(PUBLIC, exist_ok=True)
    tmp = os.path.join(PUBLIC, f".{name}.tmp")
    with open(tmp, "w") as f:
        json.dump(data, f, ensure_ascii=False)
    os.chmod(tmp, 0o644)
    os.replace(tmp, os.path.join(PUBLIC, name))


def guarded(name, fn):
    try:
        write(name, fn())
    except Exception as e:  # noqa: BLE001
        write(name, {"items": [], "error": f"{type(e).__name__}: {e}"})


def last_log(unit):
    line = run("journalctl", "-u", unit, "-n", "1", "-o", "cat", "--no-pager").strip()
    return line[:160]


def show(unit, props):
    out = run("systemctl", "show", "--timestamp=unix", unit, *[f"--property={p}" for p in props])
    return dict(line.split("=", 1) for line in out.splitlines() if "=" in line)


def unix_ts(v):
    try:
        return float((v or "").lstrip("@"))
    except ValueError:
        return 0


# --- systemd ---------------------------------------------------------------


def failed_units():
    names = [line.split()[0] for line in run("systemctl", "list-units", "--failed", "--plain", "--no-legend").splitlines() if line.strip()]
    items = []
    for name in names:
        info = show(name, ["StateChangeTimestamp"])
        items.append({
            "name": name,
            "since": ago(unix_ts(info.get("StateChangeTimestamp"))),
            "log": last_log(name),
        })
    return {"items": items, "summary": "всё работает" if not items else f"упало: {len(items)}"}


def bots():
    pattern = re.compile(CONFIG["botPattern"])
    units = run("systemctl", "list-units", "--type=service", "--all", "--plain", "--no-legend")
    items = []
    for line in units.splitlines():
        parts = line.split()
        if not parts or not pattern.search(parts[0]):
            continue
        name = parts[0]
        info = show(name, ["ActiveState", "SubState", "NRestarts", "ActiveEnterTimestamp", "LoadState"])
        if info.get("LoadState") != "loaded":
            continue
        state = info.get("ActiveState", "unknown")
        items.append({
            "name": name.removesuffix(".service"),
            "state": state,
            "ok": "yes" if state == "active" else "no",
            "restarts": info.get("NRestarts", "0"),
            "uptime": ago(unix_ts(info.get("ActiveEnterTimestamp"))) if state == "active" else "",
            "log": last_log(name),
        })
    items.sort(key=lambda i: (i["ok"] == "yes", i["name"]))
    down = sum(1 for i in items if i["ok"] == "no")
    return {"items": items, "summary": f"{len(items)} ботов, не работает: {down}"}


# --- диск ------------------------------------------------------------------


def du(path, *exclude):
    args = ["du", "-sxb", *[f"--exclude={e}" for e in exclude], path]
    out = run(*args, timeout=900).split()
    return int(out[0]) if out else 0


def disk():
    st = os.statvfs("/")
    total, free = st.f_blocks * st.f_frsize, st.f_bavail * st.f_frsize
    try:
        cache = json.load(open(DISK_CACHE))
    except (OSError, ValueError):
        cache = {}
    if NOW - cache.get("t", 0) > CONFIG["diskTtl"]:
        cache = {
            "t": NOW,
            "parts": [
                {"name": "/nix/store", "bytes": du("/nix/store")},
                {"name": "/var/lib", "bytes": du("/var/lib", "/var/lib/docker")},
                {"name": "docker", "bytes": du("/var/lib/docker") if os.path.isdir("/var/lib/docker") else 0},
            ],
        }
        with open(DISK_CACHE, "w") as f:
            json.dump(cache, f)
    parts = [
        {"name": p["name"], "size": f'{p["bytes"] / GiB:.1f} ГБ', "pct": str(round(100 * p["bytes"] / total))}
        for p in cache["parts"]
    ]
    warn = free < CONFIG["diskWarnGiB"] * GiB
    return {
        "items": parts,
        "free": f"{free / GiB:.0f} ГБ",
        "total": f"{total / GiB:.0f} ГБ",
        "usedPct": str(round(100 * (total - free) / total)),
        "warn": "yes" if warn else "no",
        "measured": ago(cache["t"]),
    }


# --- сертификаты -----------------------------------------------------------


def certs():
    items = []
    for name in CONFIG["acmeCerts"]:
        path = f"/var/lib/acme/{name}/cert.pem"
        if not os.path.exists(path):
            items.append({"name": name, "days": "?", "state": "missing"})
            continue
        out = run("openssl", "x509", "-enddate", "-noout", "-in", path).strip()
        end = datetime.strptime(out.split("=", 1)[1], "%b %d %H:%M:%S %Y %Z").replace(tzinfo=timezone.utc)
        days = int((end.timestamp() - NOW) // 86400)
        state = "expired" if days < 0 else "soon" if days < CONFIG["certWarnDays"] else "ok"
        items.append({"name": name, "days": str(days), "state": state})
    items.sort(key=lambda i: int(i["days"]) if i["days"].lstrip("-").isdigit() else -999)
    bad = sum(1 for i in items if i["state"] != "ok")
    return {"items": items, "summary": f"{len(items)} сертификатов" + (f", проблемных: {bad}" if bad else ", все в порядке")}


# --- Docker ----------------------------------------------------------------


def docker():
    items = []
    for line in run("docker", "ps", "-a", "--format", "{{json .}}").splitlines():
        c = json.loads(line)
        items.append({
            "name": c.get("Names", ""),
            "image": c.get("Image", "").split("@")[0],
            "status": c.get("Status", ""),
            "ok": "yes" if c.get("State") == "running" else "no",
        })
    return {"items": items}


# --- почта и fail2ban ------------------------------------------------------


def security():
    data = {"items": []}
    if CONFIG["mail"]:
        queue = [json.loads(l) for l in run("postqueue", "-j").splitlines() if l.strip()]
        deferred = sum(1 for m in queue if m.get("queue_name") == "deferred")
        data["mailQueue"] = str(len(queue))
        data["mailDeferred"] = str(deferred)
        data["mailOk"] = "yes" if deferred == 0 else "no"
    if CONFIG["fail2ban"]:
        status = run("fail2ban-client", "status")
        m = re.search(r"Jail list:\s*(.*)", status)
        jails = [j.strip() for j in (m.group(1) if m else "").split(",") if j.strip()]
        for jail in jails:
            s = run("fail2ban-client", "status", jail)
            cur = re.search(r"Currently banned:\s*(\d+)", s)
            tot = re.search(r"Total banned:\s*(\d+)", s)
            data["items"].append({
                "jail": jail,
                "banned": cur.group(1) if cur else "?",
                "total": tot.group(1) if tot else "?",
            })
    return data


# --- трафик (vnstat) -------------------------------------------------------


def human_bytes(b):
    for unit in ("Б", "КБ", "МБ", "ГБ", "ТБ"):
        if b < 1024 or unit == "ТБ":
            return f"{b:.1f} {unit}" if unit != "Б" else f"{b} {unit}"
        b /= 1024


def traffic():
    data = json.loads(run("vnstat", "--json"))
    iface = CONFIG["trafficInterface"]
    ifaces = data.get("interfaces", [])
    i = next((x for x in ifaces if x.get("name") == iface), ifaces[0] if ifaces else None)
    if i is None:
        return {"items": [], "error": "vnstat ещё не собрал данные"}
    t = i.get("traffic", {})

    def last(kind):
        rows = t.get(kind) or [{}]
        return rows[-1]

    day, month, total = last("day"), last("month"), t.get("total", {})
    months = []
    for m in (t.get("month") or [])[-6:]:
        d = m.get("date", {})
        months.append({"name": f'{d.get("month", 0):02d}.{d.get("year", 0)}', "rx": human_bytes(m.get("rx", 0)), "tx": human_bytes(m.get("tx", 0)), "sum": human_bytes(m.get("rx", 0) + m.get("tx", 0))})
    return {
        "items": list(reversed(months)),
        "iface": i.get("name", ""),
        "todayRx": human_bytes(day.get("rx", 0)),
        "todayTx": human_bytes(day.get("tx", 0)),
        "monthRx": human_bytes(month.get("rx", 0)),
        "monthTx": human_bytes(month.get("tx", 0)),
        "total": human_bytes(total.get("rx", 0) + total.get("tx", 0)),
    }


# --- генерации NixOS -------------------------------------------------------


def generations():
    profiles = "/nix/var/nix/profiles"
    current = os.path.realpath("/run/current-system")
    booted = os.path.realpath("/run/booted-system")
    repo = CONFIG["configRepo"]
    gens = []
    for name in os.listdir(profiles):
        m = re.fullmatch(r"system-(\d+)-link", name)
        if not m:
            continue
        link = os.path.join(profiles, name)
        target = os.path.realpath(link)
        try:
            info = json.loads(run(os.path.join(link, "sw/bin/nixos-version"), "--json") or "{}")
        except (ValueError, OSError):
            info = {}
        version = info.get("nixosVersion") or target.split("-nixos-system-")[-1].split("-", 1)[-1]
        rev = info.get("configurationRevision") or ""
        dirty = rev.endswith("-dirty")
        rev = rev.removesuffix("-dirty")
        msg = ""
        if rev:
            msg = run("git", "-c", "safe.directory=*", "-C", repo, "log", "-1", "--format=%s", rev).strip()
        gens.append({
            "n": int(m.group(1)),
            "version": version,
            "nixpkgs": (info.get("nixpkgsRevision") or version.rsplit(".", 1)[-1])[:7],
            "rev": rev[:7],
            "dirty": "yes" if dirty else "no",
            "msg": msg[:80] or ("без ревизии конфига" if not rev else ""),
            "when": ago(os.lstat(link).st_mtime),
            "current": "yes" if target == current else "no",
            "booted": "yes" if target == booted else "no",
            "path": os.path.basename(target)[:12],
        })
    gens.sort(key=lambda g: -g["n"])
    cur = next((g for g in gens if g["current"] == "yes"), None)
    return {
        "items": gens[: CONFIG["generationsShown"]],
        "current": str(cur["n"]) if cur else "?",
        "rebootNeeded": "yes" if any(
            os.path.realpath(f"{current}/{x}") != os.path.realpath(f"{booted}/{x}")
            for x in ("kernel", "initrd", "kernel-modules")
        ) else "no",
    }


if __name__ == "__main__":
    guarded("failed.json", failed_units)
    guarded("bots.json", bots)
    guarded("certs.json", certs)
    guarded("security.json", security)
    guarded("generations.json", generations)
    if CONFIG["traffic"]:
        guarded("traffic.json", traffic)
    if CONFIG["docker"]:
        guarded("docker.json", docker)
    guarded("disk.json", disk)  # последним: du может идти минутами
