---
title: "Privacy policy"
description: "What Meshbase stores on your phone, what leaves it and the choices you have."
sidebar:
  order: 3
---

**Effective 28 December 2026.** This policy covers the Meshbase Android app (`com.dw.meshbase`) and this website. Meshbase is published by drifty ([driftywinds on GitHub](https://github.com/driftywinds)).

## In short

- Meshbase has no account, advertising or developer-run analytics. The developer does not receive your messages, contacts, keys or location.
- Your data is stored on your phone. It leaves when you use the mesh, load online maps, connect over a network or share a file.
- The QR scanner includes a Google component that sends Google diagnostic and usage data. See [Google components](#google-components).

## Data stored on your phone

Meshbase keeps the following in its private app storage:

- Messages, drafts, contacts, channel names and nodes your radio has heard.
- Telemetry readings, which may include locations.
- Trails and coverage sessions you save, offline maps and cached map images.
- App settings and details needed to reconnect to your radio.
- Remote admin passwords you choose to remember. These use storage backed by Android Keystore.

Android automatic backup and device transfer are disabled for the app. The message database is not separately encrypted by Meshbase, so protect your phone with a screen lock.

## Data sent over the mesh

Messages, adverts and requests go to your radio, which transmits them to other people's devices. An advert can include your node name, public key and, if you enable it, a location. Other nodes may receive, relay, log or republish radio traffic. Anyone with a channel's key can read its messages.

The developer does not operate the mesh and cannot retrieve or delete what you transmit.

## Data sent over the internet

| When you… | What is contacted |
| --- | --- |
| View the online map | [OpenStreetMap](https://osmfoundation.org/wiki/Privacy_Policy) tile servers |
| Download an area for offline use | [OpenFreeMap](https://openfreemap.org/privacy/) |
| Download a map from a link you enter | The server in that link |
| Connect to a radio by TCP | The address you enter. Meshbase does not add encryption to this connection |
| Open help or a web link | The website, in your browser |

Map providers receive your IP address, an identifier for the Meshbase app and the map areas requested. Those areas can suggest where you are or what you are looking at. Each provider handles this data under its own policy.

## Permissions

| Permission | Why it is used |
| --- | --- |
| Bluetooth | Find and connect to your radio |
| Location | Show your position, set a radio location, share a position, and record trails or coverage. Older Android versions also need it for Bluetooth scanning |
| Camera | Scan QR codes. Meshbase does not save the camera images |
| Notifications | Show messages, alerts and connection status |

Meshbase does not request background location access. Trail and coverage recording stops when you leave the app. You can refuse or revoke any permission in Android settings, and the features that need it will be unavailable.

## Google components

QR scanning uses Google ML Kit. Codes are read on your phone. Google says its ML Kit software collects device and app information, performance metrics and other data for diagnostics and usage analytics, encrypted in transit. See [Google's ML Kit disclosure](https://developers.google.com/ml-kit/android-data-disclosure).

On phones with Google Play services, Android location requests may be handled by Google's location service. [Google's privacy policy](https://policies.google.com/privacy) applies to both.

## Files you share

Backups, telemetry exports, trails, QR codes and similar files go only where you choose to save or share them. [Backups](/settings/backups/) are encrypted with your passphrase. Other exports may be readable by anyone who has the file and can contain precise locations or keys.

## Keeping and deleting data

Data stays on your phone until you delete it, a history limit you can set removes it, or you uninstall Meshbase. You can clear message and telemetry history in the app. Clearing the app's storage in Android settings or uninstalling removes its private data from the phone.

This does not remove data held on your radio, files you exported or anything already received by others. Because the developer does not hold your app data, there is no copy for the developer to access or delete.

## This website

This website has no advertising. It is hosted on Cloudflare, which processes visitor data such as IP addresses to deliver and protect the site under [Cloudflare's privacy policy](https://www.cloudflare.com/privacypolicy/). Downloads and issue reports on GitHub are covered by [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

## Children

Meshbase is a general-purpose radio tool and is not directed at children. The developer does not knowingly collect children's personal data.

## Changes and contact

Changes will be posted on this page with a new effective date. The [page history](https://github.com/driftywinds/meshbase/commits/main/manual/src/content/docs/reference/privacy.md) is public.

For privacy questions, [open an issue on GitHub](https://github.com/driftywinds/meshbase/issues). Issues are public, so leave out private messages, keys and locations.
