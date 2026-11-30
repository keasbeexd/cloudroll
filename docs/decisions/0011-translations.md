# 0011: Translations with String Catalogs

Date: 2026-11-30

## Decision

- Cloudroll's own text goes through String Catalogs: `src/Localizable.xcstrings` for the app, `src/InfoPlist.xcstrings` for the permission texts. English is the source language; German and French come first (roadmap 1.3).
- SwiftUI literals (`Text("…")`, `Button("…")`, `.accessibilityLabel("…")`) are extracted as they are. Text built outside a view, or passed to a `String` parameter (helper buttons, enum titles, toasts, error messages), uses `String(localized:)`.
- Translated: everything the user reads in the app, including error messages shown in toasts and on the loading screen.
- Not translated: Diagnostics entries and log messages, technical errors that only end up there (`ProxyError`, manifest and asset checks, Keychain), and the local server's plain-text replies to Memories. They're for bug reports, which are read in English.
- Memories' own interface (tab names, headers, dialogs) is translated by Memories' `memories-l10n.js`, not by Cloudroll.
- There's no Mac, so Xcode never syncs the catalog. The Localizations workflow runs `xcodebuild -exportLocalizations` on CI and lists the strings without a German or French translation (`scripts/check-localizations.py`); the export is kept as an artifact for translators.

## Why

- String Catalogs are Xcode's current format, handle plurals and device variants, and need no extra tools.
- Translating errors matters most: they're what people read when something goes wrong.

## Consequences

- Each new user-facing string needs a German and French entry; the Localizations workflow fails and lists them when one is missing. German uses "du" and French "vous", as Apple's own apps do.
- Test and screenshot runs use English simulators, so tests can keep comparing English text.
- Native-speaking beta testers check the translations before the release that ships them.
