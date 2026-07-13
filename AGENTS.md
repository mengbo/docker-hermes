# AGENTS.md

本文件为 AI 编码助手（opencode、Claude Code、Cursor 等）提供项目背景与协作约定。人类用户请阅读 [README.md](./README.md)。

## 项目概述

`docker-hermes` 是 [nousresearch/hermes-agent](https://hub.docker.com/r/nousresearch/hermes-agent) 官方镜像的本地 Docker 部署壳子。它**不打包 Hermes 应用本身**，只提供：

- `docker-compose.yml`：容器编排（gateway 模式 + 可选 Dashboard）
- `dot.env.example`：配置模板（镜像源、Dashboard 鉴权、API Server）
- 三个 shell 脚本 + 一个 postinst 封装：操作 `docker compose` 与容器的友好封装
- `./data`：通过卷挂载持久化 Hermes 运行时数据（`/opt/data`）

设计灵感来自 [mengbo/docker-mysql](https://github.com/mengbo/docker-mysql)，结构与风格刻意保持一致。

## 关键约束

### 镜像源
- 默认使用 DaoCloud 加速器：`m.daocloud.io/docker.io/nousresearch/hermes-agent:latest`
- 通过 `.env` 中 `HERMES_IMAGE` 与 `HERMES_IMAGE_TAG` 覆盖
- **不要**在 `docker-compose.yml` 中硬编码镜像地址，必须用变量

### 数据持久化
- 唯一数据卷：`./data:/opt/data`（容器内 `/opt/data` 由官方镜像固定）
- `./data` 已在 `.gitignore` 中，**永远不要**提交任何子目录内容
- 用户级 Hermes 配置（API Key、profile、记忆、session）由 `./hermes.setup` 在容器内写入 `./data/.env`

### Dashboard 鉴权
- 官方硬性要求：非 loopback 绑定 + 无 `DashboardAuthProvider` = 启动失败
- 项目默认配置 Basic Auth provider，**任何修改都不得移除这三项环境变量**：
  - `HERMES_DASHBOARD_BASIC_AUTH_USERNAME`
  - `HERMES_DASHBOARD_BASIC_AUTH_PASSWORD`
  - `HERMES_DASHBOARD_BASIC_AUTH_SECRET`

### API Server 默认关闭
- `8642` 端口默认**不**在 `docker-compose.yml` 中暴露
- 启用需用户手动解开 `.env` 与 `docker-compose.yml` 中的注释
- 不要主动"为了方便"默认开启，文档明确警告公网暴露风险

### 数据目录所有权
- 镜像内 `hermes` 用户默认 UID 10000
- **`docker-compose.yml` 的 `environment:` 段固定注入 `HERMES_UID=${HERMES_UID:-1000}` / `HERMES_GID=${HERMES_GID:-1000}`**——这是必要的，原因是 `docker compose up -d` 不透传宿主 shell 环境且不支持 `-e` flag
- 默认 1000:1000；用户在 `.env` 覆盖即可
- **不要**在 `docker-compose.yml` 加 `user:` 字段去指定 UID——镜像 PID 1 是 s6 `/init`，必须以 root 启动才能跑 `usermod` + `chown -R /opt/data`
- `hermes.compose` 的 `setup()` 子命令额外用 `docker compose run --rm -e HERMES_UID=... -e HERMES_GID=...` 显式注入（`run` 子命令也不透传宿主环境，但支持 `-e`）
- `update` 子命令内部也调用 `docker compose up -d`，但**不走** `up()` 函数，避免对已 chown 的目录再迁移

### Shell 脚本风格
- `hermes`、`hermes.compose`、`hermes.setup`、`hermes.postinst` 四个脚本遵循 `docker-mysql` 风格：
  - 顶部 `#!/bin/bash`（`hermes` 用 `#!/bin/sh`）
  - `case "$1" in` 分发子命令
  - 默认子命令 + 用法提示
  - 所有 shell 脚本必须可执行（已 `chmod +x`）
- 改完脚本后**检查可执行权限是否保留**，特别是 `git mv` 等操作后

## 文件职责

| 文件 | 谁改 | 说明 |
|------|------|------|
| `docker-compose.yml` | 慎改 | 镜像、端口、环境变量、资源限制；用户可能基于此改 |
| `dot.env.example` | 改 | 添加新配置项时同步更新 |
| `.gitignore` | 少改 | 新增需要忽略的产物类型时 |
| `hermes` | 少改 | 单行 `docker exec` 包装 |
| `hermes.compose` | 改 | 增删子命令时 |
| `hermes.setup` | 少改 | 透传官方 `hermes setup` 向导；实际通过 `hermes.compose setup` 运行以复用 UID 透传 |
| `hermes.postinst` | 少改 | 升级/重建后自动执行的容器内脚本封装；首跑时从 `scripts/post-install.sh` 复制 |
| `scripts/post-install.sh` | 改 | 默认示例脚本；用户首次跑时会被复制到 `./data/post-install.sh`，之后改 `./data` 那份 |
| `README.md` | 改 | 文档同步；保持与 `docker-compose.yml` 注释一致 |
| `AGENTS.md` | 改 | 架构或约定变更时 |

## 验证清单

修改后必须验证：

1. **Compose 语法**：
   ```bash
   cp dot.env.example .env
   docker compose config
   ```
   必须无报错且输出预期的服务定义。

2. **脚本语法**（如有修改）：
   ```bash
   bash -n hermes.compose
   bash -n hermes.setup
   bash -n hermes.postinst
   bash -n scripts/post-install.sh
   sh -n hermes
   ```

3. **脚本可执行权限**：
   ```bash
   ls -l hermes hermes.compose hermes.setup hermes.postinst scripts/post-install.sh
   # 期望看到 -rwxr-xr-x
   ```

4. **可选：实际拉起测试**（用户有 Docker 环境时）：
   ```bash
   ./hermes.compose up -d
   ./hermes.compose status
   ./hermes.compose logs --tail 20
   ./hermes.compose down
   ```

## 不做的事

- **不**主动添加 LICENSE 文件（参考 `docker-mysql` 风格保持无 LICENSE）
- **不**添加 CI/CD 工作流（项目无测试套件，CI 无意义）
- **不**添加 issue / PR 模板（个人小项目）
- **不**引入新依赖（如 `make`、Python 脚本等），保持"裸 shell + docker compose"最小化
- **不**在 `docker-compose.yml` 中使用过时的 `version: '3'` 字段（Compose v2 已废弃）

## 提交约定

- 提交信息中文，遵循 `type: 简短描述` 格式
- 常见 type：`feat` / `fix` / `docs` / `refactor` / `chore`
- 一次提交只做一件事

## 常见修改任务

| 任务 | 涉及文件 |
|------|----------|
| 添加新环境变量 | `dot.env.example`、`docker-compose.yml`（如有默认值）、`README.md` |
| 添加新 compose 子命令 | `hermes.compose`、`README.md` 命令表 |
| 调整升级后安装逻辑 | `scripts/post-install.sh`、`README.md` 相关章节 |
| 调整资源限制默认值 | `docker-compose.yml`、`README.md` 相关章节 |
| 切换默认镜像源 | `dot.env.example`、`README.md` 前置章节 |
| 升级官方镜像相关注意事项 | `README.md` 升级章节、`AGENTS.md` 约束 |
