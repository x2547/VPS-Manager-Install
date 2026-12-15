# VPS-Manager 安装入口 · 1.1

仅适用于获得私有发行包访问权限的用户。管理程序、节点数据和任务记录不在此仓库。不要在公开 Issue 中提交凭据或节点信息。

在 Linux x86_64 或 ARM64 主机上通过交互式 root 终端运行。依赖 systemd、Bash、curl 7.55+、CA 证书、gzip、sed 和 coreutils。建议先查看脚本再运行。

```bash
curl -qfsSL https://raw.githubusercontent.com/x2547/VPS-Manager-Install/main/install.sh | bash
```

安装入口校验固定版本的 SHA256。首次安装输入仅管理仓库 Contents 只读的短期下载令牌，再输入独立的 Issues 读写运行令牌。也可在同一枚细粒度令牌授予这两项权限，第二次直接回车。请勿将令牌作为参数传入。运行令牌由本机服务保存，重启权限默认关闭。

重复执行自动更新至 1.1，沿用旧配置。卸载时将末尾的 bash 换成 bash -s -- uninstall 并输入 REMOVE，随后撤销令牌。卸载保留本地任务记录。
