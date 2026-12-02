#!@python@
import errno
import os
from pathlib import Path
import pty
import random
import re
import selectors
import signal
import subprocess
import sys
import termios
import tty


class KittyGraphics:
    complete = re.compile(rb"\x1b_G[^\x1b]*\x1b\\")
    partial = re.compile(rb"(?:\x1b_G[^\x1b]*\x1b?|\x1b_|\x1b)\Z")

    placement_keys = {b"i", b"p", b"x", b"y", b"w", b"h", b"X", b"Y", b"c", b"r", b"C", b"U", b"z", b"P", b"Q", b"H", b"V"}

    def __init__(self):
        self.pending = b""
        self.placement = None
        self.images = set()

    @staticmethod
    def tmux(command):
        return b"\x1bPtmux;" + command.replace(b"\x1b", b"\x1b\x1b") + b"\x1b\\"

    @staticmethod
    def place(command):
        repaint_cell_under_image = b"\x1b7\x1b[0mx\x1b8\x1b7\x1b[0m \x1b8"
        return b"\x1b[X" + KittyGraphics.tmux(command + repaint_cell_under_image)

    def wrap(self, match):
        body = match[0][3:-2]
        controls, separator, payload = body.partition(b";")
        controls = controls.split(b",")
        image = next((c for c in controls if c.startswith(b"i=")), None)
        if image is None and (b"a=T" in controls or b"a=t" in controls):
            image = b"i=%d" % random.randint(1, 2**31 - 1)
            controls.append(image)
        if b"a=d" in controls and (b"d=a" in controls or b"d=A" in controls):
            return self.delete_images(uppercase=b"d=A" in controls)
        if b"a=d" in controls and b"d=I" in controls:
            self.images.discard(image)
        if image is not None and b"a=d" not in controls:
            self.images.add(image)
        if b"a=p" in controls:
            return self.place(match[0])
        if b"a=T" in controls:
            self.placement = [c for c in controls if c.split(b"=", 1)[0] in self.placement_keys]
            controls = [b"a=t" if c == b"a=T" else c for c in controls]
        upload = self.tmux(b"\x1b_G" + b",".join(controls) + separator + payload + b"\x1b\\")
        if self.placement is None or b"m=1" in controls:
            return upload
        placement, self.placement = self.placement, None
        return upload + self.place(b"\x1b_Ga=p,q=2," + b",".join(placement) + b"\x1b\\")

    def delete_images(self, uppercase):
        mode = b"d=I" if uppercase else b"d=i"
        deletions = b"".join(self.tmux(b"\x1b_Ga=d," + mode + b"," + image + b",q=2\x1b\\") for image in self.images)
        if uppercase:
            self.images.clear()
        return deletions

    def passthrough(self, chunk):
        data = self.complete.sub(self.wrap, self.pending + chunk)
        partial = self.partial.search(data)
        self.pending = partial[0] if partial else b""
        return data[:partial.start()] if partial else data


def in_kitty_tmux():
    pane = os.getenv("TMUX_PANE")
    if not pane or not os.getenv("TMUX") or not all(os.isatty(fd) for fd in (0, 1, 2)):
        return False
    try:
        client = subprocess.run(
            ["tmux", "display-message", "-p", "-t", pane, "#{client_termname} #{allow-passthrough}"],
            capture_output=True,
        )
    except FileNotFoundError:
        return False
    return client.stdout.split() in ([b"xterm-kitty", b"on"], [b"xterm-kitty", b"all"])


def use_kitty_passthrough(args):
    noninteractive = {"-p", "--print", "--mode", "--acp", "--mcp", "--export"}
    options = {arg.partition("=")[0] for arg in args}
    protocol = os.getenv("PI_IMAGE_PROTOCOL", "auto").lower()
    return not options & noninteractive and protocol in ("auto", "kitty") and in_kitty_tmux()


def write_all(fd, data):
    while data:
        data = data[os.write(fd, data):]


def relay(master, graphics):
    with selectors.DefaultSelector() as events:
        events.register(0, selectors.EVENT_READ)
        events.register(master, selectors.EVENT_READ)
        while True:
            for key, _ in events.select():
                try:
                    data = os.read(key.fd, 65536)
                except OSError as error:
                    if key.fd != master or error.errno != errno.EIO:
                        raise
                    data = b""
                if not data:
                    write_all(1, graphics.pending)
                    return
                if key.fd == master:
                    write_all(1, graphics.passthrough(data))
                else:
                    write_all(master, data)


def terminate(signum, _frame):
    raise SystemExit(128 + signum)


def main():
    pi = Path(__file__).resolve().parent.parent / "lib/pi-bolt/pi"
    argv = [str(pi), *sys.argv[1:]]
    if not use_kitty_passthrough(sys.argv[1:]):
        os.execv(pi, argv)

    graphics = KittyGraphics()
    saved = termios.tcgetattr(0)
    size = termios.tcgetwinsize(0)
    pid, master = pty.fork()
    if pid == 0:
        termios.tcsetwinsize(0, size)
        os.environ["PI_IMAGE_PROTOCOL"] = "kitty"
        os.execv(pi, argv)

    signal.signal(signal.SIGWINCH, lambda *_: termios.tcsetwinsize(master, termios.tcgetwinsize(0)))
    signal.signal(signal.SIGTERM, terminate)
    try:
        tty.setraw(0, termios.TCSANOW)
        relay(master, graphics)
    finally:
        write_all(1, graphics.delete_images(uppercase=True))
        termios.tcsetattr(0, termios.TCSADRAIN, saved)
        os.close(master)
    status = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
    sys.exit(128 - status if status < 0 else status)


if __name__ == "__main__":
    main()
