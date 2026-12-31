# Releasing Packdrop

Only the maintainer can do this. It needs an active membership in the Apple Developer Program, a Developer ID certificate in the keychain and `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY` in `Config/Local.xcconfig`, as shown in `Config/Base.xcconfig`. Save the login for the notarization once with `xcrun notarytool store-credentials packdrop`. 0.1 was not notarized, every version since then is.

Updates are signed with a key of their own, which is in the login keychain under the account `io.github.omit2c.Packdrop`. Keep a copy in a safe place that is not this Mac, for example a password manager. `generate_keys --account io.github.omit2c.Packdrop -x packdrop-update-key` writes it to a file, which you delete afterwards. If the key is lost, a new one works only as long as the Developer ID certificate stays the same, so never replace both in one release. Sparkle's tools are in `build/SourcePackages/artifacts/sparkle/Sparkle/bin` after a build.

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`, and the version in the `shasum` command of the README. Sparkle compares the second one, so it has to grow every time. Push `main` and wait until GitHub has run the tests.
2. Archive the app with the address of the update list, and export it. Without the address, this version never finds another update. Do not set `CODE_SIGN_IDENTITY` here, because it would also apply to the command line tool, which has no team. Xcode signs the tool when it copies it into the app. The export also signs the helpers inside Sparkle, which a plain build does not.

   ```sh
   xcodebuild -project Packdrop.xcodeproj -scheme Packdrop -destination 'generic/platform=macOS' \
     -derivedDataPath build -archivePath build/Packdrop.xcarchive \
     PACKDROP_FEED_URL=https://github.com/omit2c/Packdrop/releases/latest/download/appcast.xml archive
   xcodebuild -exportArchive -archivePath build/Packdrop.xcarchive -exportPath build/release \
     -exportOptionsPlist Config/ExportOptions.plist
   ```

   `codesign --verify --deep --strict build/release/Packdrop.app` must print nothing, and `plutil -extract SUFeedURL raw build/release/Packdrop.app/Contents/Info.plist` the address.

3. Pack and notarize it with Packdrop. `security find-identity -v -p codesigning` shows the SHA-1 of the certificate.

   ```sh
   swift run --package-path PackdropKit packdrop build Packdrop.packdrop \
     --app build/release/Packdrop.app --identity <SHA-1> --notary-profile packdrop
   ```

   If Apple answers that an agreement is missing or has expired, accept it at [developer.apple.com/account](https://developer.apple.com/account).
4. Check that `spctl -a -vv -t open --context context:primary-signature build/Packdrop-<version>.dmg` says `source=Notarized Developer ID`. Open the image, start the app from it, and check that `grep -ra "$HOME"` finds nothing in the app.
5. Write the checksum with `cd build && shasum -a 256 Packdrop-<version>.dmg > Packdrop-<version>.dmg.sha256`.
6. Copy the image with `cp Packdrop-<version>.dmg Packdrop.dmg`. The download button on [timoco.de/packdrop](https://timoco.de/packdrop) always gets the file with this name from the latest release, and leads nowhere without it.
7. Write the signed update list. Go back to the project folder and put `Packdrop-<version>.dmg` into an empty folder `build/updates`, together with the release notes under the same name, `Packdrop-<version>.md`. People read these notes in the update window.

   ```sh
   generate_appcast --account io.github.omit2c.Packdrop --embed-release-notes --maximum-deltas 0 \
     --download-url-prefix https://github.com/omit2c/Packdrop/releases/download/v<version>/ build/updates
   ```

8. Create a draft release `v<version>` on GitHub with both images, the checksum file and `appcast.xml`, and the checksum in the notes. Every release needs `appcast.xml`, because Packdrop reads the one of the latest release. Do not mark it as a pre-release, or Packdrop will not see it. Publish it when everything is right, and try the [direct download](https://github.com/omit2c/Packdrop/releases/latest/download/Packdrop.dmg).
9. Update a copy of the previous version before telling anybody. 0.1 and 0.1.1 cannot update themselves.
