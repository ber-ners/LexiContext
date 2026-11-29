# Maccy

This directory contains the buildable Maccy source from upstream commit
`e24f997` (Maccy 2.8.0). See the [original documentation](../README.upstream.md)
and [MIT license](LICENSE).

Open `Maccy.xcodeproj`, select the **Maccy** scheme and run it. For local Xcode
builds, select your development team if prompted. For an ad hoc signed command-line
build on this Mac, run the following from this directory.

```sh
xcodebuild -project Maccy.xcodeproj -scheme Maccy -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath ../.build/original-maccy \
  DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- build
```
