---
name: packdrop
description: Pack a finished Mac app into a good-looking, optionally signed and notarized disk image (.dmg) with Packdrop. Use when the user wants to create, update, sign, notarize or restyle a DMG or installer image for a .app, or mentions Packdrop or a .packdrop file. Not for building the app itself, for .pkg installers or for the Mac App Store.
---

# Packdrop

Turns a finished `.app` into a disk image. The user can open the same project file in the Packdrop app and see the Finder window.

The tool is inside the app. Always call it with this path, in quotes:

```sh
"{tool}" --help
```

`packdrop` below stands for this path. If the file is missing, Packdrop was moved or deleted: ask the user to open Packdrop and update this skill under Settings > AI Agents.

## Steps

1. Find the finished app. Packdrop does not build it. For releases, use the exported app and not a debug build.
2. Look for a `.packdrop` file in the project. If there is one, use it. If not, create one in the repository, so the next version needs no decisions:

   ```sh
   packdrop init build/Glider.app Glider.packdrop --output "dist/{name}-{version}.dmg"
   ```

   For a one-off image without a project file, `packdrop build Glider.app` is enough.
3. Check it. This creates nothing. It prints the name, the version, the path of the image and whether that exists, the steps and the warnings as JSON:

   ```sh
   packdrop check Glider.packdrop
   ```

4. If the project is new or its look has changed, save the Finder window as a picture and look at it before you pack. Nothing is packed, and it takes less than a second:

   ```sh
   packdrop preview Glider.packdrop
   ```

   It prints the path of a PNG in the temporary folder. See "Changing the look" below.
5. Pack it. The path of the image is the only thing on standard output:

   ```sh
   packdrop build Glider.packdrop
   ```

   With notarization this can take several minutes, so allow for a long timeout or run it in the background.
6. Tell the user the path, and whether the image is signed and notarized.

## Rules

- `build` does not replace an image that already exists. Use `--overwrite` only if the user agrees, or if you created that image yourself in this session.
- Never ask for an Apple password or type one into a command. If there is no notarization profile, ask the user to run `xcrun notarytool store-credentials <name>` in their own terminal, and use only its name.
- Do not write team IDs into project files or messages.
- The folder of the image has to exist. Packdrop does not create it.

## Signing and notarizing

Without a certificate, the image is not signed. For an app that others download, sign and notarize it. `packdrop certificates` lists what can sign. Notarizing needs a "Developer ID Application" certificate, and the app itself must be signed with one as well.

```sh
packdrop build Glider.packdrop --identity "Developer ID Application: Jane Doe" --notary-profile my-profile
```

If two certificates have the same name, use the SHA-1 from the list. `--unsigned` ignores what the project says, for example in CI.

## Project file

JSON. Paths start at the folder of the file. Every field is optional. These are the defaults, except for `app`:

```json
{
  "app" : "build/Glider.app",
  "output" : "{name}-{version}.dmg",
  "volumeName" : "{name}",
  "window" : { "width" : 660, "height" : 400 },
  "iconSize" : 128,
  "textSize" : 13,
  "appPosition" : { "x" : 170, "y" : 176 },
  "applicationsPosition" : { "x" : 490, "y" : 176 },
  "background" : { "color" : "#E3EEF0" },
  "arrow" : true,
  "namePlates" : false
}
```

- `background`: `{ "color" : "#RRGGBB" }`, `{ "picture" : "art/background.png" }` or `"automatic"` for Finder's own, which follows light and dark mode and shows no arrow.
- `window` is the visible part without the title bar, 320 to 1600 wide and 240 to 1000 high. A picture fits best with the same proportions and twice the size in pixels.
- `iconSize` is 32 to 256, `textSize` 10 to 16. Positions are the centers of the icons, from the top left.
- `namePlates` puts light plates behind the names. Finder writes names in black on colors and pictures, so dark backgrounds need them.
- `volumeIcon`: a picture or `.icns` for the open image. Without it, the app's icon is used.
- `signingIdentity` and `notaryProfile`: the names from above, to sign every time without options.

### Changing the look

Edit the project file, run `packdrop preview`, look at the picture, repeat. The picture is what the app shows and what Finder will show: two pixels per point, with the title bar in the top 64 pixels. So a position `x`, `y` in the project file is at the pixel `2x`, `2y + 64`.

Check that the names are readable, that nothing important in the background lies below the icons or names, and that the icons line up with it. With the background `"automatic"`, also look at `--dark`. Give a path as the second argument to keep the picture, for example to show it to the user: `packdrop preview Glider.packdrop preview.png`.

Keep `{name}` and `{version}` in `output`, so every version gets its own file.

## When it fails

The last line on standard error says in plain words what is wrong. What the tools said is above it. Exit codes: 0 done, 1 failed, 2 wrong arguments, 130 cancelled. After an error or a cancellation nothing stays behind, so you can simply try again.
