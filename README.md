# VPS-Manager 2.1 安装入口

本仓库提供固定版本的 Linux 安装引导脚本及测试。没有管理权限、访问凭据或绑定密钥。需要对私有发行包的访问权限。不要在公开 Issue、聊天、脚本参数或截图中提供令牌、验证码、绑定密钥和节点信息。

## 部署

支持 systemd Linux 的 x86_64 和 ARM64。需要 root 交互终端、Python 3.7+、Bash 4+、curl、CA 证书、gzip、coreutils、useradd、getent 和 nologin。校准系统及手机时间。先确保独立救援控制台可用。

向维护者独立核对本仓库的固定提交号与脚本 SHA-256。使用可信渠道保留的值，尤其在怀疑 GitHub 账号失陷时不要使用同一来源刚发布的新摘要。示例只在已有配置时更新。首次安装将末尾 update 改为 install。

```bash
(
  set -eu
  umask 077
  read -rp '固定提交 ' rev
  read -rp '可信 SHA-256 ' digest
  [[ $rev =~ ^[a-f0-9]{40}$ && $digest =~ ^[a-f0-9]{64}$ ]] || exit 1
  f=$(mktemp)
  trap 'rm -f "$f"' EXIT
  curl -qfsSL "https://raw.githubusercontent.com/x2547/VPS-Manager-Install/$rev/install.sh" -o "$f"
  printf '%s  %s\n' "$digest" "$f" | sha256sum -c -
  bash "$f" update
)
```

1. 输入仅管理仓库 Contents 只读的短期下载凭据。输入时不回显。
2. 首次运行会在本机显示一次设置密钥。使用 Google Authenticator 手动添加，按时间生成，每台单独绑定，离线保管恢复资料，清除终端历史显示。180 秒内输入新码确认绑定并授权程序包下载。后续下载仅要求输入当次动态码。引导脚本本身需要事先取得。
3. 下载包通过 SHA-256 校验后，首次安装另填独立的 Issues 读写运行凭据、节点代号和服务开关。升级会保留原配置。安装或更新前再输入新一组验证码，已使用的 30 秒时间步不会被重复接受。
4. 等待安全快照及私有回执。验证或确认输入等待 60 秒超时，首次绑定除外。错误五次锁定五分钟。没有任何需要将动态码发给 AI 的步骤。

## 维护与卸载

本机使用 `/usr/local/sbin/vps-admin verify` 验证绑定。更换设备使用 `/usr/local/sbin/vps-admin rotate`，分别验证旧码及新码。完整操作、恢复和安全边界见私有仓库 README、AGENTS、OPERATIONS、SECURITY 文档。切换工作组不必向 AI 重发任何密钥。

已绑定的主机可将上述命令的 update 改为 uninstall，输入 REMOVE 并完成动态码验证。保留验证器状态、服务账号、任务历史、备份与下载缓存。卸载后撤销不再需要的凭据。具备 root 访问权限的人能够绕过应用层控制，请另外保护云账号、SSH 及手机解锁。
