# Engineering checks and measurement

The checked-in [engineering baseline and closure](AUDIT_REPORT.md) records an actual audit. Generated per-run evidence is written to `reports/`, outside version control.

## Verify media transactions and series progress

From a disposable checkout, run the focused SQLite tests and then publish the host's
Release NativeAOT artifact. Supply the `Tsundoku.exe` binary on Windows and `Tsundoku`
on Linux. The HTTP probe copies the artifact and creates its own isolated library.

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj --filter "FullyQualifiedName~MediaWriteTransactionTests"
dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r <rid> -o reports/native-<rid>
python -B scripts/verify_native_media_transactions.py reports/native-<rid>/<executable> reports/native-media-transactions
```

The probe injects failures with SQLite triggers, checks parent rows, season rows and
history, and restarts the server to inspect the resulting database through the API.
It also verifies the request order for first-episode promotion, Keep Status, and Undo.

## Verify the published NativeAOT statistics path

Run on each target OS in a disposable checkout. Set the RID and executable filename for the host. A Debug `dotnet test` run checks aggregation logic on CoreCLR. The separate probe starts the published executable over HTTP and can catch code generation failures specific to NativeAOT.

| Host | RID | Executable |
| --- | --- | --- |
| Windows x64 | `win-x64` | `Tsundoku.exe` |
| Linux x64 | `linux-x64` | `Tsundoku` |

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid>
python scripts/verify_native_storage.py reports/native-<rid>/<executable> reports/native-<rid>-server.log
```

Leave restore enabled on publish so it resolves dependencies for the Release RID. Check for `Generating native code` and the executable in the output directory. In the full audit, the same probe runs in the `native-storage-json` gate using the packaged server or the standalone NativeAOT fallback. The probe creates and deletes its own SQLite fixture. For Dapper dispatch investigations, use `-p:EmitCompilerGeneratedFiles=true -p:CompilerGeneratedFilesOutputPath=<absolute-evidence-path>` on a Release rebuild and inspect the generated `InterceptsLocation` entries. Use `-p:TrimmerSingleWarn=false` on publish when individual dependency warnings are needed.

## Verify backup and restore

Publish a Release NativeAOT server on the target OS and run the backup probe. The supplied log directory must be outside any installed profile. The probe creates and deletes its own data, executable copy and archive fixtures.

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj --filter "FullyQualifiedName~Backup"
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid>
python scripts/verify_native_backup.py reports/native-<rid>/<executable> reports/native-backup-<rid>
```

On a disposable Linux runner with mount privileges, set `TSUNDOKU_BACKUP_LOW_SPACE_PROBE=1` to cover actual write exhaustion during archive creation and low-space rejection before restore extraction. The probe mounts two 8 MiB tmpfs volumes within its temporary fixture, one at a time, and unmounts each in a `finally` block.

For schema compatibility, run `python -B scripts/verify_native_sqlite_schema.py <published-binary> <log-directory>`
on both targets. SQLite schema versions 0 through 9 are supported. Version 0 includes genuinely
unstamped and new databases. A newer committed schema fails before initialization or restore
installation. Keep the database and any sidecars together for a compatible release. SQLite can
recover its own hot rollback journal before it has a readable committed version. The package
rollback journal has a separate lifecycle.

### Operating a restore

- Upload the archive through Settings. HTTP 202 means the files passed validation and were staged. The current library serves until the server restarts. A second valid or invalid upload while a restore is pending returns HTTP 409.
- Restart the server using its normal desktop or service controls. Startup installs the staged library before opening SQLite or starting jobs. Check the startup log for `Backup restore committed`. The logged directory holds the previous library under `previous/`.
- A restart after an interrupted install rolls the previous library back before SQLite opens. The startup log records the rollback. If storage corruption, permissions or a filesystem failure prevent rollback, startup fails. Keep the whole `.restore-tracker.db` directory and the live data tree for recovery. Retry with the same data directory when the storage problem is fixed. Keep the previous database and its SQLite sidecars together when investigating a retained version.
- The previous generations and any crash-abandoned staging directories are kept for inspection. Factor their size into available storage. A same-device retained version aids rollback. Keep a separate offline ZIP to recover from physical disk loss. Encrypted provider credentials depend on the original installation's key file, which remains outside the ZIP.

## Verify the Linux artifact

Use a Linux x64 runner or a disposable WSL2 distro, with the checkout and tool caches on a Linux filesystem. Install .NET 10, Flutter 3.50.1, Task, Python 3, GNU Make and the build dependencies listed in the [release workflow](../.github/workflows/release.yml). Add `xvfb`, `xauth`, and `xdotool` when checking the desktop without a physical display. The audit's bounded package subprocesses use the Linux `setsid` command from `util-linux`.

The desktop client also requires an active D-Bus session with an unlocked Secret Service such as GNOME Keyring. On a minimal virtual desktop, use `dbus-run-session` with a disposable keyring and verify it with `secret-tool` before starting Flutter. Xvfb provides the display and does not provide the keyring. [Linux secure storage requirements](https://pub.dev/documentation/flutter_secure_storage_linux/latest/)

In the disposable checkout, run `task audit -- --full` for the whole baseline. For targeted artifact validation after restoring dependencies, run the following commands.

```bash
bash ./build.sh --target linux
portable="$PWD/dist/Tsundoku-Portable"
test -x "$portable/Tsundoku" && test -x "$portable/ui/tsundoku_flutter"
test -s "$portable/ui/lib/libapp.so" && test -s "$portable/openapi.json"
ldd "$portable/Tsundoku"
ldd "$portable/ui/tsundoku_flutter"
dart run scripts/smoke_test_artifact.dart "$portable/Tsundoku"
python3 scripts/verify_native_storage.py "$portable/Tsundoku" reports/linux-native-storage.log
```

For the desktop check, start `Tsundoku --headless --host 127.0.0.1 --port <unused-port> --data-dir <new-fixture>` and launch `xvfb-run -a "$portable/ui/tsundoku_flutter" --url http://127.0.0.1:<unused-port>`. Record a visible window, successful requests from that client in the server log, SQLite `PRAGMA integrity_check`, and HTTP 204 plus zero process exit from `/api/system/shutdown`. Preserve `ldd` output and check for `not found`. Exercise `install-linux.sh`, `uninstall-linux.sh`, and `update-tsundoku.sh` only in the disposable account. The update script reads the account's default Tsundoku storage for its backup, so seed that location explicitly with synthetic data if verifying the backup behavior. A disposable runner without an active `tsundoku.service` exercises the update branch that leaves the service stopped.

## Repeat the deployment gates

Use an isolated checkout and an isolated Docker engine or temporary VM. The nginx probe needs Python, nginx and OpenSSL. Run from a Linux account without root privileges. It starts nginx on ephemeral loopback ports, creates a disposable certificate and tokens, and removes fixture data after testing.

```bash
dotnet publish MediaTracker.Server -c Release -r linux-x64 -o reports/native-linux
python3 scripts/verify_remote_deployment.py reports/native-linux/Tsundoku reports/remote-probe
docker build -t tsundoku-fixture:phase3 .
python3 scripts/verify_container_deployment.py "$PWD" tsundoku-fixture:phase3
```

The container probe chooses its own project and volume, publishes an ephemeral loopback port, and destroys that project and volume after verification. It checks read-only root, UID, capabilities, health, backup and staged restore across a stop/start. Test a real bind-mount migration separately with an explicitly disposable volume snapshot. For remote ingress, use an exact trusted proxy and install a valid certificate for the configured hostname. [Remote deployment](REMOTE_DEPLOYMENT.md)

Use `dart run scripts/stress_test.dart --count=25000 --server=<isolated NativeAOT artifact>` to seed a repeatable workload. Cover fixtures are regular files in the disposable storage tree. Report request mix, row count, p95, failed requests, SQLite integrity and server working set separately. The stress run covers server API behavior. The [resource matrix](PRODUCTION_READINESS.md#resource-budgets) documents limits and the remaining workload boundaries.

On Linux, build and test desktop and AppImage separately from the native server. Use a disposable user and an isolated Secret Service session. Distinguish an Xvfb or virtual Wayland run from physical GPU and desktop-shell testing. Check FUSE startup separately from `APPIMAGE_EXTRACT_AND_RUN=1`, and exercise installer operations only on synthetic data. A passing package smoke checks the API and bundle structure. Desktop startup needs its own observation.

For Android, use an emulator and a physical test device when available. Run `flutter doctor -v`, `flutter devices`, and `flutter emulators` first. Use a test certificate trusted explicitly by the device, a second fixture profile, short-lived test tokens, a foreign cover URL and an Android document provider. Confirm revoked tokens fail on new requests. The Flutter widget tests cover part of the shared client logic and cannot verify Android trust store, secure storage or document-provider behavior.

### Android runner

Use an isolated SDK root, Android user home and emulator, with the JDK version expected by the pinned Gradle toolchain. Install Android API 36, matching build tools, the NDK declared by the Flutter SDK, platform tools, and an API 36 x86_64 system image on an x64 runner. Allow Gradle to install the additional SDK platform versions declared by plugins after reviewing and accepting the corresponding SDK licenses in that runner. Use the Android SDK CLI’s documented package syntax for its version. The current CLI uses slash-separated SDK paths. Older SDK managers and `avdmanager create avd` use semicolon-separated identifiers. [Android SDK tooling](https://developer.android.com/tools)

```text
sdkmanager --install platforms/android-36 build-tools/36.0.0 ndk/28.2.13676358 platform-tools emulator system-images/android-36/google_apis/x86_64
avdmanager create avd --name tsundoku_rollout --package "system-images;android-36;google_apis;x86_64"
emulator -accel-check
emulator -avd tsundoku_rollout -no-snapshot -no-audio
```

From `tsundoku-flutter`, use the four-variable keystore configuration in the [signing procedure](../SECURITY.md#android-release-signing) with a disposable key. Run `flutter build apk --release --target-platform android-x64`, verify the APK with `apksigner verify --verbose --print-certs`, compare the output to the independently exported certificate fingerprint, then install it on the explicitly selected disposable emulator with `adb -s <serial> install build/app/outputs/flutter-apk/app-release.apk`. For debug-certificate fixtures, explicitly set `TSUNDOKU_ANDROID_FIXTURE_SIGNING=1`. A build without signing variables or the fixture opt-in produces an unsigned APK. For a physical ARM64 device, build for `android-arm64` and repeat the [remote deployment checklist](REMOTE_DEPLOYMENT.md#android-rollout-rehearsal).

For CargoKit builds from source, provision Rustup and the corresponding Android Rust target in the build environment. The verified Windows runner used stable rustc 1.100.1 and `x86_64-linux-android` with the project’s Android NDK. Record the Rust toolchain together with the JDK, Gradle and SDK versions.

On the Windows rollout runner, Kotlin reported that incremental cache entries were already registered for `desktop_drop` and `device_info_plus`. If reproduced, preserve the stack trace and retry in the disposable Gradle user home with `kotlin.incremental=false` in its `gradle.properties`. This compiles Kotlin from source each time. The separate `file_picker` 11.0.3 issue under AGP 9 with legacy Kotlin mode is handled in the Android root Gradle configuration while the dependency remains pinned. [Kotlin compilation and caches](https://kotlinlang.org/docs/gradle-compilation-and-caches.html), [file_picker upstream issue](https://github.com/vicajilau/flutter_file_picker/issues/2200)

### Portable package recovery

Publish the backend for the host runtime and run the native journal probe from a disposable profile.
The probe makes a fresh copy of the binary and isolated SQLite data for each case. Use the Windows
binary and `python` on Windows. The probe creates journal fixtures directly, so detached signature
and transfer checks are run separately through the managed updater regression suite.

```bash
dotnet publish MediaTracker.Server -c Release -r linux-x64 -o reports/native-linux -p:TrimmerSingleWarn=false
python3 scripts/verify_package_update.py reports/native-linux/Tsundoku reports/package-recovery --release-tag "v$(cat VERSION)"
dotnet test MediaTracker.Tests -c Release --filter 'FullyQualifiedName~PackageUpdateTransactionTests|FullyQualifiedName~UpdateServiceTests'
python3 scripts/verify_native_storage.py reports/native-linux/Tsundoku reports/storage-regression
python3 scripts/verify_native_backup.py reports/native-linux/Tsundoku reports/backup-regression
```

Ordinary startup retries an interrupted portable update. If the package executable cannot start,
close the supervisor and any candidate started by it first. From the portable install, run the
retained binary with `--tsundoku-package-recover`. Its path is
`.tsundoku-package-update/pending/previous/Tsundoku` on Linux and
`.tsundoku-package-update/worker.exe` on Windows. Start the regular launcher after recovery
returns zero. Retain the package journal on failure and use its error output to diagnose the
blocked file. Leave the separate library restore journal and the configured storage paths in place.

For AppImage recovery, use the canonical path of the installed image. The retained native worker
lives beside the image in a sidecar directory keyed by the SHA-256 of the filename. The worker
accepts the original image path even when that file is missing.

```bash
image="$(realpath -m -- /absolute/install/Tsundoku.AppImage)"
key="$(printf '%s' "${image##*/}" | sha256sum | cut -d ' ' -f1)"
"${image%/*}/.tsundoku-appimage-update-$key/worker" --tsundoku-package-recover "$image"
```

Start the normal image after recovery returns zero. Keep any `pending` directory and the
`last-failure.txt` diagnostic if recovery fails. Never move or delete the only retained image
to clear an error. For the first Phase 3.3 install on an older AppImage installation, use a
trusted manual installation before opting into signed self-update. The earlier updater uses
its own replacement mechanism for that initial transition.
