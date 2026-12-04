# 补丁表（取证级）

所有偏移都是**文件偏移**（这两个 .so 的 `.text` 段 `sh_addr == sh_offset`，所以文件偏移即虚拟地址）。

## NextFind `app/app/libnf_core.so`

- 上游 sha256：`64e2a27bbe8dbd4c53345c407564ac42734068a5d6a8156d97465d4a7aebf445`
- 补丁后 sha256：`f6a814260da31ae1b4af288916d03c023bd0c704c09243db879838f9f3ac6b87`
- 大小：121152（不变）

| id | 符号 | 偏移 | 原字节 | 补丁字节 | 说明 |
|---|---|---|---|---|---|
| P1 | `nf_auth_require` | `0x015d00` | `55 48 8d` | `31 c0 c3` | `int(int cap)`；原实现失败时 rc=9 并抛 `NativeAuthorizationError`，**0 = 允许** |
| P2 | `nf_auth_active` | `0x015e20` | `55 48 8d` | `31 c0 c3` | 返回 0 = 有效 |
| P3 | `nf_auth_status` | `0x016b10` | `55 48 8d 2d 88 76 00 00 53 48 89 fb 48 89 ef 48 83 ec 08 e8 18 c8 fe ff 85 c0 0f 85 04 1e ff ff 48 8b 3d 49 76 00 00 48` | 见 README 40 字节 | 写 `{code=0, active=1, remaining=0x7fffffff, lease_seq=0x7fffffff, request_seq=0}` |

调用链取证：`auth_v4.require_v4_capability` → `_native_auth.require_operation` → `nf_auth_require`；
`_native_auth.so` 里 `0xda78` 处 `call nf_auth_require` 后 `test ebx,ebx; jne -> 抛 NativeAuthorizationError`。

## NextEmby `app/core.cpython-312-x86_64-linux-gnu.so`

- 上游 sha256：`a9c1b7fe8c6a612b413d24172e142ff7075cf0ddaf4d26dd21c0a8acc8204c0c`
- 补丁后 sha256：`0f2c05f125c6b732f467b8b93836e91c0e147f62c320ef2b25e788c0001b8488`
- 大小：7091976（不变）

| id | Python 名 / 作用 | 偏移 | 原字节 | 补丁字节 |
|---|---|---|---|---|
| P1 | `has_pro_capability` | `0x04b9f0` | `41 57 66 0f ef c0 48 8d` | `48 8b 05 31 a5 66 00 c3` |
| P2 | `require_pro_capability` | `0x04a3f0` | `41 57 66 0f ef c0 48 8d` | `48 8b 05 09 bb 66 00 c3` |
| P3 | `is_pro`（`templates/spa.html` 的 `is_pro` 来源） | `0x1fa280` | `41 57 48 8d 05 17 32 4d` | `48 8b 05 a1 bc 4b 00 c3` |

GOT 槽（`R_X86_64_GLOB_DAT` 重定位，已核对符号名）：

- `_Py_TrueStruct` @ `0x6b5f28`
- `_Py_NoneStruct` @ `0x6b5f00`
- `_Py_FalseStruct` @ `0x6b5ed0`

注桩形式：`48 8b 05 <disp32> c3` = `mov rax,[rip+disp]; ret`，正好 8 字节覆盖函数入口。
`disp = GOT槽 - (入口偏移 + 7)`。CPython 3.12 的 True/None 为 immortal，无需 `Py_INCREF`。

## 前端 `nextfind/templates/index.html`

匹配计数（上游 → 补丁后）：

| 原字符串 | 替换为 | 次数 |
|---|---|---|
| `globalNetworkStatus.auth === 'unauthorized'` | `false` | 8 |
| `globalNetworkStatus.auth !== 'authorized'` | `false` | 6 |
| `globalNetworkStatus.auth === 'authorized'` | `true` | 2 |
| `!config.team_pro_key` | `false` | 10 |
| `auth: 'checking'` | `auth: 'authorized'` | 1 |
| `if (!config.value.team_pro_key) {` | `if (false) {` | 2 |
| `team_pro_key: ''` | `team_pro_key: 'NEXTFIND-CRACKED'` | 2 |
| `.team_pro_key \|\| ''` | `.team_pro_key \|\| 'NEXTFIND-CRACKED'` | 2 |
| `v-if="config.team_pro_key && config.notification` | `v-if="config.notification` | 1 |

原文件备份为 `templates/index.html.orig`。

## 明确禁用（实测打坏过）

| 位置 | 补丁 | 后果 |
|---|---|---|
| `enforce_user_limit_check` `0x4d940` | → `Py_True` / `Py_False` / `Py_None` | `/api/system/check_limit_status` 变 `{"limit_breached": true}`，页面红条「用户数量超限，客户端访问已被强制拦截」 |
| `enforce_lb_limit_check` `0x52fa0` | → `Py_None` | 同上（属限制检查，保留原实现即 false） |
| `libne_playback_guard.so` `EVP_DigestVerify@plt` `0xdf88` | `b8 01 00 00 00` | 启动即崩：`Could not read the bound configuration database` |
| `libnf_core.nf_auth_begin_heartbeat` `0x16320` | `31 c0 c3` | 续租日志未消失，重试间隔反而 30/60s |
| `auth_v4.run_free_heartbeat_if_unlicensed` `0x9aa80` | 返回 None | 续租日志未消失，退避 30→60→120 照旧 |
