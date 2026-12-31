# Design

Packdrop is a sibling of Glider and uses the system's own controls wherever there is one.

- **Window:** preview in the center, settings in an inspector on the right, one prominent button: Create.
- **Accent:** deep teal, `#0C747E` in light mode and `#178A96` in dark mode. Only for the main button, selections, switches, guides and handles.
- **Buttons:** glass capsules on macOS 26 and later, bordered buttons before. Exactly one prominent button per window or sheet.
- **Inspector and settings:** grouped form. Short label, and an explanation in secondary text only where the label is not enough.
- **Settings window:** like Glider's and System Settings. Pages with colored symbols and a search on the left, back and forward next to the title. About is a page there, not a window of its own.
- **Preview:** drawn with the measured numbers in `docs/finder.md`. It has its own light and dark mode. `WindowPreview` in PackdropKit draws it for the app and for `packdrop preview`.
- **Icon:** `App/AppIcon.icon`, made for Icon Composer. An app drops into a tray.
- **Texts:** short sentences, no jargon where a plain word exists. German uses “du”.
