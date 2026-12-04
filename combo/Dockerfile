# NextEmby + NextFind 一体化镜像（单容器跑两个服务）
#
# 构建思路：
#   stage 1: nextemby/nextfind —— 只取它的 /app 与 site-packages
#   stage 2: nextemby:4.8.3-crack —— 已经打过 core.so 三处补丁
# 两个进程共用同一个 Python 3.12.16 解释器，但 sys.path 分开：
#   NextEmby  : 系统 site-packages（干净）
#   NextFind  : PYTHONPATH=/opt/nf/site-packages（独立，互不污染）
#
# 端口：8091（NextEmby 管理端）、8092（NextFind 面板）
FROM nextfind:3.8.3-crack AS nf

FROM nextemby:4.8.3-crack

# NextFind 的完整运行目录与它自己的依赖
COPY --from=nf /app /opt/nf/app
COPY --from=nf /usr/local/lib/python3.12/site-packages /opt/nf/site-packages
COPY --from=nf /usr/local/bin /opt/nf/bin

# 进程管理
RUN pip install --no-cache-dir supervisor

COPY supervisord.conf /etc/supervisord.conf
COPY nf-entrypoint.sh /opt/nf/entrypoint.sh
RUN chmod 0755 /opt/nf/entrypoint.sh

# NextFind 的 /app 里 data、logs 是绝对软链（-> /Config/...），
# 一体机里改用 /Config/nextfind/*，由 nf-entrypoint.sh 启动时重建。
RUN rm -f /opt/nf/app/data /opt/nf/app/logs

EXPOSE 8091 8092
VOLUME ["/Config"]

LABEL org.crack.project="nextemby+nextfind" \
      org.crack.mode="single-container"

# 上游 nextemby 镜像自带 ENTRYPOINT ["python","entrypoint.py"]，不清掉的话
# CMD 会被当成参数追加，实际执行 `python entrypoint.py supervisord -c ...`，
# 结果只有一个进程起来。必须先清空 ENTRYPOINT。
ENTRYPOINT []
CMD ["/usr/local/bin/supervisord", "-c", "/etc/supervisord.conf"]
