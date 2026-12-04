# NextEmby v4.8.3 —— 授权门禁已 patch
#
# 上游：nextemby/nextemby:v4.8.3（Python 3.12 + 41 个 Cython .so）
# 只覆盖一个文件：core.cpython-312-x86_64-linux-gnu.so
#   0x04b9f0  has_pro_capability        -> Py_True
#   0x04a3f0  require_pro_capability    -> Py_None
#   0x1fa280  is_pro（模板 spa.html 的 is_pro 来源）-> Py_True
#
# 关键：**不要往 /app 顶层放 .py**。宿主启动时会扫描 /app 下的 *.py，
# 发现未登记文件直接 _exit(1)，表现为日志停在 "Starting application..." 后静默退出。
FROM nextemby/nextemby:v4.8.3

# 备份原始 .so（回滚用）
RUN set -eux; \
    mkdir -p /app/.orig; \
    cp /app/core.cpython-312-x86_64-linux-gnu.so /app/.orig/

COPY patched/core.cpython-312-x86_64-linux-gnu.so /app/core.cpython-312-x86_64-linux-gnu.so

# Windows 上构建时文件没有 POSIX 权限位，COPY 进来会是 0000 -> Python dlopen 失败
RUN chmod 0755 /app/core.cpython-312-x86_64-linux-gnu.so \
 && ls -l /app/core.cpython-312-x86_64-linux-gnu.so

ENV PYTHONUNBUFFERED=1
EXPOSE 8091
VOLUME ["/Config"]

LABEL org.crack.project="nextemby" \
      org.crack.upstream="nextemby/nextemby:v4.8.3" \
      org.crack.patches="core.so:3"

ENTRYPOINT ["python", "entrypoint.py"]
