# Issue tracker: GitHub

Issues and specs for this repo live as GitHub issues in `New-Reality-Interactive/nudge-inator`. Use the `gh` CLI for all operations; it infers the repo from `git remote -v`.

## Conventions

- **Create an issue**: `gh issue create --title "..." --body "..." --milestone "<version>"`. Use a heredoc for multi-line bodies.
- **Read an issue**: `gh issue view <number> --json number,title,body,labels,milestone,comments`.
- **List issues**: `gh issue list --state open --json number,title,labels,milestone --jq '[.[] | {number, title, labels: [.labels[].name], milestone: .milestone.title}]'` with `--milestone`, `--label` and `--state` filters.
- **Make an issue a sub-issue of a parent**: `gh issue create --parent <parent> ...`, or `gh issue edit <parent> --add-sub-issue <child>` afterwards.
- **Comment on an issue**: `gh issue comment <number> --body "..."`
- **Apply / remove labels**: `gh issue edit <number> --add-label "..."` / `--remove-label "..."`
- **Tick a criterion**: acceptance criteria are a task list (`- [ ]`) in the issue body. Edit the body with `gh issue edit <number> --body-file <file>` after reading it fresh, never from a stale copy.
- **Close**: `gh issue close <number> --comment "..."`

GitHub shares one number space across issues and PRs, so a bare `#42` may be either: resolve with `gh pr view 42` and fall back to `gh issue view 42`.

## Features, specs and tickets

- **Feature**: one milestone per feature, titled with its version (`1.2.0`). Its description is the feature's slug (`enhancement-tags`, used in branch names), a blank line, a one-paragraph summary, a blank line, `Spec: #<n>` once the spec exists, and a line `Branch: release/<version>` (the feature's release branch, `release.md`, Release branches). Which milestone is the open feature: AGENTS.md. A later feature's milestone can be created, and its spec published there, while an earlier one is still open. Two specs may share a milestone when they release together; its description then has a `Specs:` line naming both.
- **Spec**: one issue labelled `spec`, in the feature's milestone. Its body starts with a `Version:` line, a `Compatibility:` line (`release.md`, Features and versions), a `Branch:` line (`release/<version>`) and a `Base:` line (the branch it is cut from: `main`, or another release branch when this feature builds on code that isn't released yet), as `release.md`, Release branches, says. It also carries a `Tier:` line, `Free` or `Pro` (`monetization.md`), which the developer decides.
- **Ticket**: one issue per ticket, a sub-issue of the spec and in the same milestone, numbered by GitHub (`#83`). A ticket starts `ready-for-agent`, or `ready-for-human` when its steps are the developer's.
- **Tutorial ticket** (the developer's decision, 2026-11-20): every feature spec lists a ticket for the feature's in-app tutorial, blocked by the tickets whose behaviour it teaches, unless the spec says "No tutorial" with the reason (a feature with nothing a person has to learn, such as localization). The tutorial is always a sheet of pages that works as How Sharing Works does (the developer's decision, 2026-11-20), with as many pages as the feature needs. It's a row in Settings' Tutorials section (the last section above Your Data: How It Nudges first, then the rest in the order they shipped), named "How <Feature> Works", and it opens by itself only the first time the person reaches the feature's own screen, never after an update. Its website how-to section is a release step (`release.md`, Website tutorials), not a ticket.
- **Blocked by**: GitHub's native issue dependencies: `gh api --method POST repos/New-Reality-Interactive/nudge-inator/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is `gh api repos/New-Reality-Interactive/nudge-inator/issues/<n> --jq .id` (the database id, not the `#number`). A ticket is unblocked when every blocker is closed.
- **Resolved**: the ticket is closed as completed by hand (`gh issue close`) once its PR has merged into the release branch. `Closes #<n>` closes a ticket only for a PR into `main`, so ticket PRs don't rely on it. `ticket-workflow.md` says when a ticket may be resolved.
- **Comments**: issue comments, including each agreed change to a criterion.
- **A new ticket**, including a bug found while working another, goes in the milestone of the feature it belongs to (the open feature's, AGENTS.md, when it belongs to none) as a sub-issue of its spec. A released feature's milestone gets no new tickets.
- **A split ticket**: the new part is its own issue. The tickets the original blocked are also blocked by the new one, and both issues' comments record the split.
- **After creating, splitting or merging tickets**, run `scripts/check-spec-tickets.sh <spec>`. It fails when the spec's Tickets list, its sub-issues, the native blockers, the milestone, the triage labels or the `#<n>` mentions in ticket bodies disagree: a mention of an issue outside the spec, or of a number that doesn't exist, fails; a mention of a pull request, of an issue in a closed milestone (a released feature's ticket), or of a split partner (the spec this one was split from, or one split from it, by its `Split on <date> from spec #<n>` line) or one of its tickets, is allowed. It can't tell that a mention of a real ticket is stale, so reread the mentions in a split ticket and in the tickets it touched.

## Released features

`icon-badge` (1.2.0, spec [#80](https://github.com/New-Reality-Interactive/nudge-inator/issues/80)), `testflight-readiness` (the 1.1.0 TestFlight build), `enhancement-pace` (1.1.0) and `first-version` (1.0.0). The last three's tickets are at the `tickets-archive` tag (Tickets before GitHub Issues).

A bug found while no feature is open go in a patch milestone (`1.1.1`), whose spec issue is the `Version:` and `Compatibility:` lines and one line on what it fixes.

## Tickets before GitHub Issues

Features up to 1.1.0 (`first-version`, `enhancement-pace`, `testflight-readiness`) were tracked as markdown files under `.scratch/`, removed from the tree after the tag `tickets-archive`. In comments and docs, "ticket NN" (or "<feature> ticket NN", or a `.scratch/...` path) means `.scratch/<feature>/issues/NN-*.md` at that tag: `git show tickets-archive:.scratch/<feature>/issues/<file>`, or `git ls-tree -r --name-only tickets-archive .scratch` to find it. New references use `#<n>`.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

When set to `yes`, PRs run through the same labels and states as issues, using the `gh pr` equivalents:

- **Read a PR**: `gh pr view <number> --comments` and `gh pr diff <number>` for the diff.
- **List external PRs for triage**: `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- **Comment / label / close**: `gh pr comment`, `gh pr edit --add-label`/`--remove-label`, `gh pr close`.

## When a skill says "publish to the issue tracker"

A ticket is a GitHub issue in its spec's milestone, as a sub-issue of the spec. A spec gets the `spec` label and goes in its own feature's milestone.

## When a skill says "fetch the relevant ticket"

Read it as in **Read an issue** above.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a sub-issue. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: native issue dependencies, as in **Blocked by** above.
- **Frontier query**: list the map's open sub-issues, drop any with an open blocker (`issue_dependencies_summary.blocked_by > 0`) or an assignee; first in map order wins.
- **Claim**: `gh issue edit <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment <n> --body "<answer>"`, then `gh issue close <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.
