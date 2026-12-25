# Wait Family for iPhone

A native SwiftUI app for the family cookbook. It reads recipes from https://thewaitfamily.com and needs iOS 26 or later.

- `WaitFamily/Core`: recipes, search, scaling and the API, with no UI code
- `WaitFamily/Design`: colors, fonts and shared controls, matching `client/src/index.css`
- `WaitFamily/Views`: the screens
- `WaitFamilyTests`: unit tests, which don't use the network
- `WaitFamilyUITests`: a walk through the screens against the live site. It only reads.

Files added to these folders join the project automatically.

## Build and test

```sh
xcodebuild test -project ios/WaitFamily.xcodeproj -scheme WaitFamily \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath /tmp/wait-family-build
```

If `xcodebuild` says it requires Xcode, put
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front of the command.
Delete the build folder afterwards.
