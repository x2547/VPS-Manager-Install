# VPS-Manager 安装入口 · 2.0

仅适用于获得私有发行包访问权限的用户。管理程序、节点数据和任务记录不在此仓库。不要在公开 Issue 中提交凭据或节点信息。

在 Linux x86_64 或 ARM64 主机上通过交互式 root 终端运行。依赖 systemd、Bash、curl 7.55+、CA 证书、gzip、sed 和 coreutils。建议先查看脚本再运行。

```bash
curl -qfsSL https://raw.githubusercontent.com/x2547/VPS-Manager-Install/main/install.sh | bash
```

安装入口校验固定版本的 SHA256。首次安装输入仅管理仓库 Contents 只读的短期下载令牌，再输入独立的 Issues 读写运行令牌。也可在同一枚细粒度令牌授予这两项权限，第二次直接回车。请勿将令牌作为参数传入。运行令牌由本机服务保存，重启权限默认关闭。

重复执行自动更新至 2.0，沿用旧配置。卸载时将末尾的 bash 换成 bash -s -- uninstall 并输入 REMOVE，随后撤销令牌。卸载保留本地任务记录。

若旧版安装脚本未显示下载令牌提示而将输入作为命令执行，请立即撤销误输入的令牌。只有看见下载令牌提示后才输入新令牌，输入时屏幕不会显示字符。

## 从旧版更新

```bash
curl -qfsSL https://raw.githubusercontent.com/x2547/VPS-Manager-Install/main/install.sh | bash -s -- update
```

只在已有配置时更新。按提示输入有效的下载令牌。保留节点代号、运行令牌与重启策略。更新重启管理程序并分别展示本机和管理服务的只读诊断。不会重启被检查的服务。
升级需要 useradd、getent 和 nologin，创建不可登录的专用服务账号，卸载后保留该账号和本机标记以供重新安装。

2.0 更新会运行只读安全巡检并启用每日检查。需要 Python 3.7+。只向私有仓库回传固定统计，缺少 ClamAV 时跳过病毒特征扫描。新增维护操作仅由本机管理员确认执行。升级时请预留几分钟，避免中途断开。
