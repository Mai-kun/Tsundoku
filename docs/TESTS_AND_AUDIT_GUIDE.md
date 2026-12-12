# Engineering checks and measurement

The checked-in [engineering baseline and closure](AUDIT_REPORT.md) records an actual audit. Generated per-run evidence is written to `reports/`, outside version control.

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
