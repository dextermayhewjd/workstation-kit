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
