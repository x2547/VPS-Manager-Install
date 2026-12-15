# VPS-Manager 3.4 安装入口

本仓库提供固定版本的 Linux 安装引导脚本及测试。没有管理权限、访问凭据或绑定密钥。需要对私有发行包的访问权限。不要在公开 Issue、聊天、脚本参数或截图中提供令牌、验证码、绑定密钥和节点信息。

## 部署

支持 systemd Linux 的 x86_64 和 ARM64。需要 root 交互终端、OpenSSL、Python 3.7+、Bash 4+、curl、CA 证书、gzip、coreutils、useradd、getent 和 nologin。校准系统及手机时间。先确保独立救援控制台可用。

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

1. 更新优先尝试已有运行凭据，不新增权限。已有凭据能读取仓库时无需重新输入。首次安装或读取检查失败时，输入仅管理仓库 Contents 只读的短期下载凭据。输入时不回显。
2. 若已绑定旧版本机验证器，下载和安装分别使用一组新动态码，旧绑定继续有效。未绑定时无需 Google Authenticator，核对安装包后输入 INSTALL 确认。
3. 首次安装填写独立的 Issues 读写运行凭据、节点代号和服务开关。升级保留原配置。等待本机安全快照与上报。
4. 仅从可信私有发行页获取安卓验证器并核对摘要。仅首次绑定或更换设备时在可信 root 终端运行 vps-admin pair，先粘贴手机公钥并核对指纹，再在手机中添加终端给出的主机配对串并比对主机指纹。旧版已绑定的节点配对时仍要单独验证。
5. 通过私有仓库 MOBILE.md 的 check 任务验证签名。日常审批无需终端。服务器撤销使用 vps-admin unpair。请保留独立的云控制台救援入口。

同一台主机只升级服务端时保留已有配置及配对。若换用不同签名或包名的手机应用，请先保留旧应用，再在可信终端按私有手册逐机绑定新公钥。不要把令牌、配对串或面板地址发送到聊天。

## 维护与卸载

完整操作、恢复和安全边界见私有仓库。需要本机动态码备用审批可运行 vps-admin enroll-local。该选项启用后本机管理、安装和配对需要动态码，安卓日常审批仍然使用生物识别。

请先撤销设备绑定并等待所有任务结束，再将上述命令的 update 改为 uninstall，输入 REMOVE 并按原绑定要求验证。保留本机验证器状态、任务历史、服务账号、备份与下载缓存。撤销不再需要的凭据。具备 root 访问权限的人能够绕过应用层控制，请另外保护云账号、SSH 及手机解锁。
