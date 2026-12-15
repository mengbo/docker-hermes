# docker-hermes

基于 [nousresearch/hermes-agent](https://hub.docker.com/r/nousresearch/hermes-agent) 官方镜像的本地 Docker 部署，参考 [Hermes Docker 文档](https://hermes-agent.nousresearch.com/docs/user-guide/docker)。

## 前置

- Docker 20.10+
- Docker Compose v2（`docker compose` 命令）
- 国内用户：默认已配置 DaoCloud 镜像加速器（`m.daocloud.io/docker.io/nousresearch/hermes-agent`），无需额外设置

## 快速开始

```bash
# 1. 首次跑会生成项目根目录 .env 并提示你先修改 Dashboard 凭证
./hermes.setup
# 编辑项目根目录 .env，至少修改 Dashboard 用户名/口令（生产环境请务必修改）

# 2. 再次跑会拉取镜像并启动容器内 setup 向导，配置 API Key
./hermes.setup

# 3. 启动容器
./hermes.compose up -d
```

启动成功后用浏览器访问宿主机的 9119 端口（如 `http://localhost:9119` 或 `http://<本机IP>:9119`），用项目根目录 `.env` 里配置的 Basic Auth 账号登录。

> ℹ️ **两个 `.env` 的分工**
>
> - **项目根目录 `.env`**：Docker Compose 读取，负责镜像、端口、Dashboard 登录凭据等容器环境变量。
> - `data/.env`（容器内 `/opt/data/.env`）：Hermes 运行时 home 的 `.env`，负责 API Key、平台凭据等。
>
> Hermes 加载 `data/.env` 时会覆盖容器环境变量。因此 `HERMES_DASHBOARD_BASIC_AUTH_*` 只放在项目根目录 `.env`，不要在 `data/.env` 重复设置；后续启用 Webapp 时也复用这套凭据。

## 常用命令

所有命令通过 `./hermes.compose` 调用：

| 命令 | 作用 |
|------|------|
| `./hermes.compose up` | 启动容器（后台） |
| `./hermes.compose start` | 启动已停止的容器 |
| `./hermes.compose stop` | 停止容器 |
| `./hermes.compose restart` | 重启容器 |
| `./hermes.compose status` | 查看容器状态 |
| `./hermes.compose logs` | 查看日志（`-f` 持续跟踪） |
| `./hermes.compose bash` | 进入容器交互 shell（hermes 用户） |
| `./hermes.compose update` | 拉取新镜像并重建容器 |
| `./hermes.compose postinst` | 手动运行 `./data/post-install.sh`（容器内 root） |
| `./hermes.compose down` | 停止并移除容器（保留数据） |

`./hermes <子命令>` 透传到容器内 `hermes` 二进制（以 hermes 用户执行）。

进入容器 shell：

```bash
./hermes.compose bash                      # hermes 用户（日常查看 / 改配置）
docker exec -it -u root hermes bash        # root 用户（临时装包、排查问题）
```

> ⚠️ root shell 里往 `/opt/data` 写文件会变成 root 属主，hermes 服务用户（`HERMES_UID`）可能无法读写；持久化装包请写进 `./data/post-install.sh`（见下文），root shell 仅作临时操作。

## 修改配置

首次配置后再需要调整时：

| 场景 | 操作 |
|------|------|
| 修改 Provider / API Key | `./hermes.setup` 重跑向导（可保留或覆盖已有配置） |
| 改其他高级配置（model、温度等） | `./hermes.compose bash` 进入容器，执行 `hermes config` 交互式编辑 |
| 修改 Dashboard 用户名/口令 / SECRET | 编辑项目根目录 `.env` → `./hermes.compose up -d` 重建（确保 `data/.env` 没有同名变量） |
| 启用 / 关闭 Webapp | `./hermes config set webapp.*` → `./hermes.compose up -d` 重建（详见下文“Webapp 与旧 Dashboard 并存”） |
| 改 `TZ` | 编辑项目根目录 `.env` → `./hermes.compose up -d` 重建 |
| 启用 / 修改 API Server（`API_SERVER_*`） | 编辑项目根目录 `.env` 与 `docker-compose.yml`（取消 8642 端口注释）→ `./hermes.compose up -d` 重建 |
| 改 `HERMES_UID` / `HERMES_GID` | 编辑项目根目录 `.env` → `./hermes.compose up -d` 重建（让镜像 `stage2-hook` 跑 `chown`） |
| 升级镜像版本（`HERMES_IMAGE` / `HERMES_IMAGE_TAG`） | 编辑项目根目录 `.env` → `./hermes.compose update` |
| 修改容器端口 / 资源限制 | 编辑 `docker-compose.yml` → `./hermes.compose up -d` 重建 |
| 修改 `hermes.postinst` 行为 | 编辑 `./data/post-install.sh` → `./hermes.compose postinst` 立即重跑 |
| 使用自定义 CA / 内网代理 | 在 `./data/post-install.sh` 注册证书，并在 `docker-compose.override.yml` 注入 `UV_NATIVE_TLS=1` + `SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt` → `./hermes.compose up -d` 重建 |

> 改项目根目录 `.env` 后必须 `./hermes.compose up -d` 重建才会生效；唯一例外是改镜像版本，用 `./hermes.compose update`。改 `data/.env` 后执行 `./hermes.compose restart` 即可。

## 可选：Webapp 与旧 Dashboard 并存

上游已弃用旧 Web Dashboard（`HERMES_DASHBOARD=1`，端口 `9119`），替代界面是 gateway 提供的 Webapp（Hermes Desktop 的浏览器版）。本项目默认仍保留旧 Dashboard；可以先把 Webapp 开在 `9120`，与 `9119` 并存，验证后再决定是否切换。

`docker-compose.yml` 已预留 `9120:9120` 端口映射。启用步骤：

1. 打开 Webapp 并绑定容器内 `0.0.0.0:9120`：

   ```bash
   ./hermes config set webapp.enabled true
   ./hermes config set webapp.host 0.0.0.0
   ./hermes config set webapp.port 9120
   ```

2. 重建容器让 Webapp 监听器生效：

   ```bash
   ./hermes.compose up -d
   ```

3. 浏览器访问 `http://<本机IP>:9120`，使用与 `9119` Dashboard 相同的 Basic Auth 账号登录。

4. 验证：

   ```bash
   docker exec -u hermes hermes hermes webapp --status
   curl -s http://127.0.0.1:9120/api/status | jq '.auth_required, .auth_providers'
   ```

   预期 `Serving at http://127.0.0.1:9120`、`auth_required: true`、provider 含 `basic`。

说明：

- 两个界面共享 `HERMES_DASHBOARD_BASIC_AUTH_*`，不需要另设 Webapp 账号
- 镜像已预构建 Webapp，不需要额外 build
- `webapp.host` 在容器内必须是 `0.0.0.0`；`hermes webapp --status` 显示 `127.0.0.1` 是容器内回环视角，不代表宿主只能本机访问
- 直连局域网 + Basic Auth 不需要 `webapp.public_url`；如果通过反向代理/隧道，或出现 Host/Origin 登录问题，再设置实际访问地址：

  ```bash
  ./hermes config set webapp.public_url "http://<实际访问地址>:9120"
  ```

- Webapp 是 Desktop 工作区，不是旧 Dashboard 的管理页；并存期间 `9119` 的 Config、Keys、Logs、Analytics、Cron 等页面仍然可用

### 后续切换到 9119（可选）

确认不再需要旧 Dashboard 管理页后：

1. `./hermes config set webapp.port 9119`
2. 从 `docker-compose.yml` 的 `environment:` 删除 `HERMES_DASHBOARD=...`，并删除 `"9120:9120"` 映射
3. `./hermes.compose up -d`

切换后 `9119` 由 Webapp 接管，旧 Dashboard 的页面不会出现在原地址；三项 `HERMES_DASHBOARD_BASIC_AUTH_*` 保留不变。

### 回滚并存

```bash
./hermes config set webapp.enabled false
./hermes.compose up -d
```

`docker-compose.yml` 的 `"9120:9120"` 可以保留（Webapp 关闭时不会监听），也可以删除。

## 日志

- 实时日志：`./hermes.compose logs -f`
- 持久化日志：`./data/logs/`（位于挂载的数据卷中）

## 升级

```bash
./hermes.compose update
```

⚠️ 升级会导致数十秒服务中断（容器销毁→重建），生产环境请在维护窗口执行。

## 自定义初始化脚本

每次 `./hermes.compose up -d` 或 `./hermes.compose update` 完成后，会自动执行 `./data/post-install.sh`（容器内 `/opt/data/post-install.sh`，以 root 身份运行）。在脚本里加 `apt-get install`、`pip install`、`npm i -g` 等，升级/重建后就会自动重装。

首次运行时，仓库内的 `scripts/post-install.sh` 会被复制到 `./data/post-install.sh`，之后请直接编辑 `./data/post-install.sh`，改动随持久卷保留。

需要 root 的常用模式（批量安装，已装则跳过，只 `apt-get update` 一次）：

```bash
NEED_INSTALL=""
for pkg in wget jq; do
	command -v "$pkg" >/dev/null 2>&1 || NEED_INSTALL="$NEED_INSTALL $pkg"
done
if [ -n "$NEED_INSTALL" ]; then
	apt-get update && apt-get install -y --no-install-recommends $NEED_INSTALL && rm -rf /var/lib/apt/lists/*
fi
```

> ⚠️ 包名与命令名不一致时要检查**命令名**而非包名（如 `httpie` 包提供的命令是 `http`），否则幂等失效、每次启动都会重跑 `apt-get update`。未装的应用也可以手动触发：

```bash
./hermes.compose postinst
```

若想恢复默认脚本：`cp scripts/post-install.sh ./data/post-install.sh`。

### 使用自定义 CA（内网 / 代理）

如果环境使用自定义 CA（如内网代理或自签证书），除了在 `./data/post-install.sh` 中把证书注册进系统 CA（示例见 `scripts/post-install.sh`），还需要让容器的 `uv` 使用系统 TLS / CA bundle，否则升级后 Hermes 首次依赖同步下载时会报 `UnknownIssuer`。

在 `docker-compose.override.yml`（已加入 `.gitignore`）的 `environment` 中注入：

```yaml
services:
  hermes:
    environment:
      - UV_NATIVE_TLS=1
      - SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
```

> ⚠️ 这两个变量必须放在 compose 容器环境里，**不要**放在 `data/.env`（升级后首次依赖同步可能早于 Hermes 加载 `data/.env`）。改完执行 `./hermes.compose up -d` 重建生效；升级请坚持用 `./hermes.compose update`，确保 `post-install.sh` 注册 CA。

## 清理

```bash
./hermes.compose down              # 仅移除容器，保留 ./data
```

> ⚠️ **不要**执行 `docker compose down` / `docker compose down --volumes` / `docker compose down -v`——前者会删除 `hermes-net`，后者会删除 `./data`，**不可恢复**。如确实需要彻底清理 `./data`，先 `cp -r ./data ./data.bak`，确认备份完整后再决定。

## 可选：启用 API Server

Hermes 在 `gateway run` 模式下默认提供 OpenAI 兼容的 HTTP API（端口 8642），允许 Open WebUI、LobeChat 等客户端直接对接。

默认关闭以减少攻击面。启用步骤：

1. 编辑项目根目录 `.env`，取消以下注释并设置 `API_SERVER_KEY`：
   ```env
   API_SERVER_ENABLED=true
   API_SERVER_HOST=0.0.0.0
   API_SERVER_KEY=<openssl rand -hex 32>
   ```

2. 编辑 `docker-compose.yml`，取消 `8642:8642` 端口映射的注释：
   ```yaml
   ports:
     - "8642:8642"
     - "9119:9119"
   ```

3. 重启容器：`./hermes.compose restart`

⚠️ 警告：开公网端口前请务必配置 reverse proxy + TLS，避免 API Key 泄漏。

## 可选：自定义镜像

如需在官方镜像基础上安装额外工具，构建本地镜像：

```dockerfile
# Dockerfile
FROM nousresearch/hermes-agent:latest
USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends <your-package> \
    && rm -rf /var/lib/apt/lists/*
USER hermes
```

修改项目根目录 `.env`：

```env
HERMES_IMAGE=<你的镜像名>
```

## 可选：额外挂载卷（override 文件）

如需把宿主目录（模型、知识库、笔记等）挂进容器，又**不想改动**项目自带的 `docker-compose.yml`，用 Compose 原生的 override 机制：在项目根放一个 `docker-compose.override.yml`，`docker compose` 会自动与主文件合并，`./hermes.compose` 所有子命令无需任何改动即生效。

```yaml
# docker-compose.override.yml（已加入 .gitignore，用户私有）
services:
  hermes:
    volumes:
      - /home/<user>/<目录>:<容器内路径>
```

> ⚠️ **路径必须写绝对值**：`docker compose` 读取 yml 时**不展开 `~`**，写 `~/...` 会变成项目根下字面量目录。要么写绝对路径，要么确保 `HOME` 等变量已通过启动 shell 传入。

> ⚠️ **可写挂载的 UID/GID**：容器内 hermes 进程以 `HERMES_UID`:`HERMES_GID`（默认 `1000:1000`）运行。宿主目录属主须与之匹配才能写入；不匹配时在宿主执行 `sudo chown -R 1000:1000 <宿主目录>`，或改项目根目录 `.env` 的 `HERMES_UID`/`HERMES_GID` 对齐宿主用户。

> ℹ️ **备份边界**：override 挂载的目录不在 `./data` 下，`./backup` 的 `cp -r ./data` **不会**覆盖它。这类宿主目录通常有自己的同步策略（Obsidian Sync / git / 云盘），不纳入本项目备份。

删除 `docker-compose.override.yml` 即可恢复纯净状态。

## hermes 接入其他 sidecar 服务

本项目启动时会创建一个名为 **`hermes-net`** 的 bridge 网络（见 `docker-compose.yml` 顶层 `networks:` 段，`name:` 字段锁定全局裸名）。如果其他 docker-compose 项目（如本机 vLLM、Ollama 等推理服务）需要被 hermes 调用，把它们的 sidecar 容器通过 `external: true` 加入这个网络，hermes 就能用**容器名**直接访问：

```yaml
# 其他 docker-compose.yml 的片段
services:
  my-vllm:
    image: vllm/vllm-openai:latest
    networks:
      - hermes-net

networks:
  hermes-net:
    external: true
```

本项目负责创建网络（`./hermes.compose up -d` 自动建）；其他项目与本项目启动顺序无关。

### 网络行为

| 情形 | `hermes-net` 是否保留 |
|------|------------------------|
| `./hermes.compose up` / `update` / `stop` / `start` / `restart` / `down` | 保留 |
| 手动 `docker compose down` | **会删除** |
| `docker network rm hermes-net` | 删除 |

## 故障排查

### 容器启动后立即退出

```bash
./hermes.compose logs
```

常见原因：
- 未运行 `./hermes.setup` 完成首次配置
- 项目根目录 `.env` 中 Dashboard 配置缺失或格式错误

### 登录账号不是项目根目录 `.env` 里配置的

`data/.env` 的加载优先级高于容器环境变量。检查是否残留同名覆盖：

```bash
grep -n '^HERMES_DASHBOARD' data/.env
```

有输出说明 `/opt/data/.env` 覆盖了项目根目录 `.env`；删除这些行后执行 `./hermes.compose restart`。

### 端口冲突

编辑 `docker-compose.yml` 把 `"9119:9119"` 改成 `"9121:9119"`（或其他可用端口）。注意 `9120` 已预留给 Webapp，不要把 Dashboard 改到 `9120`。

## 参考

- [Hermes 官方文档](https://hermes-agent.nousresearch.com/docs)
- [Docker 部署指南](https://hermes-agent.nousresearch.com/docs/user-guide/docker)
- [项目灵感：docker-mysql](https://github.com/mengbo/docker-mysql)