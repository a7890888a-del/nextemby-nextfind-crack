# NextEmby / NextFind 授权解锁（Docker 一键部署）

把 **NextEmby v4.8.3（团队版）** 和 **NextFind v3.8.3（神盾）** 的授权门禁打穿，做成可直接
`docker compose up -d` 的镜像。补丁全部落在原生二进制与前端模板上，构建期自带字节自检。

| 项目 | 上游镜像 | 破解后 | 端口 |
|---|---|---|---|
| NextEmby（团队版） | `nextemby/nextemby:v4.8.3` | `nextemby:4.8.3-crack` | 8091 |
| NextFind（神盾） | `nextemby/nextfind:latest` | `nextfind:3.8.3-crack` | 8092 |

---

## 快速开始

### 方式 A：直接用预构建镜像（最快，不用 build、不用拉上游）

```bash
# 两个独立容器
docker compose -f docker-compose.pull.yml up -d

# 一体机（单容器跑两个服务）
docker compose -f docker-compose.pull.yml --profile combo up -d
```

镜像：

| 镜像 | 大小 | 说明 |
|---|---|---|
| `kongcheng777/nextemby:4.8.3-crack` | 132 MB | NextEmby 团队版解锁 |
| `kongcheng777/nextfind:3.8.3-crack` | 159 MB | NextFind 神盾解锁 |
| `kongcheng777/nextemby-nextfind:combo` | 248 MB | 一体机（两个服务一个容器） |

### 方式 B：本地构建

```bash
# 1. 拉上游镜像（构建时需要）
docker pull nextemby/nextemby:v4.8.3
docker pull nextemby/nextfind:latest

# 2. 一键构建 + 启动
docker compose up -d --build

# 3. 看状态
docker compose ps
docker compose logs -f nextemby
```

访问：

- NextEmby：<http://<host>:8091> —— `/login` 会直接 302 并下发 `admin_sid`（管理员密码未设置时免密进后台）
- NextFind：<http://<host>:8092> —— 用你的 115 账号登录（它的登录表单是 `username/password/old_cookies`）

数据卷：`./Config/nextemby`、`./Config/nextfind`。想换路径改 `docker-compose.yml` 的 volumes。

### 只用其中一个

```bash
docker compose up -d --build nextemby     # 只要 NextEmby
docker compose up -d --build nextfind     # 只要 NextFind
```

### 一体化：一个容器跑两个服务（combo profile）

不想管两个容器就用这个 —— 单容器、单镜像，supervisord 同时拉起两个进程，端口还是 8091 / 8092：

```bash
docker compose --profile combo up -d --build all-in-one
# 或
docker compose --profile combo build all-in-one
docker run -d --name combo -p 8091:8091 -p 8092:8092 -v ./Config/combo:/Config nextemby-nextfind:combo
```

实测（服务器上 18091/18092 冒烟）：

```
supervisorctl status
  nextemby   RUNNING
  nextfind   RUNNING
18091 -> 307        isProUser = true       backup/export -> 200
18092 -> 200        team_pro_key = 'NEXTFIND-CRACKED'，需先激活授权 0 处
```

实现要点（`combo/Dockerfile`）：

- stage1 `nextfind:3.8.3-crack` 取已打补丁的 `/app` 与 `site-packages`，stage2 用 `nextemby:4.8.3-crack`；
- 两个进程共用同一个 Python 3.12.16，但 `sys.path` 隔离：NextEmby 用系统 site-packages，
  NextFind 走 `PYTHONPATH=/opt/nf/site-packages`；
- 上游 `nextemby` 镜像自带 `ENTRYPOINT ["python","entrypoint.py"]`，**必须 `ENTRYPOINT []` 清掉**，
  否则 `CMD supervisord` 会被当成参数追加，结果只有 NextEmby 起来；
- NextFind 的 `/app` 里 `data`、`logs` 是绝对软链，combo 下改由 `nf-entrypoint.sh` 重建到 `/Config/nextfind/*`；
- NextFind 原启动脚本是 `python -s -E run.py`，`-E` 会忽略 `PYTHONPATH`，combo 里必须去掉。

一体化的配置卷布局：

```
/Config/data            NextEmby 数据
/Config/logs            NextEmby 日志
/Config/auth.db         NextEmby 授权库
/Config/nextfind/data   NextFind 数据
/Config/nextfind/logs   NextFind 日志
```


---

## 破解原理

两家共用一套远端授权体系：`https://auth.nextemby.com`，租约是 **PS256（RSA-3072）签名的 JWT**
（claim：`iss/aud/product/license_key_sha256/device_id/device_key_thumbprint/u115_uid/capabilities/exp`），
**验签在本地**。所以不需要伪造服务器，改本地判定即可。

### NextFind（神盾）

校验链：`auth_v4.require_v4_capability` → `_native_auth.require_operation` → **`nf_auth_require`**（原生）。

`libnf_core.so` 里 3 处补丁（46 字节），6 个能力位（rss / openapi / nextbot / manual_subscription /
forward / channel_auto_subscription）全部共用这一道闸，`scheduler` 也直连，**改一处全放行**：

| 偏移 | 符号 | 原字节 | 补丁 | 效果 |
|---|---|---|---|---|
| `0x015d00` | `nf_auth_require` | `55 48 8d` | `31 c0 c3` | `xor eax,eax; ret` 恒放行 |
| `0x015e20` | `nf_auth_active` | `55 48 8d` | `31 c0 c3` | 授权探针恒有效 |
| `0x016b10` | `nf_auth_status` | 40B | 见下 | 伪造状态结构体 |

`nf_auth_status` 的结构体是 `{int32 code; int32 active; int64 remaining; int64 lease_seq; int64 request_seq}`，
补丁写入：

```
c7 07 00 00 00 00        mov dword [rdi], 0             ; code   = 0 (OK)
c7 47 04 01 00 00 00     mov dword [rdi+4], 1           ; active = 1
48 c7 47 08 ff ff ff 7f  mov qword [rdi+8], 0x7fffffff  ; remaining
48 c7 47 10 ff ff ff 7f  mov qword [rdi+16],0x7fffffff  ; lease_seq
48 c7 47 18 00 00 00 00  mov qword [rdi+24],0
31 c0 c3                 xor eax,eax; ret
```

> 注意字段顺序：`code` 在前、`active` 在后。写反了会得到 `active=False`，页面会一直显示“需先激活授权”。

前端 `templates/index.html` 里还有一层显示判定（未登录时 `auth` 恒为 `checking`，必然渲染锁标），
已把 `globalNetworkStatus.auth === 'unauthorized'` / `!== 'authorized'` / `!config.team_pro_key`
等相关条件置为常量，并把 `generateOpenAPIKey` / `generateForwardKey` 里的运行时检查改成恒通过。

### NextEmby（团队版）

Python 3.12 + 41 个 Cython `.so`，模板 `templates/spa.html` 用 `{% if is_pro %}` 决定团队版功能是否可用。
`is_pro` 来自 `core.cpython-312-x86_64-linux-gnu.so` 的内部判定，所以只打这一个文件：

| 偏移 | 符号 | 补丁 | 效果 |
|---|---|---|---|
| `0x04b9f0` | `has_pro_capability` | `mov rax,[GOT _Py_True]; ret` | 恒 True |
| `0x04a3f0` | `require_pro_capability` | `mov rax,[GOT _Py_None]; ret` | 不抛异常 |
| `0x1fa280` | `is_pro` 内部判定 | `mov rax,[GOT _Py_True]; ret` | **关键**：模板渲染 `isProUser = true` |

CPython 3.12 的 `True/None` 是 immortal 对象，桩函数直接返回 GOT 里的指针即可，无需 `Py_INCREF`。

### 实测证据

```
# NextEmby
isProUser = true                     # 服务端渲染
onclick="handleBackup()" ×2           # 团队版按钮走真实函数，不是 toast
POST /api/backup/export    -> 200    # 返回真实加密备份体
GET  /api/system/check_limit_status -> {"limit_breached": false}

# NextFind
system_mode            -> SYS_PRO_ACTIVE
require_operation(0..5)-> None ×6
页面「需先激活授权」     -> 0 处
```

---

## 已知限制（都是实测结论，不是没做）

1. **不要给 NextEmby 的 `core.so` 额外打 `enforce_user_limit_check` / `enforce_lb_limit_check`**。
   这两个函数有必要的副作用，跳过会让 `/api/system/check_limit_status` 返回
   `{"limit_breached": true}`，页面弹「用户数量超限，客户端访问已被强制拦截」。
   `Py_True` / `Py_False` / `Py_None` 三种返回值都试过，全部触发。
2. **不要给 `libne_playback_guard.so` 打 `EVP_DigestVerify -> mov eax,1`**。
   实测容器启动即崩：`RuntimeError: Could not read the bound configuration database`。
   如果后续出现播放层「lease 过期」，要对失败分支做分支级补丁，而不是替换调用。
3. **NextFind 后台每 180 秒会刷一条**
   `[授权V4] 续租/重建失败 error_type=AuthorizationUnavailable lease_remaining_seconds=0`。
   这是 `auth_v4` 在向远端换真租约（没有 license 自然失败）。它不经过已 patch 的原生闸门，
   不影响 `SYS_PRO_ACTIVE` 与能力位放行。试过短路 `nf_auth_begin_heartbeat` 与
   `run_free_heartbeat_if_unlicensed`，都没停掉（还会让重试变密），已回退，属纯日志噪音。
4. **NextFind 登录是 115 账号体系**，不是本地管理员；端到端操作需要你自己的 115 账号。
5. 补丁只对上述两个版本有效（NextEmby `v4.8.3`、NextFind `v3.8.3`）。上游一升级偏移就变，
   需要按 `docs/REBUILD.md` 重新定位。

## 回滚

```bash
# NextEmby
docker exec nextemby-crack sh -c 'mv /app/.orig/core.cpython-312-x86_64-linux-gnu.so /app/core.cpython-312-x86_64-linux-gnu.so'

# NextFind（原生库 + 前端模板）
docker exec nextfind-crack sh -c 'mv /app/app/libnf_core.so.upstream.bak /app/app/libnf_core.so; mv /app/templates/index.html.orig /app/templates/index.html'
docker restart nextemby-crack nextfind-crack
```

或者直接 `docker compose down` 后跑上游原镜像。

## 目录

```
nextemby/            NextEmby 破解镜像（Dockerfile + patched/core.so）
nextfind/            NextFind 破解镜像（Dockerfile + patched/libnf_core.so + templates/index.html）
docs/PATCHES.md      补丁表与偏移取证
docs/VERIFY.md       实测验证记录（容器 / 渲染 / API 三层）
docs/REBUILD.md      上游升级后如何重新定位补丁点
```

---

自用与自有实例部署。上游软件版权归 NextTeam，仓库只分发我自己产出的补丁差异文件，不包含上游完整镜像。
