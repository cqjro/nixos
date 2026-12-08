#!/usr/bin/env python3
"""
tubehaus_sync.py
----------------
Keeps TubeHaus playlists filled from rules ("jobs"), the TubeHaus-side
counterpart of sync_playlist.py (which fills a *YouTube* playlist).

TubeHaus already keeps the household's subscriptions and reads every
subscribed channel's public RSS feed itself (the Subscriptions page,
GET /api/p/yt/feed), so this needs no Google OAuth token and spends no Data API
quota: it only reads that feed and edits a TubeHaus playlist through the same
personal API the web app uses (/api/p/yt/*, signed in with the account's name
and password via HTTP Basic, which the server accepts from apps).

A job is one playlist plus the rule that fills it:

  {
    "name": "subscriptions-queue",           # label in the log
    "playlist": "Subscriptions Queue",       # created when missing (matched by title)
    "source": "subscriptions",               # see SOURCES below
    "lookback_hours": 24,                    # videos newer than this are added
    "keep_hours": 24,                        # items older than this are removed (default: lookback_hours)
    "exclude_shorts": true,
    "exclude_live": true,                    # streams in progress / just ended
    "min_length": 0, "max_length": 0,        # seconds, 0 = no limit
    "group": null,                           # only channels of this TubeHaus subscription group
    "channels": null,                        # or only these channel IDs (UC...)
    "max_items": 200,
    "newest_first": true                     # false: new videos are appended at the end
  }

To add another playlist later, add another job (the NixOS module takes the list
from `modules/server/tubehaus.nix`). To add another kind of rule, write a function
that returns a list of video dicts and register it in SOURCES.

Python standard library only. Usage:
  tubehaus_sync.py --config jobs.json --password-file FILE [--dry-run] [--verbose] [--job NAME]
"""

from __future__ import annotations

import argparse
import base64
import json
import logging
import sys
import time
import urllib.error
import urllib.request

log = logging.getLogger("tubehaus_sync")


# --------------------------------------------------------------------------
# TubeHaus API client
# --------------------------------------------------------------------------

class TubeHaus:
    def __init__(self, url: str, username: str, password: str, timeout: float = 30.0):
        self.base = url.rstrip("/")
        token = base64.b64encode(f"{username}:{password}".encode()).decode()
        self.auth = f"Basic {token}"
        self.timeout = timeout

    def _call(self, method: str, path: str, body: dict | None = None):
        data = None if body is None else json.dumps(body).encode()
        req = urllib.request.Request(self.base + path, data=data, method=method)
        req.add_header("Authorization", self.auth)
        if data is not None:
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                return json.loads(resp.read() or b"{}")
        except urllib.error.HTTPError as e:
            detail = e.read()[:200].decode("utf-8", "replace")
            if e.code == 401:
                raise SystemExit(
                    "TubeHaus refused the account name/password (401). Check "
                    "the password file and that the account exists."
                )
            if e.code == 429:
                raise SystemExit(f"TubeHaus is rate-limiting sign-ins (429): {detail}")
            raise SystemExit(f"{method} {path} failed: HTTP {e.code} {detail}")
        except urllib.error.URLError as e:
            raise SystemExit(f"Cannot reach TubeHaus at {self.base}: {e.reason}")

    def library(self) -> dict:
        return self._call("GET", "/api/p/yt/lib")

    def feed(self, wait: float = 120.0) -> dict:
        """The Subscriptions feed. The server refreshes it in the background when it is
        older than 15 minutes, so wait while it says it is updating."""
        deadline = time.time() + wait
        feed = self._call("GET", "/api/p/yt/feed")
        while feed.get("updating") and time.time() < deadline:
            time.sleep(5)
            feed = self._call("GET", "/api/p/yt/feed")
        if feed.get("updating"):
            log.warning("Feed still updating after %ds; using what is there", wait)
        return feed

    def playlist(self, pid: str) -> dict:
        return self._call("GET", f"/api/p/yt/pl?id={pid}")

    def create_playlist(self, title: str) -> str:
        return self._call("POST", "/api/p/yt/pl/new", {"title": title})["id"]

    def set_in_playlist(self, pid: str, video: dict, on: bool) -> dict:
        return self._call("POST", "/api/p/yt/list", {"list": pid, "on": on, "video": video})

    def move(self, pid: str, src: int, dst: int) -> None:
        self._call("POST", "/api/p/yt/pl/move", {"id": pid, "from": src, "to": dst})


# --------------------------------------------------------------------------
# Sources: each returns candidate videos (newest first), already filtered
# --------------------------------------------------------------------------

def source_subscriptions(api: TubeHaus, job: dict, lib: dict, cutoff: float) -> list[dict]:
    """New uploads from the channels subscribed to in TubeHaus (the web app's Subscriptions feed)."""
    allowed = None
    if job.get("group"):
        groups = {g["name"]: g["channels"] for g in lib.get("groups", [])}
        if job["group"] not in groups:
            raise SystemExit(
                f"Job {job['name']!r}: no subscription group named {job['group']!r} "
                f"(have: {', '.join(groups) or 'none'})"
            )
        allowed = set(groups[job["group"]])
    if job.get("channels"):
        allowed = (allowed or set()) | set(job["channels"])

    feed = api.feed()
    items = feed.get("items", [])
    if len(items) >= 400:
        log.warning("Feed has %d items, the server's cap; older ones may be missing", len(items))

    lo, hi = int(job.get("min_length") or 0), int(job.get("max_length") or 0)
    out = []
    for e in items:
        if (e.get("published") or 0) < cutoff:
            continue
        if allowed is not None and e.get("authorId") not in allowed:
            continue
        if job.get("exclude_shorts", True) and e.get("short"):
            continue
        if job.get("exclude_live", True) and e.get("live"):
            continue
        ln = int(e.get("len") or 0)
        if lo and ln and ln < lo:
            continue
        if hi and ln and ln > hi:
            continue
        out.append(e)
    out.sort(key=lambda e: e.get("published") or 0, reverse=True)
    return out


SOURCES = {
    "subscriptions": source_subscriptions,
}


# --------------------------------------------------------------------------
# One job
# --------------------------------------------------------------------------

def video_meta(e: dict) -> dict:
    return {k: e.get(k) for k in ("id", "title", "author", "authorId", "len", "published", "views")}


def run_job(api: TubeHaus, job: dict, dry_run: bool) -> None:
    name = job["name"]
    source = SOURCES.get(job.get("source", "subscriptions"))
    if source is None:
        raise SystemExit(f"Job {name!r}: unknown source {job.get('source')!r} (have: {', '.join(SOURCES)})")

    now = time.time()
    lookback = float(job.get("lookback_hours", 24))
    keep = float(job.get("keep_hours", lookback))
    max_items = int(job.get("max_items", 200))

    lib = api.library()
    # Resolve the rule first: a bad job should not leave an empty playlist behind.
    candidates = source(api, job, lib, now - lookback * 3600)[:max_items]
    pid = next((k for k, v in lib.get("playlists", {}).items() if v.get("title") == job["playlist"]), None)
    if pid is None:
        if dry_run:
            log.info("[%s] [dry-run] would create playlist %r", name, job["playlist"])
            current: list[dict] = []
        else:
            pid = api.create_playlist(job["playlist"])
            log.info("[%s] Created playlist %r (%s)", name, job["playlist"], pid)
            current = []
    else:
        current = api.playlist(pid).get("items", [])

    have = {x["id"] for x in current}

    # --- remove stale items (only ones whose publish date is known) ---
    removed = 0
    keep_cutoff = now - keep * 3600
    for item in current:
        pub = item.get("published") or 0
        if pub and pub < keep_cutoff:
            if dry_run:
                log.info("[%s] [dry-run] would remove: %r (https://youtu.be/%s)", name, item.get("title"), item["id"])
            else:
                api.set_in_playlist(pid, {"id": item["id"]}, False)
                log.info("[%s] Removed: %r (https://youtu.be/%s)", name, item.get("title"), item["id"])
            removed += 1

    # --- add new items, oldest first so that "newest first" ends up in order ---
    added = 0
    for e in reversed([c for c in candidates if c["id"] not in have]):
        if dry_run:
            log.info("[%s] [dry-run] would add: %r (https://youtu.be/%s)", name, e.get("title"), e["id"])
        else:
            res = api.set_in_playlist(pid, video_meta(e), True)
            if job.get("newest_first", True):
                count = res.get("playlist", {}).get("count", 0)
                if count > 1:
                    api.move(pid, count - 1, 0)
            log.info("[%s] Added: %r (https://youtu.be/%s)", name, e.get("title"), e["id"])
        added += 1

    log.info("[%s] Done. Added %d, removed %d.", name, added, removed)


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--config", required=True, help="JSON: {url, username, jobs: [...]}")
    parser.add_argument("--password-file", required=True, help="file holding the TubeHaus account's password")
    parser.add_argument("--dry-run", action="store_true", help="Don't create/add/remove anything")
    parser.add_argument("--verbose", action="store_true", help="Debug logging")
    parser.add_argument("--job", action="append", help="Run only this job (repeatable)")
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )

    with open(args.config) as f:
        cfg = json.load(f)
    with open(args.password_file) as f:
        password = f.read().rstrip("\r\n")
    if not password:
        raise SystemExit(f"Password file {args.password_file} is empty")

    api = TubeHaus(cfg.get("url", "http://127.0.0.1:8092"), cfg["username"], password)

    jobs = cfg.get("jobs", [])
    if args.job:
        jobs = [j for j in jobs if j["name"] in args.job]
    if not jobs:
        raise SystemExit("No jobs to run")

    failed = 0
    for job in jobs:
        try:
            run_job(api, job, args.dry_run)
        except SystemExit as e:
            # one broken job must not stop the others
            log.error("[%s] %s", job.get("name"), e)
            failed += 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
