#!/bin/bash
# Multica agent-node entrypoint：
#   1. 尽力把 agent CLI 更新到最新版（npm 全局目录在 /data，持久化缓存；失败回退镜像内置版本，不阻塞启动）
#   2. 首启登录（MULTICA_PAT 机密注入；登录态存 /data/home/.multica，之后重启不再需要 PAT）
#   3. 切工作区（可选）→ 前台跑 daemon
set -euo pipefail

export HOME="${HOME:-/data/home}"
mkdir -p "$HOME" /data/workspaces /data/npm-global

# npm 全局目录放 /data：跨容器重建复用已装版本，且非 root 可写
npm config set prefix /data/npm-global
export PATH="/data/npm-global/bin:$PATH"

PROFILE=container

# ---- agent CLI 最佳努力更新（容器每次启动都拉最新；网络失败就用缓存/内置版本）----
update_pkg() {
  local pkg="$1" bin="$2" ver
  if timeout 180 npm i -g "${pkg}@latest" >/dev/null 2>&1; then
    ver=$("$bin" --version 2>/dev/null | head -1) || ver="unknown"
    echo "[entrypoint] $pkg updated -> $ver"
  else
    echo "[entrypoint] WARN: $pkg update failed; using cached/baked version"
  fi
}
update_pkg @anthropic-ai/claude-code claude
update_pkg opencode-ai opencode

# ---- 登录：登录态文件不存在时用 MULTICA_PAT 登录一次 ----
# 注意：不能用 `multica auth status` 的退出码判断——未登录时它也返回 0（只打印提示），
# 必须直接检查 profile 配置文件是否存在
AUTH_CONFIG="$HOME/.multica/profiles/$PROFILE/config.json"
if [ ! -f "$AUTH_CONFIG" ]; then
  if [ -n "${MULTICA_PAT:-}" ]; then
    printf '%s' "$MULTICA_PAT" | multica --profile "$PROFILE" login --token
  else
    echo "FATAL: no saved auth ($AUTH_CONFIG) and no MULTICA_PAT secret injected" >&2
    exit 1
  fi
fi

# ---- 工作区：MULTICA_WORKSPACE 留空则跳过（daemon 会注册所有有权工作区）----
if [ -n "${MULTICA_WORKSPACE:-}" ]; then
  multica --profile "$PROFILE" workspace switch "$MULTICA_WORKSPACE" || true
fi

# ---- daemon：前台运行，交给平台重启策略保活 ----
exec multica --profile "$PROFILE" daemon start --foreground --no-auto-update \
  --workspaces-root /data/workspaces