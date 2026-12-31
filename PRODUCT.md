# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Stack
SwiftUI, Swift 6, macOS 15 or later. Sparkle for updates of the app is the only third-party package.

## Users
Developers who distribute finished Mac apps outside the App Store. They pack a new version every few weeks, on their Mac or in CI.

## Product Purpose
Turns a finished .app into a good-looking, signed and notarized disk image. The next version takes one click.

## Positioning
The preview is measured against Finder. The layout is written without Finder, so there are no permissions, no flashing windows, and nothing about the developer's Mac ends up in the image.

## Capabilities and Constraints
Not in version 1: uploading, update feeds, license agreements, several apps in one image, building the app.
The original app is never changed. No image is replaced without asking. Passwords are never stored, and team IDs stay out of project files and logs.

## Product Principles
- The defaults are good enough to press Create right away.
- What the preview shows is what Finder shows.
- Errors say in plain words what happened. The full log is one click away.
- The app and the command line tool read the same file, do the same and show the same preview.

## Accessibility & Inclusion
Everything works with the keyboard and VoiceOver. Light and dark mode. English and German.
