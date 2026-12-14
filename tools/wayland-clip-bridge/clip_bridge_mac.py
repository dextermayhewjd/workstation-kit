#!/usr/bin/env python3
"""
macOS-side clipboard bridge client (zero third-party dependencies).

Syncs clipboard bidirectionally with Linux `clip_bridge_server.py`:
- macOS -> Linux: watches `pbpaste` (UTF-8 text) and pushes changes immediately.
- Linux -> macOS: long-polls `/clip` and writes text (`pbcopy`) or PNG images
  (`osascript` PNGf) to the macOS clipboard.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import logging
import os
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

DEFAULT_CONFIG = Path.home() / ".config" / "clip-bridge" / "mac.json"
REPO_CONFIG = Path(__file__).resolve().parent / "mac-config.json"  # 私有仓库内置配置
DEFAULT_POLL_INTERVAL = 0.25
DEFAULT_MAX_BYTES = 5 * 1024 * 1024  # 5 MiB

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger("clip-bridge-mac")


def read_mac_text() -> bytes:
    proc = subprocess.run(
        ["pbpaste"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        env={**os.environ, "LANG": "en_US.UTF-8"},
        check=False,
    )
    return proc.stdout if proc.returncode == 0 else b""


def write_mac_text(raw: bytes) -> bool:
    proc = subprocess.run(
        ["pbcopy"],
        input=raw,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        env={**os.environ, "LANG": "en_US.UTF-8"},
        check=False,
    )
    return proc.returncode == 0


def write_mac_png(raw: bytes) -> bool:
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
            tf.write(raw)
            tmp_path = tf.name
        script = f'set the clipboard to (read (POSIX file "{tmp_path}") as «class PNGf»)'
        proc = subprocess.run(
            ["osascript", "-e", script],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            check=False,
        )
        if proc.returncode != 0:
            log.warning("osascript PNG write failed: %s", proc.stderr.decode("utf-8", "ignore").strip())
            return False
        return True
    finally:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass


class MacClipBridgeClient:
    def __init__(self, server: str, token: str, poll_interval: float, max_bytes: int) -> None:
        self.server = server.rstrip("/")
        if not self.server.startswith(("http://", "https://")):
            self.server = f"http://{self.server}"
        self.token = token
        self.poll_interval = poll_interval
        self.max_bytes = max_bytes

        self._lock = threading.Lock()
        self._last_sha256: str = ""
        self._seq: int = 0
        self._stop = threading.Event()

    def _headers(self, json_body: bool = False) -> dict[str, str]:
        h = {"Authorization": f"Bearer {self.token}"}
        if json_body:
            h["Content-Type"] = "application/json; charset=utf-8"
        return h

    def _seed_initial_state(self) -> None:
        # Record local clipboard hash so startup does not overwrite Linux
        local = read_mac_text()
        if local:
            self._last_sha256 = hashlib.sha256(local).hexdigest()

        # Fetch current server seq so startup does not overwrite Mac
        try:
            req = urllib.request.Request(f"{self.server}/health", method="GET")
            with urllib.request.urlopen(req, timeout=4) as resp:
                info = json.loads(resp.read().decode("utf-8"))
                self._seq = int(info.get("seq", 0))
                log.info(
                    "Connected to %s (extension_ready=%s, seq=%d)",
                    self.server,
                    info.get("extension_ready"),
                    self._seq,
                )
        except Exception as exc:
            log.warning("Initial /health check failed (will keep retrying): %s", exc)

    def _push_to_linux(self, mime: str, raw: bytes, digest: str) -> None:
        payload = json.dumps(
            {
                "mime": mime,
                "b64": base64.b64encode(raw).decode("ascii"),
                "sha256": digest,
            }
        ).encode("utf-8")
        req = urllib.request.Request(
            f"{self.server}/clip",
            data=payload,
            headers=self._headers(json_body=True),
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                result = json.loads(resp.read().decode("utf-8"))
                with self._lock:
                    new_seq = int(result.get("seq", self._seq))
                    if new_seq > self._seq:
                        self._seq = new_seq
                if not result.get("dedup"):
                    log.info("Mac -> Linux: mime=%s bytes=%d seq=%d", mime, len(raw), self._seq)
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "ignore")
            log.warning("Push failed (HTTP %d): %s", exc.code, body)
        except Exception as exc:
            log.warning("Push failed: %s", exc)

    def _watch_mac_loop(self) -> None:
        while not self._stop.is_set():
            try:
                raw = read_mac_text()
                if raw and len(raw) <= self.max_bytes:
                    digest = hashlib.sha256(raw).hexdigest()
                    with self._lock:
                        changed = digest != self._last_sha256
                        if changed:
                            self._last_sha256 = digest
                    if changed:
                        self._push_to_linux("text/plain", raw, digest)
            except Exception as exc:
                log.warning("Mac watcher error: %s", exc)
            self._stop.wait(self.poll_interval)

    def _pull_linux_loop(self) -> None:
        backoff = 1.0
        while not self._stop.is_set():
            with self._lock:
                since = self._seq
            url = f"{self.server}/clip?since={since}&timeout=25"
            req = urllib.request.Request(url, headers=self._headers(), method="GET")
            try:
                with urllib.request.urlopen(req, timeout=32) as resp:
                    backoff = 1.0
                    if resp.status == 204:
                        continue
                    item = json.loads(resp.read().decode("utf-8"))
                    seq = int(item.get("seq", since))
                    mime = item.get("mime", "")
                    b64 = item.get("b64", "")
                    source = item.get("source", "")
                    if not b64:
                        continue

                    raw = base64.b64decode(b64)
                    digest = hashlib.sha256(raw).hexdigest()

                    with self._lock:
                        self._seq = max(self._seq, seq)
                        if source == "remote" or digest == self._last_sha256:
                            continue
                        self._last_sha256 = digest

                    if mime == "text/plain":
                        if write_mac_text(raw):
                            log.info("Linux -> Mac: mime=text/plain bytes=%d seq=%d", len(raw), seq)
                    elif mime == "image/png":
                        if write_mac_png(raw):
                            log.info("Linux -> Mac: mime=image/png bytes=%d seq=%d", len(raw), seq)
            except urllib.error.HTTPError as exc:
                if exc.code == 401:
                    log.error("Authentication failed (HTTP 401): check your token!")
                    self._stop.wait(5.0)
                else:
                    log.warning("Pull HTTP %d, retrying in %.0fs...", exc.code, backoff)
                    self._stop.wait(backoff)
                    backoff = min(backoff * 2, 10.0)
            except Exception as exc:
                log.warning("Pull connection error (%s), retrying in %.0fs...", exc, backoff)
                self._stop.wait(backoff)
                backoff = min(backoff * 2, 10.0)

    def run(self) -> None:
        self._seed_initial_state()
        t_watch = threading.Thread(target=self._watch_mac_loop, daemon=True)
        t_watch.start()
        try:
            self._pull_linux_loop()
        except KeyboardInterrupt:
            log.info("Stopping Mac clip-bridge client...")
        finally:
            self._stop.set()
            t_watch.join(timeout=2)


def load_config(args) -> tuple[str, str]:
    server = args.server or os.environ.get("CLIP_BRIDGE_SERVER")
    token = args.token or os.environ.get("CLIP_BRIDGE_TOKEN")

    for cfg_path in (args.config, REPO_CONFIG):
        if (not server or not token) and cfg_path.is_file():
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            server = server or cfg.get("server")
            token = token or cfg.get("token")

    if not server or not token:
        raise SystemExit(
            f"Missing server or token. Pass --server http://<linux-ip>:24801 --token <TOKEN>\n"
            f"Or save them to {args.config} with --save-config."
        )

    if args.save_config:
        args.config.parent.mkdir(parents=True, exist_ok=True)
        args.config.write_text(
            json.dumps({"server": server, "token": token}, indent=2) + "\n",
            encoding="utf-8",
        )
        os.chmod(args.config, 0o600)
        log.info("Saved config to %s (mode 600)", args.config)

    return server, token


def main() -> None:
    parser = argparse.ArgumentParser(description="macOS Clipboard Bridge Client")
    parser.add_argument("--server", help="Linux server URL, e.g. http://192.168.130.88:24801")
    parser.add_argument("--token", help="Shared bearer token from Linux ~/.config/clip-bridge/token")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG, help=f"Config file (default: {DEFAULT_CONFIG})")
    parser.add_argument("--save-config", action="store_true", help="Save --server and --token to config file")
    parser.add_argument("--poll-interval", type=float, default=DEFAULT_POLL_INTERVAL, help="Mac pbpaste poll interval (s)")
    parser.add_argument("--max-bytes", type=int, default=DEFAULT_MAX_BYTES, help="Max clipboard payload bytes")
    args = parser.parse_args()

    server, token = load_config(args)
    client = MacClipBridgeClient(server, token, args.poll_interval, args.max_bytes)
    client.run()


if __name__ == "__main__":
    main()
