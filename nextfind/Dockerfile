# NextFind v3.8.3 —— 授权体系（神盾）已 patch
#
# 上游：nextemby/nextfind:latest (= v3.8.3)
# 覆盖两个文件：
#   1) app/app/libnf_core.so（原生 C++ 授权库，3 处补丁）
#        0x015d00 nf_auth_require -> 0        能力闸门恒放行（6 个能力位共用）
#        0x015e20 nf_auth_active  -> 0        授权探针恒有效
#        0x016b10 nf_auth_status  -> 写 {code=0, active=1, remaining=MAX}
#   2) templates/index.html（Vue 模板的前端授权判定）
#        8 处 auth === 'unauthorized'、6 处 auth !== 'authorized'、
#        10 处 !config.team_pro_key 置为常量；原文件保留为 index.html.orig
#
FROM nextemby/nextfind:latest

COPY patched/libnf_core.so /tmp/libnf_core.gate.so
COPY templates/index.html /app/templates/index.html
COPY tools/verify_in_container.py /usr/local/bin/nf-verify-patch

RUN set -eux; \
    cp /app/app/libnf_core.so /app/app/libnf_core.so.upstream.bak; \
    cp /tmp/libnf_core.gate.so /app/app/libnf_core.so; \
    chmod 0644 /app/app/libnf_core.so; \
    chmod 0644 /app/templates/index.html; \
    python /usr/local/bin/nf-verify-patch /app/app/libnf_core.so; \
    rm -f /tmp/libnf_core.gate.so

EXPOSE 8092
VOLUME ["/Config"]

LABEL org.crack.project="nextfind" \
      org.crack.upstream="nextemby/nextfind:v3.8.3" \
      org.crack.patches="libnf_core.so:3 + index.html:24"
