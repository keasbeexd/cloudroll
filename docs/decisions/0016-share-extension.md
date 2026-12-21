# 0016: Share extension uploads by itself

Date: 2026-12-20

Status: proposed, not implemented. For 1.5.

## Decision

- A share extension, "Upload to Nextcloud", takes photos and videos from Photos and other apps.
- Its sheet shows the account (the current one, changeable), the destination (first timeline folder) and an Upload button.
- The extension uploads itself with a background `URLSession` (`sharedContainerIdentifier` set to the App Group), so uploads continue after the sheet closes and nobody has to open Cloudroll.
- Files are copied into the App Group first and removed once the server has accepted them.
- Accounts, trusted certificate fingerprints and client identities move to a shared Keychain access group, so the extension connects exactly as the app does.
- The upload rules stay those of `UpstreamProxy.upload`: create missing folders, never overwrite. They move to `src/Shared` so both targets use one copy.
- A failed upload stays listed in Cloudroll with Retry and Delete.

## Why

- Queueing files for the app to send later keeps the password out of the extension, as [0013](0013-widgets.md) does for widgets, but nothing would upload until Cloudroll is opened. Someone who taps Upload expects it to be uploaded.
- The background session and file handling are what camera roll backup (1.6) needs, tried first on files the user picked by hand.

## Consequences

- The password becomes readable by a second process of the same developer. Widgets still don't get the access group.
- Existing Keychain items need a migration. A mistake there signs users out, so it needs a test and a TestFlight round that updates from 1.4.
- With the app lock on, the extension asks for Face ID before showing accounts.
- When the extension is gone as a transfer finishes, iOS wakes the app, which must handle the session's events and any certificate challenge.

## To verify before building

- Whether Nextcloud honours `If-None-Match: *` on `PUT`. Checking the name with `PROPFIND` and then uploading can overwrite if two uploads pick the same name at once, and a background queue makes that likelier.
- That client identities can be read across the access group on a device (mTLS itself is still untested, [0015](0015-client-certificates.md)).
- Large videos: a single `PUT` can exceed a reverse proxy's size limit. Chunked upload may be needed.
