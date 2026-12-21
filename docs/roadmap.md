# Roadmap

Cloudroll is free, with every feature included. It's funded by optional donations: an in-app tip jar, GitHub Sponsors and Ko-fi ([0006](decisions/0006-donations.md)). Tips are donations: they unlock nothing.

## Phase 0: Foundations

- [x] CI build without a Mac (XcodeGen, GitHub Actions), with private sideload builds
- [x] Sign-in with Login Flow v2, app password in the Keychain ([0002](decisions/0002-sign-in.md))
- [x] Memories in a web view, opened at the server-reported base URL
- [x] Local Nextcloud 34 + Memories test server ([dev-server.md](dev-server.md))
- [x] **Step 1:** download Memories' signed web assets and verify them
- [x] **Step 2:** local server and the pass-through to Nextcloud ([0003](decisions/0003-local-server.md))
- [x] **Step 3:** serve the Memories page from the local server and switch the app to it (Memories 9+). Older servers keep using direct mode. ([0004](decisions/0004-shell-page.md)). Device-tested on 2026-10-21: thumbnails, video playback, resuming after suspension, staying signed in.

## Phase 1: Free version

- [x] Native Liquid Glass tab bar replacing Memories' bottom bar ([0005](decisions/0005-native-navigation.md))
- [x] Native Liquid Glass selection toolbar (Share straight to originals, Add to Album, Favorite with state, three-way Delete, More); hides over Memories' dialogs
- [x] **Step 4:** the `nativex` bridge, in parts (deleting and sharing phone photos landed with 4b; the timeline can show all photos, Nextcloud only or this iPhone only):
  - [x] **4a:** downloads and sharing through the iOS share sheet (`downloadFromUrl`, `SHARE_BLOBS`, `SHARE_URL`)
  - [x] **4b:** phone photos in the timeline (PhotoKit, permission and album choice, matched with server copies by `auid`/`buid`)
  - [x] **4c:** upload phone photos to Nextcloud (never overwrites), delete phone photos, three-way delete for photos on both
  - [x] **4d:** native Liquid Glass top bar replacing Memories' header (logo, upload, search)
- [x] In-app diagnostics log (long press on the tab bar) for device-only bugs
- [x] Native full-screen photo viewer v1: zoomable images, native video, swipe to page or close, glass controls (Share, Favorite, Add to Album, Delete); Memories' hidden viewer stays in charge of the current photo
- [x] Native viewer v2: info panel (button or swipe up), Live Photos (play on arrival, touch and hold, Live badge), editing through Memories' own editor, continuous swiping with the neighbouring photos loaded ahead

## Phase 2: More native features and support

- [x] Face ID app lock (Cloudroll settings: the gear on the timeline, or touch and hold the tab bar)
- [x] Editing phone photos: light and colour, filters, rotate and crop, saved through PhotoKit so Photos can revert it; Live Photos stay live
- [x] Multiple servers or accounts: switch in Settings > Accounts, each with its own web data ([0007](decisions/0007-multiple-accounts.md))
- [x] Batch save originals to Camera Roll (Save to Photos in the selection toolbar)
- [x] App icon (reel cloud, with dark and tinted versions) and ten alternate icons in Settings, rendered from `design/icons/` by `scripts/render-icons.sh`.
- [x] Tip jar (StoreKit 2 consumables) in Settings, plus a one-time ask after 30 days
- [x] `FUNDING.yml` (GitHub Sponsors, Ko-fi, account-wide in `keasbeexd/.github`) and a README Support section with costs and what donations paid for

## Phase 3: App Store

Released 2026-11-18: https://apps.apple.com/us/app/cloudroll-for-memories/id6834525872 (174 countries and regions; China mainland left out because of its ICP filing requirement).


- [x] Apple Developer Program enrollment (individual)
- [x] Upload with `.github/workflows/app-store-upload.yml` (needs four secrets, [0008](decisions/0008-testflight.md)); 1.0 goes straight to App Review, TestFlight starts with the next update
- [x] Privacy manifest (`src/PrivacyInfo.xcprivacy`): no tracking, no data collected, reasons for UserDefaults and file attributes
- [x] App Store listing draft, privacy label answers and review notes ([docs/app-store/listing.md](app-store/listing.md))
- [x] Register the bundle ID `io.github.keasbeexd.cloudroll` (reverse of keasbeexd.github.io, where the site lives; persisted identifiers such as the Keychain services and the PhotoKit edit format keep their `app.cloudroll` prefix)
- [x] Privacy policy (https://keasbeexd.github.io/cloudroll/privacy/) and privacy label ("Data not collected")
- [x] Screenshots generated in the simulator (`.github/workflows/screenshots.yml`), store listing, a demo account for Apple's reviewers
- [x] Trademark: US CLOUDROLL (CITE, reg 5056909) is cancelled, but CITE's EU mark 014736896 (figurative, classes 9/35/42) is live until 2035, plus a Greek national mark. Checked on TMview 2026-11-10; decided to keep the name and launch everywhere. No Nextcloud or Memories logos in the listing or screenshots; "not affiliated" line in the listing and README

## Phase 4: Updates

### 1.1

- [x] iPad: universal app, all orientations, one window; the icon picker works on iPad ([0009](decisions/0009-ipad-and-iphone-duo.md))
- [x] iPhone Duo: built with the iOS 27.1 SDK so the app fills the inner display ([0009](decisions/0009-ipad-and-iphone-duo.md))
- [x] Rating prompt and a Rate Cloudroll row in Settings ([0010](decisions/0010-review-prompt.md))
- [x] iPad: Memories' desktop sidebar hidden under the native tabs and header, as on iPhone
- [ ] Check the layout on iPad and iPhone Duo:
  - [x] iPad portrait and iPhone Duo closed, in the simulator
  - [ ] Portrait and landscape on iPad and iPhone: run the Screenshots workflow with suite `layout` (`LayoutTests`) and review the shots
  - [ ] Split View and Stage Manager on iPad, iPhone Duo open: XCUITest on CI can't resize the window or open the Duo, and there's no iPad, Duo or Mac to check by hand. Ask the TestFlight beta testers with those devices instead
- [x] 13-inch iPad screenshots (required for a universal app) and iPhone Duo outer display screenshots (badge now, required from April 2027), from the Screenshots workflow; the Duo simulator can't be opened from CI, so there are no inner display shots
- [x] Product page header asset (5244 x 2950) in the App Store "Header and Search Results" slot

### 1.2: Faster, translated, and the public beta

The first connection and thumbnails sometimes take a while. Measure first, then fix the slowest step. Kept small so it ships after one TestFlight week; anything that can't be tested here waits for the beta testers.

- [x] Timing in Diagnostics: the steps of opening an account (describe, assets, local server), the shell page's wait for the request token, and any proxied request slower than 500 ms
- [x] Load the whole Memories page (to find where the scripts are) only when the assets need downloading, not on every launch
- [x] Fetch the request token while the assets are checked, which also opens the proxy's connection and Nextcloud session early
- [x] Phone thumbnails: no iCloud download unless PhotoKit has no local version, and a memory cache of encoded thumbnails
- [x] Version 1.2; the App Store upload workflow takes the version from `config/project.yml` unless one is typed in
- [x] "Join the Beta" row in Settings with the external group's public link (`Beta.joinURL`), hidden in TestFlight builds; the link in the README
- [x] The link on the site (keasbeexd.github.io/cloudroll, "What you need")
- [x] Internal TestFlight testing (the maintainer), reading the `timing` entries in Diagnostics; cut short to start the 1.3 beta sooner
- [x] One connection for `describe`, the script lookup, the request token and the proxy (saves the second TLS handshake)
- [x] A second TestFlight build with the translations and the shared connection
- [x] Submitted to App Review on 2026-11-30 by the App Store release workflow (build 202611300523)
- [x] First timings (2026-11-30, Storage Share): describe 1035 ms, request token 416 ms more, days 515 ms, thumbnail batches 550 to 650 ms, assets and local server 12 ms. The server's own response time dominates

#### Translations

The listing is in 174 countries, and many Nextcloud users are in Germany and France. Memories' web interface is already translated by its own `memories-l10n.js`.

- [x] App text through `String(localized:)` and SwiftUI literals; what's translated and what stays English ([0011](decisions/0011-translations.md))
- [x] `InfoPlist.xcstrings` with the permission texts in all four languages
- [x] Localizations workflow: exports the strings on CI and fails when a language is missing a string
- [x] German, French, Spanish and Portuguese (Brazil) in `Localizable.xcstrings`, from the CI export; the Localizations job fails when a string has no translation
- [x] Memories' interface in the shell: Memories sets its own language from the Nextcloud account's language setting (`src/native/shell.ts`, its config's `language`), so it follows Nextcloud, while Cloudroll's text follows the iPhone
- [ ] Checked by native-speaking beta testers (after release; fixes go into 1.3)
- [x] App Store listing (subtitle, promotional text, description, keywords, What's New) in German, French, Spanish and Portuguese (Brazil), in `docs/app-store/locales/`; the name stays "Cloudroll for Memories" everywhere
- [ ] Localized screenshots (English ones are shown for now)

### 1.3: Faster on slow servers, Italian and Dutch

- [x] Version 1.3; TestFlight builds from here go to the beta group

- [x] Diagnostics notes when a slow proxied response finishes, with its size, next to when it started answering, so body time shows up separately from the server's wait
- [ ] Stream proxied responses in chunks (`StreamedBytes` reads one byte per call today), if the beta's timings show body time matters
- [ ] Phone thumbnails: `PHCachingImageManager` warming the rows around the visible ones, if scrolling is still slow
- [ ] Confirm the web view caches proxied previews between launches
- [x] MetricKit launch, resume, hang and crash reports in Diagnostics (`DeviceMetrics`; they stay on the device, so the privacy label doesn't change)
- [x] Italian and Dutch, in the app and the App Store listing
- [x] Square Thumbnails switch in Settings: Memories' own Square grid mode (a per-device setting in browser storage), easier to find; asked for by a beta tester
- [x] Language row in Settings: shows Cloudroll's language, opens iOS's per-app language page, and says Memories follows Nextcloud's language
- [x] Self-signed certificates: shows the fingerprint and asks once whether to trust it, then accepts that certificate for that server only; App Transport Security off for it ([0012](decisions/0012-self-signed-certificates.md)). Asked for by a user
- [x] Try self-signed sign-in on a device: confirmed working by the maintainer on 2026-12-14
- [ ] More languages with contributors through a translation platform (e.g. Weblate's free hosting for open source)
- [x] Review notes kept in `docs/app-store/review-notes.txt` and written by the App Store release workflow, including the ATS justification ([0012](decisions/0012-self-signed-certificates.md#app-review))
- [x] Bug fixes from GitHub issues: "This iPhone only" showed server photos on days that also have phone photos (#22); the viewer showed a square crop of Nextcloud photos before the full image (#20); VP9 and other codecs AVPlayer can't play go through Memories' HLS transcoding (#14)
- [x] Submitted to App Review on 2026-12-07 by the App Store release workflow (build 202612071355); the external TestFlight week was skipped for 1.3
- [x] Folders view had no back button: Memories shows a breadcrumb there instead of its own back arrow, so the glass header now adds one on every `/folders` route (reported by a user)

### 1.4: Widgets (version 1.4 in `config/project.yml`; decision [0013](decisions/0013-widgets.md))

- [x] Widget extension with an App Group shared with the app. Changed from the plan: no shared Keychain; the app writes a cache and the widgets only read it, so the password stays in the app ([0013](decisions/0013-widgets.md))
- [x] "On this day" and random photo widgets, small to large, plus a Lock Screen size
- [x] Thumbnails cached on disk by the app for the widgets, refreshed on open, on leaving, on account changes and by a background task
- [ ] Try on a device: signed build in TestFlight (App Group created by cloud signing?), background refresh, lock on and off, account switch, a server with a self-signed certificate
- [x] Tapping a widget opens that photo in the viewer: `cloudroll://photo/<dayid>/<fileid>` (`WidgetLink`) sets Memories' `#v/<dayid>/<fileid>` fragment from the timeline tab. Confirmed on a device on 2026-12-14
- [ ] Choose which account a widget shows, once more than the open one matters
- [x] Settings row for [Memories Power Tools](https://github.com/km-coded/memories_power_tools) (statistics about cameras and lenses, a separate optional Nextcloud app by another developer), always shown: with the app on the server it opens its page in a web view that leaves other links to the browser, without it the row opens the project's GitHub page ([0014](decisions/0014-power-tools.md)). Asked for in #33
- [ ] Client certificates (mTLS): add a `.p12` per server, presented when the server asks for one ([0015](decisions/0015-client-certificates.md)). Store, challenge handling and the add/remove UI (sign-in screen and Settings) written; waiting for a compile on CI and a device test against a server that enforces mTLS. Asked for in #35
- [ ] Try on a device with a server that has Power Tools: without it the row opens GitHub; with it the page signs in and loads, charts and the photo grid work, links to Memories and Files open in the browser, closing the sheet and reopening it works

- [x] Submitted to App Review by the App Store release workflow (build 202612151346)

### 1.5: Share extension

- [ ] "Upload to Nextcloud" from Photos and other apps (decision [0016](decisions/0016-share-extension.md))

### 1.6: Backup

The biggest feature, and the one that can lose or duplicate photos if it's wrong, so it goes to the beta group for longer than one week.

- [ ] Camera roll backup to Nextcloud in the background (background URLSession, `BGProcessingTask`), never overwriting, into the timeline folder
- [ ] Sync status on phone photos (already on Nextcloud or not) and a "Not on Nextcloud" timeline filter; asked for in #22

### Later

- [ ] Mac (iPad app on Apple Silicon): check the layout with beta testers on a Mac, then allow it in App Store Connect
- [ ] Offline albums served by the local server
- [ ] Shortcuts and Siri actions
- [ ] AirPlay and slideshows

### Decided against

- Opening the last known shell straight away and checking `describe` in the background (about 1 s faster on the maintainer's server): a page from an outdated Memories could show before the reload, which isn't worth the second saved (2026-11-30)
