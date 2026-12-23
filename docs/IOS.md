# Prism Music on iPhone

The iOS app is the same Flutter code as the other platforms. Requires iOS 15 or later.

## Get the app file

1. Push to the `ios` branch, or run **iOS build** from the Actions tab.
2. Open the finished run and download the **PrismMusic-iOS** artifact.
3. Unzip it to get `PrismMusic-unsigned.ipa`.

## Install it from Windows

1. Install a sideloading tool such as Sideloadly, and connect the iPhone by USB.
2. Open the `.ipa` in the tool and sign it with your Apple ID.
3. On the iPhone, trust the certificate in Settings > General > VPN & Device Management.
   Turn on Developer Mode in Settings > Privacy & Security if iOS asks for it.

With a free Apple ID the app must be re-signed every 7 days. Install over the
existing app rather than deleting it, or its downloads and library are lost.

## What differs from Android

The rules live in `lib/core/utils/ios_support.dart`.

| Area | On iOS |
|---|---|
| Music source | YouTube first, then JioSaavn, then public relays. Set for all platforms in `lib/core/providers/resolver_order.dart`. |
| Audio format | AAC only. The iOS player cannot open WebM/Opus. |
| Downloads | Stored in the app's folder, visible in the Files app. Saved paths are repaired when iOS moves the app after an update. |
| Local proxy | Plain HTTP is allowed only on the device itself and the local network, because `just_audio` streams through `127.0.0.1`. Internet traffic must still use HTTPS. |
| Next song | A queued song that fails to load is retried or skipped at once, and iOS is asked for up to 25 seconds to do it in the background. |
| Lock screen | Next and previous track. The 10-second skips are off because iOS would show them instead. |
| Hidden | Equalizer, network speaker casting, APK updates, custom download folder, shared-storage backup. |

Not included: home screen widget, Apple Watch app, CarPlay browsing. CarPlay shows only the
Now Playing screen: browsing needs a paid Apple developer account and Apple's approval
(`com.apple.developer.carplay-audio`).

## Check on a real iPhone

- [ ] Search for and play a YouTube song and a JioSaavn song
- [ ] Lock the phone; playback continues and lock screen controls work
- [ ] The next song starts by itself while the phone is locked
- [ ] A phone call pauses playback, and it resumes afterwards
- [ ] Download a song and play it in airplane mode
- [ ] Install a new build over the old one; downloads still play
