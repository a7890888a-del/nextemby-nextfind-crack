# 上游升级后如何重新定位补丁点

补丁是**按文件偏移**打的，上游一升级偏移就变。仓库里的 `patched/*.so` 只对应：

- NextEmby `v4.8.3`（core sha256 `a9c1b7fe…`）
- NextFind `v3.8.3`（libnf_core sha256 `64e2a27b…`）

升级后按下面流程重新定位，脚本都在 `tools/` 里可以照抄思路。

## 1. 抓到新镜像

没有 docker 的机器也能拉（直接走 Registry v2 API，按层解包）：

```bash
python tools/pull_registry.py nextemby/nextemby vX.Y.Z ./rootfs
python tools/pull_registry.py nextemby/nextfind latest ./rootfs_nf
```

## 2. NextFind：`libnf_core.so` 是原生 C，符号还在 `.dynsym` 里

```bash
python - <<'PY'
from elftools.elf.elffile import ELFFile
elf = ELFFile(open("libnf_core.so","rb"))
for s in elf.get_section_by_name(".dynsym").iter_symbols():
    if s.name.startswith("nf_auth"):
        print(s.name, hex(s["st_value"]), s["st_size"])
PY
```

`nf_auth_require` / `nf_auth_active` 直接改入口 3 字节 `31 c0 c3`；
`nf_auth_status` 的结构体要重新确认（`{code, active, remaining, lease_seq, request_seq}` 是按
`_native_auth.authorization_status()` 的输出反推的，换版本先用容器内 probe 复测）：

```bash
docker exec -w /app nextfind-crack python -c \
 "import sys;sys.path.insert(0,'/app');from app import _native_auth as na;print(na.authorization_status())"
```

期望：`{'has_session': True, 'active': True, 'remaining_seconds': 2147483647, ...}`。
如果 `active` 是 False，说明结构体字段顺序变了，按输出的 `remaining/lease_seq` 反推。

## 3. NextEmby：Cython 模块靠 `PyMethodDef` 表定位

`.so` 里函数名仍在字符串表，但直接搜字符串找不到引用（Cython 用字符串表 + 重定位）。定位方法：

1. 搜目标名字符串的文件偏移 → 换算成 vaddr；
2. 扫 `.rela.dyn` 找 `r_addend == vaddr` 的 `R_X86_64_RELATIVE` 条目，其 `r_offset` 就是
   `PyMethodDef.name` 槽位；
3. `name_ptr + 8` 是函数指针，`+16` 是 flags（`0x82` = FASTCALL|KEYWORDS，`0x04` = NOARGS）。

拿到函数入口后，用 `mov rax,[GOT(_Py_True)]; ret` 覆盖入口 8 字节。
GOT 槽从 `.rela.dyn`/`.rela.plt` 里找 `_Py_TrueStruct` / `_Py_NoneStruct` 的重定位偏移。

验证是否命中：容器内

```bash
docker exec -w /app nextemby-crack python -c "import core; print(core.has_pro_capability())"
curl -s -L http://127.0.0.1:8091/login | grep -o 'isProUser = [a-z]*'
```

`isProUser = true` 才算真的过（模板 `{% if is_pro %}` 分支决定所有团队版按钮）。

## 4. 前端（NextFind）

`templates/index.html` 里搜这几个模式，按 `docs/PATCHES.md` 的替换表处理：

```
globalNetworkStatus.auth === 'unauthorized'
globalNetworkStatus.auth !== 'authorized'
!config.team_pro_key
if (!config.value.team_pro_key) {
```

## 5. 改完必须跑一次自检

```bash
docker compose build          # NextFind 的 Dockerfile 会在 build 阶段跑 nf-verify-patch
docker compose up -d
docker compose logs --tail 20 nextfind
```
