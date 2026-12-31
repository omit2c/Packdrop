# Welcome window

A sibling of Glider's welcome window: the same dotted night, but Packdrop's own story. Glider's files circle into the icon. Here, apps **drop into a tray**, and the last one lands as the app tile of Packdrop's icon.

## Who sees it

- It opens by itself, in place of the empty project window, on the first start. Not if a project file was opened or windows were restored.
- Every way out counts as finished: choosing an app, opening a project, "Start Empty" and closing the window. Quitting before that does not.
- **Help → Welcome to Packdrop** shows it again at any time, with the animation.
- On the first start of an installed version, Packdrop asks whether to eject the disk image it came from and move it to the Trash. Here, this waits until the animation has ended. Without the welcome window, it comes with the first project window.

## The window

1000 × 620 points, fixed, no title, always dark, with the usual close button. The ground is a teal night: `#041214` at the edges, up to `#0B2A2E` behind the icon. Accent `#2CC4C6`, second ink the pale mint of the icon `#C9F2EC`, quiet text `#A3C4C4`, surfaces `#0F2A2D`. Never orange, that is Glider.

Bottom bar on every page: a round back button (not on the first page), the progress as short dashes with the current one longer and in the accent, and on the right the button to go on with a ⏎ hint. Return goes on, or chooses an app on the last page. ⌘[ goes back. On pages 2 and 3 the text is on the left (320 points), the content on the right, and a still, faint field of dots lies at the lower edge.

No label above a headline, no gradient text, no glow for decoration.

## 1. Welcome

About five seconds. Everything is drawn on a coarse grid (one cell is 2 points) and reduced with an ordered 8 × 8 Bayer threshold, so shading turns into dots. The picture is a function of time and has no state.

| Seconds | What happens |
| --- | --- |
| 0 – 0.7 | Dark. Dots of teal light rise from the lower edge like a horizon. |
| 0.3 – 2.6 | The rain. App tiles, folders and little Finder windows fall from above in three depths, tumbling a little and getting faster. The closest are up to 240 points large and rush past, the farthest are small and dim. Most are mint, about one in eight is in the accent. |
| 1.3 – 3.2 | The tray. Packdrop's tray, much larger than in the icon, rises from below. The fall narrows into a stream that ends in it: things pass in front of its back wall and vanish behind its front. It dips a little under them. |
| 3.1 – 3.5 | The last one. A white app tile with the arrow drops in and sticks out, just like in the icon. The tray squashes and springs back, and a flat ring of dots runs outward. |
| 3.4 – 4.4 | The icon. Tray and tile shrink to where they are in the icon, the icon's ground forms around them out of dots, and all of it resolves into the real, sharp icon. |
| 4.2 – 5 | Headline, sentence and bottom bar appear. |

After that a few small things keep sinking slowly far behind the icon, dim. This stops while the window is not visible.

A click, Return, Space or Escape during the animation jumps to the end. With Reduce Motion nothing falls: a still picture with the icon, which fades in. VoiceOver only hears the text.

- Headline: "From app to disk image."
- Sentence: "Packdrop turns a finished Mac app into a disk image that looks good in Finder."
- Button: "Get Started"

## 2. What it does

Headline: "The preview shows what Finder will show". Text: "Packdrop writes the window layout itself. It works on a copy, and never changes your app."

On the right five tiles in two columns with different heights, all visible without scrolling. Each shows a small working picture of the thing, made of real interface parts, and a short title. It plays once when the page appears, one after the other, and again when the pointer rests on it.

- **Arrange it by hand**: a small Finder window in which app and folder move into place, with a guide line, then the arrow
- **Any background**: the same small window goes from a color to Finder's own to a picture
- **The next version in one click**: `Glider-1.2.dmg` becomes `Glider-1.3.dmg`, the settings stay
- **Signed for you**: a certificate is chosen, then a seal with a check mark
- **Also for scripts**: `packdrop build Glider.packdrop` is typed, then the path of the finished image

## 3. The first image

Headline: "Which app do you want to pack?". Text: "Packdrop fills in the name and the version. Nothing is written until you click Create."

On the right a large drop zone with the dotted tray, "Drop an app here" and a "Choose App…" button. While an app is over it, its border and tray light up. Something that is not an app is refused with the usual message, and the page stays. Below it a quieter row: "Open a Project…". At the bottom right: "Start Empty".

An app opens a new project window with this app in it, exactly as if it had been dropped there.
