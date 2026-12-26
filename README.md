# Echno iOS

The native iOS app for Echno, the construction management platform. It is a Swift and SwiftUI
client for the [Echno backend](https://github.com/tornotron/echno-backend): the backend owns the
data and the business rules, and the app signs people in, calls its REST API and shows the results.
Its look and behavior follow [Echno Android](https://github.com/tornotron/echno-android), so the two
apps feel like one product.

## Status

Early development. What works today:

* **Sign in** with Keycloak (authorization code flow with PKCE) in the system browser sheet. Tokens
  live in the Keychain and are refreshed when they expire.
* **Create an account**, with the same validation rules and messages as the web app.
* **Choose an organization** when the user belongs to more than one, and switch later.
* **Home:** project, active, worksite, city and workforce figures and average progress for all
  projects, one project or one worksite; the projects under way; open and blocked issues; and what
  waits on the user's approval or is about to expire.
* **Projects:** the organization's projects, page by page, with search and status filters.
* **Notifications:** your inbox (leave requests and approvals, low stock, document reversals), all
  or only unread, with mark as read and mark all read. Home's bell shows when something is unread.
* **Inspections:** find an inspection or create one, answer its checklist with photos and
  measurements, and submit it. Raise non-conformance reports (NCRs) and take them through to
  closing. Download the inspection report and the punch list as PDF.
* **Profile:** the signed-in user's details and the organization they work in.

Scan and the other modules in the Menu show a "Coming soon" screen until they are built.

## Tech stack

| Area | Choice |
|---|---|
| Language | Swift 6, strict concurrency, main actor by default in the app |
| UI | SwiftUI, Observation |
| Minimum iOS | iOS 18 |
| Networking | [Swift OpenAPI Generator](https://github.com/apple/swift-openapi-generator), URLSession transport |
| Sign-in | `ASWebAuthenticationSession`, PKCE, tokens in the Keychain |
| Tests | [Swift Testing](https://developer.apple.com/xcode/swift-testing/), run with `swift test` |
| Dependencies | Swift Package Manager, both lock files committed |

## Getting started

### Prerequisites

* Xcode 27.0, the version CI uses.
* An iOS 18 or newer simulator, or an iPhone.

There is nothing else to install and nothing to trust on first open: the API client is generated
ahead of time and committed, so no build plugin runs.

### Build and run

```bash
git clone https://github.com/tornotron/echno-ios.git
cd echno-ios
open echno-ios.xcodeproj           # then choose a simulator and press Run
```

From the command line:

```bash
swift test                         # the EchnoKit test suite, no simulator needed
xcodebuild -project echno-ios.xcodeproj -scheme echno-ios \
  -destination 'generic/platform=iOS Simulator' build
```

### Environments

Each build configuration points at one environment. The values come from the `ECHNO_*` build
settings in [`Config/`](Config); there are no defaults in code, and a missing value stops the app at
launch, naming the setting.

| Configuration | Environment | Used by |
|---|---|---|
| Debug | Staging, or your `Config/Local.xcconfig` | Run, previews |
| Staging | Staging, optimized | Archive (TestFlight), Profile |
| Release | Production: an `.invalid` placeholder until production exists | Nothing yet |

`backend.echno.in` and `auth.echno.in` are the staging deployment. Builds other than Release show
their environment in the sign-in footer.

To point Debug builds at a backend on your Mac, copy
[`Config/Local.xcconfig.example`](Config/Local.xcconfig.example) to `Config/Local.xcconfig`
(git-ignored) and edit it. The file explains the details.

### Signing in

The app signs in through the `echno-ios-client` client in Keycloak's `echno-realm`. It is a public
client using PKCE, with the redirect URI `com.tornotron.echno-ios://oauth/callback`. Staging already
has it; a local Keycloak needs the same client.

## The API client

`Sources/EchnoAPI` is generated from the backend's OpenAPI document and never edited by hand. To pick
up backend changes or add a module's operations:

```bash
Scripts/sync-openapi.sh --ref <echno-backend commit>   # fetches the document at that commit
Scripts/sync-openapi.sh --check                         # fails if the committed client is stale
```

The commit it was generated from is recorded in `Sources/EchnoAPI/openapi.source`, and CI checks
that the committed client matches it.

## Checks

CI runs these on every pull request that changes the app or its tests:

```bash
swift format lint --strict --recursive --parallel Sources/EchnoKit Tests echno-ios
swift test
xcodebuild -project echno-ios.xcodeproj -scheme echno-ios \
  -destination 'generic/platform=iOS Simulator' build
Scripts/sync-openapi.sh --check
```

`swift test` never touches the network. A separate live suite checks the app against a real backend;
run it before merging a change to a URL, a request or response, or date handling:

```bash
cp Scripts/smoke.env.example .env.smoke   # git-ignored; fill in one credential
Scripts/smoke.sh
```

## Project layout

```text
echno-ios/            the app: SwiftUI screens, the design system, app wiring
Sources/EchnoKit/     domain types, mapping, services, stores, sign-in; no UI
Sources/EchnoAPI/     the generated API client
Tests/EchnoKitTests/  the test suite
Config/               build settings for each environment
Scripts/              client generation, the live smoke test and checks
```

Dependencies point one way: the app uses EchnoKit, and EchnoKit uses EchnoAPI. Generated types
never reach the app: EchnoKit maps them into domain types first, which is where missing or
malformed data is caught. [CONTRIBUTING.md](CONTRIBUTING.md) explains the layers and how to add a
module.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) for the branch and commit rules, the checks and the review
process. [CHANGELOG.md](CHANGELOG.md) lists what people will notice in the next version. Report
security issues as described in [SECURITY.md](SECURITY.md), not in public issues.
