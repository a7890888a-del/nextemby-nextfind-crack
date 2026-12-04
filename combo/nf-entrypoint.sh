#!/bin/bash
# NextFind 在一体机里的启动脚本：把 /app 换成 /opt/nf/app，Config 收到 /Config/nextfind
set -e

NF=/opt/nf/app
CFG=/Config/nextfind

echo "[nextfind] 初始化容器环境..."

mkdir -p "$CFG/data" "$CFG/logs"

# data / logs 软链
rm -rf "$NF/data" "$NF/logs"
ln -s "$CFG/data" "$NF/data"
ln -s "$CFG/logs" "$NF/logs"
chmod -R 777 "$CFG/logs" 2>/dev/null || true

# TMDB 预设库：分片则拼包
if [ ! -f "$NF/preset_db/tmdb_base.db" ] && ls "$NF"/preset_db/tmdb_base.tar.gz.part* >/dev/null 2>&1; then
    echo "[nextfind] 检测到 tmdb_base.tar.gz 分片，正在拼包解压..."
    TMP_TAR=/tmp/tmdb_base.tar.gz
    rm -f "$TMP_TAR"
    for part in "$NF"/preset_db/tmdb_base.tar.gz.part*; do
        cat "$part" >> "$TMP_TAR"
    done
    tar -xzf "$TMP_TAR" -C "$NF/preset_db"
    rm -f "$TMP_TAR"
    echo "[nextfind] 预设库已生成"
fi

# 让 /app 这个名字也指得到（PyArmor runtime 与部分代码里有相对引用）
[ -e /app_nf_link ] || ln -sfn "$NF" /app_nf_link

echo "[nextfind] 启动主程序，端口 ${PORT:-8092}"
cd "$NF"
# 注意：上游 entrypoint.sh 用的是 `python -s -E run.py`，其中 -E 会忽略 PYTHONPATH；
# 一体机里依赖放在 /opt/nf/site-packages，必须让环境变量生效，所以去掉 -E。
export PYTHONPATH="/opt/nf/site-packages${PYTHONPATH:+:$PYTHONPATH}"
exec python -s run.py
