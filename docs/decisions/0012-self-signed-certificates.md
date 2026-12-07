# 0012: Self-signed certificates

Date: 2026-12-07

## Decision

- When a server presents a certificate iOS doesn't trust (self-signed, or signed by the server owner's own CA), Cloudroll shows the server's address and the certificate's SHA-256 fingerprint and asks "Trust This Certificate?". This happens when signing in, or when opening an account whose certificate changed. A changed certificate gets its own title, "Certificate Changed", and a warning that someone may be intercepting the connection.
- Trusting stores that one certificate's SHA-256 for that server (host and port) in the Keychain, next to the accounts. Only that exact certificate is accepted, and only for that server. There is no "ignore certificate errors" switch. A certificate iOS does trust is left to iOS as before.
- The trusted certificate is forgotten when the last account on that server signs out.
- Every connection to Nextcloud applies this: sign-in, `describe`, the shell's proxy, the asset download and Memories' web interface in direct mode (`ServerTrust`, `ServerTrustDelegate`). The shell's own page is plain http on 127.0.0.1 and isn't affected.
- On a server with a trusted certificate, the sign-in page opens in an in-app web view that applies the same check, instead of the Safari sheet, which knows nothing about certificates trusted in Cloudroll. Servers iOS trusts keep the Safari sheet.
- App Transport Security is off (`NSAllowsArbitraryLoads`). ATS refuses any certificate iOS doesn't trust and can't be relaxed for domains it doesn't know in advance, which a user's server always is. iOS ignores `NSAllowsArbitraryLoads` while `NSAllowsLocalNetworking` is present, so that key is gone (arbitrary loads cover 127.0.0.1 too). What ATS gave is kept in the app: only https to servers (`ServerURL`, `LoginFlow`), TLS 1.2 or later on Cloudroll's sessions, and the web view doesn't follow plain-http redirects in direct mode.

## Why

- A user asked for it: their server uses a self-signed certificate and Cloudroll refused to connect. Self-hosted Nextcloud on a home network often has one.
- Trust on first use, with the fingerprint shown, is what Nextcloud's own apps do. Accepting one certificate per server keeps the protection against interception that a blanket switch would remove.
- Installing the certificate (or the CA) as a profile and turning on full trust in Settings → General → About → Certificate Trust Settings still works and needs none of this. It's the better option for a CA that signs several servers, and the [dev server](../dev-server.md) keeps using it.

## App Review

Turning ATS off needs a justification for App Review. It's in the review notes ([`review-notes.txt`](../app-store/review-notes.txt), written by the App Store release workflow):

> Cloudroll connects to Nextcloud servers that users host themselves, at addresses only the user knows, so ATS exceptions can't name the domains. NSAllowsArbitraryLoads is set only so that a user can accept their own server's self-signed certificate after Cloudroll shows them its SHA-256 fingerprint; that one certificate is then accepted for that one server. The app still connects to servers only over https with TLS 1.2 or later, and certificates iOS trusts are evaluated by iOS as before.
