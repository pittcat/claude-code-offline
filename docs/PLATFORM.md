# 平台要求与系统依赖

## 支持范围

v1.0 只支持：

- Ubuntu x86_64
- Ubuntu 20.04 或更新版本
- glibc 2.31 或更新版本
- Linux x86-64 ELF 执行环境

构建验证机：Ubuntu 24.04、glibc 2.39、kernel x86_64。

不支持或未验证：Windows、macOS、ARM64、非 Ubuntu 发行版、glibc 2.31 以下环境。

## 动态库依赖

当前 artifacts 在本机 `ldd` 观察到的外部系统库均来自 glibc 家族：

- `linux-vdso.so.1`
- `ld-linux-x86-64.so.2`
- `libc.so.6`
- `libm.so.6`
- `librt.so.1`
- `libdl.so.2`
- `libpthread.so.0`
- `libutil.so.1`（Python）

未观察到对系统 OpenSSL、zlib、ncurses、readline 等额外动态库的硬依赖；Python runtime 自带相应库或静态链接。ripgrep 使用静态 musl 官方 release，`ldd` 显示 statically linked，因此不依赖目标机 glibc 版本之外的系统库。不同 Ubuntu 版本仍必须以 `scripts/detect-platform.sh` 和安装 smoke test 为准。

## 安装所需系统命令

安装和运行脚本需要常见用户态命令：`bash`、`sh`、`tar`、`sha256sum`、`curl`、`sed`、`awk`、`grep`、`find`、`stat`、`cut`、`tr`、`sort`、`cp`、`mv`、`rm`、`mkdir`、`readlink`。 Claude Code 的编码工作流按任务可能需要项目自身工具链（例如 C fixture 使用 `gcc`/`make`），这些不是安装器依赖。

## 磁盘与目录

- 发布 tar.gz 约 380MiB。
- 解压后约 703MiB。
- 安装默认要求至少 1600MiB 可用空间，可用 `./install.sh --min-disk-mb` 调整检查阈值。
- 用户安装不要求 root；管理员模式 `/opt/cc-offline-kit` 明确要求 root。
