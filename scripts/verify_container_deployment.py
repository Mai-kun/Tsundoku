"""Verify Docker runtime controls and backup/restore on an isolated Linux runner."""

import http.client
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import uuid


def verify(repo, image):
    project = "tsundoku-check-" + uuid.uuid4().hex[:8]
    with tempfile.TemporaryDirectory(prefix=project) as work:
        work = Path(work)
        override = work / "fixture.env"
        override.write_text("TSUNDOKU_DATA_SOURCE=tsundoku-data\nTSUNDOKU_BIND_ADDRESS=127.0.0.1\n"
                            "TSUNDOKU_REMOTE_HTTPS_HOST=\nTSUNDOKU_TRUSTED_PROXIES=\n", encoding="utf-8")
        names = ("TSUNDOKU_DATA_SOURCE", "TSUNDOKU_BIND_ADDRESS", "TSUNDOKU_REMOTE_HTTPS_HOST", "TSUNDOKU_TRUSTED_PROXIES")
        env = {key: value for key, value in os.environ.items() if key not in names}
        base = ["docker", "compose", "--env-file", str(override), "-p", project]

        def docker(*args, capture=True):
            return subprocess.run(args, check=True, env=env, capture_output=capture, text=True, timeout=100).stdout

        config = json.loads(docker(*base, "-f", str(repo / "docker-compose.yml"), "config", "--format", "json"))
        docker("docker", "image", "inspect", image)
        volume = config["volumes"]["tsundoku-data"]
        assert volume["name"] == project + "_tsundoku-data" and not volume.get("external")
        service = config["services"]["tsundoku"]
        service.pop("build")
        service["container_name"] = project
        service["image"] = image
        assert all(mount["type"] == "volume" and mount["source"] == "tsundoku-data" for mount in service["volumes"])
        assert service["ports"][0]["host_ip"] == "127.0.0.1"
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        service["ports"][0]["published"] = str(port)
        config_path = work / "compose.json"
        config_path.write_text(json.dumps(config), encoding="utf-8")
        compose = [*base, "-f", str(config_path)]

        def request(path, method="GET", body=None, headers=None):
            client = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
            try:
                data = json.dumps(body).encode() if isinstance(body, dict) else body
                client.request(method, path, body=data, headers={"Content-Type": "application/json", **(headers or {})})
                with client.getresponse() as response:
                    return response.status, response.read()
            finally:
                client.close()

        try:
            docker(*compose, "up", "-d", "--no-build", "--wait", "--wait-timeout", "65", capture=False)
            live = json.loads(docker("docker", "inspect", project))[0]
            assert live["State"]["Health"]["Status"] == "healthy"
            host = live["HostConfig"]
            assert host["ReadonlyRootfs"] and host["CapDrop"] == ["ALL"]
            assert host["PidsLimit"] == 256 and any("no-new-privileges" in item for item in host["SecurityOpt"])
            assert live["NetworkSettings"]["Ports"]["5000/tcp"][0]["HostIp"] == "127.0.0.1"
            assert int(docker(*compose, "exec", "-T", "tsundoku", "id", "-u").strip()) == 1654
            assert int(docker(*compose, "exec", "-T", "tsundoku", "id", "-g").strip()) == 1654
            docker(*compose, "exec", "-T", "tsundoku", "sh", "-c",
                   "test -w /app/data && test ! -w /app && test -w /tmp && test $(stat -c %a /app/data/.secret.key) = 600")
            print("PASS healthy non-root container with read-only root, restricted capabilities and loopback ingress", flush=True)

            bootstrap = json.dumps({"name": "container fixture", "canRead": True, "canWrite": True, "canDelete": True})
            token = docker(*compose, "exec", "-T", "tsundoku", "wget", "-q", "-O", "-",
                           "--header=Content-Type: application/json", "--post-data=" + bootstrap,
                           "http://127.0.0.1:5000/api/settings/tokens")
            auth = {"Authorization": "Bearer " + json.loads(token)["rawToken"]}

            def create(title):
                status, result = request("/api/media", "POST", {"type": "movie", "title": title}, auth)
                assert status == 201
                return json.loads(result)["id"]

            kept = create("Container snapshot fixture")
            status, archive = request("/api/settings/backup/export", headers=auth)
            assert status == 200 and archive.startswith(b"PK")
            omitted = create("Post-backup fixture")
            boundary = "tsundoku-container-backup"
            prefix = (f"--{boundary}\r\n"
                      'Content-Disposition: form-data; name="backupFile"; filename="fixture.zip"\r\n'
                      "Content-Type: application/zip\r\n\r\n").encode()
            status, _ = request("/api/settings/backup/restore", "POST",
                                prefix + archive + f"\r\n--{boundary}--\r\n".encode(),
                                {**auth, "Content-Type": f"multipart/form-data; boundary={boundary}"})
            assert status == 202
            assert request("/api/media/" + omitted, headers=auth)[0] == 200
            docker(*compose, "stop", capture=False)
            assert docker("docker", "inspect", "-f", "{{.State.ExitCode}}", project).strip() == "0"
            docker(*compose, "up", "-d", "--no-build", "--wait", "--wait-timeout", "65", capture=False)
            assert request("/api/media/" + kept, headers=auth)[0] == 200
            assert request("/api/media/" + omitted, headers=auth)[0] == 404
            print("PASS container shutdown, named volume restart, backup and staged restore", flush=True)
        finally:
            docker(*compose, "down", "-v", capture=False)


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 3:
        raise SystemExit("Use assertions: verify_container_deployment.py <isolated-checkout> <local-built-image>")
    checkout = Path(sys.argv[1]).absolute()
    if any(part.lower() == "databases" for path in (checkout, checkout.resolve()) for part in path.parts):
        raise SystemExit("The fixture checkout must be outside Databases")
    verify(checkout.resolve(strict=True), sys.argv[2])
