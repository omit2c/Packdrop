# Releasing Packdrop

Only the maintainer can do this. It needs a Developer ID certificate in the keychain and `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`. 0.1 was built with these settings, without the notarization, which has not been tried yet.

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`, and the version in the `shasum` command of the README. Push `main` and wait until GitHub has run the tests.
2. Build the app. The two settings at the end remove the paths of your home folder from it.

   ```sh
   xcodebuild -project Packdrop.xcodeproj -scheme Packdrop -configuration Release \
     -destination 'generic/platform=macOS' -derivedDataPath build \
     CODE_SIGN_IDENTITY="Developer ID Application" OTHER_CODE_SIGN_FLAGS=--timestamp \
     CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
     DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES build
   ```

3. Pack it with Packdrop. `security find-identity -v -p codesigning` shows the SHA-1 of the certificate.

   ```sh
   swift run --package-path PackdropKit packdrop build Packdrop.packdrop --identity <SHA-1>
   ```

   To notarize the image as well, add `--notary-profile <name>`. This needs an active membership in the Apple Developer Program. Then remove the steps about the blocked first start from the README and the release notes.
4. Open the image, start the app from it, and check that `grep -ra "$HOME"` finds nothing in the app.
5. Write the checksum with `cd build && shasum -a 256 Packdrop-<version>.dmg > Packdrop-<version>.dmg.sha256`.
6. Create a draft release `v<version>` on GitHub with both files and the checksum in the notes. Publish it when everything is right.
