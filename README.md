# Packdrop

Turns a finished Mac app into a good-looking disk image. For developers who distribute apps outside the App Store.

1. Drop a `.app` on the window. Name, version and file name are filled in.
2. Drag the icons, choose a color or a picture, or leave everything as it is.
3. Click **Create**.

Save the project to keep the settings. For the next version, open it and click **Create** again.

## Command line

The tool reads the same project file:

```sh
swift build -c release --package-path PackdropKit --product packdrop
packdrop build Glider.packdrop
packdrop build Glider.packdrop --unsigned --app build/Glider.app --output dist/Glider.dmg
```

`packdrop --help` lists all options. The path of the image is the only thing it writes to standard output.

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
