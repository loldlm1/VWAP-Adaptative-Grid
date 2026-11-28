# Issue tracker: GitHub

Issues and approved specs live in GitHub Issues for `loldlm1/VWAP-Adaptative-Grid`. Use gh CLI or an authorized GitHub connector targeting this repository explicitly.

- Read: `gh issue view <number> --repo loldlm1/VWAP-Adaptative-Grid --json number,title,body,labels,comments`.
- List: `gh issue list --repo loldlm1/VWAP-Adaptative-Grid --state open`.
- Create: `gh issue create --repo loldlm1/VWAP-Adaptative-Grid --title "..." --body-file <file>`.
- Edit/comment: use gh issue edit or gh issue comment with --repo and --body-file for multiline content.
- Labels: use gh issue edit with --add-label or --remove-label.
- Close: post a resolution comment, then close. Comment explicitly even when an issue is already closed.

Before first issue creation in a session verify `gh repo view --json nameWithOwner` (or connector identity). Never publish to the upstream skill repository. Publication requires applicable authorization. Use native sub-issues and blocking dependencies if supported; otherwise put `Part of #<parent>` and `Blocked by: #<number>` in child bodies and maintain the parent task list. Dependencies unlock only when integrated and required acceptance evidence passes, per the global execution contract. Preserve approved implementer model, reasoning effort and reason in each ticket.

When wayfinding is explicitly selected, use one map issue and linked children with the native wayfinding label conventions. Keep one authoritative record, link evidence rather than duplicate it, and do not expose private data.

## Pull requests as a triage surface

**PRs as a request surface: no.**
