# magic_v2_root

荣耀 Magic V2（`VER-AN10`，固件 `10.0.0.175`，内核 `5.15.180-android13-8-g1c54d617912d`）
用一条 adb 连接拿到**临时完整 root** 的最小工具：一个脚本、一个二进制、一份配置。

```
magicv2-root.sh   主机侧脚本（提权 / 以 root 执行命令）
bin/timer-shell   exploit，静态 aarch64，由 native/timer.c 构建
conf/timer.conf   这颗内核的符号地址与偏移
native/timer.c    exploit 源码（timerRoot 的 MIT 源码，针对这颗内核修改）
native/build.sh   构建脚本
LICENSE           上游 timerRoot 的 MIT 许可
```

## 自己构建

需要 [zig](https://ziglang.org/download/)（用它的 `zig cc` 做 aarch64 静态链接）：

```sh
ZIG=/path/to/zig sh native/build.sh        # 重新生成 bin/timer-shell
sha256sum bin/timer-shell                  # 05a018739677044e5acd88ddceb36d2fdc52a1e52c6576290a9582b50f773207
```

同一版本的 zig 构建结果与仓库里的二进制逐字节一致；换版本可能有差异，能跑就行。

## 要求

- 电脑上有 `adb`、`bash`、`md5sum`、`base64`。
- 手机开着 USB 调试，已授权这台电脑；**机型和内核版本必须完全一致**，脚本会检查。
- 不需要刷机、解锁 bootloader、装任何 APK。

## 用法

```sh
./magicv2-root.sh                  # 提权：推文件 → 等系统空闲 → 运行 → 验证，通常 1–3 分钟
./magicv2-root.sh id               # 之后：以 root 执行一条命令
./magicv2-root.sh -s               # 之后：逐行输入命令，exit 退出
./magicv2-root.sh -r               # 重启手机
```

提权成功的标志是最后打印的 `uid=0(root)`、`CapEff: ffffff8xxxxxxfff`、`Permissive`。

## 它做了什么

利用 CVE-2026-98260（exec 失败路径上 POSIX 定时器被提前释放）得到一次内核写，
竞争成功后对内核做 4 次 8 字节写入，然后子进程 exec 成常驻的 `rootd`，通过抽象 socket 接受命令：

| 写入 | 目标 | 效果 |
|---|---|---|
| 清零 | `cred+4` | uid/gid = 0 |
| 清零 | `cred+0x24` | 去掉 adb shell 的 `SECBIT_NOROOT`，否则 uid 0 exec 时拿不到 capability |
| 写入页地址+0xfff | `cred+0x40` cap_bset | exec 后 `CapEff` 含 DAC_OVERRIDE、DAC_READ_SEARCH、CHOWN、SETUID、SETPCAP、SYSLOG…（高位随地址，每次不同） |
| 写入页地址 | `selinux_state+0` | enforcing=0，策略和文件打标签保持原样 |

手机重启后这一切消失，下次开机需要重新跑。

## 成功率（一台机器上的实测）

提权的核心是一个竞争条件，天然是概率性的：

- 手机**空闲**时（负载 < 2、没有 dex2oat）：每次竞争约 40% 命中，4 次写入通常 1–3 分钟内完成；
  一次运行拿到完整 root 的概率约 70–80%，失败就再跑一次。
- 手机**忙**时（刚重启后的后台风暴、负载 15）：几乎 0 命中。脚本会等到空闲再开始，最多等 20 分钟。
- 拿到 root 之后是稳定的：曾连续运行 10 小时无异常。

## 失败时

- 日志出现 `parking without reap`：这一轮没成功，exploit 进程按设计永远挂着（它握着失效的内核节点，
  杀掉会往随机内存写）。脚本会以退出码 2 结束，**先重启手机、解锁，再跑**。
- 手机在运行中重启：内核竞争失败的少数情况，开机解锁后重试即可。
- 重启后 adb 要等你**解锁屏幕一次**才会回来。

## 规则

- 不要向 `/sys/fs/selinux/enforce` 写任何东西，不要 reload 策略。
- 不要杀挂起的 exploit 进程。
- 不要读整盘块设备（`/dev/block/sda`…），只读 `/dev/block/by-name/*`。
- 工具不联网、不上传任何数据；所有操作只在手机本机内存里。

## 来源

exploit 由 [timerRoot](https://github.com/173808933/timerRoot)（MIT，commit `10c3ba6`）的 `native/timer.c`
针对这颗内核修改后构建。`LICENSE` 是上游许可证，原样保留。
