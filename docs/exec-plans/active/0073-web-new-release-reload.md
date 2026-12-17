# Exec plan: The web app notices a new release and reloads

- **Status:** proposed (frames drawn on [`errors-sync.html`](../../product-specs/board/errors-sync.html), nothing built; the owner picks an option and answers the questions below)
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after a stale tab planned a feast the old way)
- **Created:** 2026-12-17

## Goal

A tab of `app.getansi.app` left open across a release finds out the release
is live and gets onto it before it can do something the server no longer
accepts. A reload never lands on an open form, an unsent answer or a save in
flight, and a reload really runs the new `main.dart.js`.

## What went wrong

A Chrome tab on an Android phone stayed open overnight while `v0.47.0`
shipped. It was still running `v0.46.0`, planned a feast by inserting rows
into its local copy, the server refused them (`42501`, plan 0072), and the
old page drew *Going through the recipes* from rows that would never sync.
Nothing in the tab knew a newer build existed, and nothing could have told
it:

- **The build doesn't know its own version.** `release.yml`'s `web` job runs
  `flutter build web` with no `--build-name`/`--build-number`, so the live
  `version.json` says `0.1.0`, build `1` (pubspec's `0.1.0+1`), on every
  release. The `android` job derives its version from the tag; `web` does not.
- **Every file is cached for ten minutes.** GitHub Pages serves
  `index.html`, `flutter_bootstrap.js`, `main.dart.js` and `version.json`
  with `cache-control: max-age=600`, behind its CDN, and `main.dart.js` has
  the same name in every release.
- **There is no service worker to help.** `flutter_service_worker.js` is
  Flutter's unregistering stub; the push worker (`web/push/sw.js`) has its
  own scope and controls no page.

## Approach

Four small pieces, in this order. Only the third has options; the rest are
plumbing whichever option is picked.

### 1. The build knows its version

The `web` job reuses the `android` job's *Derive version* rule (the tag's
`vX.Y.Z` → `X.Y.Z`; pubspec's on a dispatch rehearsal) and passes it twice:

- `--build-name` and `--build-number`, so `version.json` names the release;
- `--dart-define=ANSI_RELEASE=X.Y.Z`, compiled into the JS, read as
  `Env.release`. The running build has to know its own version from its own
  code: reading `version.json` at run time would read the *live* one.

An empty `ANSI_RELEASE` (a local or `flutter run` build) turns the whole
check off.

### 2. It learns when a newer one is live

On the web only, a small `ReleaseWatch` fetches `version.json?t=<now>` with
`cache: 'no-store'` and compares its `version` with `Env.release`:

- when the tab comes back to the front (`AppLifecycleState.resumed`, which
  is `visibilitychange` on the web, and the iPad's installed web app alike);
- every 30 minutes while it is in front;
- at once, after any refusal from the server (§5).

Different means *a new Ansi is ready*, whichever way it differs, so a
rollback reloads too. A failed fetch says nothing and waits for the next
turn. The CDN can lag a deploy by up to ten minutes; that is fine.

### 3. What the person sees — the owner picks one

Drawn as **A**, **B** and **C** on
[`errors-sync.html`](../../product-specs/board/errors-sync.html):

- **A. The strip.** *A new Ansi is ready · Reload*, in herb, where the sync
  banner sits, until tapped. Never reloads on its own. Cheapest, but a tab
  someone forgot about keeps running the old build until they read it.
- **B. The sheet.** Asked once, on the next tab root with nothing open:
  *Later* or *Reload*; *Later* leaves A's strip.
- **C. On its own, at a safe moment.** When the tab comes back to the front
  on a tab root with nothing open and nothing sending, it reloads before the
  old build gets a tap; otherwise A's strip shows until the next safe moment.
  This is the one that would have caught last night: the check runs on the
  return, before the feast was planned.

**The safe moment**, shared by B and C and by A's button: the route is a tab
root (Library, Week, Cook, Shop) with no sheet, dialog or popup route above
it; no `ref.write` or server call is in flight (an answer sending, the feast
form's `feast_save`); no kitchen timer is ringing. An open form, an unsent
answer and a save in flight are never reloaded over; A's *Reload* reads
*Reload when this is saved* until they close. PowerSync's queue is not a
reason to wait: it is in the browser's storage and uploads after the reload.

### 4. A reload fetches the new code

A plain `location.reload()` revalidates the page but can take
`flutter_bootstrap.js` and `main.dart.js` from the cache for up to ten
minutes. Two changes make the new code a new address:

- **The reload navigates to `./?v=X.Y.Z#<the current route>`.** A new query
  is a miss in the browser's cache and the CDN's alike, so `index.html` is
  the new one. The hash router ignores the query.
- **The build carries the version in its script addresses.** A step after
  `flutter build web` in the `web` job rewrites `index.html`'s
  `flutter_bootstrap.js` to `flutter_bootstrap.js?v=X.Y.Z` and the
  bootstrap's `"mainJsPath":"main.dart.js"` to `main.dart.js?v=X.Y.Z`, then
  fails the job if either rewrite did not land (Flutter changing that line is
  then a red build, not a silent stale one).

`assets/` (fonts, the asset manifest) keep their ten minutes; they rarely
change and a stale font is harmless. A tab that reloads and still finds an
older build (the CDN lagging) remembers the release it reloaded for, in
`sessionStorage`, and falls back to A's strip rather than reloading again.

### 5. An old build whose writes are refused

Today a refused upload is a dropped write: the red banner, *1 change didn't
sync*, behind it *Show me*. That stays. What changes is that any refusal, a
dropped write or a refused server call such as the feast form's save, runs
the check at once, and if a newer Ansi is live the banner's second line says
*Ansi has been updated. Reload, then do it again.* with *Reload* as its
button (the fourth frame). The refused row is already gone, so it says *do it
again*, not *retry*.

No server-side version gate: a release header checked by a PostgREST
pre-request function would refuse old builds by name, but costs a migration
per bump and a header on every request, and §2 already finds the old build
before it writes.

## Acceptance criteria

- [ ] The live `version.json` names the tag's version and the run number.
- [ ] A tab left open across a release shows the picked option within one
      return to the front, and never reloads over an open sheet, dialog or
      form, an answer sending or the feast form saving.
- [ ] After the reload, `Env.release` is the new version (asserted against the
      hosted build after the first release that carries this).
- [ ] The built `index.html` and `flutter_bootstrap.js` carry `?v=`; the `web`
      job fails when they don't.
- [ ] A refused write with a newer Ansi live shows the banner's reload line.
- [ ] Tests: `ReleaseWatch`'s compare, cadence and safe-moment rule with a
      fake clock and a fake fetch; the banner's line; the strip.
- [ ] Docs: `release.md` §6 (the stamp, the cache-busting step),
      `errors-and-sync-health.md` (the refusal line), the board frames
      replaced by what was built. No tour: nothing moves or hides.

## Open questions

Each with a recommendation; the owner's answer replaces it here.

1. **A, B or C?** *Recommend C*: it is the only one that catches a forgotten
   tab before it does anything, and its fallback is A's strip, so it is one
   check with two outcomes rather than a sheet to dismiss.
2. **How often to check?** *Recommend* on every return to the front and
   every 30 minutes while in front; not on a cold start, which already loaded
   whatever is live.
3. **Should a refused write ask for a reload?** *Recommend yes*, as the
   fourth frame: the refusal is the strongest sign the build is old, and the
   banner is already on screen. No server version gate.
4. **Should the installed Android app (Play internal track) also say *an
   update is ready*?** A question, not a decision. *Recommend not now*: Play
   updates it in the background, usually within a day, and the same old-build
   refusal already shows as a change that didn't sync. If a phone is caught
   lagging a release, the same check (reading the live `version.json`) could
   show A's strip with *Update*, opening the Play listing, with no in-app
   update plugin.
5. **Any different version, or only a newer one?** *Recommend any
   different*: a rollback should reload too, and there is nothing to parse.

## Decision log

- 2026-12-17 — drawn as a proposal with three options; nothing built.
