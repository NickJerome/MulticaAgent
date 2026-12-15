#!/bin/bash
# Multica agent-node entrypoint（对齐官方自托管快速上手顺序）：
#   0. npm 全局目录指向 /data（持久化缓存 + 非 root 可写）
#   1. 尽力把 agent CLI 更新到最新版（失败回退镜像内置版本，不阻塞启动）
#   2. config set server_url / app_url（官方顺序：先配置服务器再登录）
#   3. 无登录态时用 MULTICA_PAT 登录一次（登录态存 /data，之后重启不再需要 PAT）
#   4. 切工作区（可选）→ 前台跑 daemon
set -euo pipefail

export HOME="${HOME:-/data/home}"
mkdir -p "$HOME" /data/workspaces /data/npm-global

npm config set prefix /data/npm-global
export PATH="/data/npm-global/bin:$PATH"

PROFILE=container

# ---- 服务器地址：必须由 MULTICA_SERVER_URL 注入（不做默认兜底，缺了快速失败避免连错服务器）----
: "${MULTICA_SERVER_URL:?FATAL: MULTICA_SERVER_URL env var not injected}"
APP_URL="${MULTICA_APP_URL:-$MULTICA_SERVER_URL}"
multica --profile "$PROFILE" config set server_url "$MULTICA_SERVER_URL"
multica --profile "$PROFILE" config set app_url "$APP_URL"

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

# ---- 登录 ----
# 两个坑都避掉：
# 1) `multica auth status` 未登录时也返回 exit 0，不能用退出码判断；
# 2) `config set` 会创建 config.json（只有 server_url 没有 token），
#    所以不能只看文件存在，要 grep "token" 键（omitempty：没登录时键不存在）
AUTH_CONFIG="$HOME/.multica/profiles/$PROFILE/config.json"
if ! { [ -f "$AUTH_CONFIG" ] && grep -q '"token"' "$AUTH_CONFIG"; }; then
  if [ -n "${MULTICA_PAT:-}" ]; then
    multica --profile "$PROFILE" login --token "$MULTICA_PAT"
  else
    echo "FATAL: no saved auth in $AUTH_CONFIG and no MULTICA_PAT secret injected" >&2
    exit 1
  fi
fi

# ---- 工作区：MULTICA_WORKSPACE 留空则跳过（daemon 会注册所有有权工作区）----
if [ -n "${MULTICA_WORKSPACE:-}" ]; then
  multica --profile "$PROFILE" workspace switch "$MULTICA_WORKSPACE" || true
fi

# ---- daemon：前台运行（--foreground 交给平台重启策略保活；--no-auto-update 避免在临时 FS 里自我更新）----
exec multica --profile "$PROFILE" daemon start --foreground --no-auto-update \
  --workspaces-root /data/workspaces