# docker-hermes

基于 [nousresearch/hermes-agent](https://hub.docker.com/r/nousresearch/hermes-agent) 官方镜像的本地 Docker 部署，参考 [Hermes Docker 文档](https://hermes-agent.nousresearch.com/docs/user-guide/docker)。

## 前置

- Docker 20.10+
- Docker Compose v2（`docker compose` 命令）
- 国内用户：默认已配置 DaoCloud 镜像加速器（`m.daocloud.io/docker.io/nousresearch/hermes-agent`），无需额外设置

## 快速开始

```bash
# 1. 准备配置
cp dot.env.example .env
# 编辑 .env，至少修改 Dashboard 用户名/口令（生产环境请务必修改）

# 2. 首次运行 setup 向导，配置 API Key
./hermes.setup
# 或使用 Nous Portal 一键登录：
# ./hermes.setup --portal

# 3. 启动容器
./hermes.compose up -d

# 4. 查看状态
./hermes.compose status
```

启动成功后访问 Dashboard：`http://localhost:9119`（使用 `.env` 中配置的 Basic Auth 账号登录）。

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
| `./hermes.compose update` | 拉取新镜像并重建容器 |
| `./hermes.compose down` | 停止并移除容器（保留数据） |

进入容器执行命令：

```bash
./hermes bash                 # 进入容器 shell
./hermes hermes status        # 查看 Hermes 内部状态
./hermes hermes logs --follow # 查看 Hermes 内部日志
```

## 修改配置

首次配置后再需要调整时：

| 场景 | 操作 |
|------|------|
| 修改 Provider / API Key | `./hermes.setup` 重跑向导（可保留或覆盖已有配置） |
| 改其他高级配置（model、温度等） | `./hermes bash` 进入容器，执行 `hermes config` 交互式编辑 |
| 修改 Dashboard 用户名/口令 | 编辑 `.env` → `./hermes.compose restart` |
| 修改容器端口/资源限制 | 编辑 `docker-compose.yml` → `./hermes.compose up -d` 重建 |
| 升级镜像版本 | 编辑 `.env` 改 `HERMES_IMAGE_TAG` → `./hermes.compose up -d` |

## Dashboard 访问方式

| 场景 | 配置 | 访问方式 |
|------|------|----------|
| 本机直接访问（默认） | `HERMES_DASHBOARD_HOST` 不设置 | `http://localhost:9119` |
| 仅 SSH 隧道访问（更安全） | `HERMES_DASHBOARD_HOST=127.0.0.1` | `ssh -L 9119:127.0.0.1:9119 user@host` 后访问 |
| 同网段其他机器访问 | `HERMES_DASHBOARD_HOST=0.0.0.0` | `http://<本机IP>:9119` |

## 日志

- 实时日志：`./hermes.compose logs -f`
- 持久化日志：`./data/logs/`（位于挂载的数据卷中）

## 升级

```bash
./hermes.compose update
```

⚠️ 升级会导致数十秒服务中断（容器销毁→重建），生产环境请在维护窗口执行。

## 清理

```bash
./hermes.compose down              # 仅移除容器，保留 ./data
docker compose down --volumes      # 移除容器并删除 ./data（不可恢复）
```

## 可选：启用 API Server

Hermes 在 `gateway run` 模式下默认提供 OpenAI 兼容的 HTTP API（端口 8642），允许 Open WebUI、LobeChat 等客户端直接对接。

默认关闭以减少攻击面。启用步骤：

1. 编辑 `.env`，取消以下注释并设置 `API_SERVER_KEY`（至少 8 字符）：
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

修改 `.env`：

```env
HERMES_IMAGE=<你的镜像名>
```

## 故障排查

### 容器启动后立即退出

```bash
./hermes.compose logs
```

常见原因：
- 未运行 `./hermes.setup` 完成首次配置
- `.env` 中 Dashboard 配置缺失或格式错误

### 权限错误

镜像内 `hermes` 用户默认 UID 是 **10000**，所以容器第一次启动后 `./data` 下所有文件/目录的属主都是 `10000:10000`。如果你想用自己的账户访问这些文件（例如直接用编辑器改 `./data` 下的配置、备份时不带 `sudo`），有三种方式：

1. **推荐：直接用 `./hermes.compose up -d`**。脚本会在 `up` 子命令里自动把宿主当前的 `id -u` / `id -g` 透传给容器，镜像的 stage2-hook 会同步 `usermod` + `chown -R ./data`。

2. **手动指定**：编辑 `.env`，取消以下注释并填入你的 UID/GID（`id -u` / `id -g`）：

   ```env
   HERMES_UID=1000
   HERMES_GID=1000
   ```

   然后 `./hermes.compose up -d`（重建容器才会生效）。

3. **临时绕过**（不推荐，可能后续会反复触发权限问题）：

   ```bash
   chmod -R 755 ./data
   ```

⚠️ 第一次切换 UID 时，stage2-hook 会把 `./data` 下的所有内容 `chown` 到新 UID/GID——这是一次性迁移，再次启动会自动跳过。**切记**：`chown` 不可逆，要长期锁定某个 UID，不要来回改。

### 端口冲突

修改 `.env` 中的端口映射（编辑 `docker-compose.yml`），例如：

```yaml
ports:
  - "9119:9119"  # 改为 "9120:9119" 避免冲突
```

### Playwright / 浏览器工具异常

容器内 `/dev/shm` 默认较小，compose 已设置 `shm_size: 1g`。如仍有问题可进一步调大。

## 参考

- [Hermes 官方文档](https://hermes-agent.nousresearch.com/docs)
- [Docker 部署指南](https://hermes-agent.nousresearch.com/docs/user-guide/docker)
- [项目灵感：docker-mysql](https://github.com/mengbo/docker-mysql)