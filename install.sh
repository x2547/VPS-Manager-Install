#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077
version=1.1
asset=883665119
digest=fb9281976ccbfb7b75c2976dbf72553534c41afc781291ecc7e57661f8ca75ff
mode=${1:-install}
case "$mode" in
  --version) echo "$version"; exit 0 ;;
  install|update|uninstall) ;;
  *) echo 'Usage: bash install.sh [install|update|uninstall|--version]'; exit 2 ;;
esac
[[ $EUID == 0 && -d /run/systemd/system ]] || { echo '请在使用 systemd 的 Linux 上以 root 运行'; exit 1; }
# Bash may be reading this program from a pipe. Only prompts and the
# verified child installer may consume terminal input.
[[ -r /dev/tty ]] && (: </dev/tty) 2>/dev/null || { echo '需要交互式终端'; exit 1; }
config=/etc/vps-manager.conf
if [[ $mode == uninstall ]]; then
  [[ -f /etc/systemd/system/vps-manager.service ]] || { echo '未找到本机服务'; exit 1; }
  read -rp '移除 VPS-Manager 服务、程序、令牌配置及其备份？输入 REMOVE 确认: ' answer </dev/tty
  [[ $answer == REMOVE ]] || exit 1
  systemctl disable --now vps-manager.service
  rm -f /etc/systemd/system/vps-manager.service /usr/local/bin/vps-manager /etc/polkit-1/rules.d/49-vps-manager.rules "$config" "$config.bak"
  systemctl daemon-reload
  echo '已卸载。保留本地任务记录，请在 GitHub 撤销对应令牌。'
  exit 0
fi
case "$(uname -m)" in x86_64|aarch64|arm64) ;; *) echo '仅支持 x86_64、ARM64'; exit 1;; esac
if [[ -f $config ]]; then
  mode=update
  echo '检测到旧配置，将保留节点、运行令牌和重启权限。'
elif [[ $mode == update ]]; then
  echo '未找到旧配置，请先安装'; exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
read -rsp '下载令牌（私有管理仓库 Contents 只读）: ' key </dev/tty
echo
[[ $key =~ ^github_pat_[A-Za-z0-9_]+$ ]] || { echo '需要 fine-grained PAT'; exit 1; }
dest="$tmp/package"
url="https://api.github.com/repos/x2547/VPS-Manager/releases/assets/$asset"
opts=(--proto '=https' --silent --show-error --fail --connect-timeout 15 --max-time 180 --retry 2)
# Authenticate only the first request. Never forward the PAT to the storage host.
if ! redirect=$(printf 'Authorization: Bearer %s\n' "$key" | curl -q "${opts[@]}" -H @- -H 'Accept: application/octet-stream' -w '%{redirect_url}' -o "$dest" "$url"); then
  echo '下载失败，请检查网络和私有管理仓库的 Contents 读取权限。'; exit 1
fi
if [[ -n $redirect ]]; then
  [[ $redirect == https://* ]] || exit 1
  printf 'url = "%s"\n' "$redirect" | curl -q "${opts[@]}" --config - -L --proto-redir '=https' -o "$dest"
fi
printf '%s  %s\n' "$digest" "$dest" | sha256sum -c - || { echo '校验失败，停止安装'; exit 1; }
if [[ $mode == update ]]; then
  unset key
  bash "$dest" --update </dev/tty
else
  read -rsp '运行令牌（Issues 读写，直接回车沿用下载令牌）: ' runtime </dev/tty
  echo
  runtime=${runtime:-$key}
  unset key
  bash "$dest" --token-fd 3<<<"$runtime" </dev/tty
fi
