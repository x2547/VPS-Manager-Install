"""Run the piped installer in a PTY without credentials, network or system changes."""
import hashlib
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
    mock = root / 'curl'
    mock.write_text('''#!/bin/bash
set -eu
read -r auth
[[ "$auth" == 'header = "Authorization: Bearer github_pat_dummy"' ]]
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
    (root/'missing').write_text('NODE=demo\nRESTART=no\n')
    child = pexpect.spawn('/bin/bash',['-c',f'export PATH={d}:$PATH; cat {d}/entry | bash -s -- update'],encoding='utf-8',timeout=5)
    child.expect_exact('下载令牌')
    assert child.waitnoecho(timeout=1)
    child.sendline('github_pat_dummy')
    child.expect_exact('UPDATE_OK')
    assert 'github_pat_' not in child.before
    child.expect(pexpect.EOF)
    child.close()
    assert child.exitstatus == 0
    assert (root/'missing').read_text() == 'NODE=demo\nRESTART=no\n'
    print('PTY update passed')
