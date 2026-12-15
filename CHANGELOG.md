# Changelog

Cloudroll updates come through the [App Store](https://apps.apple.com/us/app/cloudroll-for-memories/id6834525872). The [roadmap](docs/roadmap.md) has the full list of what each version holds and the [design decisions](docs/decisions) say why.

## 1.4 (not yet on the App Store)

- Widgets: "On this day" and random photo, small to large, plus a Lock Screen size ([0013](docs/decisions/0013-widgets.md)). Tapping a widget opens the photo.
- Servers that require a client certificate (mTLS): add a .p12 file per server ([0015](docs/decisions/0015-client-certificates.md)).
- Settings always has a row for Memories Power Tools: it opens the server's page when installed, and the project's GitHub page when not ([0014](docs/decisions/0014-power-tools.md)).
- The widget extension's names are translated.

## 1.3 (2026-12-07)

- Servers with a self-signed certificate: Cloudroll shows the certificate's fingerprint and asks once whether to trust it ([0012](docs/decisions/0012-self-signed-certificates.md)).
- Italian and Dutch.
- Diagnostics includes iOS's own launch, hang and crash reports, and shows when a slow response is still downloading. They stay on the device unless you share Diagnostics.
- Square Thumbnails switch and a Language row in Settings.
- Fixed: "This iPhone only" showed Nextcloud photos, Nextcloud photos jumped when swiping in the viewer, and videos in formats the iPhone can't play (such as VP9) now play through Memories' transcoding.
- Fixed: the Folders view had no back button.

## 1.2

- Faster start: one connection to Nextcloud, fewer round trips at launch, and a cache for phone thumbnails. Diagnostics shows timings.
- German, French, Spanish and Portuguese (Brazil), in the app and the App Store listing.
- A Join the Beta row in Settings, and the public TestFlight beta.

## 1.1

- iPad (universal app, all orientations) and iPhone Duo ([0009](docs/decisions/0009-ipad-and-iphone-duo.md)).
- A rating prompt and a Rate Cloudroll row in Settings ([0010](docs/decisions/0010-review-prompt.md)).

## 1.0

Released on the App Store on 2026-11-18.
