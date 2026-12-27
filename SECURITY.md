# Tsundoku security

Report suspected vulnerabilities privately through [GitHub private vulnerability reporting](https://github.com/Mai-kun/Tsundoku/security/advisories/new). Include the version and deployment type, affected operation, expected behavior, and relevant redacted diagnostics. Keep library exports, credentials, browser profiles, and encryption keys out of reports.

## Deployments

- Bind to loopback for a desktop-only install. Native applications running under the same OS identity are inside the storage trust boundary.
- Use `network.authRequirementMode: "always"` and HTTPS for network access. Create the first unrestricted administrator token locally before enabling `always`. Use a scoped token for day-to-day clients and a separate administrator token for storage, credentials, token management, and updates. Revoke tokens when devices are lost.
- Terminate TLS at a controlled reverse proxy or other trusted endpoint. Set `TSUNDOKU_TRUSTED_PROXIES` to the exact proxy IPs and restrict direct access to the backend port. The proxy must overwrite client-supplied forwarding headers and preserve the public Host. Configure `TSUNDOKU_ALLOWED_ORIGINS` only for specific browser origins that need cross-origin access.
- Set `TSUNDOKU_REMOTE_HTTPS_HOST` to the public hostname. This requires HTTPS and tokens for requests to that hostname while retaining direct loopback administration. [nginx deployment and verification](docs/REMOTE_DEPLOYMENT.md)
- Compose publishes on loopback by default and the Docker image runs as the .NET application UID. Existing bind mounts need write access for that UID. Prepare or migrate the fixture/volume through the host's normal ownership controls before starting the new image. Keep the data and installation paths writable only by trusted accounts.
- Use an HTTPS URL for Android and other remote clients. Keep the OS credential store, data directory and browser profile access private. Use explicit local browser credential detection only for providers you intend to connect.
- Keep backups offline and private. The manifest verifies consistency and corruption. It relies on the operator for archive provenance. Store the matching installation encryption key separately if credentials must survive a move, and protect it independently of the archive.

## Release signing

Official Windows x64 Portable, Linux x64 Portable and AppImage builds include the [production RSA-4096 public key](MediaTracker.Server/Resources/release-public.pem). Its DER SubjectPublicKeyInfo SHA-256 is `428D518B4C62A9EF95D87EAE3D9B186F2238DA45A39EC238B7976D24383129D8`. Only the official `Mai-kun/Tsundoku` repository on `https://api.github.com` uses that default. The application never imports keys from a release or network response. A user must confirm installation. Container updates remain external.

**First upgrade.** Users on v0.10.0 without a configured key and enabled installer, and users of older clients, must install a verified official package manually once. Verify the initial download using an independently authenticated key and fingerprint. Back up the application and all data while stopped, including the matching installation encryption key stored separately. Follow the [upgrade and recovery runbook](docs/RELEASE_RUNBOOK.md). Install the complete package while preserving the original storage location. After the first trusted installation no key configuration is necessary.

For discovery only set `TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE=0`. Any explicitly set value other than `1` disables installation. An administrator may replace the default with one independently trusted RSA public PEM using `TSUNDOKU_UPDATE_PUBLIC_KEY_FILE` at an absolute protected path or `TSUNDOKU_UPDATE_PUBLIC_KEY` inline. Conflicting or invalid settings block installation. Custom repositories or API endpoints require an explicit key and `TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE=1`. Existing explicit configurations continue to work.

The official release workflow requires the RSA private PEM in `RELEASE_SIGNING_KEY` in the `release-signing` GitHub environment. It rejects missing keys and compares the signer's public key to the embedded resource before signing. Use a dedicated RSA key of 3072 bits or larger, generated using a trusted system RNG. Retain the master copy encrypted and offline under the maintainer's key custody policy. Limit access to the environment, require a trusted release branch or tag and independent approval where available, and inspect build provenance before approval. The workflow loads the key only in the signing step and removes its private scratch file when the step exits. Treat the runner and any workflow allowed into that environment as able to sign a release. [GitHub environment protection and secrets](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)

The versioned signature binds the repository, exact `vX.Y.Z` release tag, exact asset filename and SHA-256 digest. The updater rejects downgrades and prereleases, and validates the signature before extraction or replacement. Missing or invalid signatures prevent installation. Package rollback restores executable files only. Never open a migrated database with an incompatible executable.

The trust model supports one active key per installation. There is no time-based expiry or online revocation service. For rotation, pause installation with `TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE=0`. Independently authenticate the new public key, replace the embedded resource, update the pinned test fingerprint and documentation, and provision the corresponding environment secret before the release push. Rehearse on disposable installations. Existing users need a verified manual upgrade or an authenticated administrator override for the new identity. In a compromise, disable apply on affected instances, remove the old CI secret and trust anchor, notify operators through an independent channel, and review releases and installation logs before deploying a replacement key. Do not use a signature from a compromised key to introduce its replacement.

The Linux source update script rebuilds a local checkout. Its trust anchor is the operator's reviewed checkout and toolchain. [Security assessment](docs/SECURITY_ASSESSMENT.md)

### Maintainer provisioning and rollout

1. On a trusted offline workstation, create a private directory outside the checkout, build output, and synced folders. Store an encrypted master with two separately controlled copies. In that private directory, use an interactive OpenSSL passphrase prompt. On Windows, apply an owner-only ACL to the directory before generating material.

   ```bash
   umask 077
   openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 \
     -aes-256-cbc -out release-private.encrypted.pem
   openssl pkey -in release-private.encrypted.pem -pubout -out release-public.pem
   openssl pkey -pubin -in release-public.pem -outform DER | openssl dgst -sha256
   ```

2. Record the SHA-256 digest of the DER SubjectPublicKeyInfo and have a second maintainer compare it to a digest calculated from the exported public file. Distribute that file and the verified fingerprint through an authenticated channel independent of GitHub Releases. Operators recompute the fingerprint using the last command and compare all digits before installing the PEM at an absolute, operator-controlled path. Record which releases and deployments use that fingerprint.
3. Configure the repository's `release-signing` environment to allow only the protected `main` branch. The current workflow calculates the release tag after it starts on that branch. Protect creation and movement of the resulting `vX.Y.Z` tags separately. Require independent reviewers, prevent self-review and disable administrator bypass where the repository plan supports those controls. Review the exact commit, workflow, signing step and built artifact identities before approval. Keep the environment secret scoped to the release job. [Deployment protection rules](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)
4. On an authorized workstation, turn off shell tracing and pipe the decrypted PEM directly to the environment secret command. Use the actual release repository. Protect the workstation, GitHub account and runner since they can authorize a signature. Keep the PEM out of shell arguments, terminal output, caches, artifacts, and the checkout. The signing step uses a private temporary file and cleans it up on exit.

   ```bash
   set +x
   set -o pipefail
   openssl pkey -in release-private.encrypted.pem |
     gh secret set RELEASE_SIGNING_KEY --repo OWNER/REPO --env release-signing
   ```

   Confirm the command returned zero and the protected environment lists the secret by name. [GitHub environment secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets?tool=cli)
5. Rehearse the signed release on disposable desktop installations with no update overrides. Check the repository, exact tag, selected asset name and SHA-256 against the signed message. Verify rejection of tampered bytes, bad signatures, filename or tag mismatches and downgrades. Test interrupted startup and rollback with library, media, settings and connections preserved.
6. During rotation, pause apply and publish the replacement public key and new fingerprint through the same independent channel. Have operators verify and switch their local anchors, then rehearse with the replacement signer. In a compromise, first disable apply, remove the CI secret and revoke trust in the installed public key through the independent channel. Review the affected release window and recover affected installs from independently trusted artifacts. Provision a replacement with a new fingerprint after investigating the affected workflow and runner.
## Android release signing

The Android release task uses the keystore and alias supplied through `TSUNDOKU_ANDROID_KEYSTORE`,
`TSUNDOKU_ANDROID_STORE_PASSWORD`, `TSUNDOKU_ANDROID_KEY_ALIAS` and `TSUNDOKU_ANDROID_KEY_PASSWORD`.
All four values are required together. An unset signing configuration produces an unsigned build.
`TSUNDOKU_ANDROID_FIXTURE_SIGNING=1` explicitly selects the Android debug key for local emulator
work. Keep that setting out of release jobs.

1. Establish the distribution channel before creating the key. With Google Play App Signing,
   provision an upload key and independently record the Play app-signing certificate. For a
   sideloaded APK, the release signing key also identifies future compatible updates.
2. On a maintainer-controlled machine, create the keystore outside the checkout with
   `keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 3072 -validity 10000 -alias tsundoku-release -keystore <absolute-path>`.
   Enter the password interactively. For this PKCS12 procedure, use that password for both
   password variables. Keep the keystore and password in separate protected custody and maintain
   an encrypted, access-controlled offline backup. Rehearse retrieval using fixture material.
3. Use a dedicated GitHub environment such as `android-release-signing` with release-tag
   restrictions and maintainer review. Keep production credentials out of pull-request jobs,
   repository files and logs. A signing job should run on an ephemeral runner with
   `contents: read`, stage the keystore in the runner's temporary directory under restrictive
   permissions, and pass the password and alias through step-scoped secrets. Keep the signing job
   out of shared Gradle build caches. Store the keystore outside the artifact paths and remove it
   on success or failure. Give a separate approved publication job permission to publish the
   verified artifact.
4. Export the public certificate with `keytool -exportcert`, compute its DER SHA-256 and publish
   the expected fingerprint through a maintainer-controlled channel independent of the APK
   download. Build with `flutter build apk --release` for direct distribution or
   `flutter build appbundle --release` for Play. Verify an APK independently with
   `apksigner verify --verbose --print-certs <apk>`, compare the certificate SHA-256 with the
   expected signer for the channel, and record the APK SHA-256. Test installation over the
   preceding release before publication.
5. On key loss or compromise, halt publication and remove affected CI secrets. Request an upload
   key reset through Play for a lost Play upload key and follow Play's signing-key upgrade process
   for app-signing incidents. For direct APK distribution, test an Android-supported signing
   lineage against the minimum supported Android version before distributing a rotated APK.
   If continuity cannot be established, publish an explicit migration notice and preserve access
   to existing data before any reinstall. Update the independent fingerprint after rotation.

Production Android credentials and a production-signed upgrade have yet to be verified. See
the [Android signing guide](https://developer.android.com/studio/publish/app-signing) and
[APK verification tool](https://developer.android.com/tools/apksigner).
