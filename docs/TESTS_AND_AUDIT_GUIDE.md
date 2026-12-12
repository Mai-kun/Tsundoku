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
