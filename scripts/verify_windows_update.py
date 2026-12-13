#!/usr/bin/env python3
"""Exercise signed portable updates on a private Windows graphical desktop.

Use a disposable v0.9.0 NativeAOT publisher with the synthetic release transport,
and a fixture-branded Flutter Release bundle (Runner.rc CompanyName must be
TsundokuPhase33Fixture followed by 32 unique hexadecimal digits). Never use a
shipped app profile. Use prepare_signed_desktop_fixture.py for each release
variant expected by run_cases; healthy candidates contain v0.9.1 NativeAOT
plus ui/tsundoku_flutter.exe and its release dependencies. The parent desktop
never switches to the private desktop. This test needs a Windows GUI session.
"""

import argparse
from contextlib import redirect_stderr, redirect_stdout
import ctypes
from ctypes import wintypes
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import traceback
from urllib.error import HTTPError
import uuid
import zipfile

from verify_package_update import Fixture, digest, process_alive, request, wait_for, write


UI = "ui/tsundoku_flutter.exe"
SQLITE = "e_sqlite3.dll"
ASSET = "Tsundoku-Windows-x64.zip"
UPDATE = "/api/system/updates/apply"
PROGRESS = "/api/system/updates/progress"
CHECK = "/api/settings/update/check"
BROKEN_UI = b"Unlaunchable Phase 3.3 Windows UI fixture"
INCOMPLETE_PAYLOADS = {
    "missing-flutter-runner": UI,
    "missing-flutter-engine": "ui/flutter_windows.dll",
    "missing-flutter-aot": "ui/data/app.so",
    "missing-sqlite-runtime": SQLITE,
}
DISPLAY_PREFIX = "TsundokuPhase33Fixture"


def desktop_name(user, desktop):
    name = ctypes.create_unicode_buffer(256)
    if not user.GetUserObjectInformationW(desktop, 2, name, ctypes.sizeof(name), None):
        raise ctypes.WinError(ctypes.get_last_error())
    return name.value


class StartupInfo(ctypes.Structure):
    _fields_ = [
        ("size", wintypes.DWORD),
        ("reserved", wintypes.LPWSTR),
        ("desktop", wintypes.LPWSTR),
        ("title", wintypes.LPWSTR),
        # dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute and dwFlags
        ("window_options", wintypes.DWORD * 8),
        ("show_window", wintypes.WORD),
        ("reserved_bytes", wintypes.WORD),
        ("reserved_data", ctypes.c_void_p),
        ("standard_input", wintypes.HANDLE),
        ("standard_output", wintypes.HANDLE),
        ("standard_error", wintypes.HANDLE),
    ]


class ProcessInfo(ctypes.Structure):
    _fields_ = [
        ("process", wintypes.HANDLE), ("thread", wintypes.HANDLE),
        ("pid", wintypes.DWORD), ("thread_id", wintypes.DWORD),
    ]


def run_private_desktop(arguments, evidence):
    user = ctypes.WinDLL("user32", use_last_error=True)
    user.CreateDesktopW.argtypes = [
        wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p,
        wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
    ]
    user.CreateDesktopW.restype = wintypes.HANDLE
    user.CloseDesktop.argtypes = [wintypes.HANDLE]
    name = DISPLAY_PREFIX + uuid.uuid4().hex
    desktop = user.CreateDesktopW(name, None, None, 0, 0x02000000, None)
    if not desktop:
        raise ctypes.WinError(ctypes.get_last_error())
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateProcessW.argtypes = [
        wintypes.LPCWSTR, wintypes.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, wintypes.BOOL,
        wintypes.DWORD, ctypes.c_void_p, wintypes.LPCWSTR, ctypes.POINTER(StartupInfo),
        ctypes.POINTER(ProcessInfo),
    ]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
    kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
    info = ProcessInfo()
    try:
        startup = StartupInfo(size=ctypes.sizeof(StartupInfo), desktop=f"winsta0\\{name}")
        child_args = [
            sys.executable, str(Path(__file__).resolve()), *arguments,
            "--desktop-child", name,
        ]
        argument_line = ctypes.create_unicode_buffer(subprocess.list2cmdline(child_args))
        if not kernel.CreateProcessW(
            sys.executable, argument_line, None, None, False, 0x08000000,
            None, None, ctypes.byref(startup), ctypes.byref(info),
        ):
            raise ctypes.WinError(ctypes.get_last_error())
        if kernel.WaitForSingleObject(info.process, 1_600_000) != 0:
            kernel.TerminateProcess(info.process, 1)
            raise RuntimeError(f"Fixture desktop runner did not finish. See {evidence}")
        status = wintypes.DWORD()
        if not kernel.GetExitCodeProcess(info.process, ctypes.byref(status)):
            raise ctypes.WinError(ctypes.get_last_error())
        return status.value
    finally:
        if info.thread:
            kernel.CloseHandle(info.thread)
        if info.process:
            kernel.CloseHandle(info.process)
        user.CloseDesktop(desktop)

def require_fixture_desktop(expected):
    user = ctypes.WinDLL("user32", use_last_error=True)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    user.GetThreadDesktop.argtypes = [wintypes.DWORD]
    user.GetThreadDesktop.restype = wintypes.HANDLE
    user.GetUserObjectInformationW.argtypes = [
        wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD, ctypes.c_void_p,
    ]
    current = desktop_name(user, user.GetThreadDesktop(kernel.GetCurrentThreadId()))
    if current != expected or not current.startswith(DISPLAY_PREFIX):
        raise RuntimeError(f"Expected a private fixture desktop, got {current!r}")
    print(f"PASS private Windows desktop {current}", flush=True)


def company_name(path):
    version = ctypes.WinDLL("version", use_last_error=True)
    length = version.GetFileVersionInfoSizeW(str(path), None)
    if not length:
        return None
    content = ctypes.create_string_buffer(length)
    if not version.GetFileVersionInfoW(str(path), 0, length, content):
        return None
    result = ctypes.c_void_p()
    chars = wintypes.UINT()
    if not version.VerQueryValueW(
        content, "\\StringFileInfo\\040904e4\\CompanyName",
        ctypes.byref(result), ctypes.byref(chars),
    ):
        return None
    return ctypes.wstring_at(result.value)


def query_process_executable(pid):
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    with ProcessHandle(kernel, pid, 0x1000) as handle:
        return process_executable(kernel, handle) if handle else None


def process_executable(kernel, handle):
    kernel.QueryFullProcessImageNameW.argtypes = [
        wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.POINTER(wintypes.DWORD),
    ]
    image = ctypes.create_unicode_buffer(32768)
    size = wintypes.DWORD(len(image))
    if kernel.QueryFullProcessImageNameW(handle, 0, image, ctypes.byref(size)):
        return Path(image.value)
    return None


class ProcessHandle:
    def __init__(self, kernel, pid, access):
        self.kernel = kernel
        self.handle = kernel.OpenProcess(access, False, pid)

    def __enter__(self):
        return self.handle

    def __exit__(self, *_):
        if self.handle:
            self.kernel.CloseHandle(self.handle)


def fixture_window(executable, *, omit_pid=None):
    user = ctypes.WinDLL("user32", use_last_error=True)
    callback_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    user.EnumWindows.argtypes = [callback_type, wintypes.LPARAM]
    user.IsWindowVisible.argtypes = [wintypes.HWND]
    user.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    expected = os.path.normcase(str(executable))
    found = []

    @callback_type
    def visit(window, _):
        if not user.IsWindowVisible(window):
            return True
        title = ctypes.create_unicode_buffer(256)
        user.GetWindowTextW(window, title, len(title))
        if not title.value.startswith("Tsundoku"):
            return True
        pid = wintypes.DWORD()
        user.GetWindowThreadProcessId(window, ctypes.byref(pid))
        if pid.value != omit_pid:
            image = query_process_executable(pid.value)
            if image is not None and os.path.normcase(str(image)) == expected:
                found.append((pid.value, title.value))
        return True

    user.EnumWindows(visit, 0)
    return found[0] if found else None


def wait_window(executable, *, omit_pid=None):
    found = None

    def checked():
        nonlocal found
        found = fixture_window(executable, omit_pid=omit_pid)
        return found is not None

    wait_for(checked, seconds=100)
    return found


def stop_fixture_process(pid, executable):
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    with ProcessHandle(kernel, pid, 0x00101001) as handle:
        if not handle:
            if process_alive(pid):
                raise ctypes.WinError(ctypes.get_last_error())
            return
        if kernel.WaitForSingleObject(handle, 0) == 0:
            return
        if process_executable(kernel, handle) != executable:
            raise RuntimeError("Process image changed before terminating the fixture process")
        if not kernel.TerminateProcess(handle, 1):
            raise ctypes.WinError(ctypes.get_last_error())
        if kernel.WaitForSingleObject(handle, 10_000) != 0:
            raise RuntimeError("Fixture process did not terminate")


class FileLease:
    """Hold only a disposable package file without FILE_SHARE_DELETE."""

    def __init__(self, path):
        self.kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        self.kernel.CreateFileW.argtypes = [
            wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
            wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE,
        ]
        self.kernel.CreateFileW.restype = wintypes.HANDLE
        self.kernel.CloseHandle.argtypes = [wintypes.HANDLE]
        self.path = path
        self.handle = None

    def __enter__(self):
        self.handle = self.kernel.CreateFileW(str(self.path), 0x80000000, 3, None, 3, 0, None)
        if self.handle == ctypes.c_void_p(-1).value:
            raise ctypes.WinError(ctypes.get_last_error())
        return self

    def __exit__(self, *_):
        self.kernel.CloseHandle(self.handle)


class WindowsFixture(Fixture):
    def __init__(self, artifact, root, ui, release, identity, *, require_graceful):
        super().__init__(artifact, root)
        self.args.remove("--headless")
        self.ui = root / UI
        self.temp = root.parent / "temporary"
        self.temp.mkdir()
        self.transfer = self.data / ".tsundoku-update-transfer" / "active"
        self.environment.update({
            "APPDATA": str(root.parent / "roaming"),
            "LOCALAPPDATA": str(root.parent / "local"),
            "TEMP": str(self.temp),
            "TMP": str(self.temp),
            "DOTNET_ENVIRONMENT": "Production",
            "TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE": "1",
            "TSUNDOKU_GITHUB_REPO": "phase33-fixture/tsundoku",
            "TSUNDOKU_GITHUB_API_BASE": "https://api.github.com",
            "TSUNDOKU_PHASE33_FIXTURE_ROOT": str(release),
            "TSUNDOKU_UPDATE_PUBLIC_KEY_FILE": str(release / "trusted.pem"),
        })
        shutil.copytree(ui, self.ui.parent, dirs_exist_ok=True)
        assert company_name(self.ui) == identity
        assert (release / "trusted.pem").read_text().startswith("-----BEGIN PUBLIC KEY-----")
        self.profile = {
            "id": f"preserved-{uuid.uuid4().hex}",
            "name": "Phase 3.3 fixture profile",
            "url": "https://profiles.example.invalid",
            "isLocalAuto": False,
        }
        self.connection_file = self.ui.parent / "connections.json"
        write(self.connection_file, json.dumps({"profiles": [self.profile]}).encode())
        close_behavior = "exit" if require_graceful else "tray"
        write(self.data / "settings.jsonc", json.dumps({"window": {"closeBehavior": close_behavior}}).encode())
        self.policy_file = root / "storage.json"
        self.policy = b'{"mode":"portable"}'
        write(self.policy_file, self.policy)
        self.ui_hash = digest(self.ui)
        self.sqlite_hash = digest(root / SQLITE)
        self.release = release
        self.first_process = None
        self.first_window = None
        self.first_window_handle = None
        self.windows = set()
        self.initialized = False
        self.require_graceful = require_graceful

    def launch_desktop(self, *, omit_pid=None):
        active_pid = self.active_pid

        def new_server():
            marker = self.data / "server-instance.json"
            if not marker.exists():
                return False
            try:
                return json.loads(marker.read_text())["pid"] != active_pid
            except (OSError, ValueError):
                return False

        wait_for(new_server, seconds=150)
        # A failed trial can serve /healthz and exit before it opens a window.
        # Query library data only on the server that survives desktop startup.
        window_pid, title = wait_window(self.ui, omit_pid=omit_pid)
        self.windows.add(window_pid)
        self.server_ready()
        assert self.active_pid != active_pid, "Expected a new desktop server"
        print(f"  server pid={self.active_pid}; Flutter pid={window_pid}; title={title}", flush=True)
        wait_for(self.flutter_used_api, seconds=45)
        return window_pid

    def start_fixture(self):
        self.first_process = self.start(self.target, *self.args)
        self.first_window = self.launch_desktop()
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
        kernel.OpenProcess.restype = wintypes.HANDLE
        self.first_window_handle = kernel.OpenProcess(0x00101000, False, self.first_window)
        if not self.first_window_handle:
            raise ctypes.WinError(ctypes.get_last_error())
        if self.require_graceful:
            status, preferences = request(
                self.port, "/api/settings/app", "PUT",
                {"launchMode": "app_window", "closeAction": "exit_all"}, decode=True, timeout=10,
            )
            assert status == 200 and preferences["closeAction"] == "exit_all"
        status, item = request(self.port, "/api/media", "POST",
                               {"title": "Keep through update", "type": "movie"}, decode=True, timeout=10)
        assert status in (200, 201)
        self.library_item = item["id"]
        write(self.data / "media" / "fixture.bin", b"preserve media")
        self.initialized = True

    def flutter_used_api(self):
        candidates = sorted((self.data / "logs").glob("session_*.log"))
        if not candidates:
            return False
        value = candidates[-1].read_text(encoding="utf-8", errors="replace")
        return "HTTP GET /api/settings" in value and "responded 200" in value

    def change_requested(self):
        assert request(self.port, UPDATE, "POST") == 202

    def wait_old_exit(self):
        assert self.first_process.wait(timeout=120) == 0
        wait_for(lambda: not process_alive(self.first_window), seconds=30)
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
        code = wintypes.DWORD()
        if not kernel.GetExitCodeProcess(self.first_window_handle, ctypes.byref(code)):
            raise ctypes.WinError(ctypes.get_last_error())
        print(f"  old native server and Flutter exited with codes 0 and {code.value}", flush=True)
        if self.require_graceful:
            assert code.value == 0, "The update did not close the old Flutter client gracefully"
    def wait_handoff(self):
        self.wait_old_exit()
        window = self.launch_desktop(omit_pid=self.first_window)
        assert window != self.first_window
        wait_for(lambda: not self.node.exists(), seconds=30)
        return window

    def expect_owner_timeout(self):
        self.prepare()
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
        kernel.OpenProcess.restype = wintypes.HANDLE
        kernel.CloseHandle.argtypes = [wintypes.HANDLE]
        time_args = [ctypes.POINTER(wintypes.FILETIME)] * 4
        kernel.GetProcessTimes.argtypes = [wintypes.HANDLE, *time_args]
        times = [wintypes.FILETIME() for _ in time_args]
        with ProcessHandle(kernel, self.first_process.pid, 0x1000) as process:
            if not process or not kernel.GetProcessTimes(process, *(ctypes.byref(value) for value in times)):
                raise ctypes.WinError(ctypes.get_last_error())
        start = (times[0].dwHighDateTime << 32) | times[0].dwLowDateTime
        marker = self.node / "plan.json"
        plan = json.loads(marker.read_text())
        plan["ownerPid"] = self.first_process.pid
        # GetProcessTimes counts from 1601. DateTime.Ticks counts from 0001.
        plan["ownerStarted"] = 504911232000000000 + start
        marker.write_text(json.dumps(plan))
        worker = self.worker()
        assert worker.wait(timeout=45) == 2, worker.returncode
        assert self.first_process.poll() is None
        assert self.node.exists() and not (self.node / "installing").exists()
        self.assert_previous_package()
        assert request(self.port, "/api/system/shutdown", "POST") == 204
        assert self.first_process.wait(timeout=30) == 0
        self.start(self.target, *self.args)
        self.launch_desktop(omit_pid=self.first_window)
        assert not self.node.exists()
        self.assert_previous_package()

    def expect_rejected_package(self, expected_error="signature verification failed"):
        self.change_requested()
        failure = None

        def failed():
            nonlocal failure
            _, progress = request(self.port, PROGRESS, decode=True)
            if progress["stage"] != "failed":
                return False
            failure = progress["errorMessage"]
            return True

        wait_for(failed, seconds=100)
        assert expected_error.casefold() in failure.replace(chr(92), "/").casefold(), failure
        assert self.first_process.poll() is None
        assert process_alive(self.first_window)
        assert not self.node.exists()
        wait_for(lambda: not self.transfer.exists() and not list(self.temp.glob("tsundoku-update-*")))
        self.assert_previous_package()
        print(f"  stable installation; explicit failure={failure}", flush=True)

    def expect_downgrade_denial(self):
        _, status = request(self.port, CHECK, decode=True)
        assert status["latestVersion"] == "v0.8.9"
        assert not status["isUpdateAvailable"] and not status["canSelfUpdate"]
        try:
            request(self.port, UPDATE, "POST")
        except HTTPError as error:
            assert error.code >= 400
        else:
            raise AssertionError("Downgrade update request was accepted")
        assert self.first_process.poll() is None and not self.node.exists()
        self.assert_previous_package()

    def interrupt(self, boundary):
        self.change_requested()
        if boundary == "download":
            def partially_downloaded():
                _, status = request(self.port, PROGRESS, decode=True)
                return status["stage"] == "downloading" and status["bytesReceived"] > 0
            wait_for(partially_downloaded, seconds=70)
        elif boundary == "extraction":
            def partially_extracted():
                candidates = [self.transfer / "staging/lib/fixture-expansion.bin",
                              *self.temp.glob("tsundoku-update-*/staging/lib/fixture-expansion.bin")]
                for path in candidates:
                    if not path.exists():
                        continue
                    if 0 < path.stat().st_size < 768 * 1024 * 1024:
                        return True
                return False
            wait_for(partially_extracted, seconds=120)
        else:
            raise AssertionError(boundary)
        managed_transfer = self.transfer.exists()
        self.first_process.kill()
        assert self.first_process.wait(timeout=15) != 0
        stop_fixture_process(self.first_window, self.ui)
        assert not self.node.exists()
        self.start(self.target, *self.args)
        self.launch_desktop(omit_pid=self.first_window)
        self.assert_previous_package()
        if managed_transfer:
            assert not self.transfer.exists()
        else:
            print("  legacy OS-temp residue stays outside the installed package", flush=True)
        print(f"  terminated old server during {boundary}; clean desktop restarted", flush=True)

    def interrupt_graphical_trial(self):
        self.change_requested()
        self.wait_old_exit()
        worker = self.node.parent / "worker.exe"
        server_instance = self.data / "server-instance.json"
        trial_pid = None

        def trial_running():
            nonlocal trial_pid
            if not (self.node / "installing").exists() or not server_instance.exists():
                return False
            try:
                pid = json.loads(server_instance.read_text())["pid"]
            except (OSError, ValueError):
                return False
            if pid == self.first_process.pid or query_process_executable(pid) != self.target:
                return False
            trial_pid = pid
            return True

        wait_for(trial_running, seconds=100)
        process_ids = subprocess.check_output([
            "powershell", "-NoProfile", "-Command",
            "Get-CimInstance -ClassName Win32_Process -Filter \"Name='worker.exe'\" | Select-Object -ExpandProperty ProcessId",
        ], text=True, timeout=10).split()
        matches = [pid for pid in map(int, process_ids) if query_process_executable(pid) == worker]
        assert len(matches) == 1, matches
        stop_fixture_process(matches[0], worker)
        wait_for(lambda: not process_alive(trial_pid), seconds=25)
        assert self.node.exists() and not (self.node / "committed").exists()
        assert digest(self.target) != self.original

        # No explicit repair command or retained-worker invocation is used.
        assert self.start(self.target, *self.args).wait(timeout=30) == 0
        self.launch_desktop(omit_pid=self.first_window)
        wait_for(lambda: not self.node.exists())
        self.assert_previous_package()
        print("  terminated signed supervisor during candidate startup; ordinary desktop launch recovered", flush=True)

    def assert_user_data(self):
        assert self.policy_file.read_bytes() == self.policy
        assert (self.root / "settings.jsonc").read_bytes() == b'{"fixture":true}'
        assert (self.root / "connections.json").read_bytes() == b'{"fixture":true}'
        assert (self.root / "selected-storage/marker").read_bytes() == b"custom"
        assert self.profile in json.loads(self.connection_file.read_text())["profiles"]
        if self.initialized:
            # The worker does not replace the independently configured data directory.
            status, item = request(self.port, f"/api/media/{self.library_item}", decode=True)
            assert status == 200 and item["title"] == "Keep through update"
            assert (self.data / "media" / "fixture.bin").read_bytes() == b"preserve media"
            if self.require_graceful:
                status, preferences = request(self.port, "/api/settings/app", decode=True)
                assert status == 200 and preferences["closeAction"] == "exit_all"

    def assert_previous_package(self):
        assert digest(self.target) == self.original
        assert digest(self.ui) == self.ui_hash
        assert digest(self.root / SQLITE) == self.sqlite_hash
        self.assert_user_data()

    def preserve_evidence(self, destination):
        process_log = self.root.parent / "process.log"
        if process_log.exists():
            shutil.copyfile(process_log, destination / "process.log")
        for log in (self.data / "logs").glob("session_*.log"):
            shutil.copyfile(log, destination / log.name)

    def close(self):
        # Only the processes at the fixture paths can be stopped.
        try:
            super().close()
        finally:
            for pid in self.windows:
                stop_fixture_process(pid, self.ui)


def verify_asset_ui(release, identity, *, case, windowless):
    with zipfile.ZipFile(release / ASSET) as archive:
        if case in INCOMPLETE_PAYLOADS:
            assert INCOMPLETE_PAYLOADS[case] not in archive.namelist()
            if INCOMPLETE_PAYLOADS[case] == UI:
                return
        blob = archive.read(UI)
    if case == "failed-flutter":
        assert blob == BROKEN_UI
    elif case in {"windowless-flutter", "interrupted-graphical-trial"}:
        assert windowless is not None and blob == windowless.read_bytes()
    else:
        with tempfile.TemporaryDirectory(prefix="tsundoku-phase33-pe-") as directory:
            copy = Path(directory) / "fixture.exe"
            copy.write_bytes(blob)
            assert company_name(copy) == identity, "Candidate Flutter storage is not isolated"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old_artifact", type=Path)
    parser.add_argument("fixture_ui", type=Path)
    parser.add_argument("releases", type=Path)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--identity", required=True)
    parser.add_argument("--windowless-ui", type=Path)
    parser.add_argument("--timeout-ui", type=Path, help="Uniquely branded legacy Flutter bundle without update close handling")
    parser.add_argument("--require-graceful", action="store_true", help="Test the managed close protocol with an exit-all preference")
    parser.add_argument("--exercise-trial-interruption", action="store_true", help="Test a candidate that supports ordinary Windows startup recovery")
    parser.add_argument("--case", action="append", default=[])
    parser.add_argument("--desktop-child")
    args = parser.parse_args()
    if os.name != "nt" or not __debug__:
        parser.error("Use an actual Windows host with test assertions enabled")
    if not re.fullmatch(rf"{DISPLAY_PREFIX}[0-9a-f]{{32}}", args.identity):
        parser.error("Use a uniquely branded Windows Runner.rc fixture")
    for path in (args.old_artifact, args.fixture_ui, args.releases, args.evidence, args.timeout_ui, args.windowless_ui):
        if path is not None and "databases" in (part.casefold() for part in path.resolve().parts):
            parser.error("Use disposable fixture paths outside Databases")
    args.evidence.mkdir(parents=True, exist_ok=True)
    if args.desktop_child is None:
        return run_private_desktop(sys.argv[1:], args.evidence)

    with (args.evidence / "windows-desktop.log").open("w", encoding="utf-8", buffering=1) as log:
        with redirect_stdout(log), redirect_stderr(log):
            try:
                return run_cases(args)
            except Exception:
                traceback.print_exc(file=log)
                return 1


def run_cases(args):
    require_fixture_desktop(args.desktop_child)
    fixtures = {
        "signed-handoff": ("valid", None),
        "failed-flutter": ("failed-flutter", None),
        "locked-server": ("valid", "Tsundoku.exe"),
        "locked-flutter": ("valid", UI),
        "locked-sqlite": ("valid", SQLITE),
        "owner-timeout": ("valid", None),
        "failed-server": ("failed-server", None),
        "modified": ("modified", None),
        "corrupt-signature": ("corrupt-signature", None),
        "wrong-tag": ("wrong-tag", None),
        "wrong-asset": ("wrong-asset", None),
        "downgrade": ("downgrade", None),
        "interrupted-extraction": ("extract", None),
        "interrupted-download": ("interrupted-download", None),
    }
    if args.windowless_ui:
        fixtures["windowless-flutter"] = ("windowless-flutter", None)
    if args.exercise_trial_interruption:
        if not args.windowless_ui:
            raise ValueError("Graphical trial interruption needs the windowless candidate")
        fixtures["interrupted-graphical-trial"] = ("windowless-flutter", None)
    if args.timeout_ui:
        fixtures["managed-close-timeout"] = ("valid", None)
    for case in INCOMPLETE_PAYLOADS:
        if (args.releases / case).is_dir():
            fixtures[case] = (case, None)
    if set(args.case) - fixtures.keys():
        raise ValueError(f"Unknown Windows case: {set(args.case) - fixtures.keys()}")
    for case, (release_name, locked) in fixtures.items():
        if args.case and case not in args.case:
            continue
        release = (args.releases / release_name).resolve(strict=True)
        verify_asset_ui(release, args.identity, case=case, windowless=args.windowless_ui)
        evidence = args.evidence / case
        evidence.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="tsundoku-phase33-gui-") as folder:
            fixture_ui = args.timeout_ui if case == "managed-close-timeout" else args.fixture_ui
            fixture = WindowsFixture(
                args.old_artifact.resolve(strict=True), Path(folder) / "app",
                fixture_ui.resolve(strict=True), release, args.identity, require_graceful=args.require_graceful,
            )
            try:
                fixture.start_fixture()
                if case == "owner-timeout":
                    fixture.expect_owner_timeout()
                elif case in {"modified", "corrupt-signature", "wrong-tag", "wrong-asset"}:
                    fixture.expect_rejected_package()
                elif case == "managed-close-timeout":
                    fixture.expect_rejected_package("close the existing tsundoku window")
                elif case in INCOMPLETE_PAYLOADS:
                    fixture.expect_rejected_package(INCOMPLETE_PAYLOADS[case])
                elif case == "downgrade":
                    fixture.expect_downgrade_denial()
                elif case == "interrupted-graphical-trial":
                    fixture.interrupt_graphical_trial()
                elif case.startswith("interrupted-"):
                    fixture.interrupt(case.split("-", 1)[1])
                elif locked:
                    with FileLease(fixture.root / locked):
                        fixture.change_requested()
                        fixture.wait_handoff()
                else:
                    fixture.change_requested()
                    fixture.wait_handoff()
                if case == "signed-handoff":
                    with zipfile.ZipFile(release / ASSET) as archive:
                        for name in ("Tsundoku.exe", UI, SQLITE):
                            assert digest(fixture.root / name) == sha256(archive.read(name)).hexdigest().upper()
                    assert digest(fixture.target) != fixture.original
                    assert digest(fixture.ui) != fixture.ui_hash
                    assert digest(fixture.root / SQLITE) != fixture.sqlite_hash
                    fixture.assert_user_data()
                else:
                    fixture.assert_previous_package()
                print(f"PASS {case}", flush=True)
            finally:
                fixture.close()
                fixture.preserve_evidence(evidence)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
