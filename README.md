# Endless Notebook

An iOS app with one endless page for typing, handwriting and photos. A **cut** closes the current note, keeps it in the archive, and starts a fresh page.

- Universal app for iPhone and iPad, iOS 17 or later
- Swift, SwiftUI and PencilKit; no third-party code in the app
- Distributed to testers through TestFlight

## Building locally

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so no `.xcodeproj` lives in git.

```sh
brew install xcodegen
xcodegen generate
open EndlessNotebook.xcodeproj
```

Requires Xcode 26 or later.

## Continuous integration and delivery

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `CI` | every pull request | Generates the project, builds, runs unit tests on an iPhone simulator |
| `TestFlight` | every push to `main` | Signs the Release build with fastlane and uploads it to TestFlight |

The TestFlight workflow needs these repository secrets and skips itself until they exist:

| Secret | Contents |
| --- | --- |
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `ASC_KEY_ID` | App Store Connect API key ID (Admin or App Manager role) |
| `ASC_ISSUER_ID` | App Store Connect API issuer ID |
| `ASC_KEY_P8` | Contents of the `.p8` API key file |
| `DIST_CERT_P12_BASE64` | Apple Distribution certificate with private key, `.p12`, base64-encoded |
| `DIST_CERT_PASSWORD` | Password of that `.p12` |

## Project layout

```
project.yml              XcodeGen project definition
EndlessNotebook/         App source
EndlessNotebookTests/    Unit tests
fastlane/                Signing and TestFlight upload
scripts/                 CI helpers and the icon generator
.github/workflows/       CI and TestFlight workflows
```
