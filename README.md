# MulticaAgent

把 Multica 守护进程 + Claude Code + OpenCode 打包成单个容器镜像，部署到任意支持自定义镜像的平台（如 LeaFlow），作为 Multica 的一台「机器」（agent-node）。

- **容器 = 一台机器**：daemon 跑在里面，注册成 Multica 的一台 machine
- **容器内 CLI = 运行时**：daemon 启动时自动探测 PATH 里的 claude / opencode
- **智能体 = 配置层**：运行时上线后在 Multica UI 里创建

## 镜像构建

推送 `main` 分支自动触发 GitHub Actions 构建，产出：

```
ghcr.io/nickjerome/multicaagent:latest
ghcr.io/nickjerome/multicaagent:<commit-sha>
```

每周一 03:23 也会定时重建（刷新基线版本）。

> Forgejo 镜像仓库（git.akagiyui.com）同步构建 `git.akagiyui.com/wangjerome/multicaagent:latest`，作为备用。
>
> ⚠️ GHCR 包默认私有：首次构建成功后到仓库 Settings → Packages 把可见性改为 Public（LeaFlow 拉取免凭据）；保持私有的话需要在 LeaFlow 的 Vault 里配 GHCR 凭据。

## 版本新鲜度

镜像里烤的是构建时的基线版本；**容器每次启动时** entrypoint 会尽力 `npm i -g <pkg>@latest`
（npm 全局目录在持久盘 `/data/npm-global`），网络失败自动回退内置版本，不阻塞启动。
所以：重启/重新部署 = 最新。

## 部署（LeaFlow 表单）

| 表单项 | 值 |
|---|---|
| 容器镜像 | `ghcr.io/nickjerome/multicaagent:latest` |
| 计算规格 | Small (1C/1G) 起 |
| 容器监听端口 | `0`（后台任务模式，daemon 纯出站） |
| 默认访问域名 | 关 |
| 持久化云盘 | 挂载到 `/data`（必需：daemon 身份、登录态、工作区全在这） |
| 启动命令/参数 | 留空（走镜像 ENTRYPOINT） |
| 重启策略 | 失败时重启 |
| 进程退出后 | 保留实例 |
| 健康检查 | 全关 |

### 环境变量

| 变量 | 说明 |
|---|---|
| `MULTICA_SERVER_URL` | Multica 后端 API 地址 |
| `MULTICA_WORKSPACE` | 工作区 slug（可留空，注册所有有权工作区） |

### Vault 机密

| 机密 | 说明 |
|---|---|
| `MULTICA_PAT` | Multica 个人访问令牌（实例 `settings?tab=tokens` 生成）。首启登录用一次，之后存 `/data` |
| agent 认证 | 如 `ANTHROPIC_API_KEY` 等，按所用 CLI 需要 |

## 本地构建

```bash
docker build -t ghcr.io/nickjerome/multicaagent:local .
```