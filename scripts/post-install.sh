#!/bin/bash
# 容器升级/重建后自动执行的初始化脚本。
# 由 ./hermes.postinst 通过 `docker exec -u root hermes bash /opt/data/post-install.sh` 调用，
# 默认以 root 运行，可放心使用 apt / pip / npm -g 等需要写权限的命令。
#
# 路径：容器内 /opt/data/post-install.sh，对应宿主 ./data/post-install.sh。
# 首次运行 ./hermes.compose up -d 时，./hermes.postinst 会自动把本文件
# 复制到 ./data/post-install.sh 并 chmod +x；之后请直接编辑 ./data/post-install.sh，
# 改动会随持久卷保留下来。
#
# 提示：
# - 请保持幂等（用 `command -v xxx || apt-get install -y xxx`），因为 up/update 每次都会跑。
# - 删除或重命名本文件不会影响已在 ./data/post-install.sh 里的副本；想恢复默认值，
#   可以手动 `cp scripts/post-install.sh ./data/post-install.sh`。
#
# 重要：本文件是"模板"，不应包含真正活跃的安装命令（因为它会随仓库变更被覆盖）。
# 实际生效的副本是 ./data/post-install.sh，请在那里激活你需要的逻辑。
set -e

# =====================================================================
# 模板示例（默认全部注释）。取消对应注释或自己加新逻辑后，
# 本文件已经存在的 ./data/post-install.sh 副本不会自动更新；
# 请手动合并：把想要的片段粘到 ./data/post-install.sh 里。
# =====================================================================

# --- 示例 1：注册自定义 CA 证书 ---
# 前提：把你的证书放到宿主 ./data/<your-cert>.crt（容器内 /opt/data/<your-cert>.crt）。
# 用文件是否已复制到 /usr/local/share/ca-certificates/ 作为幂等依据，
# 因为 /etc/ca-certificates.conf 不会列出 local 目录下的证书。
# 把下面示例里的 <your-cert> 替换成你的真实证书文件名（去掉 .crt 后缀）。
# ⚠️ 如果 Hermes / uv 需要在容器内联网下载依赖，还需容器级设置
#    UV_NATIVE_TLS=1 与 SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt，
#    不要把这两个变量放 data/.env；详见 README「使用自定义 CA」。
#
# CERT_NAME=<your-cert>
# if [ -f "/opt/data/${CERT_NAME}.crt" ] \
# 	&& [ ! -f "/usr/local/share/ca-certificates/${CERT_NAME}.crt" ]; then
# 	cp "/opt/data/${CERT_NAME}.crt" "/usr/local/share/ca-certificates/"
# 	update-ca-certificates --fresh
# 	echo "[post-install] CA 证书已注册：${CERT_NAME}.crt"
# fi

# --- 示例 2：批量安装基础工具（已装则跳过，只 update 一次） ---
# 循环收集所有缺失的包后一次安装，比逐包安装少跑多次 apt-get update。
# ⚠️ 包名 ≠ 命令名时要检查「命令」而非「包名」，否则幂等失效——
#    典型如 httpie 包提供的命令是 http。
#
# NEED_INSTALL=""
# for pkg in wget telnet jq tmux; do
# 	if ! command -v "$pkg" >/dev/null 2>&1; then
# 		NEED_INSTALL="$NEED_INSTALL $pkg"
# 	fi
# done
# # httpie 的命令名是 http，单独检查
# command -v http >/dev/null 2>&1 || NEED_INSTALL="$NEED_INSTALL httpie"
# if [ -n "$NEED_INSTALL" ]; then
# 	apt-get update
# 	# shellcheck disable=SC2086
# 	apt-get install -y --no-install-recommends $NEED_INSTALL
# 	rm -rf /var/lib/apt/lists/*
# 	echo "[post-install] 已安装：$NEED_INSTALL"
# fi

# --- 在此粘贴/编写你自己的激活命令 ---
