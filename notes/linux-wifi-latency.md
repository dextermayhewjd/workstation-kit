# Ubuntu Wi-Fi 省电与 2.4GHz 导致软 KVM 延迟尖峰

## 症状
Deskflow（或 SSH/局域网投屏）鼠标光标发黏、偶尔卡顿半拍。

实测 ping Mac：
- 优化前（2.4GHz 拥挤信道 + 默认省电开）：平均 `12.26 ms`，最大尖峰 **`57.92 ms`**，抖动 `15.34 ms`
- 优化后（5GHz 频段 + 关闭省电）：平均 **`4.02 ms`**，最大 **`4.57 ms`**，抖动 **`0.24 ms`**

## 根因
1. Ubuntu 默认在 `/etc/NetworkManager/conf.d/default-wifi-powersave-on.conf` 中设置 `wifi.powersave = 3`（开启 Wi-Fi 省电休眠），无线网卡反复休眠唤醒会产生 30~60ms 尖峰。
2. 2.4GHz 频段与周边路由器同信道干扰严重，且 Linux ↔ 路由器 ↔ Mac 为 Wi-Fi 双跳。

## 解决命令
```bash
# 1. 查看周边 Wi-Fi 频段与信道拥挤度
nmcli -f IN-USE,SSID,CHAN,FREQ,RATE,SIGNAL dev wifi list --rescan no

# 2. 为 5GHz Wi-Fi 关闭省电（2 = disable）并提高自动连接优先级
nmcli connection modify "<5GHz-WiFi名>" 802-11-wireless.powersave 2 connection.autoconnect-priority 10
nmcli connection up "<5GHz-WiFi名>"

# 3. 验证延迟与抖动
ping -c 10 -i 0.2 dextermayhewdeMacBook-Pro.local
```

> 同步检查 Mac 端右上角 Wi-Fi，确保 Mac 也连在同一个 5GHz 频段上。若条件允许插网线（哪怕只给 Linux 插网线），延迟可进一步降到 `< 2ms`。

## 场景：Linux 有线 + Mac Wi-Fi（家里现状）
Linux 插网线后，尖峰只剩 Mac 的 Wi-Fi 这一跳。实测（Linux 有线）：持续 ping 平均 `2.7 ms`、最大 `4.7 ms`、丢包 0；但 Mac 空闲后首次 ping 曾出现平均 `58 ms`、最大 `169 ms`，原因是 **Mac 网卡空闲休眠，唤醒产生尖峰**，持续有流量后消失。此时 Linux 端 `--wifi` 参数无关紧要。

消除尖峰（在 Mac 端处理）：
1. Mac 连 **5GHz** 频段（避免 2.4GHz 拥挤）。
2. 使用 Deskflow 期间防止休眠/降功耗：
   ```bash
   caffeinate -i -s &        # 使用期间不进入空闲休眠（-s 仅接电源时有效）
   ```
   并在 系统设置 → 电池：关闭「低电量模式」，将「唤醒以供网络访问」设为开启。
3. 保活（可选）：在 Linux 上后台持续低频 ping Mac，避免网卡进入省电：
   ```bash
   ping -i 1 dextermayhewdeMacBook-Pro.local > /dev/null &
   ```
4. 给 Mac 在路由器上做 DHCP 保留，Deskflow 客户端直接填固定 IP，避免 `.local`(mDNS) 解析抖动。
5. 终极方案：Mac 也用有线（USB-C 网卡/扩展坞），Wi-Fi 这一跳彻底消失。
