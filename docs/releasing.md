# Releasing Packdrop

Only the maintainer can do this. It needs an active membership in the Apple Developer Program, a Developer ID certificate in the keychain and `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`. Save the login for the notarization once with `xcrun notarytool store-credentials packdrop`. 0.1 was not notarized, every version since then is.

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`, and the version in the `shasum` command of the README. Push `main` and wait until GitHub has run the tests.
2. Build the app. The two settings at the end remove the paths of your home folder from it.

   ```sh
   xcodebuild -project Packdrop.xcodeproj -scheme Packdrop -configuration Release \
     -destination 'generic/platform=macOS' -derivedDataPath build \
     CODE_SIGN_IDENTITY="Developer ID Application" OTHER_CODE_SIGN_FLAGS=--timestamp \
     CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
     DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES build
   ```

3. Pack and notarize it with Packdrop. `security find-identity -v -p codesigning` shows the SHA-1 of the certificate.

   ```sh
   swift run --package-path PackdropKit packdrop build Packdrop.packdrop --identity <SHA-1> --notary-profile packdrop
   ```

   If Apple answers that an agreement is missing or has expired, accept it at [developer.apple.com/account](https://developer.apple.com/account).
4. Check that `spctl -a -vv -t open --context context:primary-signature build/Packdrop-<version>.dmg` says `source=Notarized Developer ID`. Open the image, start the app from it, and check that `grep -ra "$HOME"` finds nothing in the app.
5. Write the checksum with `cd build && shasum -a 256 Packdrop-<version>.dmg > Packdrop-<version>.dmg.sha256`.
6. Copy the image with `cp Packdrop-<version>.dmg Packdrop.dmg`. The download button on [timoco.de/packdrop](https://timoco.de/packdrop) always gets the file with this name from the latest release, and leads nowhere without it.
7. Create a draft release `v<version>` on GitHub with all three files and the checksum in the notes. Publish it when everything is right, and try the [direct download](https://github.com/omit2c/Packdrop/releases/latest/download/Packdrop.dmg).
