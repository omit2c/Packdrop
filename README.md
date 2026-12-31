<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/welcome.png">
  <img src="docs/images/welcome.gif" alt="Apps, folders and Finder windows fall into a tray, which becomes the Packdrop app icon">
</picture>

# Packdrop

Turns a finished Mac app into a good-looking disk image. For developers who distribute apps outside the App Store.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/app-dark.png">
  <img src="docs/images/app-light.png" alt="Packdrop with a preview of the Finder window for Glider on the left and the settings on the right">
</picture>

On the first launch, the welcome window lets you choose an app, open a project, or start empty. To see it again, choose **Help → Welcome to Packdrop**.

1. Drop a `.app` on the project window. Name, version and file name are filled in.
2. Drag the icons, choose a color or a picture, or leave everything as it is.
3. Click **Create**.

Save the project to keep the settings. For the next version, open it and click **Create** again.

## Install

You need macOS 15 or later. Packdrop was only used on a Mac with Apple silicon and macOS 27.3 so far. The download also contains a version for Intel Macs, which nobody has tried yet.

1. Download the disk image from the [latest release](https://github.com/omit2c/Packdrop/releases/latest) and open it.
2. Drag Packdrop onto the Applications folder next to it. Then open Packdrop from your Applications folder.
3. If the disk image is still open, Packdrop offers to eject it and move it to the Trash. For that, macOS may ask whether Packdrop may access the folder the image is in.

Packdrop is signed with a Developer ID and notarized by Apple. Its checksum is on the release page, and `shasum -a 256 Packdrop-0.1.3.dmg` shows the one of your download.

### Updates

Versions after 0.1.1 can update themselves. Packdrop asks before it looks for updates, and installs none without your click. To look right away, choose **Packdrop → Check for Updates…**. You can turn the daily check on and off in **Packdrop → Settings**.

GitHub then sees your IP address and the version of Packdrop. Packdrop sends nothing else about your Mac. A copy that you build yourself does not look for updates.

## Command line

Packdrop contains a command line tool that reads the same project file. Install it under **Packdrop → Settings → General**, which adds a link in `~/.local/bin`. Then:

```sh
packdrop init build/Glider.app              # writes Glider.packdrop
packdrop check Glider.packdrop              # finds problems without packing, prints JSON
packdrop preview Glider.packdrop            # saves the Finder window as a PNG without packing
packdrop build Glider.packdrop
packdrop build Glider.packdrop --unsigned --app build/Glider.app --output dist/Glider.dmg
packdrop build build/Glider.app             # without a project file
packdrop certificates                       # lists what can sign
```

`packdrop --help` lists all options. `build` and `preview` write only the path of the finished file to standard output. Without a second path, `preview` uses the temporary folder. `--dark` shows the window in dark mode. Without the app, for example in CI, build the tool with `swift build -c release --package-path PackdropKit --product packdrop`.

### AI agents

**Packdrop → Settings → AI Agents** installs a skill for Claude Code (`~/.claude/skills`) or Codex (`~/.agents/skills`). With it, the agent knows how to use the command line tool, and you can ask it to make a disk image of your app. It can look at the Finder window while it works on the design. The skill is one text file, [App/SKILL.md](App/SKILL.md). It works without the link in `~/.local/bin`. If a new version of Packdrop comes with a new skill, the settings offer to update it.

## Project file

JSON with paths relative to the file. Everything that is missing has a default:

```json
{
  "app" : "../build/Glider.app",
  "background" : { "picture" : "art/background.png" },
  "output" : "../dist/{name}-{version}.dmg",
  "signingIdentity" : "Developer ID Application: Jane Doe",
  "notaryProfile" : "my-profile"
}
```

`background` is `"automatic"`, `{ "color" : "#E3EEF0" }` or `{ "picture" : "…" }`. `volumeIcon` is a picture or `.icns` for the open image; without it, the app's icon is used. The other fields are `volumeName`, `window`, `iconSize`,
`textSize`, `appPosition`, `applicationsPosition`, `arrow` and `namePlates`.

For notarization, save your login once with `xcrun notarytool store-credentials my-profile`. Packdrop only uses its name.

## Build

Open `Packdrop.xcodeproj` in Xcode 27 or later. To sign, create `Config/Local.xcconfig`, see `Config/Base.xcconfig`.
Run the tests with `swift test --package-path PackdropKit`. They need no certificate.

How Finder reads a layout, with everything that was measured: [docs/finder.md](docs/finder.md)

## Contributing

Problems, ideas, translations and code are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems [privately](SECURITY.md).

## License

[MIT](LICENSE). Packdrop follows file formats that two other projects worked out, and updates itself with [Sparkle](https://sparkle-project.org), see [THIRD-PARTY.md](THIRD-PARTY.md).
