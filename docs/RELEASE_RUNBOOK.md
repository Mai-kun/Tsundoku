# Release qualification runbook

Use this procedure on a candidate commit before authorizing distribution. **A push to main or a manual dispatch can publish a release.** Keep qualification local unless the owner explicitly authorizes a separate hosted rehearsal. Use only disposable installations for update tests.

## Signed desktop updates

An installation without the embedded key or a previously configured trusted signer needs one verified manual upgrade. Follow [release signing and rotation](../SECURITY.md#release-signing). Compare the production key fingerprint and the embedded public resource before release. Missing or mismatched signing credentials must stop official publication. Keep private material out of all packages.

Exercise discovery, confirmation, download, restart, interrupted startup and rollback on Windows Portable, Linux Portable and AppImage without any update environment variables. Check a separately configured administrator key and explicit opt-out. Verify the published signatures against the pinned key independently of the CI signer. Keep verified backups of data and prior executables together.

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

### Manual schema 3 upgrade and rollback

**Before any restart**, suspend writes, scheduled jobs and supervisor restarts. Let pending saves finish. If v0.9.0 is running, privately record the visible speeds and both server views through an authorized session. Compare `GET /api/settings/reading` (`bookPageMinutes`, `mangaChapterMinutes`) with `GET /api/settings/unified` (`readingAndPace.bookMinutesPerPage`, `readingAndPace.mangaMinutesPerChapter`). Save only the relevant values in the comparison record. The reading endpoint can update SQLite alone. The released server can then replace that edit from JSONC during its own startup. If already stopped, keep it stopped and capture the files first.

Export the native ZIP while quiescent if possible. It captures SQLite before copying JSONC separately. Stop all clients and the server. Make an immutable, verified cold backup of the entire data directory, all SQLite sidecars, effective settings and bootstrap files, covers, media, external attachments and previous application package. Escrow the matching `.secret.key` separately. It is absent from the ZIP. Keep the original account's profile and credential recovery access. Use a new isolated clone for each trial, including rollback.

Before launching **either** binary on a clone, inspect a disposable copy of the complete stopped database read-only and preserve the original JSONC. Compare the following rows with both recorded views and the effective server file. A client mirror cannot establish intent.

```sql
SELECT Key, Value, UpdatedAt FROM Settings
WHERE Key IN ('Reading_BookPageMinutes', 'Reading_MangaChapterMinutes');
SELECT f.Id, f.Name, m.Id, m.FranchiseOrder
FROM Franchises f LEFT JOIN MediaItems m ON m.FranchiseId = f.Id
ORDER BY f.Id, m.FranchiseOrder, m.Id;
```

On the stopped trial require schema 3, a clean integrity check and no foreign key violations. **Resolve conflicts per field with the owner.** Retain both sources, including missing values. Neither timestamps nor a fallback value establish which edit was intended. Do not cut over while a conflict is unresolved. On the upgraded trial, save both approved values together through `PUT /api/settings/reading` using the reading field names above. Compare both GETs, restart, and repeat the comparison after a new backup and restore. Apply the same approved values to the verified cutover copy before reopening writes. If rolling back to v0.9.0, use `PATCH /api/settings/unified` with `application/merge-patch+json` and the two nested `readingAndPace` fields on the restored working copy. Verify again after restart. Never edit the protected backup.

On the upgraded clone, require schema 10, exactly `ok` from `PRAGMA integrity_check` and no rows from `PRAGMA foreign_key_check` before and after restart and restore. Require an exact match for franchise IDs, names, member IDs and positions, including gaps and nulls, before review or further edits. Compare stored rows, since unconfirmed titles appear as individual cards. Same-category groups with at least two members can be reviewed together in franchise suggestions. Acceptance preserves the existing ID and order. Dismissal leaves the stored links inactive. Mixed groups and singletons retain their original rows without becoming new confirmed groups. Deliberate regrouping can replace selected memberships. No routine reconstruction is required. Stop on any unexplained difference.

If migration, startup or validation fails, stop the candidate and keep its failed copy, journals and sidecars separate. Earlier steps can already have committed. Verify the original hashes and restore the old package **together with its full pre-upgrade data, assets, settings and matching key** into an empty location. Check the original schema and SQLite integrity before opening. Never point an old application at an upgraded or partially migrated directory, restore a newer archive into it, or lower `user_version`. Reconcile later changes independently. Manual migration and deployment require separate approval.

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
