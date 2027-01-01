# GNOME Wayland 本地离线语音输入（Handy · 纯 CPU）踩坑备忘

适用于在 **Ubuntu GNOME Wayland** 且**无独立 GPU 或老旧显卡**的 Linux 主机上部署 [Handy](https://github.com/cjpais/Handy) 离线语音输入（配套工具见 [`tools/voice-handy-wayland/`](../tools/voice-handy-wayland/README.md)）。

---

## 1. 在 Handy 界面改了快捷键却完全没反应

- **现象**：在 Handy 设置界面把转写快捷键改成 `Ctrl+Shift+K` 后，按 `Ctrl+Shift+K` 毫无响应，`handy.log` 没有任何 `TranscribeAction::start` 记录。
- **根因**：Wayland 下应用无法直接抓全局快捷键，Handy 配置中 `keyboard_implementation` 为 `"none"`，启动日志明确提示：
  `Built-in keyboard shortcuts disabled; use CLI flags or signals`
  真正触发 Handy 的是 **GNOME 自定义快捷键**（执行 `handy --toggle-transcription`）。
- **额外坑点（Mutter 不认 `<Primary>`）**：用 GTK `accelerator_name` 序列化 `Ctrl` 会得到 `<Primary><Shift>k`，但 `libmutter` 快捷键解析只认 `<Control>` / `<Shift>`，写 `<Primary>` 会静默不触发。
- **解法**：始终通过 `wk run voice.setup`（或 `setup.sh --binding '<Control><Shift>k'`）同步更新 GNOME 快捷键、Handy 显示项与浮窗提示。

---

## 2. 语音转换时光标从输入框「跳空」，只能手动再粘贴

- **现象**：按下快捷键说话后，转写结束字没有直接上屏，输入框光标弹掉；手动点回输入框按 `Ctrl+V` 又能贴出识别结果。
- **主因（Handy 原生浮窗抢焦点）**：
  - GNOME Mutter 不支持 `wlr-layer-shell`，Handy 启动时日志会报：
    `It appears your Wayland compositor does not support the Layer Shell protocol` → `GTK layer shell not available, falling back to regular window`。
  - 如果 `settings_store.json` 中 `overlay_style` 被切成了 `"live"` 或 `"minimal"`（而非 `"none"`），进入录音/转写时会弹出普通 Wayland 窗口，GNOME 直接把焦点从当前输入框切走，`ydotool` 的 `Shift+Insert` 就会打空。
  - **解法**：保持 `overlay_style: "none"`（运行 `wk run voice.guard-fix` 一键修复并重启），状态提示完全交由 XWayland 零焦点浮窗 [`handy-overlay.js`](../tools/voice-handy-wayland/handy-overlay.js)（`Gtk.WindowType.POPUP` + `set_accept_focus(false)` + 鼠标穿透）。
- **次因（GNOME Wayland 下 `wl-copy` / `wl-paste` 瞬时焦点闪烁）**：
  - GNOME 同样不支持 `wlr-data-control`，`wl-clipboard` 读写剪贴板时会短暂创建不可见 1×1 顶层窗口抢一次 seat 焦点（`journalctl` 中可见 `gnome-shell: meta_window_set_stack_position_no_sync: assertion 'window->stack_position >= 0' failed`）。
  - 多数桌面程序不受影响；若部分浏览器 / Electron 输入框对 `blur` 敏感，可把 `paste_delay_ms` 从 `60` 适当调大（如 `120`），并将 `clipboard_handling` 设为 `dont_modify` 以减少额外一次 `wl-copy`。

---

## 3. 连续触发后「能转写进 history.db，但彻底不粘贴」

- **现象**：`history.db` 有新记录、能听见提示音，但没有任何内容上屏；`handy.log` 停在 `Saved history entry`，既没有 `handy_app_lib::clipboard` 日志也没有 `tray apply: icon=resources/handy.png`。
- **常见诱因**：上一次粘贴后的 500ms 剪贴板恢复尚未结束的同一秒就再次触发录音，导致旧进程粘贴管线卡住。
- **解法**：运行 `wk run voice.restart` 重启 Handy 与浮窗即可恢复。

---

## 4. 无独显 / 旧显卡（如 GT 730 NVK）Vulkan 推理失败

- **报错指纹**：
  ```text
  ggml_vulkan: compute pipeline creation failed for im2col_f32: vk::Device::createComputePipeline: ErrorUnknown
  Transcription GPU marked unavailable: transcription backend failed (backend error: run: backend error (status 8))
  ```
- **结论与解法**：老旧显卡不必折腾 Vulkan；将 `transcribe_accelerator` 锁定为 `"cpu"` 并选用 `cohere-transcribe-2.0-Q8_0.gguf`（i7-12700 纯 CPU 实测 **~0.3s 出字，6x–11x 实时速度**）。

---

## 5. `ydotoold` 报 `Permission denied` 无法自动粘贴

- **报错指纹**：`failed to open uinput device: Permission denied`。
- **解法**：
  ```bash
  sudo usermod -aG input "$USER"
  # 注销重新登录后：
  systemctl --user enable --now ydotool.service
  ```

---

## 6. 与 `clip-bridge` 及 Deskflow 共存时的注意点

- **跨机剪贴板隔离**：如果本机同时运行 `clip-bridge` / `clip-bridge-client`，且 Handy 的 `clipboard_handling` 为 `"copy_to_clipboard"`，每次语音转写都会把结果广播到其他机器的剪贴板；如不希望污染跨机剪贴板，运行 `setup.sh --clipboard dont_modify`。
- **跨机快捷键冲突**：若本机作为 Deskflow Client 接收主机键鼠且主机端同样用 `Ctrl+Shift+K`（如豆包输入法），建议给其中一端错开快捷键（例如副机 `setup.sh --binding '<Control><Alt>space'`）。
