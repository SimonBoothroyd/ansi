---
name: ship
description: Cut an app release from main — work out the version from the commit types, write the release docs, and dispatch the ship workflow that runs the sim suite, deploys Supabase when needed, tags, and builds to Play's internal track. Use when asked to ship, release, tag, cut or publish a version, or to get what is on main onto the phones.
---

# Ship a release

The tag is made by `.github/workflows/ship.yml`, never by you: agent sessions
may push branches but not tags. Your part is the docs, the dispatch, and
watching it through. The runbook is `docs/release.md` §3 and §5.

## 1. Read what the release is

```bash
git fetch origin main --tags
scripts/ship.sh version origin/main   # the next version; the reasons on stderr
scripts/ship.sh deploy origin/main    # `deploy`, `reseed`, or nothing (app-only)
git log --format='%h %s' "$(scripts/ship.sh last-tag origin/main)..origin/main"
```

Read the roadmap's **On main, not yet tagged**
(`docs/exec-plans/roadmap.md`): it is what the release says it is.

If `version` fails on an untyped subject, the bump cannot be trusted: say so
rather than guess, and use the `version` override only with the user's word.

**A feature release decides on a tour.** Read the range's `feat` commits and
ask of each: is it a new screen, a new door, or something that moves or hides
what people already use (behind a `⋯`, a long-press, a header icon,
Account)? If one is and `app/lib/features/tour/domain/release_notes.dart` has
no entry for this version, **stop and say so** before dispatching: the lane
that built it owes the note and its `TourAnchor`s. If none is, the §3d row
you write in step 2 says `no tour`. A patch is never asked. `ship.sh
docs-ready` fails a minor release that has neither.

**Confirm with the user before dispatching** unless they already asked you to
ship: the version, whether it deploys Supabase or reseeds, and the one-line
summary. A release reaches both phones.

## 2. Write the docs on main

In a worktree or on your branch, from `origin/main`:

- **`docs/release.md` §3d** — append one row, newest last:
  `` | `vX.Y.Z` | YYYY-MM-DD | What | — | ``. *What* is the release notes
  (`ship` copies it onto the GitHub Release): the changes in the house voice of
  the rows above, then whether it migrated or deployed, and anything a phone
  must do (update both before using X). No ` | ` inside it.
- **`docs/exec-plans/roadmap.md`** — move every bullet under *On main, not
  yet tagged* into the **Shipped** table as rows (`| — | what | \`vX.Y.Z\` |
  plan or — |`, as the rows above them), and leave that section reading
  exactly `Nothing.`.

Commit `docs: vX.Y.Z shipped — <summary>`, then `git push origin HEAD:main`
(fetch first; main may have moved). `ship` refuses to run until both are
there (`scripts/ship.sh docs-ready vX.Y.Z` checks it locally).

## 3. Dispatch ship

GitHub tool `actions_run_trigger`, method `run_workflow`, workflow
`ship.yml`, ref `main`, inputs:

| Input | Value |
|-------|-------|
| `version` | `""` (the commits decide), or the confirmed override |
| `deploy_supabase` | `"true"` when `ship.sh deploy` said `deploy` |
| `reseed_template` | `"true"` when it said `reseed` (needs the deploy too) |

Then find the run (`actions_list` → `list_workflow_runs`, `ship.yml`) and
give the user its link.

## 4. Watch it

`plan` takes a minute or two (longer while main's CI finishes), `sim` 10–15
minutes, `deploy` about 3, and `tag` waits on `release.yml`, about 30. Do not
poll: schedule a check-in for when the next job should be done.

| Fails in | Do |
|----------|----|
| `plan` | Its error says which guard: fix the docs or the ticks, push, dispatch again |
| `sim` | Pull the failing file's log. A real failure is fixed on main like any bug, its docs row updated if the release changed; a runner that never booted its emulator (stuck building the AVD snapshot) is re-run |
| `deploy` | Stop and tell the user: cloud is half-applied. Nothing is tagged yet |
| `tag` | Re-run the failed jobs: it keeps a tag already on the commit and a Release that exists, and starts `release.yml` again |

## 5. Finish

- Report the version, the GitHub Release link, and that the phones update
  from Play's internal track (Play Store → Manage apps & device → Update to
  take it at once).
- Fill the §3d row's *Runs* cell (`ship <run id> · release <run id>`) in a
  `docs:` commit to main.
- After a deploy: `scripts/cloud_verify.sh` and the cloud-setup ledger need
  the cloud credentials. Say they are owed if this session cannot run them.
