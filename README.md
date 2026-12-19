# Minty View — a clean Home Assistant dashboard for Apple TV

SwiftUI tvOS app (tvOS 17+). Controls devices and shows a status dashboard over the Home Assistant WebSocket API (live updates, no polling).

## Build
1. `brew install xcodegen`
2. `cd MintyView && xcodegen generate && open MintyView.xcodeproj`
3. In Xcode: select the MintyView target > Signing & Capabilities, choose your team (bundle id `com.stoicpeaktech.mintyview` — change if you like).
4. Run on the Apple TV simulator, or your Apple TV (pair it via Window > Devices and Simulators).

## First launch
Enter your HA URL (e.g. `http://homeassistant.local:8123`) and a long-lived access token (HA profile > Security). Use an admin user so room (area) grouping loads. The token is stored in the tvOS Keychain.
Tip: typing the token with the remote is slow; on tvOS you can enter text from a nearby iPhone via the keyboard prompt.

## Layout
- `Services/HAWebSocket.swift` — auth, request/response, event stream
- `Services/HomeStore.swift` — state, areas, reconnect, service calls
- `Views/` — Dashboard, Rooms, Scenes, Settings, entity cards, detail sheet

## Controls
Select a card to toggle (locks ask before unlocking). Long-press a card for details (brightness, thermostat, cover, media controls).

## Ideas for next
Cameras (HLS), doorbell popup, favorites, remote-friendly color/temperature pickers, Top Shelf extension.

## Entering the token without typing
- **Pairing screen (any device):** on first launch the TV shows a QR code, an address and a 5-digit PIN. Open it on your phone or Mac, paste the HA address and token, enter the PIN. Needs the Apple TV and phone on the same network; allow the local-network prompt.
- **Simulator shortcut:** in Xcode, Product > Scheme > Edit Scheme > Run > Arguments > Environment Variables, add `MINTYVIEW_URL` and `MINTYVIEW_TOKEN`. Used in Debug builds only, when nothing is saved yet. Keep those out of git (xcuserdata is normally ignored).

## Security notes
- **Token scope:** a long-lived token carries the permissions of its HA user. Minty View needs an admin user to read rooms (areas), so treat the token like a password. Give it its own name (e.g. "Minty View") in HA > Profile > Security so it can be revoked on its own.
- **Pairing page is plain HTTP:** the token travels unencrypted from your phone to the TV. Only pair on a network you trust, and revoke and recreate the token if you ever pair on an untrusted one. The page allows 5 wrong PINs, then switches to a new PIN, and the PIN changes every 10 minutes. It stops as soon as the app is connected.
- **Cleartext connections:** App Transport Security blocks plain-http connections except to local addresses. Use an https address for anything remote (for example your Nabu Casa address). If you ever need plain http to another host, add a narrow exception for that host in `project.yml`, never `NSAllowsArbitraryLoads`.
- **Away address:** Settings > Set away address. The app tries your home address first and falls back to the away address (about 8 seconds later) if home can't be reached. Settings shows which one is in use.
- **Never commit a token:** the Xcode scheme variables `MINTYVIEW_URL` / `MINTYVIEW_TOKEN` (debug builds only) live in `xcuserdata/`, which is git-ignored.
