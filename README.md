# Cloudroll

An iPhone app for [Memories](https://memories.gallery), the photo gallery app for Nextcloud. Not affiliated with Nextcloud GmbH or the Memories project.

Cloudroll is free and open source, with no ads and no tracking. It's supported by optional donations (see [Support](#support)).

## Status

[**Get Cloudroll on the App Store**](https://apps.apple.com/us/app/cloudroll-for-memories/id6834525872) (free, iOS 17+). To try new versions early, [**join the TestFlight beta**](https://testflight.apple.com/join/sQmpDCBZ). Testers on iPad and iPhone Duo are especially welcome.

With Memories 9+ Cloudroll wraps Memories in native iOS controls:

- Your iPhone's photos in the timeline next to the ones on Nextcloud, with upload, delete (from the phone, Nextcloud or both), share and Save to Photos
- A native photo viewer with Live Photos, an info panel and smooth swiping
- Editing phone photos through PhotoKit, so the Photos app can revert the edit
- Liquid Glass navigation, Face ID lock, alternate app icons
- Several Nextcloud accounts, on one server or several
- Servers with a self-signed certificate: Cloudroll shows its fingerprint and asks once whether to trust it ([0012](docs/decisions/0012-self-signed-certificates.md))
- Servers that require a client certificate (mTLS): add a .p12 file per server on the sign-in screen or in Settings ([0015](docs/decisions/0015-client-certificates.md))

Cloudroll also works with [Memories Power Tools](https://github.com/km-coded/memories_power_tools), an optional Nextcloud app by another developer that shows camera and lens statistics. Settings has a row for it: if your server has it, the row opens its page; if not, it opens the project's GitHub page ([0014](docs/decisions/0014-power-tools.md)). Cloudroll doesn't need it.

With older Memories versions it shows Memories' own web interface. See the [roadmap](docs/roadmap.md) and [design decisions](docs/decisions).

## Requirements

- iPhone or iPad with iOS 17+ (iPhone Duo is fully supported)
- Nextcloud with Memories installed. Native features will need Memories 9+, which requires Nextcloud 34+.

## Building

A Mac isn't needed. GitHub Actions builds every push (`.github/workflows/ios.yml`). To build on a Mac:

```sh
brew install xcodegen
xcodegen generate --spec config/project.yml --project .
open Cloudroll.xcodeproj
```

The Xcode project is generated from `config/project.yml` and isn't committed.

## Support

Donations are optional and help cover development costs and the hours that go into Cloudroll ([0006](docs/decisions/0006-donations.md)).

- In the app: Settings > Support Cloudroll (one-time tips through the App Store)
- Outside the app: [GitHub Sponsors](https://github.com/sponsors/keasbeexd) or [Ko-fi](https://ko-fi.com/keasbeexd)

What it costs to run each year:

| Item                    | Cost  |
|-------------------------|-------|
| Apple Developer Program | US$99 |

What donations have paid for: nothing yet. This list is updated with each release.

## License

[MPL-2.0](LICENSE)