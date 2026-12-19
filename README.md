# Minty View — a clean Home Assistant dashboard for Apple TV

SwiftUI tvOS app (tvOS 17+). Controls devices and shows a status dashboard over the Home Assistant WebSocket API (live updates, no polling).

## Features
- **Home:** favorites, scenes and scripts you pick, thermostats, climate and sensors, media players, and a "Lights and Fans Currently On" list (select one to turn it off).
- **Rooms:** devices grouped by HA area. Long-press a card for details.
- **Cameras:** live view, including a side-by-side view for dual-lens cameras such as the Eufy doorbell.
- **Doorbell popup and banners:** a popup with live video on a ring, and small banners for person, motion, package delivered and package taken events.
- **Scenes:** run any HA scene or script, and star the ones you want on Home. Scenes you create in HA show up automatically.
- **Thermostats:** current temperature, target or heat/cool range, mode, fan and preset.
- **Away address:** falls back to a second (https) address when home can't be reached, for travel.

## Build
1. `brew install xcodegen`
2. `cd MintyView && xcodegen generate && open MintyView.xcodeproj`
3. In Xcode: select the MintyView target > Signing & Capabilities, choose your team (bundle id `com.stoicpeaktech.mintyview` — change if you like).
4. Run on the Apple TV simulator, or your Apple TV (pair it via Window > Devices and Simulators).

## First launch
Enter your HA URL (e.g. `http://homeassistant.local:8123`) and a long-lived access token (HA profile > Security), or use the pairing screen below so you don't have to type them. Use an admin user so room (area) grouping loads. The token is stored in the tvOS Keychain.

## Layout
- `Services/HAWebSocket.swift` — auth, request/response, event stream, handshake timeout
- `Services/HomeStore.swift` — state, areas, reconnect and away-address fallback, service calls, doorbell events and banners
- `Services/Keychain.swift` — token and address storage, URL cleanup and validation
- `Services/PairingServer.swift` — local web page, QR code and PIN for entering the address and token from a phone
- `Models/` — entity model and JSON helpers
- `Views/` — Dashboard, Rooms, Scenes, Settings, Cameras (doorbell popup and banners), entity cards, detail sheet and thermostat panel
- `project.yml` — XcodeGen project definition. Run `xcodegen generate` after adding files or editing it.

## Controls
Select a card to toggle (locks ask before unlocking; scenes and scripts run). Long-press a card for details (brightness, thermostat, cover, media controls). Settings has the show-hidden-devices options, doorbell banner toggle with test buttons, and away address.

## Customizing the doorbell
`DoorbellConfig` in `Views/CameraViews.swift` holds the camera entity, the ring sensor, any extra cameras, and the event sensors that trigger banners. Change the entity ids there to match your setup.

## Ideas for next
Remote-friendly color/temperature pickers, Top Shelf extension, app icon and artwork.

## Entering the token without typing
- **Pairing screen (any device):** on first launch the TV shows a QR code, an address and a 5-digit PIN. Open it on your phone or Mac, paste the HA address and token, enter the PIN. Needs the Apple TV and phone on the same network; allow the local-network prompt.
- **Simulator shortcut:** in Xcode, Product > Scheme > Edit Scheme > Run > Arguments > Environment Variables, add `MINTYVIEW_URL` and `MINTYVIEW_TOKEN`. Used in Debug builds only, when nothing is saved yet. Keep those out of git (xcuserdata is normally ignored).

## Security notes
- **Token scope:** a long-lived token carries the permissions of its HA user. Minty View needs an admin user to read rooms (areas), so treat the token like a password. Give it its own name (e.g. "Minty View") in HA > Profile > Security so it can be revoked on its own.
- **Pairing page is plain HTTP:** the token travels unencrypted from your phone to the TV. Only pair on a network you trust, and revoke and recreate the token if you ever pair on an untrusted one. The page allows 5 wrong PINs, then switches to a new PIN, and the PIN changes every 10 minutes. It stops as soon as the app is connected.
- **Cleartext connections:** App Transport Security blocks plain-http connections except to local addresses. Use an https address for anything remote (for example your Nabu Casa address). If you ever need plain http to another host, add a narrow exception for that host in `project.yml`, never `NSAllowsArbitraryLoads`.
- **Away address:** Settings > Set away address. The app tries your home address first and falls back to the away address (about 8 seconds later) if home can't be reached. Settings shows which one is in use.
- **Never commit a token:** the Xcode scheme variables `MINTYVIEW_URL` / `MINTYVIEW_TOKEN` (debug builds only) live in `xcuserdata/`, which is git-ignored.
- **Secret scan before each commit:** run `brew install gitleaks` and `sh scripts/install-hooks.sh` once. The hook then scans staged changes for tokens and blocks the commit if it finds one. Hooks aren't part of the repo, so repeat the install on a new clone.
