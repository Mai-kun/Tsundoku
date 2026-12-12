"""Verify the nginx template and a published Linux server with disposable credentials."""

import contextlib
import http.client
import json
import os
from pathlib import Path
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time


HOST = "tsundoku.example.org"


def available_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


class FixtureTLS(http.client.HTTPSConnection):
    def connect(self):
        raw = socket.create_connection(("127.0.0.1", self.port), self.timeout)
        try:
            self.sock = self._context.wrap_socket(raw, server_hostname=self.host)
        except BaseException:
            raw.close()
            raise


def request(connection, path, method="GET", body=None, headers=None):
    with contextlib.closing(connection) as client:
        payload = json.dumps(body).encode() if body is not None else None
        client.request(method, path, body=payload, headers={"Content-Type": "application/json", **(headers or {})})
        with client.getresponse() as response:
            return response.status, response.headers, response.read()


@contextlib.contextmanager
def process(command, log_path, **options):
    with log_path.open("wb") as log, subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, **options) as child:
        try:
            yield child
        finally:
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait(timeout=5)


def verify(binary, evidence):
    template = Path(__file__).resolve().parents[1] / "deploy/nginx/tsundoku.conf.example"
    with tempfile.TemporaryDirectory(prefix="tsundoku-remote-") as work:
        root = Path(work)
        artifact = root / binary.name
        shutil.copy2(binary, artifact)
        for directory in (binary.parent, binary.parent / "lib"):
            if not directory.is_dir():
                continue
            target = root if directory == binary.parent else root / "lib"
            target.mkdir(exist_ok=True)
            for entry in directory.glob("*.so*"):
                if entry.is_file():
                    if not entry.resolve().is_relative_to(binary.parent):
                        raise RuntimeError("Runtime library escapes the published artifact")
                    shutil.copy2(entry, target / entry.name)

        cert, key = root / "cert.pem", root / "cert-key.pem"
        subprocess.run(["openssl", "req", "-new", "-x509", "-nodes", "-days", "1", "-newkey", "rsa:2048",
                        "-subj", f"/CN={HOST}", "-addext", f"subjectAltName=DNS:{HOST}",
                        "-keyout", str(key), "-out", str(cert)], check=True, capture_output=True)
        context = ssl.create_default_context(cafile=str(cert))

        backend, clear, secure = [available_port() for _ in range(3)]
        if len({backend, clear, secure}) != 3:
            raise RuntimeError("Selected fixture ports overlap")
        nginx_config = root / "nginx.conf"
        server_config = template.read_text(encoding="utf-8").replace("listen 80", f"listen 127.0.0.1:{clear}")
        server_config = server_config.replace("listen 443", f"listen 127.0.0.1:{secure}")
        server_config = server_config.replace("127.0.0.1:5000", f"127.0.0.1:{backend}")
        server_config = server_config.replace("/etc/tsundoku/tls/fullchain.pem", str(cert))
        server_config = server_config.replace("/etc/tsundoku/tls/privkey.pem", str(key))
        temp_paths = "\n".join(f"{kind}_temp_path {root / kind};" for kind in
                               ("client_body", "proxy", "fastcgi", "uwsgi", "scgi"))
        nginx_config.write_text(f"pid {root / 'nginx.pid'};\nerror_log stderr;\nevents {{}}\n"
                                f"http {{\n{temp_paths}\naccess_log off;\n{server_config}\n}}\n", encoding="utf-8")
        nginx = ["nginx", "-p", str(root), "-c", str(nginx_config)]
        subprocess.run([*nginx, "-t"], check=True, capture_output=True)
        launch = [str(artifact), "--headless", "--host", "127.0.0.1", "--port", str(backend), "--data-dir", str(root / "data")]
        env = {**os.environ, "DOTNET_RUNNING_IN_CONTAINER": "false", "ASPNETCORE_ENVIRONMENT": "Production",
               "TSUNDOKU_REMOTE_HTTPS_HOST": HOST, "TSUNDOKU_TRUSTED_PROXIES": "127.0.0.1"}

        def direct():
            return http.client.HTTPConnection("127.0.0.1", backend, timeout=5)

        def edge(tls=context):
            return FixtureTLS(HOST, secure, timeout=8, context=tls)

        def await_ready(server):
            for _ in range(100):
                if server.poll() is not None:
                    raise RuntimeError(f"Native fixture exited: {server.returncode}")
                try:
                    if request(direct(), "/healthz")[0] == 204:
                        return
                except OSError:
                    pass
                time.sleep(0.1)
            raise RuntimeError("Native fixture did not become ready")

        with process([*nginx, "-g", "daemon off;"], evidence / "nginx.log"):
            offline = root / "data/offline"
            offline.mkdir(parents=True)
            (offline / "title.basics.tsv").write_text(
                "tconst\ttitleType\tprimaryTitle\toriginalTitle\tisAdult\tstartYear\tendYear\truntimeMinutes\tgenres\n"
                "tt1234567\tmovie\tProxy fixture\tProxy fixture\t0\t2020\t\\N\t91\tDrama\n",
                encoding="utf-8",
            )
            with process(launch, evidence / "server-trusted.log", cwd=root, env=env) as server:
                await_ready(server)
                assert request(direct(), "/api/media", headers={"Host": HOST})[0] == 403
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as route:
                    route.connect(("192.0.2.1", 9))  # Select a local interface, no datagram is sent.
                    interface = route.getsockname()[0]
                try:
                    with socket.create_connection((interface, backend), timeout=1):
                        raise AssertionError("Backend port answered off loopback")
                except ConnectionRefusedError:
                    pass
                cleartext = http.client.HTTPConnection("127.0.0.1", clear, timeout=5)
                status, headers, _ = request(cleartext, "/api/media", headers={"Host": HOST})
                assert status == 308 and headers["Location"] == f"https://{HOST}/api/media"
                try:
                    request(edge(ssl.create_default_context()), "/healthz")
                    raise AssertionError("Untrusted certificate was accepted")
                except ssl.SSLCertVerificationError:
                    pass
                status, headers, _ = request(edge(), "/api/media")
                assert status == 401 and headers["Strict-Transport-Security"]
                assert request(edge(), "/api/media", headers={"Host": "invalid.example.test"})[0] == 421
                print("PASS TLS, certificate trust, HTTPS redirect, Host and backend bind boundaries", flush=True)

                status, _, body = request(direct(), "/api/settings/tokens", "POST",
                                          {"name": "TLS fixture", "canRead": True, "canWrite": True, "canDelete": True})
                assert status == 201
                token = json.loads(body)
                auth = {"Authorization": f"Bearer {token['rawToken']}", "Origin": f"https://{HOST}:{secure}"}
                supplied = {"X-Forwarded-For": "127.0.0.1", "X-Forwarded-Host": "localhost",
                            "X-Forwarded-Proto": "http", "Forwarded": "for=127.0.0.1"}
                assert request(edge(), "/api/media", headers={**auth, **supplied})[0] == 200
                assert request(edge(), "/api/system/open-ui", "POST", headers={**auth, **supplied})[0] == 403
                assert request(edge(), "/api/media", headers={**auth, "Origin": "https://invalid.example.test"})[0] == 403

                with contextlib.closing(edge()) as client:
                    client.request("GET", "/api/jobs/stream", headers=auth)
                    with client.getresponse() as stream:
                        assert stream.status == 200 and stream.headers["Content-Type"] == "text/event-stream"
                        assert request(edge(), "/api/settings/offline-databases/reindex", "POST", headers=auth)[0] == 202
                        assert stream.readline().startswith(b"data: ")
                assert request(direct(), "/api/settings/tokens/" + token["id"], "DELETE")[0] == 204
                assert request(edge(), "/api/media", headers=auth)[0] == 401
                assert request(direct(), "/api/system/shutdown", "POST")[0] == 204
                assert server.wait(timeout=10) == 0
                print("PASS token authentication, forwarded header sanitization, origin checks, SSE and revocation", flush=True)

            with process(launch, evidence / "server-untrusted.log", cwd=root, env={**env, "TSUNDOKU_TRUSTED_PROXIES": ""}) as server:
                await_ready(server)
                assert request(edge(), "/api/media")[0] == 403
                assert request(direct(), "/api/system/shutdown", "POST")[0] == 204
                assert server.wait(timeout=10) == 0
                print("PASS forwarded HTTPS is ignored without an explicitly trusted proxy", flush=True)


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 3:
        raise SystemExit("Run with assertions enabled: verify_remote_deployment.py <published-binary> <evidence-directory>")
    binary, evidence = [Path(arg).absolute() for arg in sys.argv[1:]]
    for path in (binary, evidence, binary.resolve(), evidence.resolve()):
        if any(part.lower() == "databases" for part in path.parts):
            raise SystemExit("Use a published binary and evidence directory outside Databases")
    evidence.mkdir(parents=True, exist_ok=True)
    verify(binary.resolve(strict=True), evidence)
