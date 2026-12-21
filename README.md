<p align="center">
  <img src="docs/images/knife.png" width="96" height="96" alt="">
</p>

<h1 align="center">Knife</h1>

<p align="center">A native macOS 27 menu bar app for reclaiming window space and hiding one persistent icon.</p>

<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#icon-access">Icon access</a> ·
  <a href="#development">Development</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" width="532" alt="Knife Settings with Dock repair enabled and the other two switches off">
  </picture>
</p>

| Setting | What it does |
| --- | --- |
| **Fix the Dock gap** | Restores full window height when Mission Control leaves space for an automatically hidden Dock at the bottom of the screen. |
| **Hide the protection icon** | Hides the System & App Protection Override menu bar item. App permissions stay the same. |
| **Open at Login** | Starts Knife in the menu bar with your chosen settings when you sign in. |

## Get started

**[Download Knife for Apple silicon](https://github.com/dongmin-dev/knife/releases/latest/download/Knife.zip)** · [Release notes and checksums](https://github.com/dongmin-dev/knife/releases/latest)

Knife requires **macOS 27**. The download is ad hoc signed and hasn’t been notarized by Apple. If macOS blocks it, you can build Knife locally.

<details>
<summary>Build from source with Xcode 27</summary>

Knife has no third-party dependencies.

```sh
git clone https://github.com/dongmin-dev/knife.git
cd knife
xcodebuild -scheme Knife -configuration Release -destination 'platform=macOS' -derivedDataPath .build build
open -R .build/Build/Products/Release/Knife.app
```

</details>

1. Unzip the download or locate your local build in Finder. Drag **Knife** to **Applications** and open it.
2. Click the Knife menu bar icon and turn on either fix. All three settings start off.
3. Choose **Settings…** to enable **Open at Login** or see the last successful Dock repair.

Closing Settings keeps Knife running in the menu bar. Its Dock icon appears while Settings is open and may appear briefly during a repair.

## Icon access

The first time you turn on icon hiding, Knife opens a folder picker. Choose **Allow Access** for the preselected Control Center **Preferences** folder. You can cancel and use Dock repair independently.

Before removing Knife, turn off **Hide the protection icon** to restore the previous visibility settings. Disable **Open at Login**, then quit Knife. Quitting alone keeps your preferences.

> [!NOTE]
> Icon hiding uses an undocumented macOS 27 preference. The icon may briefly reappear after login or wake, and a macOS update may change how the preference works.

## Development

Open [Knife.xcodeproj](Knife.xcodeproj) and press <kbd>⌘</kbd> + <kbd>R</kbd>, or run the following from the repository root.

```sh
./script/build_and_run.sh --verify
xcodebuild test -scheme Knife -destination 'platform=macOS'
```

Tests use isolated preferences and simulated display and login states.
