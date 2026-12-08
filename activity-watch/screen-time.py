import argparse
import json
import signal
import os
import socket
import subprocess
import sys
import threading
import time as clock
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, time, timedelta

SERVER = os.environ.get("ACTIVITYWATCH_URL", "http://127.0.0.1:5600")
BROWSER_APPS = [app for app in os.environ.get("SCREEN_TIME_BROWSER_APPS", "").split(",") if app]
HOST = socket.gethostname()
AFK_BUCKET = f"aw-watcher-afk_{HOST}"
WINDOW_BUCKET = f"aw-watcher-window_{HOST}"
REVIEW_BUCKET = f"screen-time-review_{HOST}"
PROJECT_EVENT_TYPE = "screen-time.project"
SHORTEST_REVIEWED_IDLE = timedelta(minutes=1)
WATCH_INTERVAL_SECONDS = 2


def request(path, body=None, method=None):
    request = urllib.request.Request(
        f"{SERVER}/api/0/{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
        method=method,
    )
    try:
        with urllib.request.urlopen(request) as response:
            content = response.read()
            return json.loads(content) if content else None
    except urllib.error.HTTPError as error:
        if error.code == 304:
            return None
        sys.exit(f"screen-time: {error.read().decode() or error}")
    except urllib.error.URLError as error:
        sys.exit(f"screen-time: cannot reach ActivityWatch at {SERVER}: {error.reason}")


def ensure_review_bucket():
    request(f"buckets/{REVIEW_BUCKET}", {"client": "screen-time", "type": "screen-time.review", "hostname": HOST})


def active_window_query(confirmed):
    windows = f'flood(query_bucket("{WINDOW_BUCKET}"))'
    if not confirmed:
        return [f"windows = {windows};"]
    return [
        f'not_afk = filter_keyvals(flood(query_bucket("{AFK_BUCKET}")), "status", ["not-afk"]);',
        f'working = filter_keyvals(query_bucket("{REVIEW_BUCKET}"), "answer", ["working"]);',
        f"windows = filter_period_intersect({windows}, period_union(not_afk, working));",
    ]


def apps_query(confirmed):
    return active_window_query(confirmed) + [
        'RETURN = sort_by_duration(merge_events_by_keys(windows, ["app"]));',
    ]


def project_buckets():
    return {
        bucket: metadata for bucket, metadata in request("buckets/").items()
        if metadata["type"] == PROJECT_EVENT_TYPE and metadata["hostname"] == HOST
    }


def projects_query(confirmed):
    buckets = project_buckets()
    if not buckets:
        return ["RETURN = [];"]
    projects = ", ".join(
        f'filter_period_intersect(query_bucket("{bucket}"), windows)' for bucket in buckets
    )
    return active_window_query(confirmed) + [f"RETURN = concat({projects});"]


def resolve_projects(events):
    changes = {}
    for index, event in enumerate(events):
        if event["duration"] <= 0:
            continue
        changes.setdefault(event_start(event), []).append((index, event))
        changes.setdefault(event_end(event), []).append((index, None))
    active = {}
    resolved = []
    boundaries = sorted(changes)
    for start, end in zip(boundaries, boundaries[1:]):
        for index, event in changes[start]:
            if event is None:
                active.pop(index, None)
            else:
                active[index] = event
        roots = [
            event for event in active.values()
            if event["data"].get("priority", 0) == 0
            and (event["data"].get("context") or event["data"].get("project"))
        ]
        if not roots:
            continue
        root = max(roots, key=event_start)
        context = root["data"].get("context")
        candidates = [root] + [
            event for event in active.values()
            if context and event["data"].get("context") == context and event["data"].get("priority", 0) > 0
        ]
        selected = max(candidates, key=lambda event: (event["data"].get("priority", 0), event_start(event)))
        resolved.append({
            "timestamp": start.isoformat(), "duration": (end - start).total_seconds(),
            "data": {"project": selected["data"].get("project", "")},
        })
    return resolved


def web_buckets_query():
    buckets = [bucket for bucket in request("buckets/") if bucket.startswith("aw-watcher-web")]
    return "concat(" + ", ".join(f'flood(query_bucket("{bucket}"))' for bucket in buckets) + ")"


def sites_query(confirmed):
    return active_window_query(confirmed) + [
        f"browser = filter_keyvals(windows, \"app\", {json.dumps(BROWSER_APPS)});",
        f"web = split_url_events(filter_period_intersect({web_buckets_query()}, browser));",
        'RETURN = sort_by_duration(merge_events_by_keys(web, ["$domain"]));',
    ]


def run_query(query, start, end):
    period = f"{start.isoformat()}/{end.isoformat()}"
    return request("query/", {"timeperiods": [period], "query": query})[0]


def day_bounds(day):
    start = datetime.combine(day, time()).astimezone()
    return start, min(start + timedelta(days=1), datetime.now().astimezone())


def event_start(event):
    return datetime.fromisoformat(event["timestamp"]).astimezone()


def event_end(event):
    return event_start(event) + timedelta(seconds=event["duration"])


def unconfirmed_active_since():
    last = request(f"buckets/{AFK_BUCKET}/events?limit=1")
    if not last or last[0]["data"]["status"] != "not-afk":
        return None
    return event_end(last[0])


def format_duration(seconds):
    if seconds < 60:
        return f"{seconds}s"
    minutes = round(seconds / 60)
    return f"{minutes // 60}h {minutes % 60:02d}m" if minutes >= 60 else f"{minutes}m"


def usage(view, day, as_json):
    ensure_review_bucket()
    key, query = {
        "apps": ("app", apps_query),
        "sites": ("$domain", sites_query),
        "projects": ("project", projects_query),
    }[view]
    start, end = day_bounds(day)
    events = run_query(query(confirmed=True), start, end)
    active_since = unconfirmed_active_since()
    if active_since and start <= active_since < end:
        events += run_query(query(confirmed=False), active_since, end)
    if view == "projects":
        events = resolve_projects(events)

    seconds = {}
    for event in events:
        if event["data"][key]:
            seconds[event["data"][key]] = seconds.get(event["data"][key], 0) + event["duration"]
    rows = [
        {"name": name, "seconds": round(total)}
        for name, total in sorted(seconds.items(), key=lambda item: -item[1])
    ]

    if as_json:
        print(json.dumps(rows, ensure_ascii=False))
        return
    for row in rows:
        print(f"{format_duration(row['seconds']):>8}  {row['name']}")
    print(f"{format_duration(sum(row['seconds'] for row in rows)):>8}  total")


def finished_idle_periods(events):
    newest_first = sorted(events, key=event_start, reverse=True)
    return [
        event
        for _, event in zip(newest_first, newest_first[1:])
        if event["data"]["status"] == "afk" and event_end(event) - event_start(event) >= SHORTEST_REVIEWED_IDLE
    ]


def reviews():
    return {event["data"]["afk_id"]: event for event in request(f"buckets/{REVIEW_BUCKET}/events")}


def record_answer(idle, answer):
    previous = reviews().get(idle["id"])
    if previous:
        request(f"buckets/{REVIEW_BUCKET}/events/{previous['id']}", method="DELETE")
    request(
        f"buckets/{REVIEW_BUCKET}/events",
        [{
            "timestamp": idle["timestamp"],
            "duration": idle["duration"],
            "data": {"afk_id": idle["id"], "answer": answer},
        }],
    )


def idle_periods_of(day):
    start, end = day_bounds(day)
    events = request(f"buckets/{AFK_BUCKET}/events?{urllib.parse.urlencode({'start': start.isoformat(), 'end': end.isoformat()})}")
    return sorted(finished_idle_periods(events), key=event_start)


def span(idle):
    return f"{event_start(idle):%H:%M}–{event_end(idle):%H:%M}"


def idle(day, working, away, as_json):
    ensure_review_bucket()
    periods = idle_periods_of(day)
    change = working or away
    if change:
        matches = [period for period in periods if f"{event_start(period):%H:%M}" == change]
        if not matches:
            sys.exit(f"screen-time: no idle period starts at {change} on {day}; run `screen-time idle` to list them")
        record_answer(matches[0], "working" if working else "away")

    answers = reviews()
    rows = [
        {
            "start": event_start(period).isoformat(timespec="seconds"),
            "end": event_end(period).isoformat(timespec="seconds"),
            "seconds": round(period["duration"]),
            "answer": answers[period["id"]]["data"]["answer"] if period["id"] in answers else "unanswered",
        }
        for period in periods
    ]
    if as_json:
        print(json.dumps(rows))
        return
    for period, row in zip(periods, rows):
        print(f"{span(period)}  {format_duration(row['seconds']):>7}  {row['answer']}")


def screen_locked():
    result = subprocess.run(["quickshell", "ipc", "call", "lock", "state"], capture_output=True, text=True)
    return result.stdout.strip() == "true"


class IdleQuestion:
    def __init__(self, idle):
        self.period = None
        self.answer = None
        self.answered = threading.Event()
        self.process = subprocess.Popen(
            [
                "notify-send",
                "--app-name=Screen time",
                "--expire-time=0",
                "--print-id",
                "--action=yes=Yes",
                "--action=back=No, just back",
                "Are you still there?",
                f"No input since {event_start(idle):%H:%M}.",
            ],
            stdout=subprocess.PIPE,
            text=True,
        )
        self.notification_id = self.process.stdout.readline().strip()
        threading.Thread(target=self.wait, daemon=True).start()

    def wait(self):
        choice = self.process.stdout.read().strip()
        self.answer = "working" if choice == "yes" else "away"
        self.answered_at = clock.monotonic()
        self.answered.set()

    def close(self):
        subprocess.run(
            [
                "gdbus", "call", "--session",
                "--dest", "org.freedesktop.Notifications",
                "--object-path", "/org/freedesktop/Notifications",
                "--method", "org.freedesktop.Notifications.CloseNotification",
                self.notification_id,
            ],
            capture_output=True,
        )


def afk_event(event_id):
    for event in request(f"buckets/{AFK_BUCKET}/events?limit=5"):
        if event["id"] == event_id:
            return event
    return None


def watch_idle():
    ensure_review_bucket()
    handled = {event["id"] for event in finished_idle_periods(request(f"buckets/{AFK_BUCKET}/events?limit=20"))}
    questions = {}

    def close_questions(*_):
        for question in questions.values():
            question.close()
        sys.exit(0)

    signal.signal(signal.SIGTERM, close_questions)
    locked_during = set()
    while True:
        latest = request(f"buckets/{AFK_BUCKET}/events?limit=3")
        current = latest[0] if latest and latest[0]["data"]["status"] == "afk" else None
        if current and current["id"] not in handled:
            handled.add(current["id"])
            if screen_locked():
                locked_during.add(current["id"])
            else:
                questions[current["id"]] = IdleQuestion(current)
        if current and screen_locked():
            locked_during.add(current["id"])

        for period in finished_idle_periods(latest):
            question = questions.get(period["id"])
            if period["id"] in locked_during or (question and not question.period and screen_locked()):
                locked_during.discard(period["id"])
                if question:
                    questions.pop(period["id"]).close()
                record_answer(period, "locked")
            elif question and not question.period:
                question.period = period
        for idle_id, question in list(questions.items()):
            if not question.answered.is_set():
                continue
            if not question.period and clock.monotonic() - question.answered_at > 30:
                question.period = afk_event(idle_id)
            if question.period:
                questions.pop(idle_id)
                record_answer(question.period, question.answer)
        clock.sleep(WATCH_INTERVAL_SECONDS)


def main():
    parser = argparse.ArgumentParser(
        prog="screen-time",
        description="Active time per app, website or project, and idle periods, from ActivityWatch.",
    )
    commands = parser.add_subparsers(dest="command", required=True)
    for view in ["apps", "sites", "projects"]:
        command = commands.add_parser(view, help=f"active time: {view}")
        command.add_argument("--day", type=date.fromisoformat, default=date.today(), help="YYYY-MM-DD, default today")
        command.add_argument("--json", action="store_true", help="print [{name, seconds}]")
    idle_command = commands.add_parser("idle", help="list idle periods and whether they count as working")
    idle_command.add_argument("--day", type=date.fromisoformat, default=date.today(), help="YYYY-MM-DD, default today")
    idle_command.add_argument("--json", action="store_true", help="print [{start, end, seconds, answer}]")
    answer = idle_command.add_mutually_exclusive_group()
    answer.add_argument("--working", metavar="HH:MM", help="count the idle period starting at HH:MM as working")
    answer.add_argument("--away", metavar="HH:MM", help="leave the idle period starting at HH:MM out")
    commands.add_parser("watch-idle", help="ask after each idle period whether it was working time")
    args = parser.parse_args()

    if args.command in ["apps", "sites", "projects"]:
        usage(args.command, args.day, args.json)
    elif args.command == "idle":
        idle(args.day, args.working, args.away, args.json)
    else:
        watch_idle()


if __name__ == "__main__":
    main()
