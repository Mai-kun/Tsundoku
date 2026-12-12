# Engineering checks and measurement

The checked-in [engineering baseline and closure](AUDIT_REPORT.md) records an actual audit. Generated per-run evidence is written to `reports/`, outside version control.

## Verify server-profile isolation

The profile controller publishes the profile ID, canonical API base and effective credential
together. A change to any of them starts a new session. Returning to an earlier profile starts
another session. A label edit and an unchanged connection check keep the active session.
Explicit library reloads also clear data through a separate revision. Server-backed providers
and view continuations check that revision before publishing results. The navigator belongs
to the session. Device-local preferences belong to the outer provider scope.

Run the focused tests from `tsundoku-flutter`.

```text
flutter test --no-enable-impeller test/shared/api/server_connections_test.dart test/views/server_session_views_test.dart
```

The fixture uses barriers for delayed requests and synthetic tokens. It exercises statistics,
history, Calendar, media detail and same-session invalidation without a live provider.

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

Run the detail and library-card progress fixtures from `tsundoku-flutter`.

```text
flutter test --no-enable-impeller test/features/update-progress/progress_controller_test.dart test/views/media_detail_view_test.dart test/widgets/media-card/movie_tv_show_card_test.dart
```

The async barriers let tests hold a progress request while the widget navigates away or
the user invokes a second action. Run `task gate` from the repository root for full
deterministic coverage and the recorded Flutter golden policy.

## Measurement definitions

- **Working set** is resident physical memory (RSS on Unix). It can contain shared pages. **Private committed memory** on Windows reflects private process commit. On Linux the optional script metric is **resident private pages**, the sum of `Private_Clean` and `Private_Dirty` from `smaps_rollup`. Compare these private metrics only on the same OS. Sizes labelled MiB use 1,048,576 bytes.
- The trim endpoint's `gcHeapMb` is the managed allocation estimate from `GC.GetTotalMemory`, reported in MiB. It excludes native memory, mmap regions and unmanaged image/code buffers. The trim samples are captured around a deliberate mutation of process state. Idle and active working-set samples use the OS and remain separate from them.
- Fresh-process startup measures launch to the first successful loopback API response on an empty fixture. It includes process launch, initialization and polling resolution. It does not assert a cold OS cache. For warm startup, stop and restart the exact same binary against the same seeded fixture and time a new process separately. A warm HTTP request within an existing process measures a different operation.
- Time a Release binary and record which runtime was used. Flutter tests, debug traces, CoreCLR benchmarks and a NativeAOT portable binary have different costs. A mean, median and percentile describe different sample statistics. The default endpoint probe has three timed samples per route. The Calendar-only mode runs three rounds of 30 with five warmups each. The stress and profile tools keep their sample counts explicit. Report failed requests separately and compare only equivalent fixture, hardware, runtime and workload conditions.
- The memory and HTTP scripts measure the server. They exclude the Flutter process, GPU and whole-system footprint. A future paired client/server session must sample each process separately, record startup and idle phases, and account for shared pages before reporting combined physical use. Summing working sets can double-count pages.

Use a disposable local fixture for every mutable run. A directory name, a helper's “development” label, or a historical audit report is insufficient evidence that a database is safe to open.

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

## Repeat the Calendar gate

Wait until builds, tests and other benchmarks finish. Record host load, SDK/runtime and the UTC fixture date. Run `task api-payloads -- --calendar --server=<absolute Release binary or DLL>` once per runtime on the same host. Preserve each `reports/calendar-payloads.json` before the next run. The same 100 ms median gate applies to every round. The 500-row fixture is created and removed by the probe.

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

## Repeat the security gates

Run the security and restore checks from a disposable checkout and keep synthetic data separate from any existing installation.

```text
dotnet test MediaTracker.Tests -c Debug --filter "Category!=LiveExternal"
dotnet test MediaTracker.Tests -c Debug --filter "Category=LiveExternal"
dotnet format --verify-no-changes
dart run scripts/security_audit.dart --reports-dir=reports/security
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid> -p:TrimmerSingleWarn=false
python scripts/verify_native_storage.py reports/native-<rid>/<executable> reports/native-storage-<rid>.log
python scripts/verify_native_backup.py reports/native-<rid>/<executable> reports/native-backup-<rid>
```

Use `win-x64` and `Tsundoku.exe` on Windows. Use `linux-x64` and `Tsundoku` on a Linux host or Linux x64 WSL instance. The native storage test exercises authorization, revocation, rejection of disallowed image destinations and client log redaction before testing SQLite and statistics on a fresh process. The backup probe verifies archive, restart and rollback behavior against an independent fixture. For the portable bundle, also run `dart run scripts/smoke_test_artifact.dart <portable executable>`.

From `tsundoku-flutter`, run `flutter analyze` and `flutter test test/architecture test/shared/api/server_connections_test.dart test/shared/ui/tsundoku_image_test.dart test/features/settings/backup_tab_test.dart test/features/settings/update_tab_test.dart`. The localization guard and the release build should use the current generated slang resources.

Advisory queries report which versions they reached and flag unavailable lookups independently of drift. A clean result covers reported advisories within that dataset and run only. Signing regression tests use generated disposable keys. Hosted release verification requires a release with a matching detached signature and a public key provisioned separately. [Deployment and signing](../SECURITY.md), [Threat model and finding matrix](SECURITY_ASSESSMENT.md)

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

## Repeat the rollout gates

### Stability

Build a Release NativeAOT artifact and run the following from the repository root with Python 3. On Windows, use `python` and the published `Tsundoku.exe` path. Each run requires a new output filename and creates its own local database, server process, token, covers, and temporary directory.

```bash
python3 scripts/verify_soak.py reports/native-linux/Tsundoku reports/soak-linux.jsonl \
  --seconds 7200 --sample-seconds 60 --rows 60
```

The default workload runs one cycle per second. It lists and searches the fixture library, writes progress, reads a stored cover and requests statistics. Advanced statistics run every 20 cycles. Offline IMDb reindexing runs about every 30 seconds and is checked through the job API. The final JSONL record checks the actual elapsed time, HTTP shutdown, process exit, at least one completed job and SQLite integrity. A missing summary indicates an unfinished or aborted run. The adjacent logs contain the fixture server and client diagnostics.

Pass `--client /path/to/portable/ui/tsundoku_flutter` to sample a desktop Flutter process independently. Run this in a dedicated OS account with private app configuration and keychain. Use a disposable Xvfb or Wayland session on a headless Linux runner. This launches the UI and keeps the API workload active. Interact with the UI or use a separate automation harness when measuring user activity such as repeated profile switching. Observe a window and client requests before calling the graphical workload verified.

The NativeAOT endpoint reports `GC.GetTotalMemory(false)` in MiB separately from working set. It estimates managed allocations without forcing a collection. Windows private commit and handles come from process counters. Linux RSS, descriptors and threads come from `/proc`, and private commit is unavailable in this probe. CPU is cumulative user and kernel time for each measured process. Divide its delta by wall time for the fraction of one logical CPU. Disk counters cover logical fixture file lengths. Inspect the server log for SQLite busy or locked errors and distinguish those observations from SQLite's internal successful lock activity. Job registry size differs from the number of managed tasks. Compare time series after warm-up, report the request rate and contention, and treat a plateau or short window as workload-specific evidence. The run exercises the local cover path and an offline provider. Live provider latency, external preview cache turnover, large collections and repeated client profile operations need separate runs.

### NuGet advisories and drift

```text
dotnet sln MediaTracker.slnx list
dotnet restore MediaTracker.slnx --force-evaluate -p:NuGetAudit=true -p:NuGetAuditMode=all
dotnet package list --project MediaTracker.slnx --no-restore --include-transitive --format json --output-version 1
dotnet package list --project MediaTracker.slnx --no-restore --include-transitive --vulnerable --format json --output-version 1
dart run scripts/security_audit.dart --reports-dir=reports/dependency-audit
python scripts/test_audit_tooling.py
```

Check that the inventory and advisory response include each solution project. If the advisory command fails, preserve its exit and output and repeat for each project with the same arguments. A successful response for a subset leaves the solution gate open.

The audit records NuGet advisories and drift separately. Restore the solution before running it. Drift reads the SDK's resolved direct and transitive package inventory for all solution projects, then queries nuget.org's listed version metadata once per distinct ID. `possibleUpdates` compares the installed package with the latest publicly listed stable release. Compatibility, the project's allowable upgrade range, unlisted versions and private feeds are outside that result. A prerelease-only package and an unavailable or malformed response are reported separately. An unavailable package causes an incomplete drift result and a nonzero audit exit. [Package-list options](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-package-list), [NuGet metadata API](https://learn.microsoft.com/en-us/nuget/api/search-autocomplete-service-resource), [Transitive audit mode](https://learn.microsoft.com/en-us/dotnet/core/compatibility/sdk/10.0/nugetaudit-transitive-packages)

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

### Synthetic signed desktop rehearsal

Use separate, disposable source copies for the installed and candidate versions. Publish with
`-p:Version=0.9.0` for the installed fixture and `-p:Version=0.9.1` for the candidate, or choose
two other increasing stable versions. Use dedicated profiles, data directories, and build outputs.
On Windows, run the graphical fixture on a private desktop and use Flutter runner resources with
a disposable storage identity. On Linux, use a dedicated user and an isolated Secret Service session
for graphical tests. Run FUSE and extraction-mode AppImage cases separately.

In the installed fixture source copy only, place
`scripts/fixtures/Phase33ReleaseFixture.cs` in `MediaTracker.Server/` and insert
`Phase33ReleaseFixture.Configure(builder);` immediately before `builder.Build()` in `Program.cs`.
The helper serves predetermined release metadata and file streams from the fixture directory.
The installed fixture still checks the repository, tag, asset name, hash, and trusted RSA public
key through the normal updater. Build the candidate and any distributable artifact from source
without this transport override.

```bash
python3 scripts/prepare_signed_desktop_fixture.py ./Tsundoku.AppImage ./fixture-release \
  --asset-name Tsundoku.AppImage --tag v0.9.1
export TSUNDOKU_PHASE33_FIXTURE_ROOT="$PWD/fixture-release"
export TSUNDOKU_GITHUB_REPO=phase33-fixture/tsundoku
export TSUNDOKU_UPDATE_PUBLIC_KEY_FILE="$TSUNDOKU_PHASE33_FIXTURE_ROOT/trusted.pem"
export TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE=1
```

For Windows, give the script the candidate ZIP and `--asset-name Tsundoku-Windows-x64.zip`.
On a host where OpenSSL is outside PATH, pass its absolute path through `--openssl`. The script
generates a disposable private key, verifies the signature with a separate public-key file, and
discards the private key. Use fresh destinations for the `modified`, `corrupt-signature`,
`wrong-tag` and `wrong-asset` variants. Use an older tag for the downgrade case, and sign a
healthy package built with a different version to test post-launch version rejection.

Launch the installed fixture against a disposable database. Send
`POST /api/system/updates/apply` to its loopback server and observe
`GET /api/system/updates/progress`, the worker log, the running version, the new window,
and the library after each case. Record the PID and a filesystem observation before killing a
process. To interrupt a fixture transfer deterministically, create an empty `pause-transfer` file
in the fixture release directory. The test transport pauses after its first chunk. On restart,
verify the application's owned `.tsundoku-update-transfer/active` directory under the selected
data directory is removed, with no package journal published. A successful synthetic rehearsal
exercises local transport substitution and real signature validation. A hosted release with a
production trust anchor needs its own rehearsal.

Run the graphical Windows harness with the installed fixture server, its isolated Flutter
bundle, and a directory containing the signed release variants. Set the test runner's resource
`CompanyName` to `TsundokuPhase33Fixture` followed by a unique 32-character lowercase hex suffix. Use
that value for `--identity` and for both Windows Flutter bundles. The harness verifies the
resource before starting the process. Its `--require-graceful` flag sets the `exit_all` close
preference and requires zero exit codes from both old processes. `--timeout-ui` takes the
isolated Flutter bundle built before managed close support and verifies that the active
installation remains usable if that client refuses to close.
Pass `--exercise-trial-interruption` with a signed windowless fixture to kill the updater
after the candidate API starts and verify that an ordinary launch restores the previous
visible Flutter window and its saved profile.

```powershell
python -B scripts/verify_windows_update.py ./old/Tsundoku.exe ./fixture-ui ./signed ./evidence `
  --identity $fixtureIdentity --require-graceful --case signed-handoff --case failed-flutter
```

For Linux, build real Type 2 AppImages with the pinned tools and `AppRun` from `build.sh`.
The installed image uses the fixture release transport. The candidate uses the regular server.
Build the failing candidate with a disposable launcher that exits nonzero, or use a Flutter
runner that stays alive without mapping a window to exercise the desktop readiness deadline.
Use the `--desktop` flag under a graphical session with an isolated user profile. The FUSE
run checks the runtime's actual mount in `/proc` and needs a working `/dev/fuse`. The
extraction-mode run checks the runtime's temporary AppDir.
Use `--expect-private-extraction --check-original-tmpdir` for the extraction-mode graphical
rehearsal. This checks the private cache permissions, the restored temporary location in
the server process and its live desktop activation socket.

```bash
python3 -B scripts/verify_appimage_update.py old.AppImage new.AppImage broken.AppImage evidence/extract
python3 -B scripts/verify_appimage_update.py old.AppImage new.AppImage broken.AppImage evidence/fuse --fuse
```

Supply `--cross-fs` with a disposable directory on a second filesystem and `--low-space`
with a dedicated bounded installation filesystem. The harness verifies that the cross-filesystem
case spans two devices. To pause a specific replacement or rollback rename, compile
`scripts/fixtures/AppImageRenameFault.c` as a shared library and pass it with `--rename-fixture`.
The preload shim is a test fixture and is excluded from distributed packages.
