#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077
version=3.4
asset=887467153
digest=0108f3cc25ccd634d9e5afdb31600ad96b91b2a8a0faa6fc8c8b7bc174b2ed5c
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
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ -x /usr/bin/python3 ]] || { echo '需要 Python 3.7+'; exit 1; }
auth() {
  if [[ -f /usr/local/lib/vps-manager/mfa.py ]]; then
    /usr/bin/python3 -I -B /usr/local/lib/vps-manager/mfa.py "$1" </dev/tty
  else
    /usr/bin/python3 -I -B -c "$(cat <<'BOOTSTRAP'
"""Local-only TOTP gate. No API credentials, no network, no session cache."""
import base64, contextlib, fcntl, hashlib, hmac, json, os, re, secrets
import signal, stat, sys, tempfile, termios, time
from pathlib import Path

ROOT=Path("/etc/vps-manager-mfa")
def reject(message):
    raise SystemExit(message)

def otp(secret, step):
    digest=hmac.new(base64.b32decode(secret),step.to_bytes(8,'big'),hashlib.sha1).digest()
    i=digest[-1]&15
    return '%06d'%((int.from_bytes(digest[i:i+4],'big')&0x7fffffff)%1000000)

def prompt(label,seconds=60):
    fd=sys.stdin.fileno()
    if not os.isatty(fd): reject('必须使用本机交互终端')
    old=termios.tcgetattr(fd)
    new=old[:]
    new[3]&=~(termios.ECHO|termios.ECHONL)
    def expired(*_):raise TimeoutError()
    previous=signal.signal(signal.SIGALRM,expired)
    try:
        termios.tcsetattr(fd,termios.TCSAFLUSH,new)
        signal.alarm(seconds)
        print(label,end='',file=sys.stderr,flush=True)
        raw=os.read(fd,128)
        if not raw.endswith(b'\n'):reject('输入中断')
        return raw[:-1].decode('ascii','replace')
    except TimeoutError:reject('验证超时，申请已退出')
    finally:
        signal.alarm(0)
        termios.tcsetattr(fd,termios.TCSAFLUSH,old)
        signal.signal(signal.SIGALRM,previous)
        print(file=sys.stderr)

def commit(state):
    fd,name=tempfile.mkstemp(dir=ROOT)
    try:
        with os.fdopen(fd,'w') as f:
            json.dump(state,f)
            f.flush()
            os.fsync(f.fileno())
        os.replace(name,ROOT/'state.json')
        directory=os.open(ROOT,os.O_DIRECTORY|os.O_RDONLY)
        try:os.fsync(directory)
        finally:os.close(directory)
    finally:
        if os.path.exists(name):os.unlink(name)

@contextlib.contextmanager
def locked():
    if os.geteuid()!=0:reject('仅本机管理员可验证')
    os.umask(0o077)
    ROOT.mkdir(mode=0o700,exist_ok=True)
    st=ROOT.lstat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid or st.st_mode&0o077:reject('验证目录权限异常')
    with open(ROOT/'lock','a') as f:
        try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:reject('另一个操作正在验证')
        yield

def initial(secret):
    return dict(secret=secret,last=-1,fail=0,until=0,used={})

def consume(state,value,now,job=None):
    if now<state['until']:reject('尝试过多，稍后再试')
    if job and job in state['used']:reject('此任务已使用')
    step=int(now)//30
    if not re.fullmatch('[0-9]{6}',value) or not hmac.compare_digest(otp(state['secret'],step),value):
        state['fail']+=1
        if state['fail']>=5:
            state.update(fail=0,until=int(now)+300)
        return False
    if step<=state['last']:reject('当前时间步已使用，等待下一组验证码并重新发起')
    state.update(last=step,fail=0,until=0)
    state['used']={k:v for k,v in state['used'].items() if v>now-86400}
    if job:state['used'][job]=int(now)
    return True

def verify(label,job=None,enroll=False,rotate=False):
    with locked():
        path=ROOT/'state.json'
        exists=os.path.lexists(path)
        if exists:
            st=path.lstat()
            if not stat.S_ISREG(st.st_mode) or st.st_uid or st.st_mode&0o077:reject('密钥文件权限异常')
            state=json.loads(path.read_text())
            if state['until']>time.time():reject('连续失败，已暂时锁定')
            if job and job in state['used']:reject('此任务已使用')
            if int(time.time())//30<=state['last']:
                print('等待 Google Authenticator 显示下一组验证码后再输入。',file=sys.stderr)
            value=prompt(label+' | Google Authenticator 6 位码（60 秒）: ')
            ok=consume(state,value,time.time(),job)
            commit(state)
            if not ok:reject('动态码错误或过期；请核对自动校时')
            if not rotate:return
        elif not enroll or (ROOT/'enrolled').exists():
            reject('未绑定或验证状态缺失，拒绝操作')
        secret=base64.b32encode(secrets.token_bytes(20)).decode()
        print('在 Google Authenticator 手动添加，按时间生成。每台机器单独保存，勿截图或转发。',file=sys.stderr)
        print('一次性显示设置密钥 '+secret,file=sys.stderr)
        new=initial(secret)
        if exists:new['used']=state['used']
        value=prompt('绑定并确认 '+label+'，输入新 6 位码（180 秒）: ',180)
        if not consume(new,value,time.time()):reject('绑定未完成，未保存新密钥')
        commit(new)
        (ROOT/'enrolled').touch(mode=0o600)
        print('已绑定。请清除终端回滚记录。',file=sys.stderr)

if __name__=='__main__':
    if not sys.stdin.isatty() or len(sys.argv)!=2:reject('缺少本机终端或操作')
    labels={'download':'下载管理程序','apply':'安装或更新管理程序','uninstall':'卸载管理程序','rotate':'更换验证器','verify':'仅测试验证器'}
    action=sys.argv[1]
    if action not in labels:reject('未知操作')
    verify(labels[action],enroll=action=='download',rotate=action=='rotate')
    print('动态码验证通过。',file=sys.stderr)
BOOTSTRAP
)" "$1" </dev/tty
  fi
}

if [[ $mode == uninstall ]]; then
  [[ -f /etc/systemd/system/vps-manager.service ]] || { echo '未找到本机服务'; exit 1; }
  read -t 60 -rp '移除 VPS-Manager 服务、程序、令牌配置及其备份？输入 REMOVE 确认: ' answer </dev/tty
  [[ $answer == REMOVE ]] || exit 1
  if [[ -e /etc/vps-manager-mfa/state.json || -e /etc/vps-manager-mfa/enrolled ]]; then auth uninstall; fi
  if [[ -f /etc/systemd/system/vps-manager-mobile.socket ]]; then
    systemctl disable --now vps-manager-mobile.socket
    rm -f /etc/systemd/system/vps-manager-mobile{.socket,@.service} /usr/local/lib/vps-manager/mobile.py
  fi
  systemctl disable --now vps-manager.service
  if [[ -f /etc/systemd/system/vps-manager-health.timer ]]; then
    systemctl disable --now vps-manager-health.timer
    systemctl stop vps-manager-health.service
    rm -f /etc/systemd/system/vps-manager-health.{service,timer} /usr/local/lib/vps-manager/audit.py /usr/local/sbin/vps-admin /run/vps-manager-health/summary
  fi
  rm -f /usr/local/lib/vps-manager/approval.py /usr/local/lib/vps-manager/mfa.py
  rm -f /etc/systemd/system/vps-manager.service /usr/local/bin/vps-manager /etc/polkit-1/rules.d/49-vps-manager.rules "$config" "$config.bak"
  systemctl daemon-reload
  echo '已卸载。保留验证器绑定和本地任务记录，请在 GitHub 撤销对应令牌。'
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
dest="$tmp/package"
url="https://api.github.com/repos/x2547/VPS-Manager/releases/assets/$asset"
opts=(--proto '=https' --silent --show-error --fail --connect-timeout 15 --max-time 180 --retry 2)
# Authenticate only the first request. Never forward the PAT to the storage host.
github_request() {
  printf 'header = "Authorization: Bearer %s"\n' "$key" | curl -q "${opts[@]}" -K - "$@"
}
probe() {
  github_request -o /dev/null -w '%{http_code}' "https://api.github.com/$1" 2>/dev/null || true
}
reuse=no
key=
if [[ $mode == update ]]; then
  key=$(sed -n 's/^TOKEN=//p' "$config")
fi
if [[ ! $key =~ ^github_pat_[A-Za-z0-9_]+$ ]]; then
read -t 60 -rsp '下载令牌（私有管理仓库 Contents 只读）: ' key </dev/tty
echo
[[ $key =~ ^github_pat_[A-Za-z0-9_]+$ ]] || { echo '需要 fine-grained PAT'; exit 1; }
else
  reuse=yes
fi
if [[ -e /etc/vps-manager-mfa/state.json || -e /etc/vps-manager-mfa/enrolled ]]; then auth download; fi
if [[ $reuse == yes && $(probe repos/x2547/VPS-Manager/contents/README.md) != 200 ]]; then
  echo '现有令牌未通过读取检查，请单独输入下载令牌，不会修改配置。'
read -t 60 -rsp '下载令牌（私有管理仓库 Contents 只读）: ' key </dev/tty
echo
[[ $key =~ ^github_pat_[A-Za-z0-9_]+$ ]] || { echo '需要 fine-grained PAT'; exit 1; }
fi
if ! redirect=$(github_request -H 'Accept: application/octet-stream' -w '%{redirect_url}' -o "$dest" "$url"); then
  repo='repos/x2547/VPS-Manager'
  identity=$(probe user)
  access=$(probe "$repo")
  contents=$(probe "$repo/contents/README.md")
  release=$(probe "$repo/releases/tags/v3.4")
  echo "诊断：身份=$identity 私有仓库=$access 文件=$contents 发布=$release"
  if [[ $identity == 401 || $access == 401 ]]; then
    echo '令牌无效、过期或已撤销。请核对新令牌。'
  elif [[ $access == 404 ]]; then
    echo '当前令牌看不到私有管理仓库，请检查 Resource owner 和 Only select repositories 中的 VPS-Manager，勿选 VPS-Manager-Install。'
  elif [[ $access == 200 && $contents != 200 && $release != 200 ]]; then
    echo '可访问仓库，但读取文件和发布包失败。检查 Contents: Read-only 及 API 限流。'
  elif [[ $release == 200 ]]; then
    echo '可访问发布页，附件下载失败。请改用浏览器下载私有 Release v3.4 的 install.sh。'
  else
    echo '请检查网络、GitHub 访问限制和发布页。'
  fi
  exit 1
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
  read -t 60 -rsp '运行令牌（Issues 读写，直接回车沿用下载令牌）: ' runtime </dev/tty
  echo
  runtime=${runtime:-$key}
  unset key
  bash "$dest" --token-fd 3<<<"$runtime" </dev/tty
fi
