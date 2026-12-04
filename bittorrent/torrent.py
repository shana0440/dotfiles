import argparse
import http.cookiejar
import json
import os
from pathlib import Path
import secrets
import sys
import urllib.error
import urllib.parse
import urllib.request


def main():
    parser = argparse.ArgumentParser(prog="torrent", description="Control the local qBittorrent app; output is JSON. Start qbittorrent first.")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("status", help="Show transfer statistics")
    commands.add_parser("list", help="List torrents and their hashes")
    for name in ("info", "files", "pause", "resume", "remove"):
        command = commands.add_parser(name)
        command.add_argument("hash", help="Torrent info hash")
        if name == "remove":
            command.add_argument("--delete-data", action="store_true", help="Also delete downloaded files")
    add = commands.add_parser("add")
    add.add_argument("input", help="Magnet link or local .torrent file")
    add.add_argument("--path", help="Download directory")
    args = parser.parse_args()

    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    credentials = json.loads((config_home / "qBittorrent/agent.json").read_text())
    base = credentials["url"]
    cookies = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cookies))

    def request(endpoint, fields=None, body=None, content_type=None):
        headers = {"Referer": base + "/"}
        if fields is not None:
            body = urllib.parse.urlencode(fields).encode()
            content_type = "application/x-www-form-urlencoded"
        if content_type:
            headers["Content-Type"] = content_type
        req = urllib.request.Request(base + "/api/v2/" + endpoint, data=body, headers=headers)
        with opener.open(req, timeout=15) as response:
            return response.read().decode()

    login = request("auth/login", {"username": credentials["username"], "password": credentials["password"]})
    if login.strip() not in ("", "Ok.") or not any(cookie.name == "SID" or cookie.name.startswith("QBT_SID_") for cookie in cookies):
        raise ValueError("Authentication failed; restart qBittorrent after applying Home Manager.")

    if args.command in ("status", "list", "info", "files"):
        endpoint = {"status": "transfer/info", "list": "torrents/info", "info": "torrents/properties", "files": "torrents/files"}[args.command]
        if hasattr(args, "hash"):
            endpoint += "?" + urllib.parse.urlencode({"hash": args.hash})
        result = json.loads(request(endpoint))
    elif args.command == "add":
        fields = {"savepath": str(Path(args.path).expanduser().resolve())} if args.path else {}
        if args.input.startswith("magnet:"):
            fields["urls"] = args.input
            reply = request("torrents/add", fields)
        else:
            path = Path(args.input).expanduser()
            boundary = secrets.token_hex(16)
            parts = []
            for name, value in fields.items():
                parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
            parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="torrents"; filename="input.torrent"\r\nContent-Type: application/x-bittorrent\r\n\r\n'.encode() + path.read_bytes() + b"\r\n")
            parts.append(f"--{boundary}--\r\n".encode())
            reply = request("torrents/add", body=b"".join(parts), content_type=f"multipart/form-data; boundary={boundary}")
        result = {"ok": True, "command": "add"}
        if reply.strip() not in ("", "Ok."):
            details = json.loads(reply)
            if details.get("failure_count", 0) or not (details.get("success_count", 0) or details.get("pending_count", 0)):
                raise ValueError("qBittorrent rejected the torrent input.")
            result["data"] = details
    else:
        endpoint = {"pause": "stop", "resume": "start", "remove": "delete"}[args.command]
        fields = {"hashes": args.hash}
        if args.command == "remove":
            fields["deleteFiles"] = str(args.delete_data).lower()
        request("torrents/" + endpoint, fields)
        result = {"ok": True, "command": args.command}
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, urllib.error.URLError) as error:
        print(json.dumps({"ok": False, "error": str(error)}), file=sys.stderr)
        sys.exit(1)
