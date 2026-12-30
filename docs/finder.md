# What Finder does with a disk image

Measured on macOS 27.3 with windows captured from the screen. Not checked on macOS 15 and 26.

## Why Packdrop writes .DS_Store itself

- It needs no permission, opens no windows and does not depend on the developer's Finder settings.
- When Finder writes the file, it stores the path of the draft image on the developer's Mac: in the alias of the
  background (tag 20) and in a bookmark next to it (`pBBk`). Packdrop's file has neither.
- `ds_store`, `mac_alias` and `dmgbuild` do the same and are MIT. See `THIRD-PARTY.md`.

## Facts

| What | Result |
|---|---|
| Position (`Iloc`) | Center of the icon, from the top left of the content |
| File names in the records | Decomposed like on HFS+ (`ü` is `u` and `¨`). Otherwise Finder ignores the position |
| `WindowBounds` | From the bottom left of the screen. The height includes the title bar, 32 pt on macOS 27 |
| Background color | Generic RGB, not sRGB |
| Color of names | Black on every color and picture, also in dark mode. White only on Finder's own background in dark mode |
| Baseline of names | `icon × 9/16 + 3.3 + 0.967 × text` below the center of the icon, within 1 pt |
| Width of names | About `max(icon + 16, 40 + 10.8 × text)`, two lines at most |
| `ShowTabView` | Must be false in the file. People who show the tab bar in all Finder windows see it anyway, and lose 36 pt at the bottom |
| Same volume name mounted twice | The alias finds the background on the first disk |
| `ditto` on a full disk | Prints an error but ends with status 0 |
| `hdiutil` on a full disk | Says so in the language of the Mac. Only `-verbose` adds the error number (28) |
| Images mounted and ejected in quick succession | Finder sometimes (1 of 14) opens a list view instead. This also happens with layouts Finder wrote itself |
| `background picture` in AppleScript | Fails with an error, also for Finder's own layouts. It says nothing about the picture |
| Icon of the open image | `.VolumeIcon.icns` plus the "has custom icon" bit (`0x0400`) in the Finder info of the top folder. Shown on the disk and in the title bar |
| Icon in the sidebar | Finder extensions (Finder Sync) that watch all disks put their app's icon there, whatever the image says. Seen with Vorssaint 3.4.7 |
