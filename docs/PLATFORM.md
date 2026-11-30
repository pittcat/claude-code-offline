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
## zvec-grep 运行边界

随包 zvec-grep `0.3.1` 使用 x86_64 glibc Linux 官方 npm payload，其二进制带有指向包内 `lib/` 的 RUNPATH；安装器通过包装脚本定位真实二进制，因此从命令目录符号链接或任意工作目录启动均可。上游 Linux x64 发布面向 glibc 2.28；本项目目标 glibc 2.31+ 覆盖该下限。当前 zvec-grep 动态依赖还引用 `GLIBCXX_3.4.25`，对应 libstdc++ 运行库（GCC 9+）；目标机应提供较新的系统 libstdc++。

包内包含 `local/potion-code-16m-v2` 的已校验 CPU/direct 嵌入模型与 tokenizer；安装时复制到用户可写缓存，首次索引或语义搜索不需要公网。CUDA 插件、其他本地模型和远程 embedding 不随包提供；这些功能需要用户显式配置可达的下载源或内网 embedding 服务。
