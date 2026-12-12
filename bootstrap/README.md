# 新机装机清单（Bootstrap）

用于快速在新 Mac 或新 Ubuntu 工作站上恢复高频基础环境。

## macOS（Homebrew）

### 导出当前 Mac 的软件清单（在现有 Mac 上运行）
```bash
brew bundle dump --force --file=bootstrap/Brewfile
```

### 在新 Mac 上一键恢复
```bash
brew bundle --file=bootstrap/Brewfile
```

> 注：如果从 GitHub Releases 手动下载的 `.dmg`（如 Deskflow）提示“已损坏”，执行 `xattr -c /Applications/<AppName>.app` 即可解除隔离属性。

## Ubuntu（桌面主力机）

当前已脚本化的桌面基础依赖集中在各模块脚本中（例如 [`tools/kvm-deskflow-solaar/scripts/setup-linux.sh`](../tools/kvm-deskflow-solaar/scripts/setup-linux.sh) 已自动处理 Flatpak / Flathub / Deskflow / UFW / 可选 pipx & Solaar）。

后续如有通用的终端/开发包清单（如 `ripgrep`、`tmux`、`fzf`、`gh`），可直接在本目录补充 `ubuntu-packages.txt` 与安装脚本。
