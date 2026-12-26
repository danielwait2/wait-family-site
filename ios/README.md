# Wait Family for iPhone

A native SwiftUI app for the family cookbook. It reads recipes, family stories and The Wait Room blog from https://thewaitfamily.com and needs iOS 26 or later.

- `WaitFamily/Core`: recipes, search, scaling, the meal plan, blog posts and the API, with no UI code
- `WaitFamily/Import`: reading recipes from web pages and photos. Reading text and Paprika or Mela files is in `Core`.
- `WaitFamily/Groceries`: adding ingredients to a list in Apple Reminders. Choosing what to call each item is in `Core`.
- `WaitFamily/Voice`: listening for spoken commands in cook mode, with Apple's on-device speech recognition. The commands
  themselves are in `Core/VoiceCommand.swift`. Audio must never be saved or leave the phone: the privacy page promises that.
- `WaitFamily/Timers`: the AlarmKit alarms that ring when a timer ends
- `WaitFamilyWidgets`: a running timer on the lock screen and in the Dynamic Island. AlarmKit needs this to ring reliably.
- `WaitFamilyShare`: the share sheet extension that reads a recipe from Safari. It leaves recipes in a folder shared with the app
  (`SharedInbox`), and the app moves them into Saved when it opens.
- `WaitFamilyShared`: code used by both the app and the widget
- `WaitFamily/Design`: colors, fonts and shared controls, matching `client/src/index.css`
- `WaitFamily/Views`: the screens
- `WaitFamilyTests`: unit tests, which don't use the network
- `WaitFamilyUITests`: walks through the screens against the live site. They only read.

Files added to these folders join the project automatically. The share extension also uses some files from `WaitFamily`,
listed under `membershipExceptions` in the project file: a file they start to need has to be added there.

## Build and test

```sh
xcodebuild test -project ios/WaitFamily.xcodeproj -scheme WaitFamily \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath /tmp/wait-family-build
```

If `xcodebuild` says it requires Xcode, put
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front of the command.
Delete the build folder afterwards.

In debug builds, setting `WAIT_FAMILY_OFFLINE` in the environment fails every web request, to check what works offline.
Setting `WAIT_FAMILY_FAKE_POSTS` answers "I made this" on the phone, so nothing is sent to the live site.
Any test that submits something must set it.
Speech recognition doesn't run in the simulator. Setting `WAIT_FAMILY_FAKE_SPEECH` to phrases separated by `|` makes
hands-free cook mode hear them instead, one every few seconds.

## TestFlight

`ios/testflight.sh check` makes a release build without signing it, to catch problems early.

`ios/testflight.sh upload` signs the build and sends it to TestFlight. It only runs on a Mac that has an App Store Connect
key with the Admin role, and needs `APPLE_TEAM_ID`, `ASC_KEY_ID` and `ASC_ISSUER_ID` in the environment. The key is read from
`~/.appstoreconnect/AuthKey_<key id>.p8`, or from `ASC_KEY_PATH`. Never commit the key.
Both commands delete their build output. Xcode picks the next build number at upload.

`WaitFamily/PrivacyInfo.xcprivacy` tells Apple what the app collects. Update it, and the privacy answers in
App Store Connect, whenever the app starts sending something new to the site.
