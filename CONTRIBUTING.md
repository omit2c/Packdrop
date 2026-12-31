# Contributing

Problems, ideas, translations and code are welcome. For a problem or an idea, [open an issue](https://github.com/omit2c/Packdrop/issues/new/choose). Please report security problems [privately](SECURITY.md).

Before you start on a larger change, open an issue and ask. [PRODUCT.md](PRODUCT.md) says what Packdrop is for and what it leaves out, and [DESIGN.md](DESIGN.md) how it should look.

## A pull request

1. Build the app and run the tests as described in the [README](README.md#build). You need no certificate and no paid developer account.
2. Keep it to one topic, and say what changes for the user.
3. GitHub builds the app and runs the tests as well.

Your contribution is under the [MIT license](LICENSE) like the rest. Please follow the [code of conduct](CODE_OF_CONDUCT.md).

## Rules

Code, comments, commit messages and documentation are in English.

- Never change the original app. Work on a copy in a temporary folder, and eject and clean up afterwards, also after an error.
- Never eject a disk that Packdrop did not mount, and never replace an image without asking. The only exception is the image Packdrop itself was installed from, and only after asking.
- Start other programs with a list of arguments, never through a shell.
- Never store passwords. Keep team IDs out of project files and logs.
- Packdrop uses only what ships with macOS, and Sparkle for updates of the app. Please open an issue before adding a dependency.
- Add a test where there is behavior to test. Tests use temporary folders and need no certificate.
- Commit no team IDs, certificate names or home folder paths. Put your signing settings in `Config/Local.xcconfig`, which Git ignores.

## Where things are

- `PackdropKit/Sources/PackdropKit` does the work: the project file, the Finder layout, packing and signing.
- `PackdropKit/Sources/packdrop` is the command line tool.
- `App` contains the views and texts, and `SKILL.md`, which teaches AI agents to use the tool. If you change the tool or the project file, change it, too.
- [docs/finder.md](docs/finder.md) has what was measured in Finder. The preview and the image both depend on it. If you change the layout, open the finished image in Finder and compare.
- [docs/onboarding.md](docs/onboarding.md) describes the welcome window.

The app is in English and German. If you add or change a text, translate it in `App/Localizable.xcstrings`, too. German says "du". To see the app in German, start it with `-AppleLanguages "(de)"`. More languages are welcome.

How a release is made: [docs/releasing.md](docs/releasing.md)
