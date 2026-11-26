#!/bin/sh
# 构建 bin/timer-shell。需要 zig（zig cc 做 aarch64 静态链接），或用 CC= 指定自己的交叉编译器。
#   ZIG=/path/to/zig sh native/build.sh            → 覆盖 bin/timer-shell
#   CC=aarch64-linux-gnu-gcc sh native/build.sh /tmp/timer-shell
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
out=${1:-$root/bin/timer-shell}
cc=${CC:-}
[ -n "$cc" ] || {
    zig=${ZIG:-zig}
    command -v "$zig" >/dev/null 2>&1 || { echo "找不到 zig（也没设 CC=）" >&2; exit 1; }
    cc="$zig cc -target aarch64-linux-musl"
}
# shellcheck disable=SC2086
$cc -O2 -std=gnu11 -static -fno-stack-protector -fno-pic \
    -ffunction-sections -fdata-sections -I"$here" \
    "$here/timer.c" -o "$out" \
    -Wl,--gc-sections -Wl,-s -Wl,--build-id=none -Wl,-z,norelro -pthread
echo "built $out ($(wc -c < "$out" | tr -d ' ') bytes)"
