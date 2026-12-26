# Release + deploy runbook

How a change on `main` becomes (a) an installed app on our phones and (b) the
schema and functions running on Supabase Cloud. Companion to
[`cloud-setup.md`](./cloud-setup.md), which is about *standing the cloud up*;
this file is about *shipping to it repeatedly*.

Three workflows do the mechanical parts:

- [`.github/workflows/ship.yml`](../.github/workflows/ship.yml) — **the
  button that cuts a release** (§3): works out the version, runs the
  simulator suite, runs the deploy below when ticked, makes the tag, and
  starts the build.
- [`.github/workflows/release.yml`](../.github/workflows/release.yml) — app
  builds on a `v*` tag; `ship` starts it on the tag it makes.
- [`.github/workflows/deploy-supabase.yml`](../.github/workflows/deploy-supabase.yml)
  — migrations + edge functions, run by `ship` or by its own manual button.

> **Where this stands (2026-09-01).** The one-time setup below is **done**, and
> this file is a runbook, not a status page — read the setup sections to
> understand a mechanism or to rebuild it, not as a to-do list.
>
> - Repo: `github.com/SimonBoothroyd/ansi`, public. All four signing secrets,
>   both Supabase deploy secrets, the PowerSync deploy token, and the five
>   endpoint secrets (§2.3, §4.1) are set.
> - **The phones update from Play's internal track.** `PLAY_SERVICE_ACCOUNT_JSON`
>   is set (the `play-publisher` service account in the `mise` Cloud project,
>   app-level *release to testing tracks* on Ansi), so every tag's AAB goes to
>   internal with no review. The app has passed Google's review once, through
>   a closed-testing release; the closed track is not kept current (§3a).
> - The Gradle signing block is committed (§1).
> - Play Console: the account exists, the **Ansi** app is created under the
>   permanent package `io.ansi.app`, the internal track and its tester list are
>   configured, and §3a's one-time walk is complete. **Do not walk §3a again** —
>   a second app under a different package can never update the installed one.
> - Tags shipped: one row per tag in [§3d](#3d-tags-shipped), append-only.

## What syncs how

Not everything is automated, and the split is deliberate: anything that can
mutate live household data stays a human act.

| What | How it ships | Trigger |
|------|--------------|---------|
| Android APK + AAB | `release.yml` → GitHub Release assets | Actions → **ship** (§3), which makes the tag |
| The phones | Play's internal track (`play-internal`, §3b); the Play Store installs the update in the background, or at once from *Manage apps & device* | same run |
| iOS build | `release.yml` → unsigned `.app` **artifact** (compile proof only, see §3) | same run |
| Migrations (`supabase/migrations/`) | `deploy-supabase.yml` → `supabase db push` | **ship** with `deploy_supabase` ticked, or Actions → deploy-supabase → Run workflow |
| `import-recipe` edge function | `deploy-supabase.yml` → `supabase functions deploy` | same run |
| `import-receipt` edge function | `deploy-supabase.yml` → `supabase functions deploy` (same step, deployed by name beside it) | same run |
| `read-label` edge function | `deploy-supabase.yml` → `supabase functions deploy` (same step, deployed by name beside them) | same run |
| `ask` edge function | `deploy-supabase.yml` → `supabase functions deploy` (same step, deployed by name beside them) | same run |
| `feast` edge function | `deploy-supabase.yml` → `supabase functions deploy` (same step, deployed by name beside them) | same run |
| PowerSync sync streams ([`docker/powersync-cloud.streams.yaml`](../docker/powersync-cloud.streams.yaml)) | `deploy-supabase.yml` → `powersync deploy sync-config` | same run — also re-run after any cloud `db reset` |
| `set-claude-key` edge function | `deploy-supabase.yml` → `supabase functions deploy` (same step, deployed by name beside them) | same run |
| Function secrets (the KEK slots `CLAUDE_KEY_KEK_A` and `CLAUDE_KEY_KEK_B`, which open every household's own Claude key; no Anthropic key — the old `ANTHROPIC_API_KEY` and `IMPORT_ALLOWED_HOUSEHOLDS` are unset once the owner has pasted his household's key in Account → *Claude*) | `supabase secrets set` | **human**, [cloud-setup §3b](./cloud-setup.md) |
| Template vocab reseed | `deploy-supabase.yml` → `seed_vocab.sql` → `seed_usda.sql` → `seed_usda_index.sql`, in that order | Actions → Run workflow with **`reseed_template`** ticked (re-runnable since migration `0020`) |
| Rolling a reseed onto existing households | [`supabase/rollout_ingredient_refresh.sql`](../supabase/rollout_ingredient_refresh.sql) (`ingredient` columns) + [`supabase/rollout_measure_refresh.sql`](../supabase/rollout_measure_refresh.sql) (measures), preview then run | **human**, [cloud-setup §2b](./cloud-setup.md) |
| Dashboard settings (auth hook, JWT audience, public sign-up) | Dashboards | **human**, cloud-setup's checklist |

**Order matters.** `db push` runs before an app build that writes new columns
reaches a device — a client writing a column the cloud schema lacks gets
`PGRST204`, and PowerSync then retries that upload forever, wedging sync
entirely rather than failing one row (cloud-setup §3b). So: deploy Supabase
first, tag the app second — `ship` runs them in that order.

---

## 1. Prerequisite — the Gradle signing block

**Done.** `app/android/app/build.gradle.kts` carries the release signing block
on `main` (landed in `ee768e6`, "release signing + the permanent Play identity
io.ansi.app"), so `release.yml`'s first guard step passes. Keep it there: the
guard fails on purpose without it, because a `--release` build missing the
block is silently signed with the **debug** key — it installs fine and can then
never update a real install.

The block the pipeline is written against reads `android/key.properties` and
falls back to debug when it is absent:

```kotlin
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
```

…with a `release` signing config consuming exactly four keys — `storeFile`,
`storePassword`, `keyAlias`, `keyPassword` — and `buildTypes.release` selecting
it only when the file was found. `applicationId` is `io.ansi.app` (the permanent
Android identity, matching the OAuth deep-link scheme; changing it orphans every
installed copy).

Commit that file, then continue.

## 2. Configure the app-release secrets

### 2.1 Create the upload keystore (once, on your machine)

```bash
keytool -genkey -v -keystore ~/upload-keystore.jks \
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

**Back this file up somewhere durable.** Lose it and you can never ship an
update that existing installs will accept — the signature is the app's identity.
It is gitignored territory; it never enters the repo.

### 2.2 Base64 it

GitHub secrets hold text, so the keystore travels as base64:

```bash
# macOS
base64 -i ~/upload-keystore.jks | tr -d '\n' > /tmp/keystore.b64
# Linux
base64 -w0 ~/upload-keystore.jks > /tmp/keystore.b64
```

### 2.3 Set the secrets

Seven **secrets** — four for signing, three for the app's endpoints.
Placeholders below — substitute your real values.

```bash
# --- secrets: the signing material ---
gh secret set ANDROID_KEYSTORE_B64 < /tmp/keystore.b64
gh secret set ANDROID_KEYSTORE_PASSWORD   # prompts; the -storepass you chose
gh secret set ANDROID_KEY_ALIAS           # prompts; "upload" above
gh secret set ANDROID_KEY_PASSWORD        # prompts; the -keypass you chose

# --- secrets: the app's compile-time config ---
gh secret set SUPABASE_URL      --body 'https://<ref>.supabase.co'
gh secret set SUPABASE_ANON_KEY --body 'sb_publishable_…'
gh secret set POWERSYNC_URL     --body 'https://<id>.powersync.journeyapps.com'

rm /tmp/keystore.b64
```

A fifth secret, `PLAY_SERVICE_ACCOUNT_JSON`, enables the Play internal-track
upload. It is set at the end of the one-time console walk in §3a, because it
does not exist until you have created the service account there. Everything in
this section works without it.

**Why secrets for those three, when none of them is secret.** They are the
same `--dart-define`s `make run` passes, and the Supabase publishable key *is*
the anon key, public by design — it ships inside every APK, and RLS is the
actual protection (`app/lib/core/config/env.dart`,
[`SECURITY.md`](./SECURITY.md)). But the repo is public and the values name one
household's own project, so they are secrets for the masking: a secret never
prints in a log, a variable does. The cost is that "which project did this
build point at?" is answered from the secrets page, not the run page.

**Why four individual signing secrets rather than one `key.properties` blob.**
A blob would have to carry `storeFile`, and that path is a *runner* detail, not
yours — the workflow writes the keystore to `$RUNNER_TEMP` and fills in the
absolute path itself. (Gradle resolves a relative `storeFile` against
`android/app/`, not `android/`, so guessing it wrong is a silent "keystore not
found".) Splitting them also lets the guard step name the one you forgot.

### 2.4 What the guard checks

`release.yml`'s first job fails in ~15 seconds, before any SDK is fetched, if:

1. `app/android/app/build.gradle.kts` has no `key.properties` block (§1), or
2. any of the seven secrets above is empty — it prints the exact
   `gh secret set` lines for the missing ones.

Both failures otherwise produce a build that *succeeds* and ships the wrong
thing: a debug-signed APK, or an app compiled in local/dev mode pointing at
nothing.

It also *probes* for `PLAY_SERVICE_ACCOUNT_JSON`, but **never fails on it**.
Play is an additive delivery channel: without the key you still get a signed
APK and AAB on the Release, and only the phone-auto-update leg is skipped. The
guard prints a notice saying so and pointing at §3a. With the key set, a skipped
`play-internal` on a tag is a fault; on a run from `main` it skips by design.

## 3. Cut a release

**Actions → ship → Run workflow**, from `main`. An agent does it with the
[`/ship` skill](../.claude/skills/ship/SKILL.md), which writes the docs rows
first and then dispatches it. Three inputs:

| Input | Meaning |
|-------|---------|
| `version` | Blank: the version the commits say. `vX.Y.Z` overrides it. |
| `deploy_supabase` | Run deploy-supabase (§4.2) before the tag. Required when the release touches migrations, edge functions, the sync streams or the share Worker. |
| `reseed_template` | Tick the reseed on that deploy. Required when the seed changed. |

**The version is read off the commit subjects** since the last tag
([`scripts/ship.sh version`](../scripts/ship.sh)): any `feat` is a minor bump,
a `!` after the type (or a `BREAKING CHANGE:` footer) is breaking — a minor
before 1.0 — and anything else is a patch. Every subject therefore starts with
its type (`fix(cook): …`); [`commits.yml`](../.github/workflows/commits.yml)
fails a push that does not, and `make hooks` installs a `commit-msg` hook that
stops it sooner.

`ship` runs four jobs, and stops at the first that fails:

| Job | Does |
|-----|------|
| `plan` | the version (never an existing tag, never behind the last); every subject since the last tag typed; **the docs say it shipped** — a §3d row for the version, a minor release's tour decided (an entry for the tag in `app/lib/features/tour/domain/release_notes.dart`, or `no tour` in its §3d row), and the roadmap's *On main, not yet tagged* reading `Nothing.`; the cloud work the commits owe is ticked ([`ship.sh deploy`](../scripts/ship.sh) reads it off the paths); the latest `app`, `backend`, `docs` and `commits` runs on `main` green (it waits up to 20 min for one still running) |
| `sim` | the whole simulator suite ([`sim.yml`](../.github/workflows/sim.yml)) on the commit about to be tagged |
| `deploy` | [`deploy-supabase.yml`](../.github/workflows/deploy-supabase.yml), when ticked |
| `tag` | the annotated tag on that commit, the GitHub Release with the §3d row as its notes, then `release.yml` started **on the tag** and watched to the end |

Why a workflow makes the tag: agent sessions may push branches but not tags,
and a tag pushed with a run's `GITHUB_TOKEN` starts no other workflow. A
dispatch is the one event that token may start, so `ship` starts `release.yml`
on the tag, and `release.yml`'s own run number stays the versionCode (§3c).
Every job is re-runnable: the tag job keeps a tag already on the commit and
a Release that exists.

A tag pushed by hand (`git push origin vX.Y.Z`) still runs `release.yml` as
it always did, with none of `ship`'s checks.

`release.yml` then runs four jobs:

| Job | Runner | Does | Output |
|-----|--------|------|--------|
| `guard` | ubuntu | §2.4 checks only | pass/fail, plus the Play notice |
| `android` | ubuntu | decode keystore → write `android/key.properties` → `flutter build appbundle --release --target-platform android-arm64` with the three dart-defines → the APK cut from that AAB by `bundletool build-apks --mode=universal`, signed with the same key → a check that both carry arm64 native code and nothing else | `ansi-v0.1.0.apk` + `ansi-v0.1.0.aab` on the **GitHub Release** for the tag, and an `android-release` artifact |
| `play-internal` | ubuntu | uploads that same AAB to the Play **internal** track (§3a); tag runs only | the release on the internal track |
| `ios` | macOS | `flutter build ios --release --no-codesign` | unsigned `Runner.app` **artifact** |

`android` needs `guard`. `play-internal` needs both, and is **skipped** (not
failed) when `PLAY_SERVICE_ACCOUNT_JSON` is absent or when the run isn't a tag.
`ios` needs nothing, so an expired signing secret never costs you the compile
signal.

`play-internal` re-uses the artifact `android` produced rather than rebuilding
— the binary on the Release and the binary on Play are byte-identical for a
given tag.

**Why arm64 only, and one Gradle build.** The phones are Pixels, and every
Pixel is arm64. Building the AAB for arm64 alone compiles the Dart once
instead of once per ABI, and cutting the APK from the AAB replaced a second
full Gradle build (about 5 minutes) with a bundletool step (seconds).
`--target-platform` does not drop the plugins' native code, so the release
build type in `app/android/app/build.gradle.kts` filters to arm64 — which
only takes with `disable-abi-filtering=true` in `gradle.properties`, because
the Flutter plugin otherwise resets the filters to all three ABIs. The job
fails if either file carries anything but `arm64-v8a` (it caught exactly
that the first time). What it costs: Play does not offer the app to a 32-bit
phone or an Intel Chromebook. To serve them again, drop the target platform,
the filter and the property together — a later versionCode carries them,
nothing is locked in.

**The NDK is cached.** Flutter needs one exact NDK and installs it inside
Gradle when it is missing; the runner image does not carry it, so every
build downloaded and unzipped 1 GB. The `android` job (and `sim.yml`) restore it from
the Actions cache, keyed on `NDK_VERSION` — bump that with `FLUTTER_VERSION`.

**Why iOS is a compile proof and nothing more.** Ansi is a two-person household
app installed from Xcode, not from the App Store. Real iOS signing in CI means
an Apple Developer account, a distribution certificate and provisioning profile
in secrets, a temporary keychain, and an export-options plist — a pile of
expiring machinery to produce an `.ipa` nobody installs. The job proves the
release configuration still compiles and stops there. The `.app` is unsigned, so
it is an artifact, never a Release asset.

CI sets `versionName` from the tag and `versionCode` from the run number — see
§3c, which is the rule you must not break by hand.

**Re-running a tag.** The publish step is re-runnable: if a Release already
exists for the tag it uploads with `--clobber` instead of failing. To rebuild
from different code you must move the tag (`git tag -f`, `git push -f origin
v0.1.0`) — which is a rewrite, so prefer a new patch tag.

**Tagging without a terminal.** GitHub → *Releases → Draft a new release →
Choose a tag* → type the new tag → *Create new tag … on publish*, target
`main`, *Publish release*. Publishing makes the tag, the tag starts this
workflow, and the publish step uploads into the Release that already exists.
This is also the road when an agent session tags: its git proxy pushes
branches but refuses tags (`v0.28.0` was made this way).

**Rehearsing without a tag.** Actions → release → Run workflow. Everything runs
except the Release publish and the Play upload (both are gated on the ref being
a tag); the builds land as artifacts.

### 3a. One-time: Google Play internal testing

Goal: the Pixel updates itself from Play when you push a tag, with no APK
sideloading. This is a **one-time console walk**. Budget half an hour.

**Before you start, two things must be true:**

- **The Gradle signing block is committed** (§1 — satisfied since `ee768e6`).
  Still the hard prerequisite: Play binds your app to a signing identity on
  first upload.
- **The first AAB must be uploaded by hand.** The Play Developer API refuses to
  create a release for an app that has never had a binary in the console. So the
  API-driven pipeline cannot bootstrap itself; step 6 below does that once.

---

**1. Create the developer account.** <https://play.google.com/console/signup> —
one-time **$25**, personal account is fine. Expect an identity check that can
take a day or two; nothing below works until it clears.

**2. Create the app.** Play Console → **All apps → Create app**.

| Field | Value |
|---|---|
| App name | `Ansi` |
| Default language | your preference |
| App or game | App |
| Free or paid | Free |

Then Play Console → **Dashboard → set up your app** and work the declarations
(privacy policy — `https://getansi.app/privacy`, the page Health Connect's
permission screen opens, which Play requires to match; ads, content rating,
target audience, data safety). They are
required even for a private internal-testing app — do the minimum honestly.

> **The package name is set by your first upload, not by a form**, and it is
> permanent. It must be exactly **`io.ansi.app`** — the `applicationId` in
> `app/android/app/build.gradle.kts`. A mismatch creates a *different app* that
> can never update the one on the phone.

**3. Enrol in Play App Signing.** This happens automatically on first upload for
new apps; confirm it at **Test and release → Setup → App signing**.

How this connects to the keystore from §2.1: with Play App Signing, **your
keystore becomes the *upload* key, not the app-signing key.** You sign the AAB
with it, Play verifies that signature, then re-signs the app with a key Google
holds for distribution. So it is one story, not two:

- `ANDROID_KEYSTORE_B64` and friends (§2.3) — still exactly what CI signs with.
- Lose that keystore and it is **recoverable**: you can register a new upload
  key with Play support. (Without Play App Signing, losing it would end the
  app's update path forever — which is why enrolling is the right call.)

**4. Create the internal testing track.** Play Console → **Test and release →
Testing → Internal testing → Testers** tab → **Create email list**. Add both
household emails — they must be the **Google accounts the phones sign in with**.

**5. Send the opt-in link.** Same screen → **Copy link** under "How testers join
your test". Open it on the Pixel, signed in as a tester, and accept. **This
opt-in is one-time and mandatory** — until it is accepted, Play shows the app as
unavailable no matter how many releases you push.

**6. The bootstrap upload (once).** Build the first AAB, then upload it by hand:

> **Use the CI artifact, not a laptop build.** Push a tag (or run the workflow
> manually), open the run, download the `android-release` artifact, and upload
> the `.aab` from it. That way the very first binary has the same provenance and
> the same versionCode sequence as every later one. A laptop build would carry
> pubspec's `+1` and burn a low versionCode CI then has to climb past (§3c).

Play Console → **Test and release → Testing → Internal testing → Create new
release** → upload the `.aab` → **Next → Save and publish**.

**7. API access.** Now wire the pipeline up.

1. Play Console → **Setup → API access**.
2. Link a Google Cloud project (**Create new project** is fine).
3. **Create service account** — this bounces you to the Cloud console:
   **IAM & Admin → Service accounts → Create service account**. Name it
   something like `play-ci`. No Cloud roles are needed. Create it.
4. On that service account → **Keys → Add key → Create new key → JSON**. It
   downloads once. Treat it as a credential.
5. Back in Play Console → **API access** → **Refresh service accounts**, find it,
   → **Manage Play Console permissions** → grant **Release manager** on the Ansi
   app (app-level, not account-wide) → **Invite user**.
6. Hand it to CI:

```bash
gh secret set PLAY_SERVICE_ACCOUNT_JSON < ~/Downloads/play-service-account.json
rm ~/Downloads/play-service-account.json
```

Permissions can take a few minutes to propagate; a first upload that 401s
immediately after step 5 usually just needs a re-run.

**What else the console holds** (needed for the one review, and for any later
one Google asks for):

- **Privacy policy:** `https://getansi.app/privacy`, the same page Health
  Connect's rationale screen opens; the share Worker renders it from
  `PRIVACY.md` on each deploy-supabase run.
- **App access:** a reviewer account (email + password, sign-up stays off),
  pre-created in the Supabase dashboard with its own household that has **no**
  Claude key; the instructions say the AI features ask for one.
- **Declarations:** Health apps (nutrition and weight management; Health
  Connect write-nutrition only), Data safety (no data shared; Health info among
  what is collected), content rating, store listing.
- **Tracks:** the household's Google accounts are on the internal tester list
  and opted in through its link; closed testing holds one hand-made release,
  made only to get the app reviewed.

### 3b. The recurring flow

From here on every release is the same button, Actions → **ship** (§3):

→ `guard` → `android` builds and signs → `play-internal` uploads the AAB to the
internal track as release `v0.2.0`, status `completed` → **Play notifies the
Pixel and it updates itself.**

Internal-track releases go live with **no review** (that is the whole point of
the internal track versus closed/open testing), but can take minutes to hours to
reach a phone, and the Play Store installs them when it next auto-updates
(usually idle, charging, on Wi-Fi). To take one at once: Play Store → profile →
**Manage apps & device** → pull to refresh → **Update**.

Closed testing is **not** a CI target: every closed release goes through
Google's review, which would hold each update for hours or days. A closed
release was made once, by hand, only to get the app reviewed (which is what
replaces the temporary `io.ansi.app (unreviewed)` name).

The GitHub Release still gets the APK, but it is **not an update path** for a
Play install: Play re-signs the app with Google's key, so a sideloaded APK
cannot install over it (nor the reverse) without uninstalling first.

A sideloaded APK through `v0.36.0` carries a versionCode 2000 higher than its
run number (`--split-per-abi` adds 1000 × the ABI's index, and arm64 is 2).
The APK cut from the AAB carries the run number itself, so it is a
*downgrade* to a phone holding one of those: uninstall first, once.

### 3c. The versionCode rule

**Play permanently rejects a `versionCode` it has already seen.** The number
must strictly increase, forever, across every upload for `io.ansi.app`.

pubspec's `version: 0.1.0+1` cannot carry that: `flutter.versionCode` reads the
`+N`, a hand-edited constant nobody remembers to bump.

> **The rule: `versionCode` = the `release` workflow's run number.**
> CI passes `--build-number=${{ github.run_number }}`. It increments on every
> run, never repeats, never goes backwards.

`versionName` is cosmetic (it is what Play displays) and tracks the tag:
`v0.2.0` → `0.2.0`. On a dispatch rehearsal there is no tag, so pubspec's stands.

Two ways to break this, both avoidable:

- **Never upload a locally built AAB to Play.** It carries pubspec's `+N` and
  burns a low versionCode CI must then climb past. This is why §3a step 6
  bootstraps from the CI artifact.
- **Never rename `.github/workflows/release.yml`.** `run_number` is per-file and
  would restart at 1 — every subsequent upload would be rejected as a duplicate.

You do not need to bump `pubspec.yaml` for a release any more; the tag is the
version of record. Keeping pubspec roughly in step is still tidy for local
builds, but nothing enforces it.

### 3d. Tags shipped

Append-only: one row per tag, newest last. Every tag since `v0.4.0` has put a
signed APK and AAB on its GitHub Release; `play-internal` skipped by design
through `v0.32.1` (whose re-run was the first upload) and uploads from `v0.32.2`; through `v0.14.0` the APK was a fat build (88–94 MB) and from the next
tag it is arm64-only (about 35 MB). Through `v0.36.0` the AAB (76–87 MB) kept
every ABI; after it the AAB is arm64-only too, and the APK is cut from it. "Deploy" is the deploy-supabase run that
went first when the tag needed one.

| Tag | Date | What | Runs |
|-----|------|------|------|
| `v0.1.0` | 2026-09-01 | The first tagged build | — |
| `v0.2.0` | 2026-09-03 | The polish pass (plan 0022) — guard · android · ios green, the first signed APK + AAB on a Release | — |
| `v0.3.0` | 2026-09-03 | Field test round two (plan 0024) | — |
| `v0.4.0` | 2026-09-03 | Field test round three (plan 0025) | release 33758932599 |
| `v0.5.0` | 2026-09-04 | The state-of-the-world sweep (plan 0030), after the 0026–0031 cloud push | release 33903706382 |
| `v0.5.1` | 2026-09-04 | The import review fixes from the wild-garlic hunt; no migrations | release 33912875394 |
| `v0.6.0` | 2026-09-05 | Field test round five — seven plans built in parallel lanes; after the 0032–0034 cloud push | release 33961427290 · deploy 33961320740 |
| `v0.7.0` | 2026-09-08 | Field test round six — the four owner notes, the all-to-all unit rule and the vocabulary unit audit; shipped onto a cloud database **rebuilt from scratch** (owner call, cloud-setup §2c) | release 34237807444 · deploy 34237512787 |
| `v0.8.0` | 2026-09-08 | The piece weight — ADR-0015, plan 0042; after the 0039 cloud push with the template reseed ticked | release 34275484036 · deploy 34274932829 |
| `v0.9.0` | 2026-09-08 | Four owner notes built in parallel lanes — a camera door on the import form, an ingredient's name on a recipe line opens its page, a chip's new word keeps the sentence's case, a ⋯ toggle prints each line's macros; no migrations | release 34284901170 |
| `v0.10.0` | 2026-09-08 | The ingredient page reads before it edits — a fact sheet with Edit behind ⋯ — every default-unit chip live with the stranded refusal as the one gate, one density note instead of two, and typed names tidied when a field is left (Title Case for ingredients, a told suggestion with keep-the-old-word); no migrations | release 34300128198 |
| `v0.11.0` | 2026-09-09 | Five owner notes on v0.10.0 — chips take the sentence's case across every word and every name kind is Title Case, the default-unit row shows only what the row can say with one note for the rest, a new ingredient saves complete or not at all, a beverage's barcode label lands per 100 ml, and a photo import waits as long as the function can run behind a stage ladder; the two smoke files red on main green again; edge function redeployed first, no migrations | release 34411719268 · deploy 34409373514 |
| `v0.11.1` | 2026-09-09 | A UPC-A typed as the pack prints it — ten middle digits — is completed with its number-system and check digits instead of refused; no cloud step | release 34413971735 |
| `v0.11.2` | 2026-09-09 | A pack quantity with a stray comma and a label served by the cup no longer read as per 100 ml; no cloud step | release 34414628238 |
| `v0.12.0` | 2026-09-09 | The serving redrawn — the per-serving row loses its free-text field and takes any kitchen unit, the density sentence takes an amount and is the one place a density is stated, the serving is kept as a measure so the page prints the label's figures first, a scan seeds that serving from the pack's bracket, and fibre is the optional fifth macro — a total states it only when every line did; no cloud step (the seed's fibre reaches households on the next template reseed + rollout) | release 34423455276 |
| `v0.12.1` | 2026-09-09 | The macro fields as one sentence of inline slots, a scan with a printed serving landing in per-serving mode with the pack's figures, a nudge on a scanned per-100 row that names no serving, kcal whole and grams to one decimal wherever printed, and flame and wheat glyphs in the dense macro lines; no cloud step | release 34431917413 |
| `v0.12.2` | 2026-09-09 | The serving row at the same inline height as the figures, its unit picker sized to its word, and a gap between the two; no cloud step | release 34433442728 |
| `v0.12.3` | 2026-09-10 | The unit picker at the inline height, a stated density staying folded, and a scan naming a row whose only stamp was a borrowed density; no cloud step | release 34470260590 |
| `v0.13.0` | 2026-09-11 | Field test round seven — eight parallel lanes: kitchen fractions, one amount-and-unit control, measures renamed and reordered in place, one name namespace with a did-you-mean, the import cascade batched and its reading screen streamed from the server, the shop counting a row in the measure it was asked for, the seed as the owner's own snapshot, and a recipe varied for one week; after the 0040 cloud push with the template reseed ticked — the function and the app share one wire shape, so they shipped together | release 34561874981 · deploy 34561587312 |
| `v0.13.1` | 2026-09-11 | Field test round eight on v0.13.0 — the unit half of every sentence is the quantity sheet's own chip at one inline height, the ingredient form reopens in the mode the numbers were entered in with hints that say what to do, the USDA door drawn where it is needed, adding from a day asks only the slot, "Edit for this week" on Cook and Plan only, the import function streaming its model calls behind heartbeats, import's learned aliases held to the one namespace, and the allowed-units ladder applied once to the owner's vocabulary as a reviewed data pass; edge function and the 315-row template reseed first, no migrations | release 34658602960 · deploy 34658424680 |
| `v0.13.2` | 2026-09-11 | Field test round nine on v0.13.1 — the import reading marker spinning in place and its checklist in the tense it is in, an optional line wearing its tag on the editor row and that tag being the switch in week mode, and import's learning loop refusing a whole printed line as a name; edge function and the template reseed first, after eight learned aliases were retired on the owner's household, no migrations | release 34667784744 · deploy 34667684551 |
| `v0.14.0` | 2026-09-12 | Round ten — the recipe page up-levelled and optional as the cook's decision (plan 0044) — with the retire guard (migration 0041), the default-measure drop (migration 0042), an empty shelf's doors carrying their book, the Supabase CLI pinned by path, the schema doc learning drop column, and the seed re-exported from the owner's household with a reseed that now carries a re-weighed measure; after the 0041–0042 cloud push with the template reseed ticked (twice: the first reseed could not move Ginger's inch piece to 7 g) | release 34698039690 · deploy 34697520449 · deploy 34697917768 |
| `v0.15.0` | 2026-09-12 | Field test round eleven on v0.14.0 (plan 0045) — a flagged import amount prints empty instead of a unit the row cannot carry, the recipe editor's line opens into the review's card so a note can be set, and a household chooses the day its week starts with the flip re-homing its weeks on the server; after the 0043 cloud push, no reseed; a pre-existing red on main (tests reading the local-only gold corpus) fixed to skip | release 34712409998 · deploy 34711560878 |
| `v0.16.0` | 2026-09-13 | Field test round twelve on v0.15.0 (plan 0046) — ticked rows gather in a basket section that keeps its aisles, a meal's slot is a field of its editor and an add opens on the day's first unfilled slot, a piece-weighted row is bought in pieces, a measure that weighs a piece is the row's word for one at every door (ADR-0016; the owner re-pointed existing lines on cloud by hand), and the last tick bursts confetti; no migrations, no deploy | release 34728629162 |
| `v0.16.1` | 2026-09-13 | Three owner notes on v0.16.0, built in parallel lanes — the week's day foot and band read in the ingredient line's grammar (flame and sheaf, no `g`) with every unit glyph centred on the digits by construction and a pixel guard under the real fonts, the shop's confetti plays on every finishing tick rather than once per list, and the camera door photographs page after page with a question between them; no migrations, no deploy | release 34762113346 |
| `v0.17.0` | 2026-09-13 | Step 10 — wide screens on the web and on an iPad in landscape (plan 0047): one outer shell putting a rail or sidebar beside the content with every back rule unmoved and sheets presented as dialogs, one file reading the viewport and one wrapper applying the measure, Cook as a single schedule sheet, the Library as an open ledger, the Week as today beside the week's agenda, the recipe page and its editor in two columns, the import review in three with the read page beside the lines, the Shop's provenance pane and the vocabulary's two panes, a hover and a focus ring on every glyph control, and the URL following the route. The browser bundle builds in CI; no migrations. `import-recipe` gained two optional fields additively, so **a deploy-supabase run is owed** before a source span can light. **`pages` did not deploy** — the `github-pages` environment refuses a `v*` tag (§6.1), which failed the job and the run with it; `guard` · `android` · `web` · `ios` are green and the signed APK and AAB are on the Release | release 34801815051 (pages ✓ on the re-run, once the environment admitted the tag) |
| `v0.18.0` | 2026-09-14 | Field test round fourteen on v0.17.0 (plan 0048) — the wide Week swaps its panes, the agenda at left naming every meal in one small mono run with the phone's macro strip under each day and the week's band at its foot, the day pane at the phone's own meal size with the one add door; the serif has five named sizes and every title reads its role off the scale, held by a structural test; the wide vocabulary's pane draws no chrome while it loads, a pick is the URL and the lit row is scrolled on screen; the servings scaler is a control not a band, the search field is the app's type with its magnifier inset, the Shop's sync line keeps its height and a fast tick draws nothing; and a tap rules a method chip or a whole step off while you cook. No migrations; the deploy-supabase run 0047 owed was made before this landing | release 34920091755 |
| `v0.19.0` | 2026-09-17 | Food cost, phase one, and a meal eaten out (plan 0049) — receipts are the price table (0044, 0046: the pack kept in the words it was bought in), the price sheet and Price group with an edit and delete door on every row, the recipe panel flipping between Macros and Cost with one `Show line figures` toggle, the week band's cost to cook and the Shop's estimates, ADR-0017; a planned meal is a recipe, a bare ingredient or a meal eaten out (0045) read through one kind; the picker names a missed search; every type role names its face. Deploy 35288483877 went first | release 35290599044 |
| `v0.20.0` | 2026-09-18 | Food cost, phase two (plan 0049) — the `import-receipt` function reads a photographed receipt in the recipe import's two calls, joins overlapping shots by position, matches every line through the cascade and learns no alias; the Shop's scan door, the reading checklist, the review with its join card and money-first line cards, Save writing the receipt whole, the Receipts ledger by week and store, and the week band's spent line. No migrations; deploy-supabase (both functions) went first — run 35315258132 | release 35315449047 |
| `v0.21.0` | 2026-09-19 | The first receipt feedback pass, off the owner's own 29-line strip (plan 0049) — a dashed date parses, a paper printing no subtotal holds its lines against the total less tax and the join card says which figure it used, an unmatched card is titled by the printed name alone (`name_printed` rides the wire and is stored, migration `0047`), Bought is a calendar door, PRICE is a chip on every open card, and a saved receipt opens the same review with Save rewriting it in place and a delete under it; a line's twins on the same receipt are answered together, and the household's own saved lines are the match memory, recalled by printed name and still taught to no alias; *keep as a measure* names the word it actually buys and the house style it is written in, with one authoring rule behind every door that types a label, and a word that already says its size says it once; the unit picker drops the serving, opens on its first chip and leads with the imprecise default; a measure that lands leaves the form ready for the next and keeps the unit it was weighed in; a pack pre-fills from the printed name's last buy; the ingredient editor carries the Price group; and an aggregate that left a meal out reads `at least` on the recipe, the week band and the Shop. Also the Shop header's `receipts ›` door, the product spec's cost-and-receipts section and its `On receipts` section, and the recipe-measures frames drawn on the board as proposals only. Deploy 35475174213 went first; 35471848148 pushed `0047` and both functions an hour earlier and then failed on the sync-stream leg | release 35475474423 |
| `v0.22.0` | 2026-09-19 | The **reader** half of a recipe's own words (ADR-0018) — a recipe coins a named amount for a share of what it makes, `blob` = 15 g, each measure carrying its own unit and gated on a `makes` in that unit's family, with migration `0048` bringing the table and its `recipe_measure` sync stream; a component line is denominated in a unit *or* in one of those words, and a measured line is read, costed, cooked and shopped in the word it was written in and cannot be re-denominated behind the cook's back — the component chip row leads with the recipe's own words, the "used in" row stops reading a wordless line as batches, and the data layer says what a word *is* rather than how many fit. **No authoring door ships here**, which is the whole point of the two-release rollout: a build older than this tag crashes on a component line whose `unit` is null, so **both phones must be on `v0.22.0` or later before the release that lets anyone coin a measure**, and until that one lands nothing can write such a line. Also: a learned alias names a thing and not a decision — a decision word is matched with a plain pattern, and a seed guard refuses a decision-shaped row with no allowance — and the seed is regenerated from the owner's cleaned household, 323 ingredients (323 complete) · 326 measures · 157 aliases, its packaging labels in the house style `pack (N oz)`. Deploy 35480151258 went first with `reseed_template` ticked | release 35480850534 |
| `v0.23.0` | 2026-09-19 | The **authoring** half of a recipe's own measures (ADR-0018) — the recipe editor's MEASURES group under what the recipe makes, and the component amount sheet picking a measure or coining one behind its `+`, wherever a component's amount is edited. **Version floor:** a build older than `v0.22.0` casts a line's `unit` to a string and fails across the whole library once a measured line syncs, so every phone in a household must be on `v0.22.0` or later before anyone coins a measure. No migrations, no deploy | release 35486566126 |
| `v0.23.1` | 2026-09-20 | The review's fixes on `v0.23.0` — a recipe measure's unit must be in a measuring family (migration `0049`), a measure coined behind the `+` returns to the amount and reaches the row that says it, a measured line resolves its word by id, and the refusals say "measure"; on receipts, an edit tombstones only the lines it dropped, a failed write keeps the review, a receipt with every line dropped cannot be saved, a hand-typed receipt is not read as paper, and recall remembers "it is food" too; plus the docs tidy. Deploy 35517516397 went first | release 35517782927 |
| `v0.24.0` | 2026-09-20 | A receipt line carries a count — a count sub-row (`8 @ $2.99`) attaches to the line above it instead of becoming a junk line, so a price is paid ÷ (count × pack); the review gains a COUNT chip and reads `8 × block (16 oz)`. Migration `0050` (additive, default 1). Deploy 35534417017 went first | release 35535846613 |
| `v0.24.1` | 2026-09-20 | A line the reader missed is added by hand from the foot of the receipt's Lines list — picker, then price — and stores no printed words, so the match memory learns nothing from it; plus the board audited against the code. No migrations, no deploy | release 35540489722 |
| `v0.25.0` | 2026-09-21 | The ingredient form reads a nutrition label off a photo as a draft (the new `read-label` function, figures as printed, never computed), and receipt names keep every printed word. No migrations. Deploy 35673295982 went first | release 35674072824 |
| `v0.26.0` | 2026-09-23 | A label read blocks the form behind a progress screen, sets the density from the serving line and replaces an old one; a density reads back as said (`⅓ cup weighs 40 g`, an ounce-only label keeps `1 oz`) or as a worked-out sentence; a typed price is the row's base price with an optional store, never a manual receipt, and a cost is the newest receipt price, else the base price. Migrations `0051`–`0053` (additive). Deploy 35874525431 went first | release 35876842531 |
| `v0.26.1` | 2026-09-27 | A receipt's time moves as well as its day — the Bought sheet holds a 24-hour clock under the calendar, *Use it* commits both, and a moment later than now is refused; plan 0049 closes. No migrations, no deploy | release 36350896806 |
| `v0.27.0` | 2026-10-09 | Timers on the recipe page (plan 0050) — a method's timer chip starts a timer at the middle of its range and counts in the step; one dock row on every screen with the recipe's whole title and +N for the list, held open in the wide sidebar; a due band with +1 min and Stop that rings for a minute; a scheduled local notification rings with the phone asleep (Android: insistent on the alarm stream, an ongoing countdown, the exact-alarm ask on the first timer; iOS: the notification delegate); Keep screen on in the page's ⋯ menu, and on the web a timer holds the wake lock and counts in the tab title. Also the receipts ledger's month reads the app's day. New packages and Android desugaring; no migrations, no deploy. Rehearsed first on the branch (run 37900879424: android · web green, iOS compiled) | release 37909905933 |
| `v0.28.0` | 2026-10-10 | A recipe's share link (plan 0051) — *Share link* in the recipe page's ⋯ menu hands `https://getansi.app/r/<token>` to the share sheet (`share_plus`; the web copies it), *Stop sharing* revokes it; the public page is the app's own Dart compiled to JS, rendered by the new `share-recipe` function behind the `ansi-share` Cloudflare Worker on `getansi.app` — nested sub-recipes, a recipe's own word with its amount, macros by the app's rule, a servings stepper, timers, schema.org JSON-LD that Import reads. Also: a line said in a recipe's own word scales with servings. Migration `0054`; deploy 38029317915 went first, 38029878853 set `SHARE_BASE_URL`; the first build to carry `SHARE_BASE_URL` and the first to compile `share_plus` for Android and iOS. Tagged from GitHub's Releases page | release 38031359237 |
| `v0.28.1` | 2026-10-10 | The web build reads the Pages site's address and builds for its path — `/` on a custom domain, `/<repo>/` on the project site — so serving the app on `app.getansi.app` needs no workflow edit (§6.1); no migrations, no deploy | release 38052670325 |
| `v0.29.0` | 2026-10-15 | A pass over buttons and menus (plan 0052) — the recipe page's Edit is a pencil in the bar, and from a week it offers *Edit recipe* and *Edit for this week* side by side; every ⋯ groups its items, with Delete last, alone and in red; Move up / Move down only where they move something, and the week menu's duplicate *Jump to today* gone; the theme's destructive is Ansi's own red (`gone`), on a menu's Delete, the confirm behind it and a failed write's toast. Also: toasts swipe away sideways as well as down. No migrations, no deploy. Tagged from GitHub's Releases page | release 38730992318 |
| `v0.30.0` | 2026-10-19 | Ask Ansi, slice 1 (plan 0053) — a question about the recipe on screen, typed or spoken, answered from the app's own scaled lines and steps by the new `ask` function relaying to the model, every number out of a tool result; three on-phone actions (a step's own timer, the servings stepper, opening another recipe); answers read aloud and a spoken question sent on a pause; a timer named by what it times read from its step first. Paid eval 28/28 first moves, 17/17 answers, $0.0044. Also: a row swapped in for the week alone has its nutrition, and a receipt line opens on the size its own name prints. No migrations. Deploy 39187852214 went first (attempt 2) | release 39188275832 |
| `v0.30.1` | 2026-10-19 | A spoken question waits for the member's pause, not the phone's — Android's recogniser ends a session on its own silence of about a second, so the app restarts it, keeps its words and sends after 2.5 s of quiet (6 s for a first word, 30 s in all). No migrations, no deploy | release 39191302407 |
| `v0.31.0` | 2026-10-19 | Ask Ansi, slice 2 (plan 0053) — the door on the Library, Week, Cook and Shop too; questions about the week, the cook plan and the list; changes to the plan and the list as a card written only on Confirm, in one transaction that refuses a meal edited meanwhile; an unsaid amount is the ingredient's usual one, and the Week's snack sheet and the Shop's top-up sheet open on it; shorter answers; a question Ansi asks back reopens the mic. No migrations. Deploy 39270405613 went first; the paid eval was not run. Tagged from GitHub's Releases page | release 39313729599 |
| `v0.32.0` | 2026-10-23 | Ask's figures (plan 0053) — calories and macros, costs beside what was spent, the trip estimate and an ingredient's latest purchases, each the screens' own figure. Eaten vs planned (plan 0054) — a tick on your own avatar and *I ate this* with its time, *Had something else* (also to Ask, `had_instead`, for a meal today or earlier), the band's EATEN line, Cook's leftover question (Kept · Binned · Eaten), and Health Connect on Android behind one switch in Account, write-only. The first build with Health Connect's client: `MainActivity` is a `FlutterFragmentActivity` and minSdk is 26. Migrations `0055`–`0057`; deploy 39765796412 went first, `ask` included, ahead of the app. Rehearsed first on main (run 39767206589: android · web · ios green). Tagged from GitHub's Releases page | release 39879653370 |
| `v0.32.1` | 2026-10-24 | Eaten vs planned fixes (plan 0054) — the tick replaces the avatar's initial; app pills and the sans face on Cook and Health; an ad-hoc meal can always be said; Health Connect says when it did not send. No migrations, no deploy. Its re-run, once `PLAY_SERVICE_ACCOUNT_JSON` was set, was the first CI upload to the internal track | release 40102760454 (attempt 2) |
| `v0.32.2` | 2026-10-24 | Android Google sign-in opens in a Custom Tab and closes it on the way back: the redirect lands on a trampoline (`AuthCallbackActivity`) that hands it to the running `MainActivity` with CLEAR_TOP, which stays `singleTop`. Also: the share Worker serves `PRIVACY.md` at `getansi.app/privacy` (live since the deploy before it). The first tag uploaded to Play by `play-internal` | release 40118371807 |
| `v0.33.0` | 2026-10-25 | The eaten block is one question, then its answer (plan 0054); the privacy page says who else can read a household's data. No migrations, no deploy | release 40154111616 |
| `v0.34.0` | 2026-10-25 | Already got it (plan 0055) — a pass at home says what is already in the cupboard, all of a row or an amount; a part-have shortens the row and says so, a whole-have moves to *At home*. Migration `0058`; deploy 40217682623 went first | release 40217832111 |
| `v0.35.0` | 2026-10-26 | The Shop refresh (plan 0056) — a row leads with what you buy and opens its breakdown from the amount (› closed, ⌄ open); Basket, *At home* and the plan's notes fold to one line each; a `To buy · At home?` toggle; one search field adds an ingredient or a non-food item; scanning moves to the receipts ledger; a row's price is the cheapest seen in 90 days with its store, and the trip and Ask's trip answer sum those. Also: an offline token refresh no longer reaches the crash toast, and iOS builds carry the CocoaPods integration `flutter_tts` needs. No migrations; deploy 40430955103 went first (`ask` only; its sync-streams leg failed on a PowerSync 500 and passed on attempt 2) | release 40431440537 |
| `v0.35.1` | 2026-10-27 | A Shop row acts only from its check box (a 44 px target) and its chevron (48 px, to the row's edge); the name, the amount and the sub-line no longer tick or open, and a basket or *At home* row goes back only from its box (plan 0056, R13). No migrations, no deploy | release 40518460490 |
| `v0.36.0` | 2026-10-29 | The week strip, one shared component, on every cook session, in the meal editor and on the recipe page; a cook gap's buttons open the editor where its fix lives, and the editor lands on MAKES or one line from a link; the copy pass (plan 0057) and foods, not ingredients (plan 0058). No migrations; the Ask prompt was redeployed by hand | release 40840070375 |
| `v0.36.1` | 2026-10-30 | A part-have's need on the Shop list says "more" ("1 at home · need 2½ more"). The first tag on the one-build pipeline: an arm64-only AAB (34.7 MB, was 87) and the sideload APK cut from it by bundletool — a phone holding a sideloaded APK from `v0.36.0` or earlier uninstalls once (§3b). No migrations, no deploy | release 40992141548 |
| `v0.37.0` | 2026-11-01 | Use it up (plan 0059) — the planning picker leads with last week's cooked leftovers still good for the day, a meal from one written with `leftover_of` and never cooked, bought or costed again, then up to three recipes that would use the most of last week's spare fresh food (sub-recipes and all), with *what's left ›* showing how it was worked out; the Shop offers that spare as at home in the row's own words, with *Use all*; Cook asks *Binned · We ate it* once a cooked leftover is past its use-by, on the phone, at a desk and for last week's batches on this week's tab, and *Kept* is gone. Also the recipe page's week band sets each day's initial over its mark. Migration `0059`; deploy 41308689885 went first | release 41310213479 |
| `v0.38.0` | 2026-11-08 | Leftovers, the reader half (plan 0060) — migration `0060` brings `leftover` (a fridge or freezer row: a recipe or the household's words, its portions and since when) and `plan_entry.from_leftover`, a meal eaten from one, which the cook plan, the shop and the week's cost pass over as they do `leftover_of`; one pure seam merges cooked batches with stored rows. **No screen writes a row yet**: both phones must be on this build before the release that does. A move through Ask now keeps a meal eaten from a leftover. Also the Week lens opening on the member signed in. Deploy 42428647817 went first | release 42429598846 |
| `v0.39.0` | 2026-11-08 | Leftovers, the writer half (plan 0060) — a fridge icon in the Week header opens one page of what cooked food is in the fridge and the freezer: a row starts from the ticks and is corrected on its stepper, **Freeze**, **Froze it** (late, dated at its fridge date), **Gone** and **Clear all**, and **＋** adds a leftover in a recipe or the household's own words; nothing clears itself — a row past its date says so, and a dot on the icon says one is. The picker's *Use up* offers both shelves, a recipe with a freezer row asks **Frozen · Cook fresh**, a meal from either shelf reads `leftover` on the Week (blue from the freezer), and Cook no longer asks what became of a batch. No migrations; `make test-sim` green on the iPhone 17 simulator (ten tests) | release 42434812542 |
| `v0.40.0` | 2026-11-14 | Leftovers by the ticks and remembered (plans 0061, 0062) — no tick means you didn't eat it; the cook day is the earliest ticked day; a fridge row is good till cook day + fridge days; each cooking is a saved record that meals link to, and ticks, corrections and freezes sum to what's left; **From leftovers · Cook fresh** whenever a pot exists, past days included; a pot picked for next week is cooked and bought once; a dish counts as a whole across its pots; one date rule; Undo on Freeze, Froze it, Remove gone off and Cook fresh instead; a recipe opened from Cook or a Week title opens at the cooking's amount; three leftovers smokes. Migration `0061` deployed first (deploy-supabase 43607885222); the full sim suite green on CI (sim 43606783601). Both phones should update together | release 43608131946 |
| `v0.40.1` | 2026-11-14 | Fixes from the phones on `v0.40.0` — a meal everyone has ticked today is eaten at once (only unticked eaters' portions stay spoken for); the sync banner sits below the status bar so *Show me* can be tapped; a partner's *Something else* shows as a swap on their avatar; a PUT that hits a natural unique key (`week_recipe_line_override`, `week_plan`) merges onto the row that holds it instead of dropping, held by a structure test over every unique key. No migrations; full sim suite green on CI (43612571583) | release 43613556759 |
| `v0.41.0` | 2026-11-22 | Optional ingredients chosen in the recipe (plan 0063): each quotes the step that uses it, the method greys what was not picked, the Shop never says optional, a copy of last week carries the ticks. Scaled amounts a measuring set holds: a spoon rounds to eighths of a teaspoon (stepping down a spoon when too coarse, a crumb a pinch), the scaler says servings only, steps a part portion to the whole either side and takes a typed amount. Five field fixes: a receipt's weight survives a printed rate, its sum closes on the total less tax, a pack of one states its size, the Shop's notes wrap, a leftover reads its cooking week's choices. No migrations; deploy 45074544116 went first (`import-receipt`, and `share-recipe` with the rebuilt page); the full sim suite green on CI (45073372191) | release 45074767029 |
| `v0.42.0` | 2026-11-27 | A step's own amount (the can of water): an `amount` step token that scales with the servings and is never bought or counted, marked with *To amount* or *＋ amount* in the method editor; import never marks one. An optional line stays a row in its own group, its `optional` pill the switch. Recipe import on Claude Haiku 5.5 with thinking off and a prompt retuned for it (a printed lemon volume wins, a mixture's later name is never a chip); receipts and labels stay on Haiku 4.5. The household's cleaned vocabulary is the seed (327 ingredients). No migrations; deploy 46049333798 went first (functions, streams, template reseed); the full sim suite green on CI (46046952185). Update both phones before using *To amount*: v0.41.0 cannot read one | release 46049622069 |
| `v0.42.1` | 2026-11-29 | Cook says a part batch in portions, never its factor: the whole-batch switch reads `1¾ portions` where it read `×0.44 exact`, a cooked tile's head reads `7 portions` and the wide sheet's tick `1¾`, and only whole batches stay a factor (`×2`). No migrations, no deploy. The first tag cut by Actions → ship (§3): the full sim suite green inside it | ship 46284665328 · release 46285928501 |
| `v0.43.0` | 2026-12-06 | Households (plan 0066, ADR-0019): each person may own one household and join another with a one-use, two-day invite code, and no sign-up is seated anywhere automatically. Each phone is in one household and moves from Account (Households, Move here), waiting for its uploads and re-syncing from empty; a move on one phone never moves another. A household started from another shares its cookbook for good (recipes, books, ingredients, edited from either) and keeps its own weeks, shopping, receipts, prices and currency, chosen once and shown on Account. A base price is the household's own, and no price crosses households. A new meal lists who is here: someone whose phone is in another household is away and left off it. Money prints in the household's currency. Scaled step amounts read as said (a word agrees with its figure, a spoon amount from half a cup is said in cups, a vague word never scales). Migration 0062 and the sync config deployed together. Update both phones before using households. | ship 47706509845 · release 47708856702 |
| `v0.43.1` | 2026-12-06 | A European receipt's date reads day-first: a slashed date whose numbers allow one reading takes it, a dotted one (03.09.2026) is day-first, and any other follows the household's currency, month-first in dollars and day-first elsewhere. Month names read in Spanish, French, German, Italian, Portuguese and Dutch. No migration; deployed the receipt import. No phone update needed. | ship 47710747773 · release 47711746071 |
| `v0.44.0` | 2026-12-12 | Homes (plan 0068, ADR-0020): one household holds more than one home, each with its own weeks, Shop, prices and currency, while recipes and ingredients are shared; homes are rows on Account, where you add a home, invite someone and say which home you are in, and your other phones follow. Each household brings its own Claude key, set once on Account and sealed on the server; import, receipts and Ask Ansi use it, with a how-to sheet at every Claude door. A welcome tour (plan 0069) shows a new phone Library, Week, Cook and Shop (and the home you are in, with two), once; after an update, a What's new sheet names the release's new things and its tour walks only those. Homes is the first note. Account gains Replay the welcome tour. Migration `0063`; deployed the streams, `set-claude-key` and the Claude functions. Update both phones, then paste the household's Claude key in Account → Claude. | ship 49056666401 · release 49058319439 |
| `v0.45.0` | 2026-12-16 | Feast (plan 0070): add a feast to any day from ‘new feast’ on the Week, with its dishes, when you eat and how many are cooking. Claude (Opus 5.5, on the household's own key) works out the timings around the home's ovens, shelves and hob rings, prep first, and asks only about clashes; the app checks every plan before it is kept. Cook from it on a timeline, a lane per dish on a tablet and one column on a phone: tick jobs off, nudge the rest ±5 minutes, and a Now card says what is next while the plan's oven timers start themselves and ring on every signed-in phone. Each home's kitchen (ovens, shelves, hob rings) is set once on Account. Account is redesigned: each home a card with its week, money and kitchen, and usual portions go up in quarters or as typed. A What's new note walks Feast. Migrations `0064`–`0068`; deployed the `feast` function and the streams. Update both phones before planning a feast. | ship 49869805276 · release 49878181199 |
| `v0.46.0` | 2026-12-16 | Feast plans on the server (plan 0070, slice 9): once asked, Claude works out the timings without the phone, so a locked phone or a closed app loses nothing and nothing is paid for twice; every phone in the home shows the same progress and the same question, the first answer is kept, and *Stop planning* ends it. Each feast's planning stops at $5, counted across its tries, with *Allow another $5* to carry on; the Week row says *planning*, or *a question* in amber. A feast's timers ring on every device of the home by push with Ansi closed (slice 8): Android through Firebase, the iPad's installed web app through Web Push, with *+1 min* (on every device) and *Stop* on the notification; *Ring on this phone* or *Ring on this tablet* turns it on or off. Claude's question, the plan ready and *Not quite there* are pushed too. A failure now reads as its sentence alone. Migrations `0069`–`0070`; deployed `feast-plan` and `feast-ring`, with the old `feast` relay kept for 0.45 phones. no tour: 0.45's note stays the one a phone has not seen. | ship 49934528170 · release 49939565674 |
| `v0.47.0` | 2026-12-17 | Feast planning online (plan 0072): the phone asks the server about a feast's planning instead of trusting its synced copy, so opening it from a push, a refresh or on a weak signal shows the run as it is and can never start or replace one; the server keeps one run going per feast, and a repeated tap starts nothing new. The planning page updates live, with a strip when it can't reach Ansi, and an answer that fails to send stays chosen with *Send* to try again. The feast form's save goes to the server, which refuses a change to what Claude plans from while it plans; the reason shows on the form with your edits kept. Android asks for notifications after sign-in, and *Ring on this phone* says when they are off. Migration `0071`; deployed `feast-plan` and the streams. Update every phone before planning a feast: a 0.46.0 phone can no longer start one. no tour. | ship 50019772061 · release 50025950677 |
| `v0.48.0` | 2026-12-17 | Feast asks about clashes whole (plan 0074): Claude drafts the day at every recipe's figures, then asks one question per stretch of the day where clashes overlap, earliest first, each option a whole plan with a line per dish; an answer holds for the rest of the planning, shown as settled. Every hot dish comes off the heat at serving, apart from its own rest, and nothing is cooked early to wait; a dish moved to another temperature takes the time the cook or Claude gives it. The web app notices a new release (plan 0073): it reloads onto it on its own at a safe moment, or shows *A new Ansi is ready* with Reload, and a change refused by an older page says *Ansi has been updated*. Every spinner turns on its own centre. No migrations; deployed `feast-plan`. no tour. | ship 50157364206 · release 50162622854 |
| `v0.49.0` | 2026-12-20 | Feast plans by patch (plan 0074): Claude writes the day once, then checks only what each change moves, offers each option as a plan that has passed its check, and hands in the chosen plan by its check; a question offering an unchecked or failing plan is refused. Fewer words a plan, so planning is quicker and cheaper. No migrations; deployed `feast-plan`. no tour. | ship 50669774746 · release 50674227428 |
| `v0.50.0` | 2026-12-25 | A feast you can read (plan 0070): the plan opens on *Steps*, every job in time order with its instruction in full and the amounts it needs, in place of the cut-short lanes. *Ingredients* is one list of what to get out for the whole feast, each dish with its own amount and note, checked off as Shop is (on this device, while the page is open). The lanes are under *Timeline*, as they were. On a tablet the Now card and the timers show their words whole. No migrations, nothing deployed. | ship 51800679683 · release 51808109752 |
| `v0.51.0` | 2026-12-25 | Feast timers and editing (plan 0070): what cooks is two steps, put in and take out. *It's in* starts the timer and *It's out* ends it, on the plan, on the Now card and on a notification; nothing starts by itself any more. When something goes in late the later steps move back, and dinner too if it needs to, with *Undo*. The pencil edits a plan, before the day or on it: reorder, change, add or remove steps, with a clash said under the step that was moved; it takes the place of *Nudge*. A step opens its recipe, and a plan that has moved warns only about what is left to do. Every search field clears in one tap (plan 0075, phase 0). Migration `0072` (`feast_start`, `feast_edit`); deployed the sync streams and the edge functions. Update every phone and tablet in the home before cooking a feast: one still on `v0.50.0` starts its own timers and nothing it starts rings elsewhere. | ship 51854754027 · release 51857741874 |
| `v0.52.0` | 2026-12-25 | Recipes without servings (plan 0075, phases 1 and 2): a spice mix or a mincemeat can be saved without saying how many it serves. Serves and each *Makes* amount follow one rule: + adds it, ✕ clears it; clearing the first amount moves the second up. A new recipe opens with neither said, and an import leaves Serves empty when the page prints none. Such a recipe scales in batches, says *makes 80 g* where others say *serves 4*, and gives its macros and cost per 100 g, or per spoon, cup, piece or batch. Clearing something in use asks first on Save: *Keep 4 servings* or *Save anyway*. Planning one asks for its servings, and Cook shows a gap until it has them; the picker's *Recent* leaves it out until something is typed. Migration `0073`; deployed the edge functions. **Update every phone, and reload any open web tab, before adding, importing or clearing a recipe without servings**: an older build cannot open its recipes once one is there. no tour. | ship 51867829636 · release 51870787985 |

## 4. Deploy Supabase

### 4.1 Configure it (once)

```bash
# Personal access token — supabase.com/dashboard/account/tokens (starts sbp_).
# Not a project API key (sb_publishable_… / sb_secret_…): those are the
# app's and the functions' keys, and the CLI refuses them. Fine-grained, with
# exactly the scopes listed under this block. A step-1 "Invalid access token"
# means the stored token is no longer valid (revoked, or expired); "necessary
# privileges" means it is scoped too narrowly.
gh secret set SUPABASE_ACCESS_TOKEN

# The project's database password (Supabase → Project Settings → Database)
gh secret set SUPABASE_DB_PASSWORD

# Project ref — the <ref> in https://<ref>.supabase.co (a secret for the
# masking: it names the household's project and the repo is public)
gh secret set SUPABASE_PROJECT_REF --body '<ref>'

# PowerSync personal access token — powersync.com dashboard → account → tokens
gh secret set POWERSYNC_ADMIN_TOKEN

# PowerSync instance id — the <id> in https://<id>.powersync.journeyapps.com
# (the CLOUD_POWERSYNC_URL in cloud.env)
gh secret set POWERSYNC_INSTANCE_ID --body '<id>'

# Optional — the share host's Worker (cloud-setup §3d). Unset, step 3b skips.
gh secret set CLOUDFLARE_API_TOKEN
gh variable set CLOUDFLARE_ACCOUNT_ID --body '<account id>'

# Optional — turns a recipe's Share link on in release builds, and sets the
# share-recipe function's SHARE_BASE_URL to match. Set it last (§3d step 6).
gh variable set SHARE_BASE_URL --body 'https://getansi.app'
```

**The access token's scopes.** Projects: only Ansi. Preset *No access*, then
exactly these; everything else stays None, including every scope under
*Infrastructure and delivery* and *Account and organization*:

| Group | Scope | Level | Which step needs it |
|---|---|---|---|
| Project | Project Settings | Read | `link` reads the project |
| Database | Database | Read-write | the opt-in reseed's `db query --remote` |
| Database | Database Config | Read | `link` |
| Database | Connection Pooling | Read | `link` and `db push` find the host |
| Database | Migrations | Read | `db push` applies over the DB password, not the token |
| Application services | API Keys | Read | `link` |
| Application services | API Key Secrets | Read | `link` reads the keys' values; without it step 1 fails on `GET …/api-keys` |
| Application services | Auth Config | Read | `link` |
| Application services | Data API Config | Read | `link` |
| Application services | Storage Config | Read | `link` |
| Application services | Edge Functions | Read-write | functions deploy |
| Application services | Edge Function Secrets | Read-write | step 3b's `secrets set SHARE_BASE_URL` |

A 403 from the CLI does not name the scope it lacks. To find it, run `supabase
link --project-ref <ref> --debug` locally with the token in
`SUPABASE_ACCESS_TOKEN`: the last `HTTP GET` before the refusal is the
endpoint. Add that scope by editing the token (the secret stays valid), then
re-run.

### 4.2 Run it

Actions → **deploy-supabase** → Run workflow. One job, in order:

1. **link** — `supabase link --project-ref $SUPABASE_PROJECT_REF`
2. **db push** — `db push --yes --remote`: applies migrations the project has
   not seen (idempotent). Every hosted call in the job carries `--yes`, and
   the database ones `--remote`: CLI v3 refuses an unattended hosted change
   without the first and targets the local stack without the second
3. **functions deploy** — ships `import-recipe`, `import-receipt`,
   `read-label`, `ask` and `feast`, each by name
4. **sync streams** — validates then deploys
   `docker/powersync-cloud.streams.yaml` to the PowerSync instance
   (`powersync deploy sync-config`, CLI pinned). The CLI insists on a project
   directory even with an explicit file path, so the repo carries
   [`powersync/cli.yaml`](../powersync/README.md) — one line, `type: cloud`,
   and deliberately no `service.yaml` (that would let a run rewrite the
   instance config; only the sync config rides this button). This leg exists because of
   the 2026-09-01 outage: a cloud rebuild left the dashboard streams frozen at
   step 7.5, so `ingredient_measure` synced to no device while every
   repo-side check stayed green. Streams now ride the same button as the
   schema they must match — run this workflow after ANY cloud `db reset`,
   even one with no migration changes.

5. **reseed the template vocabulary** — only when the run was dispatched with
   **`reseed_template` ticked**: `seed_vocab.sql` → `seed_usda.sql` (skipped
   when the reference table is already populated; its 8,204 plain inserts
   never change between releases) → `seed_usda_index.sql`, in the runbook's
   order, against the member-less template household only. This is the
   **promote-to-template** leg of the cloud → seed direction: `seed_vocab.sql`
   is generated from an export of the owner's live household, and the button
   puts those curated rows back as the template new households clone.
   Re-runnable since migration `0020` (one live template row per
   `match_text`; the generated seed upserts on it). Tick it whenever
   `supabase/seed/**` or `supabase/seed_vocab.sql` changed.

Then it prints a step summary naming the legs it deliberately did not do.

### 4.3 The posture, and the trade

Dispatch-only, never push-triggered. A migration is immutable once applied to
cloud and a bad `db push` is not a revert away, so touching cloud stays a
deliberate act — CI's job is to make that act *one button with the right order
and credentials*, not to make it automatic on merge. This matches
[`supabase/AGENTS.md`](../supabase/AGENTS.md) ("migrations are immutable once
merged") and cloud-setup's insistence that dashboard state is walked by a human.

The trade being made knowingly: a Supabase PAT in CI is a credential that can
do anything to the project. It is accepted here because the repo is private,
the workflow cannot be triggered by a PR, and the alternative — running
`db push` from a laptop with the same token in a shell — is not safer, just
less repeatable. The repo being public does not change this: a workflow that
only runs on `workflow_dispatch` can be started only by a collaborator, and
GitHub never hands repository secrets to a workflow triggered from a fork.
What would change it is adding a push- or pull-request-triggered job that
reads the token — do not.

### 4.4 What this workflow will never do

- **Roll a reseed onto existing households**
  ([cloud-setup §2b](./cloud-setup.md)). A reseed updates the *template*
  household; households already onboarded keep their old clone until the §2b
  rollouts run — `rollout_ingredient_refresh.sql` for `ingredient` columns,
  `rollout_measure_refresh.sql` for measures. Preview first — each reports the
  per-household blast radius — then run it, then re-run the preview: every
  leg should read 0.
- **Set function secrets.** The KEK slots `CLAUDE_KEY_KEK_A` and
  `CLAUDE_KEY_KEK_B` are `supabase secrets set` only ([cloud-setup
  §3b](./cloud-setup.md)). CI has no business holding them, and `supabase
  secrets list` shows names, not values.
- **Touch dashboard-only settings.** Auth hook, JWT audience, public sign-up —
  cloud-setup's checklist, walked by a human. (Sync streams left this list on
  2026-09-01: the workflow's step 4 deploys them via the PowerSync CLI.)

After a deploy, run [`scripts/cloud_verify.sh`](../scripts/cloud_verify.sh) and
record the run in cloud-setup's ledger.

## 5. Full ship checklist

The [`/ship` skill](../.claude/skills/ship/SKILL.md) walks this for an agent.

1. `scripts/ship.sh version` and `scripts/ship.sh deploy` say what the release
   is and what cloud work it owes.
2. Write the docs on `main`: the version's row in §3d, and the roadmap's
   untagged rows moved into Shipped, leaving `Nothing.`. `ship` refuses to run
   without both.
3. Seed changed? `reseed_template` on the run (§4.2 step 5), then cloud-setup
   §2b (§4.4) by hand if existing households need it.
   **The reseed handles renames, re-weighs and deletions itself.** The template on cloud
   is long-lived and the seed upserts by `match_text`, so a renamed row still
   arrives under its new key — but the generated file then soft-deletes every
   template row, measure and alias the snapshot no longer carries, and raises
   a notice saying how many went. The old name is retired by the same run that
   adds the new one. Read that notice: a count far off what you changed means
   the snapshot, not the template, is wrong. (Renames used to need a hand-run
   statement first; six of them once left five orphans to tombstone by hand.)
4. Actions → **ship** → Run workflow, ticking what step 1 said. (No pubspec
   bump — the tag is the version of record, §3c.)
5. Watch it: `plan` · `sim` · `deploy` · `tag`, and the release run `tag`
   links: `guard` · `android` · `web` · `ios` · `play-internal` green, and
   `pages` deployed — it skips itself where no host exists, and fails the
   whole run where the `github-pages` environment will not admit the tag
   (§6.1).
6. After a deploy: `scripts/cloud_verify.sh` clean, and the deploy appended to
   cloud-setup's ledger.
7. Update each phone from the Play Store (§3b). Confirm sync.

## 6. Web — the browser build and its host

The same tag that builds the phones builds the browser. `release.yml`'s **web**
job runs `flutter build web --release` with the same three defines as `android`
and attaches the output as the `web-release` artifact; the **pages** job
publishes that artifact to GitHub Pages, and runs only on a tag, and only when
Pages is actually configured.

### 6.1 The host

Pages is **on**, with **Settings → Pages → Source: GitHub Actions** — not
"Deploy from a branch", which ignores the workflow and serves the repo. The
site's address is moving to **`https://app.getansi.app/`**, a custom domain on
the project site, from `https://simonboothroyd.github.io/ansi/`, which then
redirects to it (the steps below; until they are walked it is still the
latter). The build's `--base-href` follows whichever is live: the `web` job
reads the site's address from the Pages API (`html_url`) and builds for its
path — `/` on the custom domain, `/<repo>/` on the bare project site — so
nothing is typed and a bundle is never built for the wrong path (one built for
the wrong path loads and 404s every asset, §6.5). The browser origins a
sign-in needs are listed on the Supabase dashboard
([`cloud-setup.md` §1.6](./cloud-setup.md#1-supabase-cloud-project)). Switching
the host on was the owner's call to accept §6.2's trade — read that section
before changing anything here.

**The custom domain, `app.getansi.app`.** Free: GitHub serves it and issues
its certificate; Cloudflare holds `getansi.app`'s DNS (cloud-setup §3d) and
needs one record. The bare `getansi.app` stays the share Worker's. In order —
the site is broken between step 2 and step 4, because the bundle then live
was built for `/ansi/`:

1. **Cloudflare** → `getansi.app` → **DNS → Records → Add record**: type
   `CNAME`, name `app`, target `simonboothroyd.github.io`, proxy status
   **DNS only** (the grey cloud — proxied, GitHub cannot see the record or
   issue the certificate).
2. **GitHub** → the repo → **Settings → Pages → Custom domain**:
   `app.getansi.app` → **Save**. Wait for the DNS check to pass, then tick
   **Enforce HTTPS** (it can take a few minutes to become available while
   the certificate is issued). No `CNAME` file is needed: an Actions-deployed
   site keeps the domain in its settings.
3. **Supabase** → **Authentication → URL Configuration → Redirect URLs**: add
   `https://app.getansi.app/` and `https://app.getansi.app/**` (cloud-setup
   §1.6). Google's own settings do not change: it returns to Supabase's
   callback, not to the page.
4. **Cut a release** (§4.4, or the Releases page). Its `web` job finds the
   custom domain and builds for `/`. Check: `https://app.getansi.app/` loads,
   *Continue with Google* comes back signed in, and the old
   `simonboothroyd.github.io/ansi/` redirects there.
5. Optional, once it works: **GitHub → your account → Settings → Pages →
   Add a domain** verifies `getansi.app` with a TXT record in Cloudflare, so
   no other GitHub account can ever claim a subdomain of it. The old
   `/ansi/` redirect origins can then come off Supabase's list.

The `github-pages` deployment environment admits the default branch **and
`v*` tags** — every deploy here rides a tag, and an environment that admits
only its branch refuses it in a second (`Tag "vX.Y.Z" is not allowed to
deploy to github-pages due to environment protection rules`) and takes the
tag's whole release run red, because the job is not `continue-on-error`.
Deploying from `main` instead would publish a commit no tag names, which is
the wrong trade for a runbook built around the tag.

What a future operator re-checks, in this order:

1. `GET /repos/<owner>/<repo>/pages` answers at all (that call is the `web`
   job's own gate) and reports `build_type: workflow`.
2. The `github-pages` environment still admits `v*` tags (Settings →
   Environments → github-pages → Deployment branches and tags).
3. The origins in cloud-setup §1.6 still list the site, or "Continue with
   Google" is refused at the redirect rather than on the page.
4. The `web` job's log names the address Pages reports and the base href it
   built for, and they agree with the site's settings.

### 6.2 The trade: hosting publishes the endpoints

`--dart-define` values are compiled into `main.dart.js`. Hosting that file
means the Supabase URL, the Supabase anon key and the PowerSync URL are
readable by anyone who opens the page. The anon key is public by design — RLS
is the protection, see [`SECURITY.md`](./SECURITY.md) — but the two endpoints
are kept as repo *secrets* rather than variables precisely so a public repo
never prints them (§2.3), and this hands them out. What keeps that safe is the
ledger row nobody may relax: **public sign-up stays OFF**
([cloud-setup.md](./cloud-setup.md) checklist row 8). With sign-up closed, a
stranger holding the endpoints and the anon key can create no account, so
reaches no household's rows. Turning Pages on is the owner's call to accept
that; nothing in the repo makes it for them.

### 6.3 Three facts about the build

- **Cross-origin isolation is not required.** PowerSync's web build opens,
  writes and persists in Chrome with *and* without the COOP/COEP headers, which
  is what makes a static host viable at all — Pages cannot set headers. What is
  lost without them is `SharedArrayBuffer`: the database falls back to the
  worker's asynchronous access path instead of shared-memory synchronous
  access. It is slower under a heavy write burst and identical in behaviour;
  nothing in the app depends on it. **ADR-0002's "web support in PowerSync is in
  beta" line no longer holds** — an ADR is immutable, so it is corrected here:
  the web path is shipped, and this repo's own runs are the evidence.
- **The router stays on hash URLs** (`…/#/week`). Pages serves static files and
  cannot rewrite an unknown path back to `index.html`, so `usePathUrlStrategy()`
  would give clean URLs that 404 on every refresh and every shared link. It
  becomes a one-line change the day the app is hosted somewhere with an SPA
  rewrite. What each route puts *in* that hash, and why the bar follows a pushed
  page at all, is
  [`navigation.md` §7](./design-docs/navigation.md#7-the-url-is-the-route).

- **The build is stamped with its release, and a tab reloads onto a new
  one.** The `web` job builds with `--build-name X.Y.Z` (so `version.json`
  names the release; the tag's, as for Android) and
  `--dart-define=ANSI_RELEASE=X.Y.Z` (so the running build knows itself),
  then runs [`scripts/web_cache_bust.sh`](../scripts/web_cache_bust.sh),
  which makes `index.html` load `flutter_bootstrap.js?v=X.Y.Z` and the
  bootstrap load `main.dart.js?v=X.Y.Z`, failing the job if either rewrite
  misses. Pages serves every file for ten minutes and `main.dart.js` has
  one name in every release, so without the query a reload could run the
  old code. A tab asks for `version.json` (no cache) when it comes back to
  the front, every 30 minutes in front and when a write is refused; on a
  different release it reloads to `?v=X.Y.Z` at a safe moment, or shows
  *A new Ansi is ready*
  ([plan 0073](./exec-plans/active/0073-web-new-release-reload.md),
  `features/release`). A build with no `ANSI_RELEASE` never checks.

### 6.4 What a browser does not get

Three doors are gated, not broken — each says what it is rather than throwing:

| Door | On the web | Why |
|---|---|---|
| Take a photo (import) | one "Choose image files" door, and a line saying so | a tab has no camera door worth the name; `image_picker`'s web path is a file input |
| Crop / rotate a page | skipped; pages go up as chosen | `image_cropper` needs `WebUiSettings`, which means cropperjs in `index.html` and a `BuildContext` the provider has not got — disproportionate for a door reached from a phone |
| Scan a barcode | not offered; the typed barcode field is on the ingredient form as always | `mobile_scanner`'s web build fetches its detector from a CDN and then asks for a camera |

Each row is a `kIsWeb` branch with a test behind it, not a `try`/`catch` around
a plugin: the point is that the screen never offers what the platform cannot do.
The layout half of the web story is
[`wide-screen.md`](./design-docs/wide-screen.md); this table stays here with the
hosting.

### 6.5 Serving the build locally

```bash
cd app
flutter build web --release --base-href / \
  --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_ANON_KEY=… \
  --dart-define=POWERSYNC_URL=…
python3 -m http.server 8080 --directory build/web
```

`--base-href /` matters: a bundle built for another path (the CI build's
`/<repo>/` while the site has no custom domain) 404s every asset when served
from the root.
Whatever port you use has to be a listed Supabase redirect origin before Google
sign-in works there (§6.1).
