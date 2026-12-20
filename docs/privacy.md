# Minty View Privacy Policy

Effective December 19, 2026

Minty View is an independent app for Apple TV that connects to your own Home Assistant server. It is made by Stoic Peak Tech LLC. It is not affiliated with, endorsed by or sponsored by Home Assistant or Nabu Casa.

## The short version
Minty View does not collect your data. It has no accounts, no ads and no analytics. The developer never receives anything you enter or anything from your home.

## What the app stores on your Apple TV
- **Your Home Assistant address and, optionally, an away address.** These are kept in the app's settings on your Apple TV.
- **Your long-lived access token.** It is kept in the tvOS Keychain.
- **Your choices in the app,** such as favorite devices, hidden devices, banner settings and which doorbell sensors you picked.

This information stays on your Apple TV. If you sign out in Settings or delete the app, it is removed.

## Where your data goes
Minty View talks only to the Home Assistant server you tell it to use. Your token, device states, commands and camera images travel between your Apple TV and that server, and nowhere else. If you set an away address, the app connects to that address when your home address can't be reached. Who runs that server, and whether you use a remote-access service such as Nabu Casa, is up to you. Their privacy practices apply to that part of the connection.

The developer does not run any server that receives your data, and does not use any third-party analytics, advertising or crash-reporting service.

## Entering your details from a phone
To save you from typing on a TV remote, the app can show a short-lived web page on your local network. You open it from a phone or computer on the same network, enter your details and a PIN shown on the TV, and the details go straight to your Apple TV. This page uses plain HTTP on your home network, so use it only on a network you trust. The page closes when you leave the setup screen.

## Camera and doorbell images
Camera pictures and live video are requested from your Home Assistant server when you open the Cameras tab or when your doorbell rings. They are shown on screen and are not saved by the app.

## Information from Apple
If you install the app through the App Store or TestFlight, Apple may give the developer aggregate information such as download counts and crash reports, depending on your device settings. Apple's privacy policy covers that.

## Children
Minty View is not directed at children and collects no personal information from anyone.

## Changes
If this policy changes, the new version will be posted at https://stoicpeaktech.com/mintyview/privacy/ with a new effective date.

## Contact
Questions about this policy: open an issue at github.com/stoic-peak-tech/mintyview, or email support@stoicpeaktech.com.
