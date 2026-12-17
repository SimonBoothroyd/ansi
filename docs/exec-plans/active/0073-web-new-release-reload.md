# Exec plan: The web app notices a new release and reloads

- **Status:** built on branch `web-update`, not yet tagged; ships in the same release as the spinner fix. Drawn on [`errors-sync.html`](../../product-specs/board/errors-sync.html); every question ruled (see *Rulings*). Not yet seen on a phone
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after a stale tab planned a feast the old way)
- **Created:** 2026-12-17

## Goal

A tab of `app.getansi.app` left open across a release finds out the release
is live and gets onto it before it can do something the server no longer
accepts. A reload never lands on an open form, an unsent answer or a save in
flight, and a reload really runs the new `main.dart.js`. Web only.

## What went wrong

A Chrome tab on an Android phone stayed open overnight while `v0.47.0`
shipped. It was still running `v0.46.0`, planned a feast by inserting rows
into its local copy, the server refused them (`42501`, plan 0072), and the
old page drew *Going through the recipes* from rows that would never sync.
Nothing in the tab knew a newer build existed, and nothing could have told
it:

- **The build didn't know its own version.** The `web` job ran
  `flutter build web` with no `--build-name`, so the live `version.json`
  said `0.1.0`, build `1` (pubspec's `0.1.0+1`), on every release.
- **Every file is cached for ten minutes.** GitHub Pages serves
  `index.html`, `flutter_bootstrap.js`, `main.dart.js` and `version.json`
  with `cache-control: max-age=600`, behind its CDN, and `main.dart.js` has
  the same name in every release.
- **There is no service worker to help.** `flutter_service_worker.js` is
  Flutter's unregistering stub; the push worker (`web/push/sw.js`) has its
  own scope and controls no page.

## Rulings

The owner's answers to this plan's questions:

1. **What the person sees:** the reload on its own at a safe moment, with
   the strip as the fallback (drawn option C; the strip alone and a sheet
   were the other two). Checked when the tab returns to the front and every
   30 minutes while it is in front; never on a cold start.
2. **A refused write** checks at once, and when the build is out of date
   the red banner reads *Ansi has been updated. Reload, then do it again.*
   with *Reload*. No server-side version gate.
3. **The installed Android app:** not now. Web only.
4. **Any different release** is out of date, not only a newer one, so a
   rollback reloads too.
5. **Shipping:** in the same release as the spinner fix.

## What is built

### The build knows its version

`release.yml`'s `web` job derives the release the `android` job's way (the
tag's `vX.Y.Z` → `X.Y.Z`; pubspec's on a dispatch rehearsal) and passes it
as `--build-name` (with the run number as `--build-number`), so
`version.json` names the release, and as `--dart-define=ANSI_RELEASE`,
compiled in as `Env.release`. The running build knows itself from its own
code; reading `version.json` at run time would read the *live* one. A blank
`ANSI_RELEASE` (a local or `flutter run` build) turns the whole check off.

### It learns a different one is live

`ReleaseWatch` (`features/release`) fetches `version.json?t=<now>` with
`cache: 'no-store'` and compares its `version` with `Env.release`:

- when the tab comes back to the front (`AppLifecycleListener.onResume`;
  `visibilitychange` on the web, the iPad's installed web app alike);
- every 30 minutes while it is in front;
- at once, when the server refuses a write (a new entry in
  `droppedWritesProvider`).

A failed read changes nothing and waits for the next turn. The CDN can lag a
deploy by up to ten minutes.

### What the person sees

Back in front at a **safe moment**, it reloads at once, before the old build
gets a tap. The safe moment: the route is a tab root (`/`, `/week`, `/cook`,
`/shop`); neither the shell navigator nor the root one can pop (no sheet,
dialog or pushed page); no `ref.write` is on its way
(`guardedWritesInFlight`); no kitchen timer is due; no text field has focus.
The planning page, the feast form, an answer sending and every editor are
pushed pages or sheets, so they are never reloaded over. PowerSync's queue
is not a reason to wait: it is in the browser's storage and uploads after
the reload.

Any other time (the half-hourly check, a refusal, back in front over
something open) it shows **the strip**, in the sync banner's place:
*A new Ansi is ready.* over *Reload to get it. Everything you've saved
stays.*, with *Reload*. The sync banner wins the place when sync is stuck or
a change was refused. *Reload* drops the keyboard and reloads once the
moment is safe, reading *Reloading once this is saved…* until then.

### A reload fetches the new code

The reload navigates to `<path>?v=X.Y.Z#<the current route>`: a new query is
a miss in the browser's cache and the CDN's alike, so `index.html` is the
new one, and the hash router keeps the route.
[`scripts/web_cache_bust.sh`](../../../scripts/web_cache_bust.sh), run by
the `web` job after the build, makes that page load
`flutter_bootstrap.js?v=X.Y.Z` and the bootstrap name
`main.dart.js?v=X.Y.Z`, and fails the job when either rewrite does not land.
`assets/` (fonts, the asset manifest) keep their ten minutes; they rarely
change and a stale font is harmless.

**The loop guard:** a tab remembers the release it reloaded for, in
`sessionStorage` (`ansi.reloaded_for`). Back in front and still not on that
same release (the host still serving the old build), it shows the strip
instead of reloading again; a later release reloads as usual.

### An old build whose writes are refused

A refused upload is still a dropped write. Any refusal runs the check, and
while a different release is live the red banner keeps its first line
(*1 change didn't sync.*) and says *Ansi has been updated. Reload, then do
it again.* with *Reload* in place of *Show me*. The drops stay recorded, so
after the reload the new build's banner still names what to do again.

## Acceptance criteria

- [x] `version.json` names the release and the run number (proved on a
      local build with the job's flags).
- [x] The built `index.html` loads `flutter_bootstrap.js?v=`, the bootstrap
      loads `main.dart.js?v=`, and the job fails when they don't
      (`scripts/tests/web_cache_bust_test.sh`; a served local build requested
      both addresses).
- [x] Tests: the rule (`test/features/release/release_test.dart`: any
      different release, safe moment or strip, the loop guard), the watch's
      cadence (`release_watch_test.dart`: no cold-start check, resume,
      the half hour, a refusal, *Reload* waiting), and the strip and the
      refused banner (`test/shared/sync_banner_release_test.dart`).
- [ ] After the first release that carries this, the hosted `version.json`
      names it, and a tab left open across the next release reloads.
- [x] Docs: `release.md` §6.3, `errors-and-sync-health.md`, the board. No
      tour: nothing moves or hides.

## What could not be proved locally

- The live host: Pages' CDN honouring a new query as a miss, and how long it
  lags a deploy.
- A real tab returning to the front on Android Chrome and on the iPad's
  installed web app; the lifecycle is Flutter's, tested with a fake binding.

## Decision log

- 2026-12-17 — drawn as a proposal with three options; ruled (see
  *Rulings*) and built.
