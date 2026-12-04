#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""镜像内自检：确认 /app/app/libnf_core.so 的授权闸门已被 patch。

不依赖 capstone/unicorn，只用标准库按文件偏移核对字节——构建期 RUN 里跑。
exit 0 = 全部命中；exit 1 = 有缺失（构建失败，避免产出假破解镜像）。
"""
import sys

PATH = sys.argv[1] if len(sys.argv) > 1 else '/app/app/libnf_core.so'

EXPECT = [
    ('P1 nf_auth_require ', 0x15d00, '31c0c3'),
    ('P2 nf_auth_active  ', 0x15e20, '31c0c3'),
    # 2026-12-04 修正：结构体是 {int32 code; int32 active; int64 remaining; int64 lease_seq; int64 request_seq}
    # 第一版把 code 写成 1、active 写成 0，_native_auth.authorization_status 读出 active=False，
    # 前端 globalNetworkStatus.auth 因此一直是 unauthorized。
    ('P3 nf_auth_status  ', 0x16b10,
     'c70700000000' 'c7470401000000' '48c74708ffffff7f' '48c74710ffffff7f' '48c7471800000000'),
]

data = open(PATH, 'rb').read()
print('[verify] %s  size=%d' % (PATH, len(data)))

ok = True
for name, off, hexstr in EXPECT:
    got = data[off:off + len(hexstr) // 2].hex()
    hit = got == hexstr
    ok = ok and hit
    print('[verify] %-20s off=0x%06x expect=%s got=%s  %s'
          % (name, off, hexstr, got, 'OK' if hit else 'MISSING'))

anchor = data[0x19860:0x19860 + 44].decode('ascii', 'replace')
print('[verify] trust-anchor head: %s...' % anchor)

if not ok:
    print('[verify] FAILED —— 授权闸门未被 patch')
    sys.exit(1)
print('[verify] PASS —— 授权闸门已恒等放行')
