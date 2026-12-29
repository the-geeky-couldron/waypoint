# Building and releasing Waypoint

The public update channel is `the-geeky-couldron/waypoint` on GitHub Releases. Android installation remains user-confirmed. This APK distribution is intended for GitHub sideloading, not Google Play in-app updates.

## What runs automatically

- Pull requests run source checks: [actionlint](https://github.com/rhysd/actionlint) and [zizmor](https://github.com/zizmorcore/zizmor) for workflow safety; repository hygiene and version checks; all 39 authored map styles and their night variants; ESLint and TypeScript for the editable motion source; and the [Dependency Review Action](https://github.com/actions/dependency-review-action) to reject new dependencies with moderate or more severe known vulnerabilities. Pull requests never receive signing secrets.
- Pull requests and pushes to `dev` and `main` build the debug APK, run unit tests and Android lint, and run the device tests on three Android emulators, including packaged security, quest storage, car sessions and main-screen behaviour. [`device-tests.txt`](../app/src/androidTest/device-tests.txt) says which test class runs where. Add every new class to it: `python3 scripts/device_tests.py check` fails if one is missing. Only a push to `main` then signs the optimized release APK. The debug APK and test reports are saved for 14 days.
- The `Android` workflow graph starts with repository integrity, fans out into workflow, dependency, map-style and motion-source checks, then joins again. It also builds the Android app and runs the emulator; on a `main` push it signs the release artifact. The final `CI tree` job writes an indented result tree to the run summary and fails if any check required for that event failed or was skipped. Require **CI tree** in the `main` branch rules if you want a single branch-protection check.
- Every push to `dev` checks the public site and deploys the `docs/` site through pinned GitHub Pages Actions. Pages has no manual branch dispatch; a deployment always checks out the pushed `dev` commit. The `github-pages` environment accepts only `dev` deployments. Keep `dev` branch write access limited to reviewed maintainers.
- Pull requests and pushes to `dev` and `main` run the Android route map: workflow safety, dependency review (pull requests), CI summary tests, release-page validation, style and icon checks, motion lint, debug build, JVM tests, Android lint, release-variant preflight and emulator coverage. Main builds continue through signing and GitHub artifact attestation; a newer push never cancels the main run, so the release workflow can use that exact commit's artifact.
- After a successful `Android` workflow on `main`, the `Release` workflow checks the version and bundled notes, downloads that run's signed artifact, and verifies its checksum. Its protected `release` job creates the version tag and GitHub release page with the APK, checksum and release notes. The existing owner approval remains required before publishing. Re-running a main build for an already-published version does not replace the tag or release.
- The `iOS` workflow gives the iPhone app the same gates. A push to `main` that changes the version builds and tests the unsigned IPA, attests its build provenance, and checks the version and iPhone notes. Its protected `publish` job then waits for the same owner approval, verifies the checksum and attestation, creates the `ios-v*` tag and publishes the IPA from that exact run. The release is marked as a prerelease and never as the latest one, because Android's updater reads the latest release. Android and iPhone releases need one approval each, and neither waits for the other.
- Published releases are announced in Discord's Releases and Announcements channels with a release card, notes excerpt, GitHub download link and an `@everyone` mention. Both the normal and manual release paths use the protected `release` environment before accessing webhook credentials.
- Pushing a `v*` tag remains a supported recovery path for a successful `main` build of the exact same commit. The release workflow does not rebuild or re-sign the APK and rejects tags that do not match `version.properties` or a successful main artifact.
- The signing job disables Gradle caches. Other Android jobs use the basic GitHub cache provider, with pull requests and emulator jobs read-only. npm dependencies use lockfiles and the setup-node cache.
- The motion-source and map-style checks also run `npm audit` at moderate severity.
- [Dependabot](../.github/dependabot.yml) checks Gradle, both npm toolchains and pinned GitHub Actions weekly, and proposes updates for review. Repository security updates are enabled; Dependabot opens security pull requests against `main`. This configuration becomes active when it reaches the default branch. Dependency changes still have to pass the Android check tree before merging.
- Actions are pinned to commit hashes; the actionlint and XcodeGen binaries are pinned to a release and SHA-256 digest, and the Pillow package to its published hashes. Signing jobs are read-only; only the tag-publish job receives repository-content write permission and read access to Actions artifacts. The release job checks for a successful exact-commit `main` build before checking out repository code. zizmor runs without paid GitHub Advanced Security.

## Protect release authority

The hosted `release` environment accepts the `main` branch and `v*` tags and requires approval from the repository owner before publishing. The owner must verify the effective GitHub rules for `main` and `v*` tags before relying on the signed update channel: require review and passing checks before changes reach `main`, limit who can create release tags, and prevent tag replacement or deletion. The automatic release is based only on a completed successful `Android` push run on `main`; the manual tag path accepts only an exact matching main artifact. Record who can change workflow files and who can access release signing secrets. Main and tag rules are hosted controls and are not established by this repository's source.

The published artifact must come from a completed successful `main` run, match the release commit exactly, pass checksum verification and carry a GitHub build-provenance attestation. The attestation has to name the `Android` workflow (or `iOS` for the IPA), the `main` branch and that commit, and come from a GitHub-hosted runner. Signed APK and unsigned IPA artifacts expire after 14 days. The IPA has no signing identity to verify: each person signs it with their own account when installing.

## Discord release announcements

Create one incoming webhook in each target Discord channel, then add their URLs as **environment secrets** on the protected `release` environment, named `DISCORD_RELEASES_WEBHOOK_URL` and `DISCORD_ANNOUNCEMENTS_WEBHOOK_URL`. Keep the URLs private. Scoping them to this environment means the release approval gate runs before either workflow receives the credentials. The announcer only accepts HTTPS webhooks on `discord.com`, posts to those two destinations, and explicitly allows the `@everyone` mention; each webhook must be allowed to send messages and mention everyone in its channel. It does not need a bot account or a bot token.

The release-created workflow calls the announcer in the same protected job after GitHub publishes the APK and notes. GitHub does not start a second workflow for a release created using `GITHUB_TOKEN`, so that direct call is needed for the normal release path. The separate published-release workflow handles manual GitHub releases behind the same protected environment and approver.

## Signing

The automatic `main` signing job requires four repository Actions secrets:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Base64 contents of the signing keystore |
| `ANDROID_STORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Signing key alias |
| `ANDROID_KEY_PASSWORD` | Private-key password |

Keep an encrypted, offline backup of the keystore. Never commit it, paste it into issues, or upload it as a workflow artifact. The workflow restores it only in the runner's temporary directory and removes it after the build. Release builds fail if the signing secret is missing.

The initial project installation used a local development signing identity. Its existing identity is retained for this personal release channel so installed copies can update without losing saved places. Forks should create and retain their own release key before distributing their first APK; a fork's APK cannot replace the official release. Do not generate a fresh key on each workflow run.

Local release builds accept `WAYPOINT_KEYSTORE`, `WAYPOINT_STORE_PASSWORD`, `WAYPOINT_KEY_ALIAS` and `WAYPOINT_KEY_PASSWORD` environment variables. Without them, the release APK is unsigned and cannot be installed. GitHub's release workflow always requires the explicit signing secrets.

## Publish an update

1. Change `version.properties`. Use a stable `major.minor.patch` version, with each part from 0–999. Set `VERSION_CODE = major × 1,000,000 + minor × 1,000 + patch`. This matches the updater in the published app, which checks the APK code against the release tag. Always increase the code; `1.5.0` uses `1005000`. The iPhone app has the same version: set `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `ios/project.yml` to the same two values.
2. Write release-specific Markdown to `docs/releases/<version>.md`, copy it to `docs/releases/current.md`, `app/src/main/assets/release-notes.md` and `app/src/main/assets/release-notes-<version>.md`, then add the version to `ReleaseNotesHistory.kt`. Build the public page at `docs/releases/<version>.html` with its matching `release.css` and point `current.html` to it. Credit issue reporters in the release notes with links to public reports; identify private Discord reporters by handle without exposing private ticket URLs. Write the iPhone notes to `ios/releases/<version>.md`; they become the body of the iPhone release. Add a new top section to `CHANGELOG.md` with an `### iPhone` part, and refresh the README’s **What’s new** summary and source-tree version; keep user credits out of the README. The bundled Markdown powers the post-update What’s New screen and GitHub release body. `scripts/check_version.py` checks the copies, history, web route, README and changelog against the version and rejects a reused previous note body. Update UI tests/screenshots when behavior or appearance changes.
3. Build and test the app before promoting to `dev`: run the local Gradle build, unit tests and lint, then exercise relevant flows on a connected device or emulator for UI changes. Inspect portrait and landscape captures where layout changed. Review the tested branch in a PR to `dev`, wait for its site checks after merging, then review a `dev` to `main` PR. After merging to `main`, the Android workflow builds, tests, lints, signs and saves the APK. On success, the Release workflow verifies that exact run, waits for the configured owner approval, then publishes the version tag, APK, checksum and release notes:

```sh
python3 scripts/check_version.py
python3 scripts/check_release_page.py
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
# Example only: first update version.properties and all release-note copies.
git add version.properties README.md CHANGELOG.md docs/releases ios/project.yml ios/releases app/src/main/assets/release-notes*.md app/src/main/java/com/waypoint/app/updates/ReleaseNotesHistory.kt app/src/test/java/com/waypoint/app/ReleaseNotesHistoryTest.kt
git commit -m "Prepare Waypoint release"
git push
```

Watch the PR source checks. After merge, confirm the `Android` workflow passed and approve the protected `Release` job. Do the same for the `iOS` workflow and its **Publish the iPhone preview** job. Verify the published APK, checksum and notes on the GitHub release page. Keep release tags immutable. Use a new patch version for corrections; never replace an already-published APK.

## Updater behavior

Waypoint checks GitHub's latest stable release API when the app enters the foreground, at most once every 30 minutes. A manual Settings check remains available at any time. Drafts, prereleases and older/equal versions are ignored. An available update is offered over the idle map and returns on each launch until installed; choosing Later dismisses it only for the current foreground entry. The update prompt and Settings show GitHub's release notes before download. After installation, a one-time What’s New dialog shows the matching notes bundled in the APK. Downloads remain explicit, with no GitHub credentials or location information involved.

Version 2.0.0 also schedules background checks by default, about twice a day, using Android's persistent JobScheduler with network and battery constraints. Android chooses the actual execution time and may delay checks while the phone sleeps. A contextual explanation precedes the notification permission request. Battery settings are offered with an explanation of delayed checks; declining either permission path leaves normal use and manual checks available. There is no direct battery-exemption permission or always-running update service.

An allowed App updates notification opens update details and is deduplicated per release version. It never starts an APK download or installation. The notification channel and Android notification settings remain under the user's control. Checks defer notifications during driving navigation or Android Auto use. No paid push provider, account or new backend is involved.

On a later foreground entry, Waypoint refreshes an earlier available offer so a newer release can supersede it. A temporary check failure keeps the earlier offer; an active download or verified APK remains available until the user acts on it.

Pushing a commit to `main` automatically creates a signed APK artifact. Once its Android workflow succeeds and the owner approves the protected release job, the workflow publishes a stable `v*` GitHub release with the notes and APK. Installed users see the update prompt after publication and they next open Waypoint on the phone. Version 2.0.0 and later can also notify while closed after a scheduled check, if Android allows notifications. Older installed versions gain that background behaviour only after updating.

Before showing Install update, Waypoint checks:

- Stable semantic version and a higher Android version code.
- Exactly one uploaded `Waypoint.apk` asset at this repository's expected release URL.
- HTTPS downloads restricted to GitHub's release hosts.
- Positive declared size, complete download matching that size and GitHub's SHA-256 asset digest.
- Correct Android package, version name/code and the same signing identity as the installed app.

Partial files are discarded when a download fails or is cancelled. Downloads survive screen rotation while the app process lives; if Android ends the process, check and download again. Only the dedicated cache/updates directory is shared with Android's installer through a non-exported FileProvider. Android may require the user to allow installation from Waypoint. The app never toggles that setting or installs silently. Installation is disabled during active navigation.

The release APK compresses its native libraries and Android extracts them when installing. This keeps all supported ABIs in one download while staying below the size limit built into previously published versions. `scripts/check_update_size.py` enforces that limit on the signed APK before the artifact can be published.

Waypoint 2.5.3 and later have no fixed client-side APK size cap. They check that the phone has enough free space before downloading and stop if bytes received exceed the release's declared size. The signed release APK remains subject to the 150 MiB publishing check so older installed versions can still update directly.

Private GitHub repositories need authenticated release access and are not supported by this public, token-free update channel. A fork must change `ReleaseUpdate.REPOSITORY`, README links and the signing identity to its own values.

## Android Auto distribution and testing

The GitHub APK channel alone does not guarantee visibility in a real car. Google's
[testing documentation](https://developer.android.com/training/cars/testing#real-vehicles)
requires a trusted source for Car App Library apps; **Unknown sources** does not cover this
category. Do not describe a missing launcher entry as fixed by a manifest change or DHU test.

1. Build locally and run `scripts/check_packaged_manifest.py debug` (or `release` for the
   release variant). This checks service discovery, the template descriptor, car API metadata,
   and navigation/surface permissions in the packaged manifest.
2. Exercise the build using the Android Auto Desktop Head Unit. This is local development
   validation, not a distribution eligibility check.
3. For real-vehicle validation, the maintainer must establish a Google Play Internal App
   Sharing or Internal Test Track channel and install through that channel. Follow Play's
   setup and signing requirements; keep its signing identity compatible with the intended
   update channel. No Play channel is created or published by this repository's GitHub workflow.
4. Confirm that Waypoint appears in **Customize launcher**, opens on a real head unit,
   and provides map, preview, guidance and voice. Record the installation channel and test
   outcome without publishing personal routes or device identifiers.

Keep the host certificate allowlist intact. Do not fake an installer identity or relax host
validation to work around launcher eligibility.
