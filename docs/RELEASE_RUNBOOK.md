# Release qualification runbook

Use this procedure on a candidate commit before authorizing distribution. **A push to main or a manual dispatch can publish a release.** Keep qualification local unless the owner explicitly authorizes a separate hosted rehearsal. Leave production update installation disabled.

## Prepare and build

The lead registers [isolated workspaces](TESTS_AND_AUDIT_GUIDE.md#workspace-lifecycle), uses disposable accounts, profiles, credentials and libraries, and retains evidence outside the checkout. Set `EVIDENCE` to a fresh absolute evidence directory. Record the Git SHA, clean status, target version, OS and runner image, architecture, tool versions, dependency graph and lockfile hashes, commands, exit codes, artifact SHA-256 values and outstanding exceptions. Compare the lockfile before and after each build. Use the same candidate SHA and stable X.Y.Z version throughout.

| Distribution | Build inputs | Output |
|---|---|---|
| Windows x64 portable | Git Bash, PowerShell, Visual Studio C++ with ATL and Windows SDK | Tsundoku-Windows-x64.zip |
| Linux x64 portable and AppImage | Clang, CMake, Ninja, GTK, mpv, libsecret, zlib, LZMA development packages, zip and pinned AppImage tools | Tsundoku-Linux-x64.zip and Tsundoku.AppImage |
| Android client | JDK 17, Android SDK 36, matching NDK, Gradle wrapper, signing fixture | APK per selected ABI, separate distribution |
| Linux amd64 server | Docker with Compose, digest-pinned base images | Local image, separate deployment |

Use .NET 10, Flutter 3.50.1, Dart, Python 3.11+, Task and OpenSSL. Follow the [release matrix](../.github/workflows/release.yml) on each target OS. On local Windows the lead prefixes heavyweight commands with `C:/Users/Admin/AppData/Local/BuildMgr/buildmgr.exe run --agent codex`, including WSL builds with limited workers. Never nest managers.

1. Run `task gate` once for the integrated executable changes. Preserve raw Flutter results and the exact golden exception matches. Record skipped tests and NativeAOT warnings. Separately run `dart run scripts/security_audit.dart --reports-dir="$EVIDENCE/security"` after restore. Review unavailable advisory feeds and failures before approval. The deterministic job excludes live providers and advisory checks.
2. On each desktop target, set `TARGET` to `windows` or `linux` and `VERSION` to the candidate version. Run `bash ./build.sh --target "$TARGET" --version "$VERSION"` then `dart run scripts/smoke_test_artifact.dart dist/Tsundoku-Portable/Tsundoku`. Use the workflow's ZIP commands on the bundle contents. Keep test profiles, signing fixtures, logs and databases out of all packages.
3. Stage both ZIPs, the AppImage and the Linux bundle's `openapi.json` in a fresh `release-assets` directory. Run `python3 scripts/validate_release_assets.py release-assets "$VERSION"`. Inspect the file inventory, bundled libraries, executable modes and versions. Retain the separate `checksums-<rid>` receipts from each native build. Run the workflow checksum comparison before signing. Compare every package and the schema with their producer hashes, then check the complete upload set again after signing. Keep receipts internal. Protect both runners and the artifact store. Run the actual AppImage separately. Its structural checks alone cannot prove it boots.

## Install, upgrade and recover

Use a fresh disposable OS account per platform. Extract the complete ZIP into an empty directory. Windows uses a portable executable and has no installer lifecycle. For isolated portable storage, place `{"mode":"portable"}` in `storage.json` beside the executable before startup. Verify first launch, loopback `/healthz` returning 204, a visible window, a saved record and settings after restart. Retain the previous package and an offline backup. Rehearse replacing the package and reopening the same synthetic library, including removal and re-extraction of the disposable application files only.

- Set `BIN` to the absolute path of the published executable. Run `python3 scripts/verify_native_backup.py "$BIN" "$EVIDENCE/backup"` and `python3 scripts/verify_package_update.py "$BIN" "$EVIDENCE/update" --release-tag "v$VERSION"`. Use `python` on Windows. The package probe exercises the journal directly.
- Test Windows and Linux backup exports on both targets and the container. Include a legacy archive. Check current manifest sizes and hashes. Restore must return 202, keep the old library until restart and reject a second restore with 409. Verify media, history, lists, franchises, settings, covers and attachments. With the server stopped, require SQLite integrity_check to return ok and foreign_key_check to return no rows. Protect the backup as sensitive. Re-enter synthetic credentials on a new installation. The installation encryption key stays outside the archive. Follow [restore recovery](TESTS_AND_AUDIT_GUIDE.md#operating-a-restore) on interruption.
- Run the [signed desktop rehearsal](TESTS_AND_AUDIT_GUIDE.md#synthetic-signed-desktop-rehearsal) with disposable keys and an isolated installed fixture. Keep transport overrides out of distribution builds. Reject missing or corrupt signatures, wrong keys, changed bytes, wrong name, platform, tag or repository and downgrades before activation. Interrupt download and replacement. Force failed startup and missing window readiness. Verify rollback, old package and data, ordinary restart and cleanup. Exercise FUSE and `--appimage-extract-and-run` separately. Use trusted manual installation when migrating from a pre-journal AppImage.
- If restart cannot recover, stop the fixture supervisor and candidate. Preserve the journal, previous package, logs and SQLite sidecars. Use the [retained recovery worker](TESTS_AND_AUDIT_GUIDE.md#portable-package-recovery) for the installed format. Relaunch only after successful recovery. Keep the library restore journal separate.

## Deployment and device checks

On an authorized isolated Linux engine, set `TAG` to an unused local image tag. From a clean source export run the following commands. The nginx probe uses a non-root Linux account, nginx, OpenSSL and the published Linux executable.

```bash
docker build --platform linux/amd64 --target final -t "$TAG" .
docker image inspect "$TAG"
python3 scripts/verify_container_deployment.py "$PWD" "$TAG"
python3 scripts/verify_remote_deployment.py "$BIN" "$EVIDENCE/ingress"
```

Check final image contents, non-root UID, read-only root, temporary space, volume ownership, health, backup, restart and shutdown. Test replacement against a disposable volume, interrupted restore and denied writes. Separately exercise [HTTPS through the real container](REMOTE_DEPLOYMENT.md) with an exact trusted proxy on an isolated network. Verify TLS, Host, origin, administrator and client tokens, revocation, request limits and SSE.

Use the [Android runner](TESTS_AND_AUDIT_GUIDE.md#android-runner) with a disposable signing identity. For an emulator fixture use a disposable Android user home, leave all four release signing variables unset and set `TSUNDOKU_ANDROID_FIXTURE_SIGNING=1` for this process only. From `tsundoku-flutter` run `flutter build apk --release --target-platform android-x64 --build-name="$VERSION"`. Never distribute this test-signed APK. Verify the signer fingerprint with `apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk`. Install on the isolated emulator with `adb -s "$SERIAL" install build/app/outputs/flutter-apk/app-release.apk` after confirming the serial. Exercise [TLS, authentication and profiles](REMOTE_DEPLOYMENT.md#android-rollout-rehearsal), search, images, imports, jobs, document export, restore and restart. Keep emulator, physical device and ABI results separate.

### Physical checks requiring a designated test environment

- Windows operator — close to tray during a job, reopen from the icon, confirm one client and current data, exit through the tray, verify both processes stop and settings survive restart.
- Native Linux operator — record distribution, X11 or Wayland, driver, GPU and renderer. Use D-Bus with unlocked Secret Service. Verify window management, keyboard, mouse, images, scrolling, focus, tray where supported and shutdown. Label WSL2 and Xvfb separately.
- Authorized device owner — repeat the Android checks with the intended ABI and test identity on a dedicated device, including backgrounding, resuming and the system document picker.

## Hosted approval and failure handling

1. Obtain authorization for a private staging repository and disposable signing identity. Protect main, release tags and the `release-signing` environment with independent review. Confirm the engineering job, version job and both builds must succeed. Inject one test failure, formatting error, dependency restore failure and platform build failure in separate runs. Verify release is skipped. Enforce separate security review before allowing the release job.
2. Inject missing, swapped and damaged packages, incompatible keys, changed signed bytes, a duplicate tag and interrupted upload. Confirm no public release appears. Inspect drafts, tag state and partial assets before retry. Never overwrite an existing version. Stop on mismatch, retain evidence, correct the source and rerun affected checks. Require a hosted install and rollback rehearsal on disposable systems.
3. The workflow can publish unsigned packages when the key is absent. Withhold approval for a signed rollout in that state. Follow [key custody and provisioning](../SECURITY.md#maintainer-provisioning-and-rollout) only with explicit owner authorization. Require RSA ≥3072, SHA-256 and PKCS#1 v1.5. Verify each package's detached `.sig` against the independently authenticated public key, lowercase repository, exact tag, filename and digest. The upload checksum also covers the schema. It stays internal to the workflow.
4. Record outstanding platform gaps and the exact candidate hashes. Obtain separate authorization for production signing and public publication. Any later decision to enable in-app installation requires its own approval.
