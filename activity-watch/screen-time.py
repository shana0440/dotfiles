import argparse
import json
import os
import socket
import sys
import urllib.error
import urllib.request
from datetime import date, datetime, time, timedelta

SERVER = os.environ.get("ACTIVITYWATCH_URL", "http://127.0.0.1:5600")
BROWSER_APPS = os.environ.get("SCREEN_TIME_BROWSER_APPS", "zen-beta").split(",")


def active_window_query(host, confirmed):
    windows = f'flood(query_bucket("aw-watcher-window_{host}"))'
    if not confirmed:
        return [f"windows = {windows};"]
    return [
        f'afk = filter_keyvals(flood(query_bucket("aw-watcher-afk_{host}")), "status", ["not-afk"]);',
        f"windows = filter_period_intersect({windows}, afk);",
    ]


def apps_query(host, confirmed):
    return active_window_query(host, confirmed) + [
        'RETURN = sort_by_duration(merge_events_by_keys(windows, ["app"]));',
    ]


def web_buckets_query():
    buckets = [bucket for bucket in request("buckets/") if bucket.startswith("aw-watcher-web")]
    return "concat(" + ", ".join(f'flood(query_bucket("{bucket}"))' for bucket in buckets) + ")"


def sites_query(host, confirmed):
    return active_window_query(host, confirmed) + [
        f"browser = filter_keyvals(windows, \"app\", {json.dumps(BROWSER_APPS)});",
        f"web = split_url_events(filter_period_intersect({web_buckets_query()}, browser));",
        'RETURN = sort_by_duration(merge_events_by_keys(web, ["$domain"]));',
    ]


def request(path, body=None):
    request = urllib.request.Request(
        f"{SERVER}/api/0/{path}",
        data=body and json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(request) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        sys.exit(f"screen-time: {error.read().decode() or error}")
    except urllib.error.URLError as error:
        sys.exit(f"screen-time: cannot reach ActivityWatch at {SERVER}: {error.reason}")


def run_query(query, start, end):
    period = f"{start.isoformat()}/{end.isoformat()}"
    return request("query/", {"timeperiods": [period], "query": query})[0]


def unconfirmed_active_since(host):
    last = request(f"buckets/aw-watcher-afk_{host}/events?limit=1")
    if not last or last[0]["data"]["status"] != "not-afk":
        return None
    return datetime.fromisoformat(last[0]["timestamp"]) + timedelta(seconds=last[0]["duration"])


def format_duration(seconds):
    if seconds < 60:
        return f"{seconds}s"
    minutes = round(seconds / 60)
    return f"{minutes // 60}h {minutes % 60:02d}m" if minutes >= 60 else f"{minutes}m"


def main():
    parser = argparse.ArgumentParser(
        prog="screen-time",
        description="Active time per app or per website for one day, from ActivityWatch.",
    )
    parser.add_argument("view", choices=["apps", "sites"])
    parser.add_argument("--day", type=date.fromisoformat, default=date.today(), help="YYYY-MM-DD, default today")
    parser.add_argument("--json", action="store_true", help="print [{name, seconds}]")
    args = parser.parse_args()

    host = socket.gethostname()
    key = "app" if args.view == "apps" else "$domain"
    query = apps_query if args.view == "apps" else sites_query
    start = datetime.combine(args.day, time()).astimezone()
    end = min(start + timedelta(days=1), datetime.now().astimezone())
    events = run_query(query(host, confirmed=True), start, end)
    active_since = unconfirmed_active_since(host)
    if active_since and start <= active_since < end:
        events += run_query(query(host, confirmed=False), active_since, end)

    seconds = {}
    for event in events:
        if event["data"][key]:
            seconds[event["data"][key]] = seconds.get(event["data"][key], 0) + event["duration"]
    rows = [
        {"name": name, "seconds": round(total)}
        for name, total in sorted(seconds.items(), key=lambda item: -item[1])
    ]

    if args.json:
        print(json.dumps(rows, ensure_ascii=False))
        return
    for row in rows:
        print(f"{format_duration(row['seconds']):>8}  {row['name']}")
    print(f"{format_duration(sum(row['seconds'] for row in rows)):>8}  total")


main()
