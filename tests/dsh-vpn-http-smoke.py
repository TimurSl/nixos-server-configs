"""Exercise the patched app with isolated state and real HTTP requests."""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

root = pathlib.Path(sys.argv[1])
work = pathlib.Path(tempfile.mkdtemp(prefix='dsh-wg-smoke.', dir=os.environ['TMPDIR']))
(work / 'home').mkdir()
env = dict(os.environ, HOME=str(work / 'home'), DSH_HOME=str(work / 'home'))
url = 'http://127.0.0.1:13080'
def request(authority, origin):
    req = urllib.request.Request(url + '/api/settings.describe', data=json.dumps({'id': 'vpn-smoke', 'params': {}}).encode(), headers={'Host': authority, 'Origin': origin, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=10) as res:
            return res.status
    except urllib.error.HTTPError as exc:
        return exc.code
with (work / 'startup.log').open('w') as log:
    app = subprocess.Popen([str(root / 'bin/dsh'), 'web', '--no-open', '--host', '127.0.0.1', '--port', '13080'], env=env, stdout=log, stderr=log)
    try:
        for attempt in range(45):
            if app.poll() is not None:
                raise RuntimeError(f'app exited; see {work}/startup.log')
            try:
                urllib.request.urlopen(url, timeout=1).close()
                break
            except (urllib.error.URLError, TimeoutError):
                time.sleep(1)
        else:
            raise RuntimeError(f'app readiness timeout; see {work}/startup.log')
        for authority, expected in [('10.77.0.1:3080', 200), ('10.77.0.3:3080', 200), ('10.77.0.2:3080', 403)]:
            status = request(authority, 'http://' + authority)
            print(f'{authority} settings.describe: {status}', flush=True)
            assert status == expected
        status = request('10.77.0.1:3080', 'http://evil.example')
        print(f'hostile Origin: {status}', flush=True)
        assert status == 403
        print(f'Real HTTP smoke passed; isolated log: {work}/startup.log', flush=True)
    finally:
        app.terminate()
        try:
            app.wait(timeout=15)
        except subprocess.TimeoutExpired:
            app.kill()
            app.wait()
