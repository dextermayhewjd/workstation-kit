#!/usr/bin/env python3
"""
Linux-side clipboard bridge server for GNOME Wayland (no extension needed).

GNOME (mutter) keeps the Wayland clipboard and the Xwayland CLIPBOARD selection
in sync in both directions. This daemon talks to the clipboard through GTK3 on
the X11 backend (Xwayland), which gives:
  - owner-change notifications (XFixes) when any app copies -> no polling
  - read/write without focus, no visible window, no flicker
  - no GNOME Shell extension, no portal permission prompt

It exposes an authenticated HTTP long-polling API on the LAN so the macOS client
(clip_bridge_mac.py) can sync text and PNG images bidirectionally.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import logging
import os
import signal
import threading
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Callable, Optional
from urllib.parse import parse_qs, urlparse

# Must be set before importing Gdk: use Xwayland so we get background clipboard access.
os.environ["GDK_BACKEND"] = "x11"
os.environ.setdefault("DISPLAY", ":0")

import gi  # noqa: E402

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk  # noqa: E402

DEFAULT_PORT = 24801
DEFAULT_MAX_BYTES = 5 * 1024 * 1024  # 5 MiB
ALLOWED_MIMES = {"text/plain", "image/png"}

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger("clip-bridge")


class ClipboardState:
    def __init__(self) -> None:
        self._cond = threading.Condition()
        self.seq = 0
        self.mime = ""
        self.b64 = ""
        self.sha256 = ""
        self.source = ""

    def update(self, mime: str, b64: str, sha256: str, source: str) -> tuple[int, bool]:
        with self._cond:
            if sha256 == self.sha256 and mime == self.mime:
                return self.seq, False
            self.seq += 1
            self.mime, self.b64, self.sha256, self.source = mime, b64, sha256, source
            self._cond.notify_all()
            return self.seq, True

    def wait_for_update(self, since: int, timeout: float) -> Optional[dict]:
        with self._cond:
            if self.seq <= since:
                self._cond.wait(timeout=timeout)
            if self.seq > since and self.b64:
                return {
                    "seq": self.seq,
                    "mime": self.mime,
                    "b64": self.b64,
                    "sha256": self.sha256,
                    "source": self.source,
                }
            return None

    def snapshot(self) -> dict:
        with self._cond:
            return {"seq": self.seq, "mime": self.mime, "sha256": self.sha256, "source": self.source}


def run_on_main(func: Callable[[], object], timeout: float = 3.0) -> object:
    """Run func on the GTK main thread and wait for its result."""
    done = threading.Event()
    box: dict = {}

    def _call() -> bool:
        try:
            box["result"] = func()
        except Exception as exc:  # pragma: no cover
            box["error"] = exc
        finally:
            done.set()
        return GLib.SOURCE_REMOVE

    GLib.idle_add(_call)
    if not done.wait(timeout):
        raise TimeoutError("GTK main loop did not respond")
    if "error" in box:
        raise box["error"]
    return box.get("result")


class XwaylandClipboard:
    """Clipboard access via GTK3 on Xwayland. All methods run on the GTK main thread."""

    def __init__(self, state: ClipboardState, max_bytes: int) -> None:
        self.state = state
        self.max_bytes = max_bytes
        self.cb = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
        self._suppress_sha: str = ""  # sha of content we wrote ourselves (echo suppression)
        self.cb.connect("owner-change", self._on_owner_change)

    # ---- local -> bridge ----
    def _on_owner_change(self, _cb, _event) -> None:
        self.cb.request_targets(self._on_targets)

    def _on_targets(self, _cb, atoms, _n=None) -> None:
        names = {a.name() for a in (atoms or [])}
        text_targets = {"UTF8_STRING", "text/plain;charset=utf-8", "text/plain", "STRING", "TEXT"}
        if names & text_targets:
            self.cb.request_text(self._on_text)
        elif "image/png" in names:
            self.cb.request_image(self._on_image)

    def _on_text(self, _cb, text: Optional[str]) -> None:
        if text:
            self._publish("text/plain", text.encode("utf-8"))

    def _on_image(self, _cb, pixbuf: Optional[GdkPixbuf.Pixbuf]) -> None:
        if pixbuf is None:
            return
        ok, buf = pixbuf.save_to_bufferv("png", [], [])
        if ok:
            self._publish("image/png", bytes(buf))

    def _publish(self, mime: str, raw: bytes) -> None:
        if not raw or len(raw) > self.max_bytes:
            return
        digest = hashlib.sha256(raw).hexdigest()
        if digest == self._suppress_sha:
            return  # our own write coming back
        seq, changed = self.state.update(mime, base64.b64encode(raw).decode("ascii"), digest, "linux")
        if changed:
            log.info("Linux -> bridge: mime=%s bytes=%d seq=%d", mime, len(raw), seq)

    # ---- remote -> local ----
    def set_content(self, mime: str, raw: bytes) -> bool:
        self._suppress_sha = hashlib.sha256(raw).hexdigest()
        if mime == "text/plain":
            self.cb.set_text(raw.decode("utf-8", "replace"), -1)
        elif mime == "image/png":
            loader = GdkPixbuf.PixbufLoader.new_with_type("png")
            loader.write(raw)
            loader.close()
            self.cb.set_image(loader.get_pixbuf())
        else:
            return False
        self.cb.store()
        return True

    def seed_current(self) -> None:
        self.cb.request_targets(self._on_targets)


def make_handler(state: ClipboardState, clip: XwaylandClipboard, token: str, max_bytes: int):
    expected_auth = f"Bearer {token}"

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt: str, *args) -> None:
            pass

        def _send_json(self, code: int, payload: dict) -> None:
            body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _authorized(self) -> bool:
            return hmac.compare_digest(self.headers.get("Authorization", ""), expected_auth)

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            if parsed.path == "/health":
                # extension_ready kept for client compatibility: clipboard backend is up
                self._send_json(HTTPStatus.OK, {"ok": True, "extension_ready": True,
                                                "backend": "xwayland-gtk3", "seq": state.snapshot()["seq"]})
                return
            if not self._authorized():
                self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "unauthorized"})
                return
            if parsed.path != "/clip":
                self._send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})
                return
            qs = parse_qs(parsed.query)
            try:
                since = int(qs.get("since", ["0"])[0])
                timeout = min(max(float(qs.get("timeout", ["25"])[0]), 0.5), 60.0)
            except ValueError:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": "invalid query"})
                return
            item = state.wait_for_update(since=since, timeout=timeout)
            if item is None:
                self.send_response(HTTPStatus.NO_CONTENT)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            self._send_json(HTTPStatus.OK, item)

        def do_POST(self) -> None:
            if not self._authorized():
                self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "unauthorized"})
                return
            if urlparse(self.path).path != "/clip":
                self._send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                length = -1
            if length <= 0 or length > int(max_bytes * 1.45) + 4096:
                self._send_json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"error": "bad payload size"})
                return
            try:
                data = json.loads(self.rfile.read(length).decode("utf-8"))
                mime = data.get("mime", "text/plain")
                b64 = data.get("b64", "")
                if mime not in ALLOWED_MIMES or not isinstance(b64, str) or not b64:
                    raise ValueError("invalid mime or b64")
                raw = base64.b64decode(b64, validate=True)
                if not raw or len(raw) > max_bytes:
                    raise ValueError("decoded data size out of range")
            except Exception as exc:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": f"bad request: {exc}"})
                return

            digest = hashlib.sha256(raw).hexdigest()
            snap = state.snapshot()
            if snap["sha256"] == digest and snap["mime"] == mime:
                self._send_json(HTTPStatus.OK, {"ok": True, "seq": snap["seq"], "dedup": True})
                return
            try:
                ok = bool(run_on_main(lambda: clip.set_content(mime, raw)))
            except Exception as exc:
                log.warning("set_content failed: %s", exc)
                ok = False
            if not ok:
                self._send_json(HTTPStatus.SERVICE_UNAVAILABLE, {"ok": False, "error": "clipboard write failed"})
                return
            seq, _ = state.update(mime, b64, digest, "remote")
            log.info("Remote -> Linux: mime=%s bytes=%d seq=%d", mime, len(raw), seq)
            self._send_json(HTTPStatus.OK, {"ok": True, "seq": seq, "sha256": digest})

    return Handler


def load_token(token_arg: Optional[str], token_file: Path) -> str:
    if token_arg:
        return token_arg.strip()
    if os.environ.get("CLIP_BRIDGE_TOKEN"):
        return os.environ["CLIP_BRIDGE_TOKEN"].strip()
    if token_file.is_file():
        return token_file.read_text(encoding="utf-8").strip()
    raise SystemExit(f"No token found. Run install-linux.sh or create {token_file}")


def main() -> None:
    parser = argparse.ArgumentParser(description="GNOME Wayland Clipboard Bridge Server (Xwayland backend)")
    parser.add_argument("--bind", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--token", default=None)
    parser.add_argument("--token-file", type=Path, default=Path.home() / ".config" / "clip-bridge" / "token")
    parser.add_argument("--max-bytes", type=int, default=DEFAULT_MAX_BYTES)
    args = parser.parse_args()

    if not Gtk.init_check(None)[0]:
        raise SystemExit(f"Cannot open X display {os.environ.get('DISPLAY')} (is Xwayland running?)")

    token = load_token(args.token, args.token_file)
    state = ClipboardState()
    clip = XwaylandClipboard(state, args.max_bytes)
    clip.seed_current()

    httpd = ThreadingHTTPServer((args.bind, args.port), make_handler(state, clip, token, args.max_bytes))
    httpd.daemon_threads = True
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    log.info("ClipBridge listening on %s:%d (backend=xwayland-gtk3, DISPLAY=%s)",
             args.bind, args.port, os.environ.get("DISPLAY"))

    def shutdown(*_a) -> None:
        log.info("Shutting down ClipBridge server...")
        threading.Thread(target=httpd.shutdown, daemon=True).start()
        Gtk.main_quit()

    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGTERM, shutdown)
    Gtk.main()
    httpd.server_close()


if __name__ == "__main__":
    main()
