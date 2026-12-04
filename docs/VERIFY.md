# 实测验证记录

环境：fnOS 6.18.18（Debian 12 系）/ Docker 28.5.2 / x86_64 / 8 核 7.8G
时间：2026-12-04

## 一、NextEmby（8091）

### 容器
```
Status=running   Restarts=0   0.0.0.0:8091->8091/tcp
```

### 服务端渲染（templates/spa.html 的 is_pro 分支）
```
isProUser = true
isProActivated" value="true"
onclick="handleBackup()"                     ×2   （团队版导出按钮走真实函数）
残留「数据导出为团队版功能」                    0 处
#overclockMode        无 disabled
#openRegistration     无 disabled
```

### API（带 admin_sid；`/login` 免密 302）
```
POST /api/backup/export               200   真实加密备份体（220B）
POST /api/backup/preview             422   field required: file（路由通，非授权拦截）
GET  /api/system/check_limit_status  200   {"limit_breached": false}
GET  /api/system/heir_pool_count     200   {"status":"success","count":0}
GET  /api/stats?refresh=true         200   真实统计
```
前端引用的 49 个 API 逐个 GET 探测：无 403 / 无 500 / 无授权拦截响应。

### 容器内
```
core.has_pro_capability()  -> True
core.require_pro_capability() -> None
```

## 二、NextFind（8092）

### 容器
```
Status=running   Restarts=0   0.0.0.0:8092->8092/tcp
```

### 原生授权链
```
system_mode                  -> SYS_PRO_ACTIVE
require_valid_authorization  -> None
require_operation(0..5)      -> None ×6
nf_auth_status               -> code=0 active=1 remaining=2147483647 lease_seq=2147483647
```

### 渲染后 DOM
```
可见文本「需先激活授权」        0 处
可见文本「团队版功能，请先激活」  0 处
NextBOT 按钮                  「添加机器人」
RSS 按钮                      「添加 RSS」
```
前端引用的 56 个 API 未认证探测：无 403 / 无 500（401 = 需要 115 登录，不是授权拦截）。

## 三、构建期自检

NextFind 镜像 build 时执行 `nf-verify-patch`，逐偏移核对 P1/P2/P3 字节，不匹配直接构建失败：

```
[verify] P1 nf_auth_require  off=0x015d00 expect=31c0c3 got=31c0c3  OK
[verify] P2 nf_auth_active   off=0x015e20 expect=31c0c3 got=31c0c3  OK
[verify] P3 nf_auth_status   off=0x016b10 expect=c70700000000c747040100000048c74708ffffff7f48c74710ffffff7f48c7471800000000 got=... OK
[verify] PASS —— 授权闸门已恒等放行
```

## 四、排错备忘（踩过的坑）

1. **Windows 构建 COPY 进来的 .so 是 `0000` 权限** → Python `dlopen` 失败，容器 `EXIT 1`，日志只停在
   `Starting application...`。必须 `chmod 0755`。
2. **NextEmby 的 `/app` 顶层不能放 `.py`** → 宿主启动扫描到未登记 `.py` 就静默 `_exit(1)`（无 traceback）。
   在 upstream 镜像里 `echo '# x' > /app/x.py` 即可复现；`.json` 文件不受影响。
3. **`enforce_user_limit_check` 不要打**（见 PATCHES.md 的禁用表）。
4. **`libne_playback_guard.so` 的验签调用不要替换**（启动崩）。
