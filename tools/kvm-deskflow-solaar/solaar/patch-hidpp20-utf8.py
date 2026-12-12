#!/usr/bin/env python3
"""
幂等补丁：修复 Solaar 1.1.20 读取含中文/多字节 UTF-8 主机名时
因按 14 字节分片单独 .decode() 导致的 UnicodeDecodeError。

用法：
  python3 solaar/patch-hidpp20-utf8.py [可选: 指定 hidpp20.py 路径]
"""

from pathlib import Path
import sys

OLD_BLOCK = """                    name = ""
                    remaining = nameLen
                    while remaining > 0:
                        name_piece = device.feature_request(SupportedFeature.HOSTS_INFO, 0x30, host, nameLen - remaining)
                        if name_piece:
                            name += name_piece[2 : 2 + min(remaining, 14)].decode()
                            remaining = max(0, remaining - 14)
                        else:
                            remaining = 0
                    host_names[host] = (bool(status), name)"""

NEW_BLOCK = """                    name_bytes = bytearray()
                    remaining = nameLen
                    while remaining > 0:
                        name_piece = device.feature_request(SupportedFeature.HOSTS_INFO, 0x30, host, nameLen - remaining)
                        if name_piece:
                            name_bytes.extend(name_piece[2 : 2 + min(remaining, 14)])
                            remaining = max(0, remaining - 14)
                        else:
                            remaining = 0
                    name = name_bytes.decode("utf-8", errors="replace")
                    host_names[host] = (bool(status), name)"""


def find_targets() -> list[Path]:
    if len(sys.argv) > 1:
        return [Path(p).expanduser().resolve() for p in sys.argv[1:]]

    candidates: list[Path] = []
    home = Path.home()
    patterns = [
        home / ".local/share/pipx/venvs/solaar/lib",
        home / ".local/lib",
    ]
    for base in patterns:
        if base.exists():
            candidates.extend(base.glob("python*/site-packages/logitech_receiver/hidpp20.py"))
    return sorted(set(candidates))


def patch_file(path: Path) -> None:
    if not path.is_file():
        print(f"[跳过] 文件不存在: {path}")
        return

    text = path.read_text(encoding="utf-8")
    if NEW_BLOCK in text:
        print(f"[已修复] 无需重复打补丁: {path}")
        return
    if OLD_BLOCK not in text:
        print(f"[跳过] 未匹配到 1.1.20 目标片段（可能版本已自带修复）: {path}")
        return

    path.write_text(text.replace(OLD_BLOCK, NEW_BLOCK, 1), encoding="utf-8")
    print(f"[成功] 已修复 UTF-8 主机名解码: {path}")


def main() -> int:
    targets = find_targets()
    if not targets:
        print("未自动找到已安装的 logitech_receiver/hidpp20.py，请手动传入路径作为参数。")
        return 1

    for target in targets:
        patch_file(target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
