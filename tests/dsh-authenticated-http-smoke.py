"""Check the current DSH browser-auth flow using isolated state, without printing credentials."""
import http.client
import json
import os
import pathlib
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.parse

root = pathlib.Path(sys.argv[1])
work = pathlib.Path(tempfile.mkdtemp(prefix='dsh-auth-smoke.', dir=os.environ['TMPDIR']))
(work / 'home').mkdir()
with socket.socket() as reserved:
    reserved.bind(('127.0.0.1', 0))
    port = reserved.getsockname()[1]
env = dict(os.environ, HOME=str(work / 'home'), DSH_HOME=str(work / 'home'))

def request(path, host, origin=None, cookie=None, payload=None):
    headers = {'Host': host}
    if origin is not None:
        headers['Origin'] = origin
    if cookie is not None:
        headers['Cookie'] = cookie
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload)
    conn = http.client.HTTPConnection('127.0.0.1', port, timeout=15)
    try:
        conn.request('GET' if payload is None else 'POST', path, data, headers)
        response = conn.getresponse()
        return response.status, dict(response.getheaders()), response.read()
    finally:
        conn.close()

log_path = work / 'startup.log'
with log_path.open('w') as log:
    log_path.chmod(0o600)
    app = subprocess.Popen([str(root / 'bin/dsh'), 'web', '--no-open', '--host', '127.0.0.1', '--port', str(port), '--trusted-host', '10.77.0.1:3080'], env=env, stdout=log, stderr=log)
    try:
        token = None
        for attempt in range(90):
            if app.poll() is not None:
                raise RuntimeError(f'app exited; private startup log: {log_path}')
            token_match = re.search(r'[?&]token=([A-Za-z0-9_-]+)', log_path.read_text())
            if token_match:
                token = token_match.group(1)
                try:
                    if request('/', '10.77.0.1:3080')[0] == 401:
                        break
                except OSError:
                    pass
            time.sleep(1)
        else:
            raise RuntimeError(f'app readiness timeout; private startup log: {log_path}')
        authority = '10.77.0.1:3080'
        status, headers, _ = request('/?token=' + urllib.parse.quote(token), authority)
        assert status == 303, f'token exchange returned {status}'
        cookie = headers['set-cookie'].split(';', 1)[0]
        assert request('/', authority, cookie=cookie)[0] == 200
        envelope = {'type': 'client-request', 'rpcId': 'auth-smoke', 'method': 'settings/describe', 'payload': {'args': []}}
        endpoint = '/api/settings/describe'
        status = request(endpoint, authority, 'http://' + authority, payload=envelope)[0]
        assert status == 401, f'unauthenticated RPC returned {status}'
        status, _, body = request(endpoint, authority, 'http://' + authority, cookie, envelope)
        assert status == 200, f'authenticated settings RPC returned {status}'
        result = json.loads(body)
        assert result.get('type') == 'server-response', 'RPC response envelope missing'
        assert result.get('result', {}).get('ok') is True, 'settings RPC failed'
        assert request(endpoint, authority, 'http://evil.example', cookie, envelope)[0] == 403
        assert request(endpoint, '10.77.0.2:3080', 'http://10.77.0.2:3080', cookie, envelope)[0] == 403
        assert request(endpoint, '127.0.0.1:3080', 'http://127.0.0.1:3080', cookie, envelope)[0] == 401
        print('Current DSH HTTP: login redirect/cookie, authenticated settings, missing-cookie 401, hostile-Origin/untrusted-peer 403, authority-bound cookie passed')
    finally:
        app.terminate()
        try:
            app.wait(timeout=15)
        except subprocess.TimeoutExpired:
            app.kill()
            app.wait()
