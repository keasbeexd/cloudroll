# Contributing to Cloudroll

Bug reports, ideas, translations and pull requests are welcome.

## Reporting and asking

- Bugs and ideas: [open an issue](https://github.com/keasbeexd/cloudroll/issues/new/choose). The bug form asks for your Cloudroll, iOS and server versions and the Diagnostics log (touch and hold the tab bar).
- Questions about setting up: the [support page](https://keasbeexd.github.io/cloudroll/support/).
- Security problems: report them privately through the Security tab, not in a public issue.
- Bugs in Memories itself (timeline, albums, search) belong to the [Memories project](https://github.com/pulsejet/memories/issues).

## Building

A Mac isn't needed: GitHub Actions builds every push. To build on a Mac, see [Building](README.md#building) in the README. The Xcode project is generated from `config/project.yml` and isn't committed.

## Pull requests

- Open the pull request against `main`. CI builds the app and runs the unit tests in `tests/CloudrollTests`.
- Keep a change to one thing, and say in the description what it does and how you tried it.
- Larger changes: open an issue first, so we can agree on the approach. Past choices and the reasons are in [docs/decisions](docs/decisions); a new one gets its own numbered file.
- Update the docs in the same pull request: the [README](README.md), the [roadmap](docs/roadmap.md) and the [CHANGELOG](CHANGELOG.md) when the change is something users can see.
- Cloudroll is MPL-2.0 ([LICENSE](LICENSE)). By contributing you agree your change is under the same license.

## Translations

Text the user reads goes through String Catalogs: `src/Localizable.xcstrings` and `src/InfoPlist.xcstrings` ([0011](docs/decisions/0011-translations.md)). English is the source. A new string needs an entry in every language, and the Localizations workflow fails and lists what's missing. Corrections to an existing translation are welcome as a pull request or an issue.

## Behavior

Be kind and assume good faith. See the [code of conduct](CODE_OF_CONDUCT.md).
