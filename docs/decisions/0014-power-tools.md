# 0014: Link to Memories Power Tools

Date: 2026-12-13

## Decision

- [Memories Power Tools](https://github.com/km-coded/memories_power_tools) is a separate, optional Nextcloud app by another developer (issue #33). It adds camera, lens and exposure statistics next to Memories and has its own web page at `/index.php/apps/memories_power_tools/`.
- Settings always shows a "Memories Power Tools" row (changed 2026-12-14, was shown only when installed). When the signed-in server has it, the row opens that page in a sheet. When it doesn't, the row opens the project's GitHub page in the browser, where its install steps are, and the footer says so. While the check runs the row is disabled. Cloudroll doesn't install, configure or require it, and has no code from it.
- Detection (`NextcloudAPI.hasPowerTools`; a failed check counts as not installed): one request for the app's page with the app password. 200 on a Power Tools URL means installed; a 404, a failure, or ending on another page (the login page) means not. It runs when Settings opens, never at launch.
- The page is shown in its own `WKWebView` at the server's real address, not through the local shell. The shell never serves remote pages on its own origin, because they could reach the native bridge (`LocalRouter`).
- The first request carries the app password in an `Authorization` header, and Nextcloud answers with a session cookie that the page's own requests use. That is how the shell's proxy signs in too. The web view uses a non-persistent data store, so nothing outlives the sheet.
- Navigation stays on Power Tools' pages on that server (`ServerURL.isPowerToolsPage`: https, same host and port, under the app's path). Any other link, including Power Tools' "open in Memories" and "open in Files" links, goes to the browser, so the app password is only ever sent to the one page it opens.
- Wording says it's another developer's optional app and not part of Cloudroll.

## Why

- A Power Tools user and its author asked for it (#33), and a link costs little: no new native screens, no dependency.
- Opening it in Safari would need a second sign-in to Nextcloud, because Cloudroll's session isn't shared with the browser.
- Building the statistics into Cloudroll would mean reading Memories' database tables, which only a server app can do, and is a different size of project.

## Consequences

- Cloudroll's free promise is untouched: the row is only a link to something that is already on the user's server.
- Power Tools is young (version 0.8 at the time) and its page can change. Cloudroll depends only on its app id and page URL, both set in its `info.xml` and `routes.php`.
- If the page can't load, the sheet says so and the rest of Settings is unaffected.
- Not testable in CI or the simulator without a server that has Power Tools. Checked on a device with such a server before release (see the roadmap).
