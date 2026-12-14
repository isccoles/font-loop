<p align="center">
  <img src="Design/AppIcon-1024.png" width="160" alt="Font Loop icon">
</p>

<h1 align="center">Font Loop</h1>
<p align="center">Your fonts, on every Mac. Free and open source.</p>

<p align="center">
  <a href="https://github.com/isccoles/font-loop/releases/latest"><b>Download the latest version</b></a>
</p>

---

Font Loop lives in your menu bar and keeps the fonts installed on all your Macs in sync through iCloud Drive. Install a font on one Mac and it shows up on the others. Remove it everywhere with one click. It also fixes fonts whose weights install as separate families, so Gotham shows up as one Gotham in Illustrator instead of seven.

## Install

1. Download the `.dmg` from the [latest release](https://github.com/isccoles/font-loop/releases/latest).
2. Open it and drag **Font Loop** into Applications.
3. Open Font Loop. macOS blocks it the first time because it isn't signed with a paid Apple Developer ID. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**, then enter your password.

Or remove the block in Terminal:

```bash
xattr -dr com.apple.quarantine "/Applications/Font Loop.app"
```

You only need to do this once per Mac.

Install Font Loop on **every Mac** you want your fonts on, each signed into the **same iCloud account** with iCloud Drive turned on. Start with the Mac that has your full font collection.

## Features

**Sync through iCloud Drive.** Fonts in your user Fonts folder are copied to `iCloud Drive/Font Loop` and installed on every Mac running Font Loop with the same iCloud account. You can pick another synced folder (Dropbox, Google Drive) in Settings.

**Family Fixer.** Finds families that installed as separate fonts (Gotham Bold, Gotham Light and so on) and rewrites their names so they group as one family with proper weights. PostScript names are never changed, so documents that already use the fonts keep working. Originals are backed up and every fix can be undone.

**Live preview.** Type your own text and see it in every font at any size, switch between weights, and filter by Sans, Serif, Script, Display or Mono.

**Duplicate cleanup.** Finds the same font installed more than once, recommends the newest version with the most glyphs, and removes the rest.

**Remove fonts.** Remove fonts from this Mac only or from all your Macs. Removed fonts can be restored for 30 days.

**Menu bar first.** Sync status, recent activity and a drop zone for installing fonts everywhere, all from the menu bar. Light and dark themes follow your Mac or can be set by hand.

## Requirements

* macOS 14 Sonoma or later
* iCloud Drive turned on (or another folder that syncs between your Macs)

## How sync works

```
iCloud Drive/Font Loop/
├── Fonts/        the shared library, one copy of every synced font file
├── Removed/      one small file per font removed from all Macs
└── Devices/      one check in file per Mac, used for the Your Macs list
```

* Font Loop has no account of its own. It uses whichever Apple Account each Mac is signed into for iCloud Drive, so every Mac on the same account shares one library.
* Each Mac installs fonts by copying them into `~/Library/Fonts`, the same place Font Book installs to, so every app sees them, including Adobe apps.
* Font Loop only touches fonts it installed or that you installed for your user account. System fonts and `/Library/Fonts` are never synced.
* Each Mac remembers which fonts it manages in `~/Library/Application Support/Font Loop/state.json`. That's how it tells a font you removed on purpose from one that was never synced.
* Removing a font from **this Mac only** keeps it in the library and on your other Macs. Removing it from **all Macs** moves it out of the library, and every other Mac removes it on its next sync.
* Font Loop syncs whenever a font changes and at least once a minute.

## Licensing your fonts

Font Loop copies font files between your own Macs. Many commercial font licenses limit how many computers a font can be installed on. Only sync fonts your license allows on each of your Macs.

## Known limitations

* Font collections (`.ttc`) sync and preview, but Family Fixer can't edit them yet.
* Removing fonts from `/Library/Fonts` needs an administrator. Font Loop tells you when to remove one in Finder.
* Adobe Fonts are managed by Creative Cloud and aren't part of Font Loop.
* A font that changes on two Macs at the same moment keeps the most recently modified copy.

## Build from source

You need Xcode 16 or later.

1. Clone the repo.
2. Open `FontLoop.xcodeproj`.
3. Choose **My Mac** as the run destination and press **⌘R**.

The project signs the app to run locally, so no Apple Developer account is needed, and apps you build yourself don't show the Gatekeeper warning.

## Releases

GitHub builds Font Loop automatically on a Mac runner (`.github/workflows/build.yml`):

* Every push to `main` builds the app. The DMG and zip are kept on the workflow run's page under **Artifacts**.
* To publish a new release, change the number in the `VERSION` file (for example to `0.1.1`) and push to `main`. The build tags it `v0.1.1` and publishes the release with the DMG and zip.

## Project layout

```
FontLoop/
├── App/            app entry point and shared state
├── Fonts/          scanning, the sfnt reader and writer, Family Fixer, duplicate finder
├── Sync/           the sync engine, folder watching, Recently Removed
├── Views/          SwiftUI screens, theme and components
└── Assets.xcassets app icon and accent color
Design/             logo SVGs, Icon Composer layers, 1024 px icon
```

## Liquid Glass app icon

The project ships a standard app icon that works on every supported macOS version. To make a layered Liquid Glass icon for macOS 26:

1. Open Apple's **Icon Composer** and drop in `Design/IconComposer/IconComposer-Background-1024.svg` and `IconComposer-Foreground-1024.svg` as two layers.
2. Save it as `AppIcon.icon` inside the `FontLoop` folder.
3. Delete `Assets.xcassets/AppIcon.appiconset` so the two icons don't conflict.

## License

MIT. See [LICENSE](LICENSE).
