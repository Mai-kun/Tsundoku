# Remote deployment with nginx

Use the [nginx template](../deploy/nginx/tsundoku.conf.example) with a certificate for your public DNS name. Replace `tsundoku.example.org` in the template and in the server configuration. Configure certificate renewal through your existing certificate manager. Protect the private key with normal host permissions. The template accepts TLS 1.2 and TLS 1.3, redirects plaintext requests for the configured hostname to HTTPS, and rejects other hosts.

## Same-host server

Run Tsundoku as a dedicated service identity with a private writable data directory. Bind the backend to loopback. For example, configure your service as follows, then install the nginx template in a path included from the `http` context.

```text
TSUNDOKU_REMOTE_HTTPS_HOST=tsundoku.example.org
TSUNDOKU_TRUSTED_PROXIES=127.0.0.1
/opt/tsundoku/Tsundoku --headless --host 127.0.0.1 --port 5000 --data-dir /var/lib/tsundoku
```

In the service manager put the first two lines in its environment, and the last line in its start command. Run `nginx -t` before reloading. Keep the backend port off all externally reachable interfaces. The exact trusted IP is the socket peer Kestrel observes. On a shared host, processes that can connect directly from that address are inside the proxy boundary. Separate mutually untrusted workloads using network namespaces or a dedicated host.

Use a direct loopback connection with a loopback Host to bootstrap the first administrator token. Use a scoped token for each client profile and reserve the administrator token for recovery and management. The configured public hostname requires HTTPS and tokens even if the stored auth policy allows LAN traffic. `/healthz` stays public for liveness. Configure `TSUNDOKU_ALLOWED_ORIGINS` only if a separate browser frontend needs cross-origin access. Leave remote HTTP profiles free of credentials. [ASP.NET Core proxy trust](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/proxy-load-balancer?view=aspnetcore-10.0)

The template replaces forwarded IP and scheme using the connection observed by nginx, preserves Host, strips other forwarding headers, and disables response buffering for the job event stream. A quiet SSE connection may reconnect after ten idle minutes. Keep client request paths and image query strings out of proxy logs. The template streams large backup uploads and leaves archive validation to Tsundoku. [nginx proxy directives](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)

## Container deployments

Keep the Compose host bind on loopback when a host nginx is the public edge. For a containerized nginx, use a dedicated private Docker network, expose only nginx, and configure the exact stable IP that the backend sees from that proxy. A host proxy accessing a published port can appear as the bridge gateway. Verify the observed peer for your deployment before setting the trust list. Do not copy the same-host loopback IP into a container configuration without checking it. [Container storage and permissions](docker-and-migration.md)

## Verify before exposing the service

Run the [isolated nginx verification](TESTS_AND_AUDIT_GUIDE.md#repeat-the-deployment-gates) against the published artifact. In deployment, check the certificate and hostname from a client, confirm the backend port is unreachable externally, and verify that an unauthenticated library request fails. Verify the job stream, a scoped token, token revocation on a new request, and the client’s HTTPS profile before handing access to other devices.

## Android rollout rehearsal

Use the published server in a disposable account, with a new data directory, two test profiles, and a synthetic token for each. Place a known cover on the server and use a separate HTTPS origin for a second cover. Review request method, path and presence of the credential header on the fixture origins. Keep the token values out of the evidence.

1. Install the release-mode fixture APK on a dedicated emulator or test phone. Record Android API level, ABI, certificate trust configuration and APK digest. Check a fresh launch, background and resume, and active profile recovery after force-stopping and relaunching the app.
2. Connect first to a TLS endpoint with an untrusted certificate and confirm it is rejected. Then connect to a hostname with a valid certificate whose issuing CA is trusted by Android. Use an isolated emulator trust store if running a private CA; release Android apps generally require a system-trusted CA. Hostname and chain verification stay enabled. Use a valid HTTPS hostname or a certificate with the emulator host alias as an IP SAN. [Android network security configuration](https://developer.android.com/privacy-and-security/security-config)
3. Switch between the two profiles and verify the corresponding library and server-side authorization. Force-stop and relaunch, then verify the active profile reconnects. Revoke its token on the server and verify the next protected request fails. Create a plain remote HTTP fixture profile without credentials and confirm it cannot attach a token. The Android emulator host alias `10.0.2.2` is remote for the client’s credential rules. [Emulator networking](https://developer.android.com/studio/run/emulator-networking)
4. Confirm the authenticated cover loads. Confirm the separate image origin receives no Tsundoku Authorization header even when its cover loads. Toggle the fixture server off and back on, then verify the client can reconnect with the expected profile.
5. From a dedicated test profile authorized to export backups, open the system save dialog, select a document provider and verify that the saved ZIP can be opened and passes archive integrity validation. Repeat cancellation and confirm no successful export is reported. Use a disposable export location.

Record emulator and physical-device results separately. The [rollout matrix](PRODUCTION_READINESS.md#phase-31-rollout-gates) distinguishes Android device evidence from Flutter regression tests on desktop.

The Phase 3.1 fixture used a disposable API 33 Google APIs emulator, a Windows NativeAOT server bound to host loopback, and a fixture CA. The emulator first rejected the unknown issuer. For the positive control, the runner started the emulator in writable-system mode and added the CA to the fixture’s system trust store. The app used its normal certificate checks. Operators can reproduce the live client checks with a valid certificate on their controlled HTTPS server and the stock trust store. [Emulator writable system](https://developer.android.com/studio/run/emulator-commandline), [Android validation evidence](AUDIT_REPORT.md#android-build-investigation)
