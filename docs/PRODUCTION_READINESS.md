# Phase 3 production readiness (historical)

For the current desktop defaults see [release signing](../SECURITY.md#release-signing). The rollout restrictions below describe the earlier Phase 3 qualification.

The server can enforce a TLS-only public hostname with mandatory tokens and can run behind an exact trusted proxy. The in-app installer remains disabled by default. Hosted-signature installation and interruption recovery for application binaries still require a release rehearsal. Treat the results below as evidence for the exercised configurations.

## Trust and deployment

- The [security policy](../SECURITY.md#release-signing) covers custody, key delivery, rotation and compromise. The server accepts one independently provisioned RSA-3072-or-larger public key from a file or environment. An operator must explicitly enable installation. The signed message includes the canonical repository, tagged version, name and SHA-256 digest. The release job is assigned to the `release-signing` GitHub environment. Its protections and secret must be set by the repository operator. With a provisioned key the workflow requires RSA of at least 3072 bits and verifies each detached PKCS#1 v1.5 signature before reporting signed output. A missing key retains the unsigned path. Local verification uses the public key derived from the supplied key. Independently confirm the distributed trust anchor before release. On an authorized hosted runner rehearse failed engineering checks, a rejected key, a missing asset, a duplicate tag and a partial upload.
- The [nginx deployment guide](REMOTE_DEPLOYMENT.md) covers the exact proxy peer, backend boundary, scheme and Host enforcement, token bootstrap, Forwarded header handling and unbuffered SSE. Port 80 redirects only for the configured hostname. The backend verifies the forwarded scheme under the exact configured proxy trust.
- The [container guide](docker-and-migration.md) documents the unprivileged user, read-only root, named volume, temporary storage, health, privileges and log limits. The base image indexes are pinned by digest. apt repository content remains variable.
- The packaging script now verifies pinned AppImage tool and runtime digests before running the build tool. The pins are maintained with the version and must be reviewed together. They provide deterministic expected inputs. Artifact signing provides the separate authenticity guarantee for an installed release. [AppImage tooling](https://github.com/AppImage/appimagetool/releases/tag/1.9.1), [Runtime release](https://github.com/AppImage/type2-runtime/releases/tag/20251108)

See the [release qualification runbook](RELEASE_RUNBOOK.md) for package validation, operator checks and authorization boundaries.

## Resource budgets

| Surface | Phase 3 control | Verification and remaining boundary |
| --- | --- | --- |
| Cover, gallery and public preview images | 10 MiB encoded. Both dimensions are at most 16,384 pixels and decoded area at most 64 megapixels. The GIF proxy checks the logical canvas. | Tests cover the exact byte limit, next-byte rejection, dimensions and native format processing. The GIF aggregate animation workload is outside this cap. |
| Preview cache and concurrent downloads | At publication, at most 250 MiB and 4,096 completed images. Evict old files before publishing. Up to 12 concurrent downloads contribute at most 120 MiB of actively written preview bodies, with at most six simultaneous downloads per host bucket. | Cache tests verify eviction during publication. Existing crash-abandoned scratch files can persist until an opportunistic sweep. The volume still needs an operator quota. |
| Restore and update ZIP indexes | Up to 32 MiB of central-directory bytes before object materialization. Check each declared record and require the index to end at its footer. Backup limit 100,000 entries. Update limit 20,000 entries. | Tested ordinary ZIP and ZIP64 with 65,536 entries, over-budget rejection, and the published backup recovery checks. Existing 32 GiB expanded backup and 8 GiB update limits still apply. |
| Expensive API requests | Two simultaneous import requests, two statistics requests, one backup export or restore. Excess requests return HTTP 429 immediately. | A controlled statistics test holds both permits, checks rejection, releases them and verifies recovery. The import and job queue counts are separate. |
| Outbound HTTP provider metadata | At most 32 MiB of decompressed content and eight connections per destination per configured handler. The limit applies even to streaming callers. Existing provider timeouts still apply. | Synthetic exactly-at-limit and above-limit responses verified. Cover and update transport retain their specialized streaming caps. There is no single aggregate budget across every provider host. |
| Logs and temporary storage | The application rolls current log files at 10 MiB and keeps up to five files for that session. Startup retains at most four prior log files. Docker uses its local driver with five 10 MiB files, and reserves a 64 MiB runtime `/tmp`. Backup work uses the writable data volume. | Forced rollover passed under 2,000 disposable requests, and Linux backup/restore passed actual disk exhaustion. Large-image RSS and multi-hour soak remain separate checks. Retained restore generations and abandoned job files require operator storage planning. |

## Read-only complexity review

| Priority | Confirmed opportunity | Why it remains separate |
| --- | --- | --- |
| High | `UpdateService` uses unrelated handoff mechanisms for Windows, Linux portable and AppImage. The portable copy and Windows handoff do not use a single transaction for binaries and dependencies. | Make the installed package switch recoverable and test failure injection on both platforms before enabling signed installation. The backup recovery journal already protects library restoration and has a different contract. |
| Medium | Phase 4.5 bounded the two job queues and made SSE subscription atomic. | [Admission, shutdown and retention](JOBS_AND_IMPORT.md#job-ownership) cover both workers and the snapshot boundary. |
| Medium | Phase 4.5 separated input, reconciliation, transactional persistence and managed SocialLib copies. | [Import ownership](JOBS_AND_IMPORT.md#import-ownership) describes conflict recovery and private artifact limits. |
| Low | `UpdatePayloadApplier` still has a separate legacy `wwwroot` replacement path. Current builds use a native Flutter bundle under `ui/`. | Check compatibility requirements for historic manual updates before removing support. |
| Low | `MediaEndpoints` combines unrelated request groups. | Consider splitting registration only when further isolated endpoint changes justify it. No API overhaul was undertaken. |

## Rollout order

1. Provision and protect release signing. Rehearse signed installation, interrupted handoff and recovery on Windows and Linux with a manually trusted staging key. Keep production apply disabled pending that evidence.
2. Verify a deployed proxy and certificate renewal. Validate Android profile storage, token revocation, disconnect recovery and document-provider publication from an Android runner and a physical device.
3. Check permissions for each operator's existing container mounts and enforce volume budgets. Run multi-hour stability checks, include cancellation during a long import, and measure handles and memory under sustained representative load.
4. Finish bounded job admission, cover animation workload, provider compatibility and the remaining cross-platform GUI and updater checks. Preserve the earlier [audit backlog](AUDIT_REPORT.md).

## Phase 3.1 rollout gates

Keep in-app update installation disabled. The release environment metadata request returned HTTP 404. This did not establish whether the environment is absent or the caller lacks access. Production key custody, independent fingerprint delivery and a hosted signed rehearsal require the maintainer. The [provisioning procedure](../SECURITY.md#maintainer-provisioning-and-rollout) describes the exact release ref, key format, GitHub scope and rotation steps.

### Signing and recovery

| Gate | Evidence and scope |
| --- | --- |
| Release identity and archive integrity | The signing contract includes normalized repository name, exact stable tag, exact asset filename and archive SHA-256. The release workflow signs the Windows and Linux ZIP assets. A valid detached signature still requires the operator’s independently installed public key and explicit enablement. |
| Rejection and download recovery | The regression exercises the update service with a modified download, a corrupted signature and an interrupted transfer. It checks failed updater progress, staging cleanup and preservation of fixture settings before the installation stage. Previous cases cover name and tag binding, unsigned discovery and downgrade denial. |
| Windows installation handoff | The generated batch script waits for the current processes, copies the installed bundle with a fallback copy, and starts the new executable. There is no readiness callback or previous bundle recovery after an interrupted copy or a failed startup. |
| Linux portable and AppImage handoff | The portable installer replaces the executable before copying supporting files. Startup can remove an old executable before initialization completes. AppImage renames the incoming image into place and launches it without retaining the previous image until readiness. There is no automatic rollback across these handoffs. |
| Library preservation | The synthetic archive application checks cover binary updates with protected library, settings and connection files. The Phase 1B restore journal protects backup restores. It does not roll back application packages. |

### Cross-platform release matrix

| Gate | Windows x64 | Linux x64 | Android |
| --- | --- | --- | --- |
| Release build | **PASS** — unchanged Phase 3 NativeAOT and Flutter artifacts, rechecked in Phase 3.1 | **PASS** — fresh NativeAOT publish with matching SHA-256 on repeat | **PASS** — clean release-mode x86_64 APK with standard incremental build settings |
| Artifact integrity | **PASS** — native digest recorded, portable package smoke passed | **PASS** — identical repeat-publish digest, ELF and native linkage checks passed | **PASS** — fixture APK digest and signature verified. **BLOCKED** — production Android signing and distribution |
| Startup | **PASS** — published server and portable headless smoke | **PASS** — published server on Ubuntu WSL2 and fresh Flutter Xvfb startup. Phase 3 also verified virtual Wayland startup | **PASS** — API 33 emulator installed and launched the corrected release APK. API 36 was boot-checked only |
| Server connectivity | **PASS** — published server loopback API | **PASS** — published server loopback API and nginx with controlled HTTPS | **PASS** — API 33 emulator rejected the unknown issuer, then used HTTPS to the trusted fixture. A removed and restored tunnel produced an offline and recovered session |
| Authentication | **PASS** — native permission, token revocation and host checks | **PASS** — native permissions, token revocation and exact proxy trust | **PASS** — administrator and scoped tokens, server-side revocation, and remote HTTP credential rejection |
| Storage | **PASS** — disposable SQLite initialization and data behavior | **PASS** — disposable SQLite initialization and data behavior | **PASS** — two saved profiles, switching, private credential storage observations and profile reuse after process restart |
| Backup and restore | **PASS** — native archive, restart and interruption recovery | **PASS** — native archive, restart and interruption recovery | **PASS** — Downloads export and cancellation, manifest and SQLite checks, staged restore, native restart and library reload on the device |
| Detached update signature | **PASS** — generated local Windows ZIP signature and negative verification tests | **PASS** — generated local Linux ZIP signature and negative verification tests | **NOT APPLICABLE** — native desktop updater |
| Hosted signed install | **BLOCKED** — production signing and controlled hosted release unavailable | **BLOCKED** — production signing and controlled hosted release unavailable | **NOT APPLICABLE** — native desktop updater |
| Automatic package rollback | **BLOCKED** — generated script has no readiness or rollback mechanism. No installed rehearsal completed | **FAIL** — injected portable copy interruption left a replacement executable active. AppImage lacks a verified rollback mechanism | **NOT APPLICABLE** — native desktop updater |
| Clean server shutdown | **PASS** — HTTP shutdown and exit zero from published server | **PASS** — HTTP shutdown and exit zero from published server | **NOT APPLICABLE** — Android client hosts no server |
| Android background and resume | **NOT APPLICABLE** | **NOT APPLICABLE** | **PASS** — launcher backgrounding and same-process resume |

The Android column refers to the x86_64 API 33 emulator and disposable APK signing. Production Android distribution, physical-device validation and public foreign-image delivery require separate evidence. Troubleshooting and measurement logs are linked in the [engineering audit](AUDIT_REPORT.md#phase-31--production-rollout-gate-closure).

### Rollout order

1. Make installed package handoff recoverable on Windows and Linux. Preserve a complete prior generation until the new server acknowledges readiness. Rehearse interrupted copy and failed startup with disposable installs.
2. Confirm protection of the GitHub environment and provision the independent trust anchor. Rehearse a hosted signed release through download, signature rejection, install, failed startup, rollback and library preservation before enabling any production instance.
3. Configure and verify Android distribution signing, and repeat the remote deployment gates on the intended ABI and a controlled physical device. Rehearse a reachable public foreign-image origin with credential presence logging. Keep the emulator evidence separate.
4. Repeat the stability workload under representative library and cache pressure. Keep the Phase 3 deployment, operational and upstream dependency backlog open.

## Phase 3.2 portable recovery and Android distribution

Phase 3.2 replaces the Windows batch copy and Linux portable executable-first copy with a supervised package transaction. It retains the previous bytes and records the installation plan on the installation filesystem before replacement. The new server must bind successfully and acknowledge startup. A desktop launch with a packaged Flutter client also checks that the window process stays alive through startup. An interrupted or unacknowledged installation is retried or rolled back on startup. The independent backup and restore journal continues to manage library recovery.

| Gate | Current rollout disposition |
| --- | --- |
| Windows x64 portable and Linux x64 portable | **PASS** for nine published NativeAOT journal cases on each platform, including healthy startup, failed startup, corruption rejection, interrupted replacement and repeated rollback interruption. Linux also passed graphical startup and rollback under Xvfb. **BLOCKED** for a hosted signed graphical install pending production provisioning. See the [fault matrix](AUDIT_REPORT.md#phase-32--installer-recovery-android-release-closure-and-update-reliability) for actual process termination and seeded boundaries. |
| Linux AppImage | Existing independent handoff. No rollback acceptance evidence for this format. |
| Android | **PASS** for synthetic x86_64 APK signing, API 33 emulator startup, public cover delivery, rejection of invalid upstream TLS and credential isolation across the tested redirect and profiles. **BLOCKED** for production signing and physical-device verification. See the [Android signing procedure](../SECURITY.md#android-release-signing). |
| NuGet | The SDK resolved inventory and nuget.org metadata now cover all solution projects. Drift indicates possible newer stable releases. Advisory findings are tracked separately. |

Keep the production update flag unset. Before rollout, provision the desktop trust anchor and the Android distribution signer, rehearse a hosted update through recovery on the intended platforms, and resolve or gate AppImage update installation separately. The [runbook](TESTS_AND_AUDIT_GUIDE.md#portable-package-recovery) includes emergency portable restart recovery.

## Phase 3.3 desktop rollout gate

Use the [Phase 3.3 audit](AUDIT_REPORT.md#phase-33--parallel-desktop-update-handoff-validation)
for the current desktop results and the [signed desktop runbook](TESTS_AND_AUDIT_GUIDE.md#synthetic-signed-desktop-rehearsal)
for reproduction. The release workflow includes the Linux AppImage in detached signing when
the protected release environment has been provisioned.

Synthetic Windows tests passed on a private Win32 desktop, including normal signed handoff,
rollback after failed startup and ordinary restart after killing the updater. Synthetic Linux
tests passed in real FUSE and extraction modes, with Flutter rendered under GTK/Xvfb and actual
process interruption around image replacement. Both retained the isolated library and settings.

| Priority | Release gate | Next action |
| --- | --- | --- |
| P1 | **BLOCKED** — production release signing and hosted Windows and Linux installation | Provision and independently verify the production trust anchor. Rehearse a hosted signed candidate, a failed candidate, and recovery on the intended desktop environments. Leave automatic installation disabled. |
| P1 | First update from an older AppImage | Bootstrap the transactional installer through a trusted manual installation before opting into update installation. Verify the archive and protect the previously installed image during this transition. |
| P1 | Package rollback across a future incompatible schema migration | Before publishing a release with a schema compatibility change, rehearse that release with a disposable copy of a representative backup. Package rollback restores executable payloads. The separate backup and restore journal protects the library and its schema. |
| P2 | Broader operating system and storage coverage | Repeat the desktop runbook on a conventional Linux desktop, with native Wayland, representative external filesystems and a Windows quota-limited fixture. Include recovery after hardware reset and filesystem errors where infrastructure permits. |
| P2 | Flutter visual baseline | Review the three golden differences reproduced from the pre-change snapshot. The affected update tests and analyzer pass. |
| P2 | Upstream NativeAOT warnings | Track Serilog IL2067 and FluentValidation IL3050. Validate both desktop targets before changing either dependency. |

Android distribution signing, physical-device verification, and the longer operational soak
requirements retain their earlier rollout dispositions. Phase 3.3 exercised desktop updates
with disposable identities and laboratories only. Keep the rollout gated on the hosted signed
rehearsal and the existing deployment and storage conditions.
