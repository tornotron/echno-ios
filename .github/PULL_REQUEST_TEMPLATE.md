## Summary

<!-- What changes for the user or the code, and why. Name the issue. The last commit closes it ("Closes #12"): in a stack, GitHub ignores that line here. -->

## Commits

<!-- One line per commit, in order. Reviewers read the pull request commit by commit. -->

1.

## Screenshots

<!-- For UI changes: before and after, light and dark. Delete this section otherwise. -->

## Test plan

- [ ] Each commit builds and passes `swift test` on its own
- [ ] Branch tip: `swift test`, the simulator build, `Scripts/sync-openapi.sh --check`
- [ ] Live smoke test (`Scripts/smoke.sh`), if a URL, request, response or date handling changed
- [ ] Tried in the Simulator or on a device against: <!-- local / staging -->

## Checklist

- [ ] At most 1,500 changed lines (2,500 is the limit) and 30 commits
- [ ] Every commit has one purpose and works on its own
- [ ] The commit that finishes the issue ends with `Closes #…`, and no message names a co-author or a tool
- [ ] Tests written first, for every behavior change
- [ ] No generated types in the app target; new operations pinned to their paths
- [ ] Mobile operations used, or the web one explained with a `TODO(echno-backend#…)`
- [ ] No figures worked out in the app that the backend should serve, or a `TODO(echno-backend#…)` says why
- [ ] Works with VoiceOver and larger text (labels, headers, combined elements)
- [ ] Titles, labels and buttons in Title Case; body, helper text and messages in sentence case
- [ ] No secrets, tokens or personal data in code, logs or screenshots
- [ ] `CHANGELOG.md` has a line, if people will notice the change
- [ ] README or CONTRIBUTING.md updated if setup or conventions changed

## Notes for reviewers

<!-- Decisions worth a second look, backend changes this relies on, follow-ups. Delete if none. -->
