#!/usr/bin/env python3
"""caldav-mcp: a small stdio MCP server for one CalDAV account.

Deliberately thin and auditable (one file; only nixpkgs' `mcp`, `caldav` and
`icalendar` libraries). Built for the Radicale on MENTICIDE
(modules/server/calendar.nix) but speaks plain CalDAV.

Credentials are never in the Nix store, on a command line or in the repo. They
are read at first use from a KEY=VALUE file (mode 0600, refused otherwise) at
$CALDAV_MCP_CREDENTIALS, default ~/.config/caldav-mcp/credentials:

    URL=https://cal.cqjro.ca/radicale/
    USERNAME=agent
    PASSWORD=...
    # optional
    EXTRA_HOMES=https://cal.cqjro.ca/radicale/cairo/   # other users' calendar homes
    TIMEZONE=Europe/Lisbon      # for naive times; default: /etc/localtime, else UTC
    READ_ONLY=1                 # register no write tools at all
    ALLOW_DELETE=1              # register delete_event (off by default)

Write access is deliberate: create_event and update_event exist unless
READ_ONLY=1, delete_event only exists when ALLOW_DELETE=1, and every write needs
an explicit `calendar` (no guessing). The server enforces the rest (Radicale
rights: modules/server/calendar.nix).
"""

import functools
import os
import stat
import sys
import uuid
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

import caldav
import icalendar
from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError

CRED_FILE = Path(
	os.environ.get("CALDAV_MCP_CREDENTIALS")
	or Path.home() / ".config" / "caldav-mcp" / "credentials"
)

mcp = MCPServer("caldav")
_state: dict = {}


def _tool(fn):
	"""Register `fn` as a tool; failures reach the agent as a short message, with
	the password scrubbed (the SDK hides unexpected exceptions entirely)."""

	@functools.wraps(fn)
	def wrapper(*args, **kwargs):
		try:
			return fn(*args, **kwargs)
		except (ValueError, RuntimeError) as exc:
			raise ToolError(str(exc)) from exc
		except Exception as exc:
			message = f"{type(exc).__name__}: {exc}"
			password = _state.get("creds", {}).get("PASSWORD")
			if password:
				message = message.replace(password, "***")
			raise ToolError(message[:300]) from exc

	return mcp.tool()(wrapper)


def _load_credentials() -> dict:
	try:
		mode = CRED_FILE.stat().st_mode
	except FileNotFoundError:
		raise RuntimeError(
			f"credentials file {CRED_FILE} does not exist; the human creates it "
			"(see README, Calendar and contacts)"
		)
	if mode & (stat.S_IRWXG | stat.S_IRWXO):
		raise RuntimeError(f"{CRED_FILE} must be mode 0600 (it is group/world accessible)")
	creds = {}
	for line in CRED_FILE.read_text().splitlines():
		line = line.strip()
		if line and not line.startswith("#") and "=" in line:
			key, _, value = line.partition("=")
			creds[key.strip().upper()] = value.strip()
	for key in ("URL", "USERNAME", "PASSWORD"):
		if not creds.get(key):
			raise RuntimeError(f"{CRED_FILE} is missing {key}=")
	return creds


def _conn() -> dict:
	if "client" not in _state:
		creds = _load_credentials()
		client = caldav.DAVClient(
			url=creds["URL"], username=creds["USERNAME"], password=creds["PASSWORD"]
		)
		extra = [u.strip() for u in creds.get("EXTRA_HOMES", "").split(",") if u.strip()]
		calendars = list(client.principal().calendars())
		for url in extra:
			calendars += caldav.CalendarSet(client=client, url=url).calendars()
		_state.update(client=client, creds=creds, calendars=calendars)
	return _state


def _tz() -> ZoneInfo | timezone:
	name = _conn()["creds"].get("TIMEZONE") or os.environ.get("TZ")
	if not name:
		try:
			target = os.path.realpath("/etc/localtime")
			name = target.split("zoneinfo/", 1)[1]
		except (IndexError, OSError):
			name = "UTC"
	try:
		return ZoneInfo(name)
	except Exception:
		return timezone.utc


def _name(cal) -> str:
	return str(cal.name or cal.url.path.rstrip("/").rsplit("/", 1)[-1])


def _pick(calendar: str | None, required: bool):
	cals = _conn()["calendars"]
	if calendar is None:
		if required:
			raise ValueError("`calendar` is required for writes; call list_calendars first")
		return cals
	wanted = calendar.strip().lower()
	hits = [
		c for c in cals
		if wanted in (_name(c).lower(), str(c.url).lower(), str(c.url.path).lower())
	]
	if len(hits) != 1:
		raise ValueError(
			f"calendar {calendar!r} matched {len(hits)} calendars; "
			f"use one of: {[_name(c) + ' = ' + str(c.url) for c in cals]}"
		)
	return hits[0]


def _parse(value: str, tz) -> date | datetime:
	"""ISO 8601 date (all-day) or datetime; naive datetimes use the configured zone."""
	if len(value) == 10:
		return date.fromisoformat(value)
	parsed = datetime.fromisoformat(value)
	return parsed if parsed.tzinfo else parsed.replace(tzinfo=tz)


def _summarise(component, calendar) -> dict:
	def text(key):
		value = component.get(key)
		return str(value) if value is not None else None

	def when(key):
		value = component.get(key)
		return value.dt.isoformat() if value is not None else None

	return {
		"uid": text("UID"),
		"summary": text("SUMMARY"),
		"start": when("DTSTART"),
		"end": when("DTEND"),
		"location": text("LOCATION"),
		"description": text("DESCRIPTION"),
		"recurring": component.get("RRULE") is not None,
		"calendar": _name(calendar),
	}


@_tool
def list_calendars() -> list[dict]:
	"""List the calendars this account can see (name and URL)."""
	return [{"name": _name(c), "url": str(c.url)} for c in _conn()["calendars"]]


@_tool
def list_events(start: str, end: str, calendar: str | None = None) -> list[dict]:
	"""List events between two ISO 8601 dates/datetimes (recurring events are
	expanded into occurrences). Naive times use the configured time zone.
	Omit `calendar` to search every visible calendar."""
	tz = _tz()
	begin, finish = _parse(start, tz), _parse(end, tz)
	cals = _pick(calendar, required=False)
	cals = cals if isinstance(cals, list) else [cals]
	found = []
	for cal in cals:
		for event in cal.search(start=begin, end=finish, event=True, expand=True):
			for component in event.icalendar_instance.subcomponents:
				if component.name == "VEVENT":
					found.append(_summarise(component, cal))
	return sorted(found, key=lambda e: e["start"] or "")


@_tool
def get_event(uid: str, calendar: str | None = None) -> dict:
	"""Fetch one event by UID (searching every visible calendar unless given)."""
	cals = _pick(calendar, required=False)
	for cal in cals if isinstance(cals, list) else [cals]:
		try:
			event = cal.get_event_by_uid(uid)
		except Exception:
			continue
		for component in event.icalendar_instance.subcomponents:
			if component.name == "VEVENT":
				return _summarise(component, cal)
	raise ValueError(f"no event with UID {uid!r}")


def _register_writes() -> None:
	@_tool
	def create_event(
		calendar: str,
		summary: str,
		start: str,
		end: str | None = None,
		location: str | None = None,
		description: str | None = None,
	) -> dict:
		"""Create an event. `start`/`end` are ISO 8601: a date (YYYY-MM-DD) makes an
		all-day event (end is exclusive, default one day), a datetime a timed one
		(default one hour). Always creates a new UID; never overwrites."""
		tz = _tz()
		cal = _pick(calendar, required=True)
		begin = _parse(start, tz)
		finish = _parse(end, tz) if end else (
			begin + timedelta(days=1) if type(begin) is date else begin + timedelta(hours=1)
		)
		vevent = icalendar.Event()
		uid = str(uuid.uuid4())
		vevent.add("uid", uid)
		vevent.add("summary", summary)
		vevent.add("dtstamp", datetime.now(timezone.utc))
		vevent.add("dtstart", begin)
		vevent.add("dtend", finish)
		if location:
			vevent.add("location", location)
		if description:
			vevent.add("description", description)
		doc = icalendar.Calendar()
		doc.add("prodid", "-//caldav-mcp//nixos//EN")
		doc.add("version", "2.0")
		doc.add_component(vevent)
		cal.add_event(doc.to_ical().decode())
		return {"uid": uid, "calendar": _name(cal), "summary": summary}

	@_tool
	def update_event(
		calendar: str,
		uid: str,
		summary: str | None = None,
		start: str | None = None,
		end: str | None = None,
		location: str | None = None,
		description: str | None = None,
	) -> dict:
		"""Change the given fields of one existing, non-recurring event; fields you
		omit are kept. Refuses recurring events (edit those in a calendar app)."""
		tz = _tz()
		cal = _pick(calendar, required=True)
		event = cal.get_event_by_uid(uid)
		component = event.icalendar_component
		if component.get("RRULE") is not None or component.get("RECURRENCE-ID") is not None:
			raise ValueError("recurring events are not editable through this tool")
		for key, value in (("summary", summary), ("location", location), ("description", description)):
			if value is not None:
				component.pop(key, None)
				component.add(key, value)
		for key, value in (("dtstart", start), ("dtend", end)):
			if value is not None:
				component.pop(key, None)
				component.add(key, _parse(value, tz))
		component.pop("last-modified", None)
		component.add("last-modified", datetime.now(timezone.utc))
		event.save()
		return _summarise(component, cal)


def _register_delete() -> None:
	@_tool
	def delete_event(calendar: str, uid: str) -> dict:
		"""Delete one event (the whole series if it recurs). Irreversible unless
		the server keeps history; only present when ALLOW_DELETE=1."""
		cal = _pick(calendar, required=True)
		cal.get_event_by_uid(uid).delete()
		return {"deleted": uid, "calendar": _name(cal)}


def _flag(name: str) -> bool:
	# Registration happens before any connection, so read the flags straight from
	# the credentials file without validating it (errors surface on first use).
	try:
		for line in CRED_FILE.read_text().splitlines():
			key, _, value = line.partition("=")
			if key.strip().upper() == name:
				return value.strip().lower() in ("1", "true", "yes")
	except OSError:
		pass
	return False


if __name__ == "__main__":
	if "--check" in sys.argv:
		conn = _conn()
		print(f"ok: {len(conn['calendars'])} calendar(s) visible as {conn['creds']['USERNAME']}")
		sys.exit(0)
	if not _flag("READ_ONLY"):
		_register_writes()
		if _flag("ALLOW_DELETE"):
			_register_delete()
	mcp.run()
