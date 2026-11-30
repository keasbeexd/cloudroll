# 0008: TestFlight uploads from GitHub Actions with Xcode cloud signing

Date: 2026-10-27

## Decision

- A separate, manually started workflow (`.github/workflows/app-store-upload.yml`, named `testflight.yml` until 2026-11-13) archives a Release build and uploads it to App Store Connect. The push workflow keeps building the unsigned IPA for SideStore.
- Signing is cloud-managed: `xcodebuild -allowProvisioningUpdates` with an App Store Connect API key creates and renews the distribution certificate and profile. Nothing else is stored in the repository.
- Four repository secrets: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (the contents of the `.p8` file). The key needs the Admin role: App Manager keys get "Cloud signing permission error" because they can't create the cloud-managed distribution certificate (first upload, 2026-11-13).
- The build number is a UTC timestamp (`YYYYMMDDHHMM`), which always increases. The version is typed in when the workflow is started.

## Why

- No Mac: everything has to run on the macOS runner.
- Cloud signing avoids exporting a certificate and a provisioning profile into secrets and renewing them by hand every year. It replaces the fastlane plan in the roadmap; plain `xcodebuild` is enough and adds no Ruby setup.

## Setup after enrollment

1. Register the bundle ID `io.github.keasbeexd.cloudroll` (Certificates, IDs & Profiles) and create the app in App Store Connect with it.
2. In App Store Connect, Users and Access → Integrations → App Store Connect API, create a team key with the Admin role. Download the `.p8` once; note the key ID and issuer ID.
3. Add the four secrets under the repository's Settings → Secrets and variables → Actions. The team ID is under Membership details in the developer account.
4. Run Actions → App Store upload → Run workflow.

Version 1.0 is submitted for review straight from the uploaded build, without a TestFlight round (decided 2026-11-13); TestFlight starts with the next update.

From 1.2 each version gets about a week in TestFlight's internal group (the maintainer) before App Review. An external group with a public link (https://testflight.apple.com/join/sQmpDCBZ) is open from 1.2; Settings offers it as "Join the Beta" (`Beta.joinURL`), except in TestFlight builds, which already are the beta. Each new version's first build for the external group goes through Beta App Review. The workflow's version input defaults to `MARKETING_VERSION` in `config/project.yml`, so the version is bumped there.

From 1.2 a second workflow, App Store release (`.github/workflows/app-store-release.yml`, `scripts/asc-release.py`), does what used to be done by hand in App Store Connect: it creates or finds the version, attaches the newest processed build, writes the listing in every language from `docs/app-store/locales/`, copies the App Review details from the live version, and with `submit` sends it to App Review. It uses the same API key. Run it once without `submit` to check the result in App Store Connect first.

## Consequences

- The first run may fail if the account still has an agreement to accept (Paid Apps agreement for tips) or no app record; App Store Connect shows what's missing.
- Revoking the API key stops uploads without touching anything else.
