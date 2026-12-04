#!/usr/bin/env bash
# 一键部署：拉上游镜像 -> 构建破解镜像 -> 启动
# 用法： ./deploy.sh            # 两个都起
#        ./deploy.sh nextemby   # 只起 NextEmby
#        ./deploy.sh nextfind   # 只起 NextFind
set -euo pipefail

cd "$(dirname "$0")"
TARGET="${1:-all}"

need() { command -v docker >/dev/null 2>&1 || { echo "需要 docker"; exit 1; }; }
need
docker compose version >/dev/null 2>&1 || { echo "需要 docker compose v2"; exit 1; }

echo "==> 拉取上游镜像"
if [ "$TARGET" = "all" ] || [ "$TARGET" = "nextemby" ]; then
  docker pull nextemby/nextemby:v4.8.3
fi
if [ "$TARGET" = "all" ] || [ "$TARGET" = "nextfind" ]; then
  docker pull nextemby/nextfind:latest
fi

echo "==> 构建破解镜像"
case "$TARGET" in
  all)      docker compose build ;;
  nextemby) docker compose build nextemby ;;
  nextfind) docker compose build nextfind ;;
  *) echo "未知目标: $TARGET（可选 all/nextemby/nextfind）"; exit 1 ;;
esac

echo "==> 启动"
case "$TARGET" in
  all)      docker compose up -d ;;
  nextemby) docker compose up -d nextemby ;;
  nextfind) docker compose up -d nextfind ;;
esac

sleep 5
docker compose ps

cat <<'EOF'

完成：
  NextEmby  http://<host>:8091   （/login 免密 302 进后台）
  NextFind  http://<host>:8092   （用 115 账号登录）

看日志： docker compose logs -f
回滚：   docker compose down && docker run <上游原镜像>
EOF
