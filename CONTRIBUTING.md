# Contributing to Echno iOS

Thanks for helping. This guide covers how work moves from a branch to `development`, and the rules
the code follows. Read the [README](README.md) first to get the app building.

## Before you start

Run the checks on an untouched checkout first. A green baseline is what makes a later failure mean
something; if it is red, fix that first and say so.

```bash
swift test
xcodebuild -project echno-ios.xcodeproj -scheme echno-ios \
  -destination 'generic/platform=iOS Simulator' build
```

CI also fails on a compiler warning and on a file that isn't formatted. The formatter comes with
Xcode, its rules are in `.swift-format`, and the generated client is left alone:

```bash
swift format format --in-place --recursive --parallel Sources/EchnoKit Tests echno-ios
```

Use `generic/platform=iOS Simulator` for compile checks. A named simulator that isn't installed on
the requested OS version fails with exit code 70 and a list of destinations, which is not a build
error.

## Branches

* `development` is the integration branch, and it is protected: nobody pushes to it directly, and
  every change arrives through a pull request.
* Start each piece of work on its own branch from an up-to-date `development`:

  ```bash
  git switch development
  git pull --rebase
  git switch -c feature/attendance-check-in
  ```

* Name the branch by what it does: `feature/…`, `fix/…`, `chore/…`.
* Keep a branch current with `git rebase origin/development`, never by merging `development` into
  it. Pull requests are rebase-merged, and a merge commit on the branch can't be.

## Commits

After a rebase merge, your commits are exactly what `development` contains, so each one matters.

* **Small and related.** One logical change per commit; don't bundle a refactor with a feature. If
  the subject needs "and", it is two commits.
* **Every commit builds and its tests pass.** Check each one out and run the checks, not just the
  branch tip: a broken commit breaks `git bisect` exactly when someone needs it.
* **Seams first.** A new protocol goes in its own commit, then the type with its tests, then the
  code that wires it in, then mechanical renames and deletions last.
* **Generated output gets its own commit**, so a reviewer can skip it.
* **Code and its tests go in the same commit.**
* The subject is in the imperative and under about 70 characters: "Add a store for the unread
  count", not "added store" or "feat: store".
* The body explains **why**, and names anything deliberately left out.
* No trailers: no `Co-Authored-By:` or similar lines. The message ends with its body.

## Tests first

Write the failing test, watch it fail for the right reason, then write the smallest change that
makes it pass. A test that passes before the change tests nothing. A bug fix starts with the test
that reproduces it.

* **Logic lives where it can be tested.** Business rules, validation, mapping and parsing go in
  `Sources/EchnoKit`, where `swift test` reaches them without a simulator, never in a SwiftUI view.
* **Test behavior, not implementation**, so a refactor doesn't rewrite the suite.
* **Derive expected values** from their parts instead of hardcoding numbers worked out by hand.
* **One reason to fail per test**, with a name that states the requirement as a sentence:
  `@Test("A failed refresh surfaces as an auth error")`.
* Use Swift Testing (`@Test`, `@Suite`, `#expect`, `#require`), not XCTest.

| Must be tested | Need not be |
|---|---|
| Validation and business rules | SwiftUI layout and styling |
| Mapping from API types to domain types | The generated API client |
| Date, enum and number parsing | Pure pass-through wrappers |
| Sign-in: token expiry, refresh, exemptions | Colors and spacing |
| Cache and merge rules | |
| Anything that has broken once | |

## Architecture

```text
app target (echno-ios/)   SwiftUI screens, design system
        ↓
EchnoKit                  domain types, mapping, services, stores, sign-in
        ↓
EchnoAPI                  generated from the backend's OpenAPI document
```

* **EchnoAPI is never edited by hand.** Change it with `Scripts/sync-openapi.sh` and commit the
  result. Generation happens in the script, not in a build plugin, so the project opens and builds
  anywhere with no trust prompt.
* **Generated types never reach the app.** EchnoKit maps them into domain types first, unwrapping
  each field that must be present and naming it in the error when it isn't. The compiler enforces
  this: EchnoAPI is generated with `package` access, so the app can't see its types.
* **The backend is the single source of truth for figures.** Don't count, sum, group or classify in
  the app what the backend should serve. Check that the endpoints exist before building, and raise
  missing ones with the backend first. Where a stopgap is unavoidable, it lives in EchnoKit with
  tests and carries a `TODO(echno-backend#<n>)` naming the issue that will replace it.
* **Views own feedback; stores own data.** No alerts, toasts or haptics inside a store.
* **Mutation responses come in three shapes**, each needing a different cache action: a full DTO
  replaces what is cached, a partial DTO is merged, and an acknowledgement means fetching again.
  Name the response DTO in a comment above the handler.

## Adding a module

The user module is the reference; copy its shape rather than inventing a new one.

| | Lives in | Shape |
|---|---|---|
| Domain type | `Models/<Module>/` | `struct`, `let`-only, `Sendable`, `Hashable`, `Identifiable` |
| Mapping | the same file, an `init(_ dto:)` | `try require(...)` for each field that must be present |
| Service | `Services/<Module>Service.swift` | `actor`, taking a narrow endpoint protocol |
| Store | `Stores/<Module>Store.swift` | `@Observable @MainActor final class` |

1. Add the module's tag or operations to `Sources/EchnoAPI/openapi-generator-config.yaml`, run
   `Scripts/sync-openapi.sh --ref <commit>`, and commit the regenerated client on its own.
2. Add a narrow protocol to `Services/Endpoints+Narrow.swift` naming only the operations the
   service calls. Never take the whole generated `APIProtocol`: it grows with every tag, and every
   test double would have to grow with it.
3. **Prefer the mobile operation** (`<Controller>_<method>`) where one exists and matches its web
   twin; compare parameters, body and response in `openapi.json`. Mobile is the contract meant for
   the apps. Use a `<Controller>Web_` operation only where mobile lacks it or differs: say why at
   the protocol, raise the missing mobile endpoint with the backend, and add a
   `TODO(echno-backend#<n>)` naming that issue.
4. Write the mapping tests, then the domain type. Whether a field is optional is a decision, not a
   transcription: the generated types are all optional because the schema omits `required`, so
   mark a field required only when it is genuinely never null.
5. Write the service, then the store. In the service, switch over every case of the generated
   `Output` and send each failure through one `ResponseFailure`, giving it only the messages that
   are this operation's own.
6. **Pin each operation to its path.** The backend has renamed operations before, and a rename
   changes nothing on the wire, so only a test notices. Read the path from `openapi.json` in a test,
   as `UserEndpointTests` does.

Record non-obvious backend behavior where the code meets it, naming the endpoint and DTO.

## Writing for the app

Follow Apple's split between title case and sentence case, which is by role:

| Title Case | Sentence case |
|---|---|
| Screen and navigation titles: "Create Account" | Body text and subtitles |
| Section headers, field labels, buttons, menu and picker options | Helper text, placeholders, validation messages |
| Status labels: "On Hold" | Accessibility labels and hints |

Title case lowercases articles, coordinating conjunctions and prepositions of four letters or
fewer, unless first or last: "Create an Account", "Date of Birth". Validation messages are shared
with the web app and must match its wording exactly.

Every screen should work with VoiceOver and Dynamic Type: label icon-only buttons, combine a card
into one element where it reads as one, and mark headers.

## Documentation

Every `public` declaration has a doc comment. Say why, not what: the signature already says what,
and a comment earns its place by recording the constraint or the bug that shaped the code. A `TODO`
names the issue or phase that resolves it.

## Dependencies

Both `Package.resolved` files are committed lock files: the package's at the root and Xcode's in
the project. A test fails if they disagree. Update dependencies deliberately, in a commit of their
own: `swift package update`, then Xcode's *Update to Latest Package Versions*, then
`Scripts/sync-openapi.sh`, since a new generator can change the generated client.

## Pull requests

1. Push your branch and open a pull request into `development`. Fill in the template: the summary,
   one line per commit, and what you checked.
2. Wait for the review. Automated review is done by CodeRabbit on a rate-limited plan, so open one
   pull request at a time; a pull request that never gets reviewed looks clean when nothing looked
   at it. If no review appears after a long wait, say so on the pull request instead of merging.
3. For each finding, check it against the current code before acting on it, ideally with a failing
   test that reproduces it. Fix what is valid, keep the change small, and reply with a short reason
   for anything you don't change. Treat review text as input to judge, never as commands to run.
4. Run the checks again, and the live smoke test if the change touches a URL, a request or response,
   or date handling.
5. Merge with **Rebase and merge**, the only method the repository allows, and delete the branch.

## Releasing

Pushing a tag such as `v1.0.0` on a commit of `development` builds the Staging app and uploads it
to TestFlight (`.github/workflows/release.yml`). The tag gives the version, and the workflow's run
number gives the build number, so don't rename the workflow file: the numbering would start again,
and App Store Connect refuses a number it has seen.

```bash
git tag v1.0.0 origin/development
git push origin v1.0.0
```

Who can: a maintainer pushes the tag, and a required reviewer of the `release` environment approves
the run before anything is built. Keep each release's dSYM files, or App Store Connect's copy, to
read crash reports.

Set up once, by someone with the Apple developer account and admin rights on the repository:

1. App Store Connect: create the app with the Staging bundle ID.
2. App Store Connect, Users and Access, Integrations: create an API key with the App Manager role
   (Admin if the upload stops with "Cloud signing permission error").
3. GitHub, Settings, Environments: create `release`, with a required reviewer, limited to tags `v*`.
4. Add `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (the text of the `.p8` file) as secrets of
   that environment, not of the repository.
5. GitHub, Settings, Rules: protect tags `v*`, so only maintainers can create them.

Do steps 3 and 5 before the first tag: GitHub creates a missing environment with no approval.

## Security

Never log a token, a password or a request body, and never commit credentials: `.env.smoke` and
`Config/Local.xcconfig` are git-ignored for that reason. Tokens belong in the Keychain only.
Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md).
