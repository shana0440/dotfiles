from kittens.tui.handler import result_handler
from kitty.boss import Boss
from kitty.clipboard import Clipboard


def main(args: list[str]) -> None:
    pass


def clipboard_holds_only_image() -> bool:
    types = Clipboard().get_available_mime_types_for_paste()
    has_image = any(t.startswith("image/") for t in types)
    has_text = any(t.startswith("text/plain") or t in ("UTF8_STRING", "STRING", "TEXT") for t in types)
    return has_image and not has_text


@result_handler(no_ui=True)
def handle_result(args: list[str], answer: str, target_window_id: int, boss: Boss) -> None:
    window = boss.window_id_map.get(target_window_id)
    if window is None:
        return
    if clipboard_holds_only_image():
        window.send_key("ctrl+v")
    else:
        boss.paste_from_clipboard()
