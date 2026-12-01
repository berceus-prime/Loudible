<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Loudible app icon">
</p>

<h1 align="center">Loudible</h1>

<p align="center">
  Export the Audible audiobooks you own to plain M4B files, on your Mac.
</p>

<p align="center">
  <a href="https://github.com/berceus-prime/Loudible/releases/latest"><img src="https://img.shields.io/github/v/release/berceus-prime/Loudible?include_prereleases" alt="Latest release"></a>
  <a href="https://github.com/berceus-prime/Loudible/releases"><img src="https://img.shields.io/github/downloads/berceus-prime/Loudible/total" alt="Downloads"></a>
  <a href="https://github.com/berceus-prime/Loudible/actions/workflows/release.yml"><img src="https://github.com/berceus-prime/Loudible/actions/workflows/release.yml/badge.svg" alt="Release build"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue?logo=apple" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-lightgrey" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
</p>

A small native SwiftUI app that signs in to Audible, lists the audiobooks you bought, and exports
the selected ones to M4B files.

## Features

* **Lossless export.** The audio is not re-encoded; chapters, metadata, and cover art are kept.
* **Stays in sync with Finder.** Files you rename, move, or delete are picked up automatically.
* **Private by design.** Credentials live in the macOS Keychain; key material is stored with
  mode 0600 outside your Documents folder.
* **Small.** About 3.5 MB, with a minimal LGPL build of FFmpeg bundled.

## Install

Download `Loudible-<tag>-arm64.dmg` from the
[latest release](https://github.com/berceus-prime/Loudible/releases/latest), open it, and drag Loudible
to Applications. The release also includes `Loudible-<tag>-arm64.zip` if you prefer a ZIP.
Both contain the Developer ID signed, notarized app; the DMG is signed and notarized too.
Requires an Apple Silicon Mac with macOS 14 or later.

## Using the app

1. Choose a marketplace and click **Sign In**. Amazon's sign-in page opens in an embedded,
   non-persistent browser. If that page gives you trouble, open it in your web browser
   instead. After signing in, paste the address of the page you land on
   ( `…/ap/maplanding?…` ) into the sheet.
2. Your purchased library loads. Audible Plus catalog titles, podcasts, and series or podcast
   containers are hidden. Search for books.
3. **Download** keeps a book's encrypted Audible file (`Title [ASIN].aaxc`, or `.aax` for
   legacy titles) in `~/Documents/Loudible/` . **Export** turns it into
`Title [ASIN].m4b` in the same folder: the audio is not re-encoded; chapters, metadata, 
   and cover art are kept. Exporting a book that is not downloaded yet downloads it first and
   keeps the file. If a file with that name already exists, the new one gets a numbered
   suffix: `Title [ASIN] (2).m4b` .
4. Each book has a menu (the dots next to its title, or right-click) with Download, Cancel,
   Export to M4B, Show in Finder, Show Exported File in Finder, and Delete Download. Click covers
   to select several books; Download and Export buttons then appear in the toolbar and act on
   every selected book that offers them.
5. A badge on the cover shows the book's state: queued, downloading or exporting (a progress
   ring), or downloaded.

## Disclaimer

Loudible is for making personal copies of audiobooks you have bought. It is not affiliated with, 
endorsed by, or connected to Audible or Amazon. Respect the laws and terms that apply where you
live.

## Acknowledgements

* [Libation](https://github.com/rmcrackan/Libation) and the
  [ `audible` ](https://github.com/mkb79/Audible) Python package, whose work documents the Audible
  protocol this app follows.
* [Alamofire](https://github.com/Alamofire/Alamofire), which handles downloads and native resumption (MIT).
* [FFmpeg](https://ffmpeg.org), which does the decryption and remuxing (LGPL-2.1-or-later).

