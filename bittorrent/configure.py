import base64
import configparser
import hashlib
import json
import os
from pathlib import Path
import secrets
import sys

config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
config_dir = config_home / "qBittorrent"
config_dir.mkdir(parents=True, exist_ok=True)
credentials_path = config_dir / "agent.json"
if credentials_path.exists():
    credentials = json.loads(credentials_path.read_text())
else:
    credentials = {"url": "http://127.0.0.1:8087", "username": "agent", "password": secrets.token_urlsafe(32)}
    fd = os.open(credentials_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as stream:
        json.dump(credentials, stream)
credentials_path.chmod(0o600)

path = config_dir / "qBittorrent.conf"
config = configparser.RawConfigParser()
config.optionxform = str
config.read(path)
if not config.has_section("Preferences"):
    config.add_section("Preferences")
salt = secrets.token_bytes(16)
key = hashlib.pbkdf2_hmac("sha512", credentials["password"].encode(), salt, 100000)
secret = base64.b64encode(salt).decode() + ":" + base64.b64encode(key).decode()
settings = {
    "General\\UseCustomUITheme": "true",
    "General\\CustomUIThemePath": sys.argv[1],
    "WebUI\\Enabled": "true",
    "WebUI\\Address": "127.0.0.1",
    "WebUI\\Port": "8087",
    "WebUI\\Username": credentials["username"],
    "WebUI\\Password_PBKDF2": f"@ByteArray({secret})",
    "WebUI\\LocalHostAuth": "true",
    "WebUI\\AuthSubnetWhitelistEnabled": "false",
    "WebUI\\UseUPnP": "false",
    "WebUI\\CSRFProtection": "true",
    "WebUI\\HostHeaderValidation": "true",
    "WebUI\\ServerDomains": "127.0.0.1;localhost",
}
for name, value in settings.items():
    config.set("Preferences", name, value)
with path.open("w") as stream:
    config.write(stream, space_around_delimiters=False)
