# 0015: Client certificates (mTLS)

Date: 2026-12-14

Status: written, not yet tested on a device or against a server that enforces mTLS. Asked for in #35.

## Decision

- A user can add a client certificate (a PKCS#12 file, `.p12` or `.pfx`, with its password) for a server. Cloudroll presents it whenever that server asks for one, so a server that enforces client certificate authentication (mTLS) works.
- One certificate per server (host and port, the same key as [0012](0012-self-signed-certificates.md)). Accounts on the same server share it.
- The identity (certificate and private key) is stored in the Keychain, this device only, available after first unlock. A small Keychain item per server maps the server to it. Nothing is written to disk outside the Keychain, and the password is used once, to open the file, and never kept.
- It is forgotten when the last account on that server signs out, like a trusted self-signed certificate.
- It is answered in `ServerTrust.handle`, which every connection to Nextcloud already goes through (sign-in, `describe`, the shell's proxy, asset downloads, Memories' web interface in direct mode). No call site changes.
- Sign-in on a server with a client certificate opens in the in-app web view, as it does for a trusted self-signed certificate, because the Safari sheet can't use a certificate stored in Cloudroll.
- Where it is added: the server setup screen (before sign-in, because the sign-in itself needs it) and Settings.
- Not in this version: certificates from the Files app's profile store or the system keychain (iOS gives apps no access to them), intermediate certificates beyond the leaf, per-account certificates on one server, and cert enrollment (SCEP).

## Why

- Self-hosters who put Nextcloud behind a reverse proxy often require client certificates so that only their own devices reach it. The official Nextcloud iOS client is adding support (nextcloud/ios#4136).
- `ServerTrust` already centralises authentication challenges, so the change is one new challenge type and a store, not a new networking path.

## Open questions

- Whether a server that sends a client certificate request only on some paths (for example only for the web UI) behaves with a certificate stored per host. Needs a real server to test.
- Whether the issuing CA's intermediate must be sent. Start with the leaf only and see what a real setup needs.

## Security notes (audit 2026-12-14)

- The certificate is offered only to the server it was added for: `ServerTrust.handle` looks it up by the challenge's own host and port, so a redirect or a link to another host gets none. The credential is not persisted by URLCredentialStorage, so removing the certificate takes effect at once.
- The identity is stored `AfterFirstUnlockThisDeviceOnly`: not in backups, not on a new device. The `.p12` password is used once and cleared; the file itself stays wherever the user keeps it (Files, iCloud), which is outside Cloudroll's control.
- Removing a server's certificate deletes the identity from the Keychain unless another server uses the same certificate (compared by certificate, not by reference bytes).
- The `cloudroll://photo/<dayid>/<fileid>` link used by widgets accepts only whole numbers and only sets a route in Memories' own page; any app or web page can open it, but the server still decides whether the account may see that photo. Covered by `WidgetLinkTests`.
- Not checked yet: expiry of the added certificate (a failed handshake just shows the usual connection error).
