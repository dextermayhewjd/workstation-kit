#!/usr/bin/env python3
"""
Linux-side clipboard bridge server for GNOME 46+ Wayland.

Bridges the local GNOME Shell extension (`clip-bridge@workstation-kit`) over
Session D-Bus to a lightweight authenticated HTTP long-polling endpoint on the
LAN so macOS (or other clients) can sync clipboard text & PNG images in real time.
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
import sys
import threading
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Optional
from urllib.parse import parse_qs, urlparse

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GLib", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

DBUS_NAME = "org.gnome.Shell"
DBUS_PATH = "/org/workstationkit/ClipBridge"
DBUS_IFACE = "org.workstationkit.ClipBridge"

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
        self.seq: int = 0
        self.mime: str = ""
        self.b64: str = ""
        self.sha256: str = ""
        self.source: str = ""

    def update(self, mime: str, b64: str, sha256: str, source: str) -> tuple[int, bool]:
        with self._cond:
            if sha256 == self.sha256 and mime == self.mime:
                return self.seq, False
            self.seq += 1
            self.mime = mime
            self.b64 = b64
            self.sha256 = sha256
            self.source = source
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
            return {
                "seq": self.seq,
                "mime": self.mime,
                "sha256": self.sha256,
                "source": self.source,
            }


class GnomeClipboardBus:
    def __init__(self, state: ClipboardState, max_bytes: int) -> None:
        self.state = state
        self.max_bytes = max_bytes
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self._sub_id = self.bus.signal_subscribe(
            DBUS_NAME,
            DBUS_IFACE,
            "Changed",
            DBUS_PATH,
            None,
            Gio.DBusSignalFlags.NONE,
            self._on_changed,
            None,
        )

    def _on_changed(
        self,
        _conn,
        _sender,
        _obj_path,
        _iface,
        _signal_name,
        params,
        _user_data,
    ) -> None:
        try:
            mime, b64 = params.unpack()
            if mime not in ALLOWED_MIMES or not b64:
                return
            raw = base64.b64decode(b64, validate=True)
            if not raw or len(raw) > self.max_bytes:
                return
            digest = hashlib.sha256(raw).hexdigest()
            seq, changed = self.state.update(mime, b64, digest, source="linux")
            if changed:
                log.info("Linux -> bridge: mime=%s bytes=%d seq=%d", mime, len(raw), seq)
        except Exception as exc:
            log.warning("Failed to handle GNOME Changed signal: %s", exc)

    def ping(self) -> bool:
        try:
            res = self.bus.call_sync(
                DBUS_NAME,
                DBUS_PATH,
                DBUS_IFACE,
                "Ping",
                None,
                GLib.VariantType("(s)"),
                Gio.DBusCallFlags.NONE,
                1000,
                None,
            )
            return res.unpack()[0] == "ok"
        except Exception:
            return False

    def seed_current(self) -> None:
        try:
            res = self.bus.call_sync(
                DBUS_NAME,
                DBUS_PATH,
                DBUS_IFACE,
                "GetCurrent",
                None,
                GLib.VariantType("(ss)"),
                Gio.DBusCallFlags.NONE,
                1500,
                None,
            )
            mime, b64 = res.unpack()
            if mime in ALLOWED_MIMES and b64:
                raw = base64.b64decode(b64, validate=True)
                if raw and len(raw) <= self.max_bytes:
                    digest = hashlib.sha256(raw).hexdigest()
                    self.state.update(mime, b64, digest, source="linux")
                    log.info("Seeded initial clipboard from GNOME: mime=%s bytes=%d", mime, len(raw))
        except Exception:
            log.info("GNOME extension not active yet (will connect automatically once loaded).")

    def set_content(self, mime: str, b64: str) -> bool:
        try:
            res = self.bus.call_sync(
                DBUS_NAME,
                DBUS_PATH,
                DBUS_IFACE,
                "SetContent",
                GLib.Variant("(ss)", (mime, b64)),
                GLib.VariantType("(b)"),
                Gio.DBusCallFlags.NONE,
                2000,
                None,
            )
            return bool(res.unpack()[0])
        except Exception as exc:
            log.warning(
                "SetContent D-Bus call failed (is GNOME extension enabled after re-login?): %s",
                exc,
            )
            return False

    def close(self) -> None:
        if self._sub_id:
            self.bus.signal_unsubscribe(self._sub_id)
            self._sub_id = 0


def make_handler(state: ClipboardState, bus: GnomeClipboardBus, token: str, max_bytes: int):
    expected_auth = f"Bearer {token}"

    class ClipBridgeHandler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt: str, *args) -> None:
            # Keep default request logs quiet; explicit logs cover state changes
            pass

        def _send_json(self, code: int, payload: dict) -> None:
            body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _authorized(self) -> bool:
            auth = self.headers.get("Authorization", "")
            return hmac.compare_digest(auth, expected_auth)

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            if parsed.path == "/health":
                snap = state.snapshot()
                self._send_json(
                    HTTPStatus.OK,
                    {
                        "ok": True,
                        "extension_ready": bus.ping(),
                        "seq": snap["seq"],
                    },
                )
                return

            if not self._authorized():
                self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "unauthorized"})
                return

            if parsed.path == "/clip":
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
                return

            self._send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            if not self._authorized():
                self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "unauthorized"})
                return

            if parsed.path != "/clip":
                self._send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})
                return

            try:
                content_len = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": "invalid content-length"})
                return

            # Allow base64 overhead (~1.37x) + JSON wrapper
            max_body = int(max_bytes * 1.45) + 4096
            if content_len <= 0 or content_len > max_body:
                self._send_json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"error": "payload too large"})
                return

            try:
                body = self.rfile.read(content_len)
                data = json.loads(body.decode("utf-8"))
                mime = data.get("mime", "text/plain")
                b64 = data.get("b64", "")
                if mime not in ALLOWED_MIMES or not isinstance(b64, str) or not b64:
                    self._send_json(HTTPStatus.BAD_REQUEST, {"error": "invalid mime or b64"})
                    return
                raw = base64.b64decode(b64, validate=True)
                if not raw or len(raw) > max_bytes:
                    self._send_json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {"error": "decoded data too large"})
                    return
            except Exception as exc:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": f"bad json/base64: {exc}"})
                return

            digest = hashlib.sha256(raw).hexdigest()
            snap = state.snapshot()
            if snap["sha256"] == digest and snap["mime"] == mime:
                self._send_json(HTTPStatus.OK, {"ok": True, "seq": snap["seq"], "sha256": digest, "dedup": True})
                return

            ok = bus.set_content(mime, b64)
            if not ok:
                self._send_json(
                    HTTPStatus.SERVICE_UNAVAILABLE,
                    {"ok": False, "error": "gnome extension unavailable (re-login required?)"},
                )
                return

            seq, _ = state.update(mime, b64, digest, source="remote")
            log.info("Remote -> Linux: mime=%s bytes=%d seq=%d", mime, len(raw), seq)
            self._send_json(HTTPStatus.OK, {"ok": True, "seq": seq, "sha256": digest})

    return ClipBridgeHandler


def load_token(token_arg: Optional[str], token_file: Path) -> str:
    if token_arg:
        return token_arg.strip()
    if os.environ.get("CLIP_BRIDGE_TOKEN"):
        return os.environ["CLIP_BRIDGE_TOKEN"].strip()
    if token_file.is_file():
        return token_file.read_text(encoding="utf-8").strip()
    raise SystemExit(
        f"No token found. Run install-linux.sh or pass --token / create {token_file}"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="GNOME Wayland Clipboard Bridge Server")
    parser.add_argument("--bind", default="0.0.0.0", help="Listen address (default: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help=f"Listen port (default: {DEFAULT_PORT})")
    parser.add_argument("--token", default=None, help="Shared bearer token")
    parser.add_argument(
        "--token-file",
        type=Path,
        default=Path.home() / ".config" / "clip-bridge" / "token",
        help="Path to bearer token file",
    )
    parser.add_argument("--max-bytes", type=int, default=DEFAULT_MAX_BYTES, help="Max clipboard payload bytes")
    args = parser.parse_args()

    token = load_token(args.token, args.token_file)
    state = ClipboardState()
    bus = GnomeClipboardBus(state, max_bytes=args.max_bytes)
    bus.seed_current()

    handler_cls = make_handler(state, bus, token, args.max_bytes)
    httpd = ThreadingHTTPServer((args.bind, args.port), handler_cls)
    httpd.daemon_threads = True

    http_thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    http_thread.start()
    log.info(
        "ClipBridge server listening on %s:%d (extension_ready=%s)",
        args.bind,
        args.port,
        bus.ping(),
    )

    loop = GLib.MainLoop()

    def shutdown(*_args) -> None:
        log.info("Shutting down ClipBridge server...")
        httpd.shutdown()
        bus.close()
        loop.quit()

    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGTERM, shutdown)

    try:
        loop.run()
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
