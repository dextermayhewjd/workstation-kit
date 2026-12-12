# Workstation Kit

个人私有的跨设备工作站工具与配置集成仓库，用来沉淀平时在 **Linux（家里 / 公司）+ macOS** 之间复用的精选工具、安装脚本、配置模板与踩坑记录。

> **设计原则**：只存放轻量纯文本配置、幂等脚本与复刻指南；不存放大体积源码包，严禁提交任何 TLS 私钥、密码、Token 或设备敏感凭证。

---

## 已收录模块

| 模块目录 | 适用平台 | 用途说明 |
| :--- | :--- | :--- |
| [`tools/kvm-deskflow-solaar/`](tools/kvm-deskflow-solaar/README.md) | Linux (Ubuntu X11) + macOS | **Deskflow 软 KVM + Solaar**：用一套 HHKB Hybrid + MX Master 3S 无缝控制 Linux 主力机与 Mac，免切蓝牙、支持双向剪贴板与 `Ctrl+Shift+K` 透传，含 5GHz/Wi-Fi 省电优化与 Solaar 1.1.20 中文主机名补丁 |

---

## 快速在新机器上拉取

```bash
git clone https://github.com/dextermayhewjd/workstation-kit.git
cd workstation-kit
```

然后进入对应模块目录按其 `README.md` 执行即可，例如在公司 Linux 上复刻 Deskflow：

```bash
cd tools/kvm-deskflow-solaar
./scripts/setup-linux.sh --autostart
```

---

## 目录扩展规范（后续新增工具参考）

```text
workstation-kit/
├── README.md                     # 总索引
├── .gitignore                    # 全局敏感文件防护
└── tools/
    ├── kvm-deskflow-solaar/      # 跨设备键鼠共享（Deskflow + Solaar）
    └── <next-tool>/              # 后续工具按独立子目录存放：README.md + scripts/ + config/
```

新增任何工具时，只需在 `tools/` 下新建一个独立子目录，放好 `README.md` 和脚本/配置模板，并在上方表格补一行索引即可。
