# Solaar 蓝牙权限与 1.1.20 中文主机名崩溃

## 问题 1：`solaar show` 报 `No supported device found`
### 根因
蓝牙/USB 罗技设备对应的 `/dev/hidraw*` 默认权限为 `root:root (0600)`，未安装 Solaar udev 规则时普通用户无读写权限。

### 解决
将 `42-logitech-unify-permissions.rules`（需包含蓝牙匹配 `KERNELS == "0005:046D:*"`）复制到 `/etc/udev/rules.d/` 并立即生效：
```bash
sudo cp 42-logitech-unify-permissions.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
sudo udevadm trigger -s hidraw
```

---

## 问题 2：Solaar 1.1.20 执行 `solaar show` 报 `UnicodeDecodeError`
### 根因
已配对主机名中包含中文等多字节 UTF-8 字符（如 `dextermayhew的MacBook P`）时，Solaar 1.1.20 在 `logitech_receiver/hidpp20.py` 的 `get_host_names()` 中按 14 字节分片读取并逐片调用 `.decode()`，字符正好跨分片边界就会抛出 `unexpected end of data`。

### 解决
运行本仓库自带的幂等补丁脚本（先拼接完整 `bytearray` 再统一 UTF-8 解码）：
```bash
python3 tools/kvm-deskflow-solaar/solaar/patch-hidpp20-utf8.py
```

---

## 问题 3：`rules.yaml` 里 `change-host` 的通道编号是 0 起始
鼠标底部指示灯 1 / 2 / 3 对应 `rules.yaml` 里的 `0` / `1` / `2`：
- 通道 1（Bolt 接收器）→ `0`
- 通道 2（Mac）→ `1`
- 通道 3（家里 Linux）→ `2`
