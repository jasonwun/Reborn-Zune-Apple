# Issue tracker: GitHub

Issues and specs for this repo live as GitHub issues. Use the `gh` CLI for all operations.

## Conventions

- **Create an issue**: `gh issue create --title "..." --body "..."`. Use a heredoc for multi-line bodies.
- **Read an issue**: `gh issue view <number> --json number,title,body,labels,comments`.
- **List issues**: `gh issue list --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` with appropriate `--label` and `--state` filters.
- **Make an issue a sub-issue of a parent**: `gh issue create --parent <parent> ...`, or `gh issue edit <parent> --add-sub-issue <child>` afterwards (`gh` 2.94+). Older `gh`: `gh api --method POST repos/<owner>/<repo>/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>` (database id, as in **Blocking** below). Without sub-issues, put `Part of #<parent>` at the top of the child body.
- **Comment on an issue**: `gh issue comment <number> --body "..."`
- **Apply / remove labels**: `gh issue edit <number> --add-label "..."` / `--remove-label "..."`
- **Close**: `gh issue close <number> --comment "..."`

Infer the repo from `git remote -v`; `gh` does this automatically when run inside a clone.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

When set to `yes`, PRs run through the same labels and states as issues, using the `gh pr` equivalents:

- **Read a PR**: `gh pr view <number> --comments` and `gh pr diff <number>` for the diff.
- **List external PRs for triage**: `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- **Comment / label / close**: `gh pr comment`, `gh pr edit --add-label`/`--remove-label`, `gh pr close`.

GitHub shares one number space across issues and PRs, so a bare `#42` may be either: resolve with `gh pr view 42` and fall back to `gh issue view 42`.

## When a skill says "publish to the issue tracker"

Create a GitHub issue.

## When a skill says "fetch the relevant ticket"

Read it as in **Read an issue** above.

## Design to implementation

1. **Design owner** links the approved design revision and interactive sample.
   Name the observable outcome, excluded surfaces and unverified inputs. A
   design PR records intent. The engineering ticket owns the behavior.
2. **Engineering owner** uses `/grill-with-docs` to resolve scope, conflicting
   ADRs and test boundaries with the owner. Publish the agreed `/to-spec`
   GitHub issue. Use `/to-tickets` to propose independently usable slices,
   get the owner's agreement on the split and dependencies, then publish the
   children with acceptance criteria, parent and blocking edges. A tracking
   item may index these links. It cannot supply a missing GitHub issue.
3. **Before dispatch** read the parent, child and comments. Verify the child is
   open, belongs to that spec and covers the intended change. Run the
   [dependency check](#implementation-dependency-gate) and record its result
   with the links, agreed tests and design revision in the handoff. Resolve
   missing or ambiguous inputs before editing. Use `/implement` on the child
   with `/tdd` at the agreed boundaries. Preserve the focused failing output
   and the passing rerun. Split newly discovered independent work before
   expanding scope.
4. **Before merge** recheck dependencies and review the actual diff against
   both the ticket and [coding standards](../../CODING_STANDARDS.md).
   Record the base, head and separate Standards and Spec findings from
   `/code-review`. For UI changes, get design review on that revision.
   If the head moves, inspect the delta and repeat affected checks. Record
   why any earlier visual evidence still applies. A successful dependency
   check cannot attest to skill execution, scope or review.
5. **After merge** verify the merge commit's main run and any agreed
   installation checks. Use `/retro` to turn repeatable failures into checks
   and capture judgment calls in the relevant guide. Link the evidence and
   remaining limitations before declaring completion.

### Worked example

[The detail redesign](https://github.com/jasonwun/Reborn-Zune-Apple/pull/98)
cited two design PRs. The old dependency check accepted both without finding
an implementation ticket. For a Playlist change, follow the structure of
[the existing spec](https://github.com/jasonwun/Reborn-Zune-Apple/issues/17)
and [its Playlist child](https://github.com/jasonwun/Reborn-Zune-Apple/issues/23).
That child is closed. Use a new ticket for new behavior.

A small slice might restore the options button on the same duplicate Playlist
entry after returning from Artist. Specify how a fresh visit differs from
history navigation, and what happens when the entry disappears. Verify
Return opens that entry's menu exactly once and leaves playback unchanged.
Track Identity alone cannot distinguish two entries for the same track.
A separate gesture change needs its own acceptance criteria and a dependency
only if one slice cannot ship without the other.

## Implementation dependency gate

Run the offline regression suite for both commands with
`python3 .github/test_check_issues.py -v`. CI runs it on PRs and main.
The suite uses simulated GitHub responses and needs no credentials.

For live checks, run from this repository with an authenticated GitHub CLI. Substitute the
actual parent and child numbers. For the PR check, supply the PR number.

```sh
python3 .github/check_issues.py --spec PARENT CHILD
python3 .github/check_issues.py --pr NUMBER
```

Use a single open spec (title beginning `Spec:` or a populated
`## Problem Statement` section). Each open child must have a populated `## Acceptance criteria`
section and a matching native parent. Put the behavior in plain text or
a checklist. Comments, fenced examples, empty checkboxes and dependency
declarations alone do not count. Where sub-issues are unavailable,
put `Part of #<parent>` on the first line. Do not repeat it. The check reads all pages of
native blockers and also honors `Blocked by: #<n>, #<n>` lines. Omit that
line when no blockers exist. Resolve API errors or a mismatch between the
dependency summary and the returned list before proceeding.

Stop before editing on an open dependency. Report each blocker. Only a later
owner instruction explicitly accepting those reported blockers permits work
to begin. Never substitute placeholder behavior. This exception does not
waive the merge check. Rerun it after blockers close.

### PR body

For changes to Apps, Sources, Plugins, Tests, Swift files, entitlements or
project configuration, include these lines outside comments and code blocks.
Replace the placeholders. Repeat the second line for each additional ticket.

```text
Spec: #<parent>
Closes #<child>
```

Use `Implements: #<child>` to keep the ticket open, or `Fixes` or `Resolves`
for automatic closure. A full issue URL in this repository also works.
Other prose and design links are context. CI checks declared tickets when
the PR opens, reopens, changes head, is edited or becomes ready for review.
Recheck before merge because editing an issue alone does not trigger a PR run.
Pure design, documentation and workflow retrospectives need no invented issue.
A mixed change follows the product rule, including renames out of product paths.

## Integrated-validation readiness

Before marking or claiming a final integration/validation issue as
`ready-for-agent`, check dependency completeness as well as declared blockers.
Every open owning slice must be connected through a native `blocked_by` edge (or
the documented fallback). An empty blocker list does not make an integrated
validation ready when its owning slices remain open; add the missing edge before
dispatching the work.

Record the acceptance matrix before starting:

- which target platforms require native interaction and visual verification;
- which other platforms require only shared tests and builds;
- which shared changes would expand that matrix.

Only the stated target platforms require native sweeps. Expanding the matrix
requires explicit user approval. Report the host OS, Xcode version, deployment
floors in `Package.swift` and `project.yml`, and the applicable ADRs. Stop and
escalate conflicts between the requested acceptance environment, deployment
configuration, and parent specification rather than silently choosing one.

A BLOCKED handoff must list open blockers, issues that need reopening, missing
dependency edges, required human-provided environments, PR/CI state, and the
conditions for resuming validation. The agent may add missing dependency edges
directly. Ask before reopening a closed issue or changing the accepted scope.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a GitHub sub-issue (see **Make an issue a sub-issue of a parent**). Where sub-issues aren't enabled, add the child to a task list in the map body and put `Part of #<map>` at the top of the child body. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: GitHub's **native issue dependencies**, the canonical, UI-visible representation. Add an edge with `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the blocker's numeric **database id** (`gh api repos/<owner>/<repo>/issues/<n> --jq .id`, _not_ the `#number` or `node_id`). GitHub reports `issue_dependencies_summary.blocked_by` (open blockers only, the live gate). Where dependencies aren't available, fall back to a `Blocked by: #<n>, #<n>` line at the top of the child body. A ticket is unblocked when every blocker is closed.
- **Frontier query**: list the map's open children (`gh issue list --state open`, scoped to the map's sub-issues / task list), drop any with an open blocker (`issue_dependencies_summary.blocked_by > 0`, or an open issue in the `Blocked by` line) or an assignee; first in map order wins.
- **Claim**: `gh issue edit <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment <n> --body "<answer>"`, then `gh issue close <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.
