# shellcheck shell=bash
# agy-mode shell hook（bash / zsh 通用），由 install.sh 写入 ~/.bashrc / ~/.zshrc。
# 作用：让日常敲的 `agy` 经过 agy-mode：api 模式下只给 agy 这个进程注入 GEMINI_API_KEY，
# Key 不会进入当前 shell 的环境变量。需要绕过时用 `command agy`。
agy() {
  if command -v agy-mode >/dev/null 2>&1; then
    command agy-mode exec -- "$@"
  else
    command agy "$@"
  fi
}
