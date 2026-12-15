# AGENTS.md

本文件为 AI 编码助手（opencode、Claude Code、Cursor 等）提供项目背景与协作约定。人类用户请阅读 [README.md](./README.md)。

## 文档职责分工（AI 必读）

- **README.md = 用户操作手册**（见其章节顺序）。**AI 改业务逻辑/约定前先 `grep` README.md**，避免与用户文档不一致。
- **AGENTS.md = AI 协作约定**（本文件）：架构约束、红黑榜、`.env` 保护、验证清单、常见任务索引。**与 README 重复的内容不写这里**。
- **遇到不确定的领域**，先 `grep` README.md 与本文件交叉印证；两文件冲突时 README 优先（它是用户面对的），但 AGENTS.md 要立刻同步修订。

## `.env` 处理规则（高频踩坑）

**核心原则：** 项目根目录 `.env` 是用户私有，AI 助手**永远不要主动写它**——但**字段集要尽量与 `dot.env.example` 保持同步**。

**两个 `.env` 的分工（不要混）：**
- **项目根目录 `.env`**：Docker Compose 读取，负责镜像、端口、`HERMES_DASHBOARD_BASIC_AUTH_*` 等容器环境变量。
- `data/.env`（容器内 `/opt/data/.env`）：Hermes 运行时 home 的 `.env`，负责 API Key、平台凭据等。
- Hermes 以 `override=True` 加载 `data/.env`，**同名变量会覆盖**项目根目录 `.env` 经 `docker-compose.yml` 注入的值。因此 `HERMES_DASHBOARD_BASIC_AUTH_*` 只放在项目根目录 `.env`，**禁止**在 `data/.env` 重复设置。

**绝不可做的破坏性操作：**
- `cp dot.env.example .env` 覆盖已有项目根目录 `.env`（一旦存在就是用户私有配置，任何覆盖都是数据丢失）
- `rm -f .env`（即便只是"清理测试文件"）
- README / AGENTS.md / 帮助脚本里**禁止**写"先 `rm .env` 再 `cp dot.env.example .env`"这种破坏性建议

**验证/调试流程：**
1. 跑任何 compose 命令（`config` / `up -d` / `up`）**前先 `test -f .env`**
2. 项目根目录 `.env` 不存在 → **退出**，提示用户 `cp dot.env.example .env`，**不要**自动生成
3. 项目根目录 `.env` 存在 → 正常使用，不要再覆盖

**改 `dot.env.example` 时的项目根目录 `.env` 同步规则（先 `diff dot.env.example .env || true` 看影响）：**

| 场景 | 处理 |
|------|------|
| `dot.env.example` 新增键，项目根目录 `.env` 没有 | **不要**自动追加；把新键列给用户，让用户决定是否填 |
| `dot.env.example` 删除键 | 从项目根目录 `.env` 中同步删除对应行（含注释行），保持字段集一致 |
| `dot.env.example` 改值/改名 | 列给用户，**不**自动改项目根目录 `.env` |
| 敏感字段（`HERMES_DASHBOARD_BASIC_AUTH_*` / `API_SERVER_KEY` 等） | 项目根目录 `.env` 当前值是用户真实配置，**绝对不要动**；只有用户**明确**说"换 SECRET/换 key"时才用 `openssl rand -hex 32` 或用户提供的新值 |

## 提交约定

- 提交信息中文，遵循 `type: 简短描述` 格式
- 常见 type：`feat` / `fix` / `docs` / `refactor` / `chore`
- 一次提交只做一件事
- **禁止**提交 `.env` 或 `./data/` 下任何文件——`.gitignore` 已包含，AI 助手在 `git add` 前应再 `git status` 检查

## 项目概述

`docker-hermes` 是 [nousresearch/hermes-agent](https://hub.docker.com/r/nousresearch/hermes-agent) 官方镜像的本地 Docker 部署壳子。它**不打包 Hermes 应用本身**，只提供：

- `docker-compose.yml`：容器编排（gateway 模式 + 可选 Dashboard/Webapp）
- `dot.env.example`：配置模板（镜像源、Dashboard/Webapp 鉴权、API Server）
- 四个 shell 脚本：`hermes` / `hermes.compose` / `hermes.setup` / `hermes.postinst`，封装 `docker compose` 与容器操作
- `./data`：通过卷挂载持久化 Hermes 运行时数据（`/opt/data`）

设计灵感来自 [mengbo/docker-mysql](https://github.com/mengbo/docker-mysql)，结构与风格刻意保持一致。

## 关键约束

### Dashboard/Webapp 鉴权
- 官方硬性要求：非 loopback 绑定 + 无 `DashboardAuthProvider` = 启动失败
- 项目默认配置 Basic Auth provider，**任何修改都不得移除这三项环境变量**：
  - `HERMES_DASHBOARD_BASIC_AUTH_USERNAME`
  - `HERMES_DASHBOARD_BASIC_AUTH_PASSWORD`
  - `HERMES_DASHBOARD_BASIC_AUTH_SECRET`
- 这三项由**项目根目录 `.env`** 提供，经 `docker-compose.yml` 的 `environment:` 注入容器
- **禁止在 `data/.env` 重复设置这三项**：Hermes 加载 home `.env` 时 `override=True`，会覆盖容器环境变量，导致改了项目根目录 `.env` 却不生效
- Webapp 与旧 Dashboard 共享同一套 Basic Auth，后续启用 Webapp 时不需要另设账号
- **`HERMES_DASHBOARD_BASIC_AUTH_SECRET` 等高敏感值不允许在 `dot.env.example` 留可运行的默认值**——要么注释掉让 Docker 走 fallback 启动失败（fail-closed），要么改项目根目录 `.env` 时**必须** `openssl rand -hex 32` 重写。占位串（如 `change-me-...`）等同于空口令，**不得**保留

### Webapp 与旧 Dashboard 并存
- `9119`：旧 Dashboard，由 `HERMES_DASHBOARD=1` 激活，是镜像声明的 s6 slot
- `9120`：Webapp，由 `data/config.yaml` 的 `webapp:` 段控制（`enabled` / `host` / `port`），**不是环境变量**
- 同一容器并存是官方支持的拓扑；两者共享上面的 Basic Auth，不需要另设账号
- `webapp.host` 在容器内必须为 `0.0.0.0`；镜像已预构建 Webapp，不需要额外 build
- `docker-compose.yml` 预留 `"9120:9120"`；`webapp.enabled: false` 时不会监听
- 切换到 `9119`：设 `webapp.port: 9119`，从 `docker-compose.yml` 删除 `HERMES_DASHBOARD` 和 `"9120:9120"`，重建容器。旧 Dashboard 管理页随之消失
- **不要**用 `hermes gateway migrate --backends --apply` 自动迁移：dashboard 是镜像声明的 s6 slot，命令会退出 6，只能手工改 compose + config
- 迁移时只删除 `HERMES_DASHBOARD`，三项 `HERMES_DASHBOARD_BASIC_AUTH_*` 必须保留

### API Server 默认关闭
- `8642` 端口默认**不**在 `docker-compose.yml` 中暴露
- 启用需用户手动解开项目根目录 `.env` 与 `docker-compose.yml` 中的注释
- 不要主动"为了方便"默认开启，文档明确警告公网暴露风险

### 共享网络 `hermes-net`
- `docker-compose.yml` 顶层声明 `networks: hermes-net: { name: hermes-net, driver: bridge }`，**本项目启动时自动创建**
- `name: hermes-net` 是关键字段——锁定全局裸名，让其他 docker-compose 项目能直接 `external: true` 引用并加入；**不要**改名为项目前缀式（`<project>_hermes-net`）
- `hermes` service 段 `networks: - hermes-net` 必须保留，否则容器不会加入该网络
- 不要再额外加 `external: true` / `external: false`——本项目是创建方
- **生命周期由 `hermes.compose` 维护**：
  - `up()` / `update()` / `start()` / `stop()` / `restart()` 均不删网络
  - `down()` 内部走 `docker compose stop` + `docker compose rm -f`，**不**调用 `docker compose down`，避免删除 `hermes-net` 导致其他 sidecar 项目断连
  - **不要**把 `down()` 改回 `docker compose down`——后者会按 Compose 默认行为删除项目级网络
- **手动调用 `docker compose down` 会破坏 `hermes-net`**：如需手工停容器，请直接用 `./hermes.compose down` 或分步 `docker compose stop` + `docker compose rm -f`
- 真正想清理网络时由用户自行 `docker network rm hermes-net`（需先断开所有 sidecar）

### 数据目录所有权
- 镜像内 `hermes` 用户默认 UID 10000
- **`docker-compose.yml` 的 `environment:` 段固定注入 `HERMES_UID=${HERMES_UID:-1000}` / `HERMES_GID=${HERMES_GID:-1000}`**——这是必要的，原因是 `docker compose up -d` 不透传宿主 shell 环境且不支持 `-e` flag
- 默认 1000:1000；用户在项目根目录 `.env` 覆盖即可
- **不要**在 `docker-compose.yml` 加 `user:` 字段去指定 UID——镜像 PID 1 是 s6 `/init`，必须以 root 启动才能跑 `usermod` + `chown -R /opt/data`
- **交互式 `docker exec` 必须带 `-u hermes`**：镜像 `Config.User` 为 root，且 `docker exec` 绕过 entrypoint 的 `s6-setuidgid` 降权——不带 `-u` 会以 root 运行，往 `/opt/data` 写出 root 属主文件，hermes 服务用户随后无法读写
- `hermes` 与 `hermes.compose bash` 均以 `-u hermes` 执行；唯一例外是 `hermes.postinst`（装包需要 root，故意为之，勿改）

### 数据持久化
- 唯一数据卷：`./data:/opt/data`（容器内 `/opt/data` 由官方镜像固定）
- `./data` 已在 `.gitignore` 中，**永远不要**提交任何子目录内容
- 用户级 Hermes 配置（API Key、profile、记忆、session）由 `./hermes.setup` 在容器内写入 `./data/.env`

### 自定义 CA 与 uv TLS
- 自定义 CA 由 `./data/post-install.sh` 注册（`scripts/post-install.sh` 只是模板示例）
- `uv` 默认使用内置 CA，不信任自定义 CA；升级后首次依赖同步需要容器级 `UV_NATIVE_TLS=1` + `SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt`
- 这两个变量**禁止**放 `data/.env`（首次依赖同步可能早于 Hermes 加载它），只能经 compose / 用户私有 `docker-compose.override.yml` 注入
- `docker-compose.override.yml` 已 gitignore：**不要**主动改它或纳入版本管理；用户操作步骤见 README「使用自定义 CA」

### 本地备份目录 `./backup`
- `./backup/` 已在 `.gitignore` 中，**与 `./data/` 同样完全不上库**（仅本地磁盘独享）
- 用途：手动快照 `./data/`，避免误操作后无法回滚
- 命名约定：`./backup/data-<YYYYMMDD-HHMMSS>/`，时间戳用 `date +%Y%m%d-%H%M%S` 生成
- 备份方式：`cp -r ./data ./backup/data-<时间戳>/`（无需脚本，简单透明）
- **不要**写成自动化脚本——保持"裸 shell + docker compose"最小化风格
- **不要**把备份目录里的内容同步到 git（已经被 gitignore 兜住，但 AI 在 `git add` 前应再 `git status` 确认）

### 镜像源
- 默认使用 DaoCloud 加速器：`m.daocloud.io/docker.io/nousresearch/hermes-agent:latest`
- 通过项目根目录 `.env` 中 `HERMES_IMAGE` 与 `HERMES_IMAGE_TAG` 覆盖
- **不要**在 `docker-compose.yml` 中硬编码镜像地址，必须用变量

### Shell 脚本风格
- `hermes` / `hermes.compose` / `hermes.setup` / `hermes.postinst` 四个脚本遵循 `docker-mysql` 风格：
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
| `hermes.setup` | 少改 | 透传官方 `hermes setup` 向导 |
| `hermes.postinst` | 少改 | 升级/重建后自动执行的容器内脚本封装；首跑时从 `scripts/post-install.sh` 复制 |
| `scripts/post-install.sh` | 改 | 默认示例脚本；用户首次跑时会被复制到 `./data/post-install.sh`，之后改 `./data` 那份 |
| `README.md` | 改 | 文档同步；保持与 `docker-compose.yml` 注释一致 |
| `AGENTS.md` | 改 | 架构或约定变更时 |

## 验证清单

修改后必须验证（操作细节详见 README.md）：

1. **项目根目录 `.env` 存在性预检**：`test -f .env`，缺失则退出提示用户 `cp dot.env.example .env`
2. **Compose 语法**（改了 compose 时）：`docker compose config` 无报错
3. **脚本语法**（改了 shell 时）：
   ```bash
   bash -n hermes.compose hermes.setup hermes.postinst scripts/post-install.sh
   sh -n hermes
   ```
4. **脚本可执行权限**：
   ```bash
   ls -l hermes hermes.compose hermes.setup hermes.postinst scripts/post-install.sh
   # 期望看到 -rwxr-xr-x
   ```
5. **可选：实际拉起**（用户有 Docker 环境时）：
   ```bash
   ./hermes.compose up -d
   ./hermes.compose logs --tail 20
   ./hermes.compose down
   ```
   验证完成后**不**主动清理项目根目录 `.env`（除非用户明确要求）。

6. **认证来源**（改了 Dashboard/Webapp 凭据时）：
   - `grep -n '^HERMES_DASHBOARD' data/.env` 应为空（不能有 home `.env` 覆盖）
   - `docker exec -u hermes hermes printenv HERMES_DASHBOARD_BASIC_AUTH_USERNAME` 与项目根目录 `.env` 一致
   - 用项目根目录 `.env` 的账号 POST `/auth/password-login` 返回 200

7. **Webapp 并存**（改了 compose 端口或 `webapp` 配置时）：
   - `docker exec -u hermes hermes hermes webapp --status` 显示 serving
   - `curl -s http://127.0.0.1:9120/api/status | jq '.auth_required, .auth_providers'` 为 `true` + `basic`
   - `9119` 与 `9120` 的 `/auth/password-login` 都应返回 200

## 不做的事

- **不**主动添加 LICENSE 文件（参考 `docker-mysql` 风格保持无 LICENSE）
- **不**添加 CI/CD 工作流（项目无测试套件，CI 无意义）
- **不**添加 issue / PR 模板（个人小项目）
- **不**引入新依赖（如 `make`、Python 脚本等），保持"裸 shell + docker compose"最小化
- **不**在 `docker-compose.yml` 中使用过时的 `version: '3'` 字段（Compose v2 已废弃）

## 常见修改任务

| 任务 | 涉及文件 |
|------|----------|
| 添加新环境变量 | `dot.env.example`、`docker-compose.yml`（如有默认值）、`README.md` |
| 添加新 compose 子命令 | `hermes.compose`、`README.md` 命令表 |
| 调整升级后安装逻辑 | `scripts/post-install.sh`、`README.md` 相关章节 |
| 调整资源限制默认值 | `docker-compose.yml`、`README.md` 相关章节 |
| 切换默认镜像源 | `dot.env.example`、`README.md` 前置章节 |
| 升级官方镜像相关注意事项 | `README.md` 升级章节、`AGENTS.md` 约束 |
| 启用 / 切换 Webapp | `docker-compose.yml`（`ports`）、运行时 `data/config.yaml`（`webapp:` 段）、`README.md`、`AGENTS.md` |
| 让 hermes 接入其他 sidecar 服务 | `docker-compose.yml`（`networks:` 段）、`README.md` |
| 改 post-install 默认实现 | `scripts/post-install.sh`（**新**默认仅从此改）；已有 `./data/post-install.sh` 由用户自管，**不要**覆盖 |
| 自定义 CA / 内网代理 TLS 问题 | `README.md`「使用自定义 CA」、`AGENTS.md`「自定义 CA 与 uv TLS」 |