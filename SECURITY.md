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

In-app installation requires explicit operator enablement, a detached RSA-SHA256 signature and an independently trusted public key. The default is disabled. Install the maintainer's PEM-encoded RSA public key at an absolute, operator-controlled path and point `TSUNDOKU_UPDATE_PUBLIC_KEY_FILE` at it, or use `TSUNDOKU_UPDATE_PUBLIC_KEY` as the sole source. Do not configure both. Obtain the key and its SHA-256 fingerprint through an existing trusted channel before accessing the release. A fingerprint derived from the same release download cannot establish trust. The updater never learns a key from release metadata.

The release workflow can sign archives when the maintainer provisions an RSA private PEM as the `RELEASE_SIGNING_KEY` secret in the `release-signing` GitHub environment. Use a dedicated RSA key of 3072 bits or larger, generated using a trusted system RNG. Retain the master copy encrypted and offline under the maintainer's key custody policy. Limit access to the environment, require a trusted release branch or tag and independent approval where available, and inspect build provenance before approval. The workflow loads the key only in the signing step and removes its private scratch file when the step exits. Treat the runner and any workflow allowed into that environment as able to sign a release. [GitHub environment protection and secrets](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)

The versioned signature binds the repository, exact `vX.Y.Z` release tag, exact asset filename and SHA-256 digest. The updater rejects downgrades and prereleases, and validates the signature before extraction or replacement. Keep `TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE` unset until a trusted staging release and rollback exercise have passed on each supported installation type. An authorized operator can then explicitly set it to `1`. Existing unsigned releases remain discoverable for manual servicing.

The trust model supports one active key per installation. There is no time-based expiry or online revocation service. For rotation, pause signed apply, provision the new public key independently, sign a new release, validate the transition on a disposable install, and resume after clients have switched. In a compromise, disable apply on affected instances, remove the old CI secret and trust anchor, notify operators through an independent channel, and review releases and installation logs before deploying a replacement key. Do not use a signature from a compromised key to introduce its replacement.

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
5. First publish a controlled release for a disposable installation with a separately provisioned trust anchor. Compare the repository, exact tag, selected asset name and archive SHA-256 with the signature input. Test rejection of a modified artifact, invalid signature, name or tag mismatch and downgrade before rehearsal of the installation handoff. Keep the production flag unset until process interruption, failed startup, automatic rollback and preservation of the database, media, settings and connections are all verified on the distributed Windows and Linux packages. The current handoff lacks a startup acknowledgement and verified binary rollback. [Rollout gate evidence](docs/PRODUCTION_READINESS.md#phase-31-rollout-gates)
6. During rotation, pause apply and publish the replacement public key and new fingerprint through the same independent channel. Have operators verify and switch their local anchors, then rehearse with the replacement signer. In a compromise, first disable apply, remove the CI secret and revoke trust in the installed public key through the independent channel. Review the affected release window and recover affected installs from independently trusted artifacts. Provision a replacement with a new fingerprint after investigating the affected workflow and runner.
