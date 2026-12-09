import argparse
import hashlib
import os
from pathlib import Path
import re
import sys
import tempfile
from urllib.parse import unquote, urlsplit


def main():
    parser = argparse.ArgumentParser(description="Print cached image URIs, then refresh the copy from a local path or mounted share.")
    parser.add_argument("source", help="Local path or file URI, including files on mounted shares")
    args = parser.parse_args()
    uri = urlsplit(args.source)
    if uri.scheme and (uri.scheme != "file" or uri.netloc not in ("", "localhost")):
        parser.error("expected a local path or file URI")
    source = Path(unquote(uri.path) if uri.scheme else args.source).expanduser()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "quickshell/images"
    cache.mkdir(parents=True, exist_ok=True)
    sources = cache / "sources"
    sources.mkdir(exist_ok=True)
    index = sources / hashlib.sha256(os.fsencode(source.absolute())).hexdigest()
    previous = ""
    try:
        previous = index.read_text().strip()
    except (FileNotFoundError, UnicodeError):
        pass
    if re.fullmatch(r"[0-9a-f]{64}", previous) and (cache / previous).is_file():
        print((cache / previous).as_uri(), flush=True)
    else:
        previous = ""
    temporary = None
    try:
        digest = hashlib.sha256()
        with source.open("rb") as image, tempfile.NamedTemporaryFile(dir=cache, delete=False) as output:
            temporary = Path(output.name)
            while chunk := image.read(1024 * 1024):
                digest.update(chunk)
                output.write(chunk)
        fingerprint = digest.hexdigest()
        destination = cache / fingerprint
        temporary.replace(destination)
        with tempfile.NamedTemporaryFile(mode="w", dir=sources, delete=False) as output:
            temporary = Path(output.name)
            output.write(fingerprint)
        temporary.replace(index)
        if fingerprint != previous:
            print(destination.as_uri(), flush=True)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        print(f"Could not cache image: {error}", file=sys.stderr)
        sys.exit(1)
