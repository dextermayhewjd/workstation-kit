#!/usr/bin/env bash
# __TOOL__ 示例脚本：幂等；--check 只读检查（退出码 0=正常）
set -euo pipefail
if [ "${1:-}" = "--check" ]; then
  echo "__TOOL__: ok"
  exit 0
fi
echo "__TOOL__: 在这里实现操作"
