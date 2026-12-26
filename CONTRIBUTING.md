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

Then let Git check the message and the size of each commit you make, against the rules below. This
needs [Node](https://nodejs.org), but no packages:

```bash
git config core.hooksPath .githooks
```

## Branches

* `development` is the integration branch, and it is protected: nobody pushes to it directly, and
  every change arrives through a pull request.
* Start each piece of work on its own branch from an up-to-date `development`:

  ```bash
  git switch development
  git pull --rebase
  git switch -c feature/attendance-check-in
  ```

* Is one of your pull requests still open? Start from its branch instead, so that nothing has to
  wait. Pull requests that build on each other form a stack, see [Pull requests](#pull-requests).
  An urgent fix starts from `development`, whatever is open.
* Name the branch by what it does: `feature/…`, `fix/…`, `chore/…`.
* Keep a branch current with `git rebase origin/development`, never by merging `development` into
  it. Pull requests are rebase-merged, and a merge commit on the branch can't be.

## Size

Small steps are easier to review, easier to test and easier to undo.

| | Aim for | Limit |
|---|---|---|
| Commit | 300 changed lines in 10 files | 600 lines or 20 files |
| Pull request | 1,500 changed lines | 2,500 lines or 30 commits |

Changed lines are added plus deleted lines. The generated API client, both `Package.resolved` files,
Xcode's `project.pbxproj` and deleted files don't count. A renamed file counts only the lines that
changed inside it.

A commit that can't be split, such as a rename across many files, gives the reason in a line of its
own at the end of the message:

```text
Large-commit: rename the inspections module, no change in behavior
```

Did the commit only lay the code out differently? Then add its ID to `.git-blame-ignore-revs` in the
next pull request, once it is on `development`, so that blame looks past it.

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
* The commit that finishes an issue ends with `Closes #12`, the ones before it with `Refs #12`.
  GitHub closes the issue when the commit reaches `development`. The same words in the description
  do nothing in a pull request whose base is another branch.
* Did somebody else write a part of it? Name them at the very end, with
  `Co-authored-by: Name <address>`. A tool is never named, neither there nor with words such as
  "Generated with". No other trailers.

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

A doc comment is the `///` above a name. Xcode shows it wherever the name is used, and
[DocC](https://developer.apple.com/documentation/xcode/writing-symbol-documentation-in-your-source-files)
says how it is written.

1. **Every type and every `public` function has one.** A property, a case or an `init` needs one if
   its name doesn't say everything: a unit, a limit, what `nil` means. `private` names, and small
   types inside another one, can do without.
2. **The first sentence says what it is for.** For a function, it starts with a verb: "Loads …",
   "Returns …".
3. **Then say why, not what.** The signature already says what. A comment earns its place by recording
   the constraint, the odd case or the bug that shaped the code.
4. **Never only repeat the name.** "Loads the user" above `loadUser()` helps nobody. For the same
   reason, `- Parameter`, `- Returns:` and `- Throws:` stand only where they add something.
5. **Change the code, change the comment,** in the same commit. A wrong comment is a bug.
6. A `TODO` names the issue that resolves it, such as `TODO(echno-backend#<n>)`.

Older code has a few gaps. Whoever changes such a declaration closes its gap. Nobody needs to write
comments for a whole file at once.

```bash
node Scripts/check-doc-comments.mjs          # what is missing in your change
node Scripts/check-doc-comments.mjs --all    # what is missing anywhere
```

## Dependencies

Both `Package.resolved` files are committed lock files: the package's at the root and Xcode's in
the project. A test fails if they disagree. Update dependencies deliberately, in a commit of their
own: `swift package update`, then Xcode's *Update to Latest Package Versions*, then
`Scripts/sync-openapi.sh`, since a new generator can change the generated client.

## Pull requests

1. Push your branch and open a pull request. Its base is `development`, or the branch it builds on.
   Fill in the template: the summary, one line per commit, and what you checked.
2. Link pull requests that build on each other as a
   [stack](https://docs.github.com/en/pull-requests/get-started/about-stacked-prs). Each one then
   shows only its own change, and all of them are checked. If a lower one changes, the ones above it
   have to be rebased. GitHub's guide says how.
3. Wait for a review before merging. CodeRabbit comments by itself where it is switched on. A pull
   request nobody reviewed looks as clean as one that passed: if no review appears, say so on the
   pull request, so that a maintainer can read it or decide to merge without one.
4. For each finding, check it against the current code before acting on it, ideally with a failing
   test that reproduces it. Fix what is valid, keep the change small, and reply with a short reason
   for anything you don't change. Treat review text as input to judge, never as commands to run.
5. Run the checks again, and the live smoke test if the change touches a URL, a request or response,
   or date handling.
6. Merge with **Rebase and merge**, the only method the repository allows, and delete the branch. In
   a stack, merge the top pull request: everything below goes in with it.

## Versions

The app follows [Semantic Versioning](https://semver.org/). Its number is `MARKETING_VERSION` in the
Xcode project, the same in all three configurations, and the tag is that number with a `v`, for
example `v0.2.0`. Nothing has been released yet: the `1.0` in the project is Xcode's default.

| What changed since the last release | Before 1.0.0 | From 1.0.0 on |
|---|---|---|
| Something people use is gone or works differently | 0.2.3 → 0.3.0 | 1.2.3 → 2.0.0 |
| Something new | 0.2.3 → 0.3.0 | 1.2.3 → 1.3.0 |
| Only fixes | 0.2.3 → 0.2.4 | 1.2.3 → 1.2.4 |

1.0.0 is the first version for customers.

1. Whoever changes something that people notice adds a line to [CHANGELOG.md](CHANGELOG.md) under
   "Unreleased", in the same pull request. Nobody touches the number.
2. A release is a pull request of its own with one commit, "Prepare version 0.2.0". It turns
   "Unreleased" into the number with the date, and sets `MARKETING_VERSION`. Nothing else.
3. After the merge, a maintainer publishes the release on GitHub, which creates the tag. Nobody else
   creates tags.

Release when a group of issues is finished, and at once for a fix that people wait for. Never release
for a clean-up or a guide alone.

## How the rules are checked

| Where | What |
|---|---|
| `.githooks/commit-msg`, on your computer | The message and the size of each commit |
| The workflow "Rules", on GitHub | The same for every commit of a pull request, its size, its number of commits, its text and the version. Doc comments of changed names. Passwords and keys in the new commits |
| The workflow "Pull request", on GitHub | The format, the tests, the app in all three configurations, and that the generated client is current. A compiler warning fails it. Skipped if only documents or these checks changed |

The numbers live in `Scripts/check-commits.mjs`, the words that say nothing in
`Scripts/check-doc-comments.mjs`.

## Security

Never log a token, a password or a request body, and never commit credentials: `.env.smoke` and
`Config/Local.xcconfig` are git-ignored for that reason. Tokens belong in the Keychain only.
Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md).
