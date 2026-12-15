# syntax=docker/dockerfile:1
# Multica agent-node：daemon + Claude Code + OpenCode，持久化全部落在 /data
FROM node:22-bookworm-slim

# 两个 agent CLI 都装：镜像内烤一个基线版本，运行时由 entrypoint 尽力更新到最新
# （npm 全局目录指向 /data/npm-global，持久化缓存 + 非 root 可写）
RUN npm i -g @anthropic-ai/claude-code opencode-ai

RUN apt-get update \
    && apt-get install -y --no-install-recommends git curl ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd -m -s /bin/bash agent

# Multica CLI（官方安装脚本）：root 可写 /usr/local/bin，显式指定目标目录
# 注意：脚本默认就装到 /usr/local/bin，不要再 `install "$(command -v multica)" /usr/local/bin/multica`（同文件会报 exit 1）
RUN curl -fsSL https://raw.githubusercontent.com/multica-ai/multica/main/scripts/install.sh | MULTICA_BIN_DIR=/usr/local/bin bash \
    && multica version

RUN mkdir -p /data/home /data/workspaces && chown -R agent:agent /data
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

USER agent
WORKDIR /data
ENV HOME=/data/home \
    PATH=/usr/local/bin:/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin

ENTRYPOINT ["/bin/bash", "/entrypoint.sh"]