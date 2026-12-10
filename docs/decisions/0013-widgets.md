# 0013: Widgets read a cache the app writes

Date: 2026-12-10

## Decision

- Two widgets in a WidgetKit extension (`src/Widgets`): **On This Day** (photos from today's date in past years, widening to three days around it when there are none) and **Random Photo**. Sizes: small, medium, large and the Lock Screen rectangle.
- The extension never talks to the server and never sees the account's password. The app (`WidgetRefresher`) fetches from Memories with the credential it already has, saves 640 px thumbnails and a small manifest in the App Group `group.io.github.keasbeexd.cloudroll`, and asks WidgetKit to reload. The widgets only read that folder.
- The app refreshes when it opens, when it goes to the background (at most every three hours), when the account changes, and in a `BGAppRefreshTask` about every six hours. Each widget timeline holds 36 entries, a new photo every five minutes for three hours, so the photo changes without the extension running; iOS may still delay a change. Entries keep only the thumbnail file, not the decoded image, to stay inside the extension's memory limit.
- "On this day" uses the same request as Memories' own page: a POST to `api/days` with a day id for every year back, here for the date and three days either side. Random Photo picks ten days at random (weighted by how many photos each has) and takes photos from them. Both go through the server's timeline settings, so archived photos and folders outside the timeline stay out.
- Phone photos are not shown: the widgets show the Nextcloud timeline only.
- With the app lock on, the cache is emptied and the widgets say so. Signing out empties it too.
- Thumbnails are written with file protection "until first user authentication", so widgets render while the phone is locked.

## Why

- The roadmap planned a shared Keychain group so the extension could fetch itself. A cache avoids that: the password stays in the app's own Keychain item, a self-signed certificate the user trusted needs no second copy of the trust store in the extension, and a widget's small time and memory budget is never spent on the network.
- Nothing leaves the phone beyond what the app already sends to the user's server, so the privacy label stays "Data Not Collected".

## Consequences

- Widgets are as fresh as the last refresh: iOS decides when a background refresh runs, so a widget can show yesterday's photos until the app is opened.
- The App Group must be registered for both bundle IDs (`io.github.keasbeexd.cloudroll` and `io.github.keasbeexd.cloudroll.widgets`). Cloud signing creates it on the first upload; if that fails, add it under Certificates, IDs & Profiles. Sideloaded unsigned builds only have a container when SideStore adds the App Group; without one the widgets show "Open Cloudroll to show your photos."
- Tapping a widget opens the app. Opening the photo in the viewer needs a URL scheme and a way to open a photo by id; that is still on the roadmap.
