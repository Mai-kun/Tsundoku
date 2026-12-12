# Phase 2 security assessment

This assessment covers the local-first server, Flutter clients, provider access, file and credential storage, and the release process. The review started on `dev` at `4a458428504ca095bd5e2853e0c075562047e704` with the prior engineering and restore work present. See the [audit report](AUDIT_REPORT.md#phase-2--security-hardening) for test results and [Security](../SECURITY.md) for deployment guidance.

## Threat model

The assets are the library database, notes and quotes, media assets, backups, API tokens, provider credentials, browser sessions, configuration, and the integrity of the installed executables. The principal boundaries are the socket and HTTP origin, token scope, client profile and credential store, storage directory, outbound DNS and TLS connection, browser credential store, and release-signing key.

| Deployment | Threats and assumptions | Mitigations |
| --- | --- | --- |
| Windows desktop | An untrusted site can make browser requests, the client can receive external media metadata, and the server account can launch applications. Local processes under that account can read private data. | Validate origin, require a literal loopback Host for implicit local privileges, restrict server-side opens, and use a private Windows user profile. |
| Linux desktop | Local sockets, browser links, stale temporary snapshots, and co-writable paths can expose content to other local accounts. | Private temp directories and key permissions, no link traversal in reviewed storage reads, OS Secret Service, user-owned data paths. |
| Home LAN | Another device can probe endpoints or present a leaked scoped token. Some deployments intentionally allow LAN access to normal library routes without tokens. | Use HTTPS and `always` mode, grant minimal token scopes, and require an administrator for control-plane operations even in optional auth modes. |
| Remote through a proxy | Incorrect forwarding or a directly reachable backend can make remote traffic appear local. | Trust exact proxies, replace forwarding headers at the edge, preserve Host, and restrict direct ingress. |
| Untrusted network | Unauthenticated clients, malicious authenticated clients, high request volume, and bearer-token interception are credible. | Use TLS with mandatory auth and operator-managed ingress limits. Use admin-only settings and backups. Never expose the desktop shell over the network. |
| Android remote client | A misconfigured HTTP server, hostile cover URI, or compromised server can affect an authenticated client. Device compromise can expose credentials in use. | Send credentials only over HTTPS or local loopback and bind image credentials and URLs to the selected origin. Keep the platform keystore and app installation trusted. |

Other principals include malicious provider content and archives, an adversary who can influence DNS or HTTP redirects, a malicious or misconfigured configured proxy, and a compromised distribution account. The application cannot preserve confidentiality from its own OS identity, a proxy trusted to terminate TLS, or a signer authorized to publish updates.

## Attack surface and findings

Severity reflects boundary impact. Confirmed findings below are grounded in the affected code paths. The regression matrix describes protective tests and their limits.

| ID | Severity | Evidence and impact | Remediation |
| --- | --- | --- | --- |
| S2-01 | Critical | `AttachmentManager.OpenFileAsync` accepted stored uploads for OS-assisted opening. An HTTP caller allowed to upload and open an attachment could reach the server's shell under its OS identity. | Require a local desktop connection and restrict OS opens to passive file types. Other attachments can still be downloaded explicitly. Apply local-only checks to system shell routes and constrain reveal paths to data. |
| S2-02 | High | Attachment view trusted uploaded content types and the static media mount also exposed attachment bytes. With an uploaded active document and a victim who opened its URL, same-origin content could reach the victim's library session. | Serve approved inline formats with sandbox and nosniff. Force downloads for other types. Restrict the public static media surfaces to raster asset paths and reject links. |
| S2-03 | High | The public image proxy initially checked the hostname string, then handed DNS, redirects and connection selection to the HTTP stack. Image URLs and redirects crossed the server egress boundary. | Use bounded manual redirects and validate every destination. Resolve all IPs and connect directly to an approved address. Allow configured proxies for known HTTPS provider roots. Restrict formats and response sizes at the image boundary. [OWASP SSRF Prevention](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) |
| S2-04 | High | `ApiEndpointScopes` originally derived broad rights from method and path prefix. A scoped settings token could reach delegation, policy changes or full backup operations. The localhost bypass used the socket without checking the HTTP Host. | Require an unrestricted administrator with read, write and delete for sensitive routes. Require delete permission for destructive reset POSTs. Check socket, forwarding status and Host for implicit local trust. |
| S2-05 | High | `UpdateService` applied distributed binaries using release metadata without an independent authenticity check. A compromised distribution path could deliver code for installation. | Bind a trusted RSA signature to the repository, release tag, asset name and SHA-256. Require a newer signed release and enforce byte and extraction limits before installation. Pin release actions and scope workflow permissions. |
| S2-06 | High | Automatic Simkl discovery opened user browser credential stores from startup and provider queries without an explicit request to import credentials. | Remove automatic detection and require explicit local invocation. Snapshot browser databases into private disposable storage and hide profile paths from API and log responses. |
| S2-07 | High | Provider logging could receive complete URLs, including key-bearing queries, and upstream exception strings. Flutter sent raw exception messages and stacks to a server endpoint that recorded them. Logs and diagnostics were accessible through broad system scope. | Record origin and structured status at outbound boundaries, and store fixed client-error categories. Protect logs, suppress default HTTP client loggers, and return generic exception details. Previously written logs require operator handling. |
| S2-08 | High | `TsundokuImage` treated a matching URL string prefix and alternate loopback URLs as trusted and attached API headers independently of transport. A matching unrelated host or remote HTTP hop could receive the active profile token. | Resolve cover URLs using exact origin, send foreign image URLs through the configured server, and apply the same HTTPS/loopback credential rule as the API client. |
| S2-09 | Medium | Key loading could regenerate key material after a read failure. Backup snapshots and browser copies in shared temporary storage could be exposed on hosts using permissive defaults. | Fail closed on damaged keys, preserve the original, publish new keys without overwrite, and enforce Linux key permissions. Use private directories and restrictive export file creation. AES-GCM continues to authenticate encrypted values. |
| S2-10 | Medium | ZIP and tar update extraction relied primarily on archive helpers. Duplicate names, link types and expanded size were not validated uniformly before installation. | Validate canonical entry names, reject duplicates and non-regular entries, and enforce limits before publishing. Retain the Phase 1B restore journal and legacy archive support. |
| S2-11 | Medium | Docker started as root and Compose published to every interface by default. Client URL launching accepted non-web schemes. | Run as the runtime application UID, publish on loopback by default, and restrict externally supplied links to HTTP(S) without userinfo. |

### Review coverage

- **API and storage.** Reviewed token issuance, hashed lookup, revocation, method and scope dispatch; proxy and settings routes; image, attachment and backup handling; update application; and storage path resolution. Kestrel/multipart size limits, parameterized SQLite queries, import parsers and Phase 1B validation are existing controls. The review did not prove every filter, collection and file parser has a meaningful per-operation workload bound.
- **Provider and import traffic.** Reviewed proxy routing, fixed provider roots, image and import requests, redirects, header propagation and browser extraction. A configured proxy is trusted for the resolution and final connection to known HTTPS provider roots after the local DNS preflight. Unknown targets use direct pinned connections. Custom public ports, redirects to internal services and HTTPS downgrades are intentionally rejected. Stock operator HTTP, HTTPS and SOCKS5 configuration remains supported.
- **Secrets and client.** Reviewed browser snapshots, profile URL and token handling, logs, settings and the per-installation AES-GCM key. The server persists API token hashes. Profile tokens depend on OS secure storage. Physical copies of backup archives and the installation key need independent protection. No provider credential rotation or cross-installation key migration was added.
- **Updates and supply chain.** Reviewed backend update service and launch/apply code, archive extraction, release assets, scripts and Docker. The signing pair needs maintainer provisioning and independent public-key distribution. Hosted signed release installation and source-update execution were not exercised. An attacker authorized to sign releases remains inside the trust boundary. [GitHub artifact attestations](https://docs.github.com/en/actions/concepts/security/artifact-attestations), [GitHub immutable releases](https://blog.github.com/changelog/2025-10-28-immutable-releases-are-now-generally-available/)

## Regression matrix

| Boundary | Regression coverage | Evidence limit |
| --- | --- | --- |
| Authentication | `ApiTokenAuthTests`, `TrustBoundaryTests`, and the published server storage/security probe cover ordinary auth modes, delegated access, trusted Host requirements and revocation. | No deployed reverse-proxy product or Android hardware used. |
| Egress | `TrustBoundaryTests` checks parsed destinations, mixed address sets and redirect decisions with an in-memory transport. The native probe verifies rejection before an image request leaves the process. | DNS resolver and configured proxy behavior not verified with real authenticated providers. |
| Signed update and archives | Synthetic RSA key checks bind bytes, filenames and tags. Archive tests exercise duplicate entries and preservation of protected files. | No real signed release applied or installed. |
| Files and recovery | Backup and attachment backend tests plus the published recovery probe exercise import, restart, and rollback using disposable storage. | No OS-level concurrent path replacement or hardware power-failure simulation. |
| Credentials and client | A damaged key fixture verifies preservation. Diagnostics tests verify origin-only logging. Flutter tests verify foreign cover routing, HTTPS image credentials, and credential omission over remote HTTP. | Real browser profiles and production credentials were not used. |

## Changed file inventory

- Authentication and API: `ApiKeyAuthMiddleware.cs`, `ApiTokenPermissions.cs`, `MediaEndpoints.cs`, `SettingsEndpoints.cs`, `SystemEndpoints.cs`, `GlobalExceptionHandler.cs`, `AppJsonPayloads.cs`, `AppJsonSerializerContext.cs`, and `Program.cs`.
- Requests, providers, and logging: `ProxyAddressGuard.cs`, `PublicHttpTransport.cs`, `MetadataSourceRegistry.cs`, `ServiceCollectionExtensions.cs`, `ProxyExternalImageEndpoint.cs`, `TestProxyHandler.cs`, `ExternalApiLog.cs`, `ExternalHttpLoggingHandler.cs`, `ClientLogHandler.cs`, `SearchCacheService.cs`, and the Simkl, SocialLib and source settings handlers.
- Storage and keys: `StoragePathGuard.cs`, `ImageStorageService.cs`, `AttachmentManager.cs`, `BackupService.cs`, and `EncryptionService.cs`.
- Updates, deploy and client: `ReleaseSignature.cs`, `UpdateService.cs`, `UpdateDtos.cs`, `release.yml`, `Dockerfile`, `docker-compose.yml`, Flutter `api.dart`, `main.dart`, `tsundoku_image.dart`, the native and web platform services, and the update tab and translations.
- Verification: `ApiTokenAuthTests.cs`, `TrustBoundaryTests.cs`, `DomainRulesCoverageTests.cs`, `MangalibImportHandlerTests.cs`, `SearchCacheServiceTests.cs`, `UpdateServiceTests.cs`, `verify_native_storage.py`, `verify_native_backup.py`, and Flutter cover/profile tests.

## Remaining work

| Priority | Risk and next step |
| --- | --- |
| High | Establish trusted key distribution, key custody and hosted signed-release validation before enabling automatic apply in production. Unsigned releases fail closed. Exercise a staged install and interrupted apply on Windows and Linux when a trusted key and release are available. |
| High | TLS, proxy identity, and scoped-token deployment depend on configuration. Require mandatory auth on untrusted networks and exercise real reverse-proxy and Android deployments with fixture credentials. |
| Medium | Add end-to-end HTTP, HTTPS, and SOCKS5 fixture tests and measure provider compatibility. Retest any required cross-origin or custom-port endpoints before expanding the allow rules. |
| Medium | Bound image dimensions, ZIP index allocation, total shared image-cache demand and expensive API/import work under load. Extend fuzz and desktop filesystem race tests. A user who can mutate the storage tree as the application runs is outside the present filesystem guarantee. |
| Medium | Document a separate encrypted recovery procedure for the installation key and an incident plan for old logs. Keep application-level risks from earlier phases in the main audit backlog. |
| Low | Verify Docker bind-mount migration in a disposable container environment. Assess native toolkit and actions provenance beyond dependency advisory and pin checks. |
| Low | Review credential memory lifetime inside the trusted process. Provider credentials still pass through managed strings, and the pooled plaintext buffers in the existing encryption implementation can retain bytes after use. |

## Phase 3 disposition

The HTTPS deployment profile, nginx template, container runtime controls and bounded work admission are described in the [production readiness assessment](PRODUCTION_READINESS.md). The independently provisioned signing key has a documented custody, rotation and compromise procedure. Production enablement and the installed updater rollback rehearsal remain open. The reverse-proxy probe exercises TLS, Host, forwarded headers, SSE and token revocation with disposable credentials. Already-open streams were authorized when connected. Revocation of an active stream is still unverified.

The read-only architecture review retains the previous queue, archive, provider compatibility, and key-recovery backlog. Ingress isolation and volume sizing remain part of the operator's deployment boundary. [Remote deployment](REMOTE_DEPLOYMENT.md), [Security policy](../SECURITY.md)
