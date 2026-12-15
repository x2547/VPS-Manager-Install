"""Run the piped installer in a PTY without credentials, network or system changes."""
import hashlib, hmac, time, base64, json
from pathlib import Path
import tempfile
import pexpect

with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    fixture = root / 'package'
    fixture.write_text('''set -eu
if [[ $1 == --update ]]; then echo UPDATE_OK; exit 0; fi
[[ $1 == --token-fd ]]
read -r secret <&3
read -rp 'node? ' node
[[ $node == demo ]]
[[ $secret == "$EXPECTED" ]]
echo TEST_OK
''')
    source = Path('install.sh').read_text()
    start = source.index('[[ $EUID')
    source = source[:start] + source[source.index('\n',start):]
    source = source.replace('config=/etc/vps-manager.conf','config='+d+'/missing')
    source = source.replace('digest='+source.split('digest=')[1].splitlines()[0],
                            'digest='+hashlib.sha256(fixture.read_bytes()).hexdigest())
    source = source.replace('export PATH=/usr/sbin:/usr/bin:/sbin:/bin','')
    source = source.replace('/etc/vps-manager-mfa',d+'/auth').replace('/usr/local/lib/vps-manager/mfa.py',d+'/none')
    source = source.replace('if os.geteuid()!=0:', 'if False:').replace(' or st.st_uid or ', ' or False or ')
    def make_code(seed,step):
        mac=hmac.new(base64.b32decode(seed),step.to_bytes(8,'big'),hashlib.sha1).digest()
        off=mac[-1]&15
        return '%06d'%((int.from_bytes(mac[off:off+4],'big')&0x7fffffff)%1000000)
    def legacy(child):
        import shutil
        # Only the temporary fixture owns this state.
        seed='A'*32
        child.expect_exact('6 位')
        assert child.waitnoecho(timeout=1)
        current=int(time.time())//30
        if int(time.time())%30>=29:
            time.sleep(1.05)
            current=int(time.time())//30
        child.sendline(make_code(seed,current))
        child.expect_exact('动态码验证通过')
        assert (root/'auth/state.json').stat().st_mode & 0o777 == 0o600
        shutil.rmtree(root/'auth')
    mock = root / 'curl'
    mock.write_text('''#!/bin/bash
set -eu
read -r auth
[[ "$auth" == 'header = "Authorization: Bearer github_pat_dummy"' ]]
if [[ ${!#} == */contents/README.md && -n ${PROBE:-} ]]; then echo "$PROBE"; exit 0; fi
if [[ -n ${FAIL_STAGE:-} ]]; then
  case "${!#}" in
    */assets/*) exit 22 ;;
    */user) echo 200 ;;
    */VPS-Manager) echo "$FAIL_STAGE" ;;
    *) echo 404 ;;
  esac
  exit 0
fi
for arg do
  if [[ $arg == -o ]]; then cp "$(dirname "$0")/package" "$2"; exit 0; fi
  shift
done
exit 1
''')
    mock.chmod(0o700)
    (root/'entry').write_text(source)
    for separate in (False,True):
        expected = 'github_pat_other' if separate else 'github_pat_dummy'
        child = pexpect.spawn('/bin/bash',['-c',f'export PATH={d}:$PATH EXPECTED={expected}; cat {d}/entry | bash'],encoding='utf-8',timeout=5)
        for prompt,value in [('下载令牌','github_pat_dummy'),('运行令牌',expected if separate else '')]:
            child.expect_exact(prompt)
            assert child.waitnoecho(timeout=1)
            child.sendline(value)
        child.expect_exact('node? ')
        assert 'github_pat_' not in child.before
        child.sendline('demo')
        child.expect_exact('TEST_OK')
        child.expect(pexpect.EOF)
        child.close()
        assert child.exitstatus == 0
        print('PTY passed', 'separate' if separate else 'shared')
    for code, expected in [('404','当前令牌看不到'),('200','可访问仓库，但读取文件')]:
        child = pexpect.spawn('/bin/bash',['-c',f'export PATH={d}:$PATH FAIL_STAGE={code}; cat {d}/entry | bash'],encoding='utf-8',timeout=5)
        child.expect_exact('下载令牌')
        child.sendline('github_pat_dummy')
        child.expect_exact(expected)
        assert 'github_pat_' not in child.before
        child.expect(pexpect.EOF)
        child.close()
        assert child.exitstatus == 1
        print('404 diagnosis passed',code)
    (root/'auth').mkdir(mode=0o700)
    state=root/'auth/state.json'
    state.write_text(json.dumps(dict(secret='A'*32,used={},fail=0,last=-1,until=0)))
    state.chmod(0o600)
    (root/'missing').write_text('NODE=demo\nRESTART=no\n')
    child = pexpect.spawn('/bin/bash',['-c',f'export PATH={d}:$PATH; cat {d}/entry | bash -s -- update'],encoding='utf-8',timeout=5)
    child.expect_exact('下载令牌')
    assert child.waitnoecho(timeout=1)
    child.sendline('github_pat_dummy')
    legacy(child)
    child.expect_exact('UPDATE_OK')
    assert 'github_pat_' not in child.before
    child.expect(pexpect.EOF)
    child.close()
    assert child.exitstatus == 0
    assert (root/'missing').read_text() == 'NODE=demo\nRESTART=no\n'
    print('PTY update passed')
    for code in ('200','404'):
        config='NODE=demo\nTOKEN=github_pat_dummy\nRESTART=yes\n# preserve\n'
        (root/'missing').write_text(config)
        child=pexpect.spawn('/bin/bash',['-c',f'export PATH={d}:$PATH PROBE={code}; cat {d}/entry | bash -s -- update'],encoding='utf-8',timeout=5)
        if code=='404':
            child.expect_exact('下载令牌（')
            assert child.waitnoecho(timeout=1)
            child.sendline('github_pat_dummy')
        child.expect_exact('UPDATE_OK')
        assert 'github_pat_' not in child.before
        child.expect(pexpect.EOF)
        child.close()
        assert child.exitstatus==0 and (root/'missing').read_text()==config
        print('Reuse / fallback test passed',code)
