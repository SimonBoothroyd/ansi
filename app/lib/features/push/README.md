# Feature: push

**Plan:** [0070 — feast](../../../../docs/exec-plans/active/0070-feast.md),
slice 8. Owner set-up: [`docs/cloud-setup.md` §3e](../../../../docs/cloud-setup.md).

A feast's timers ring on every device of everyone who lives in the feast's
home, with Ansi closed. The server sends them
(`supabase/functions/_shared/push.ts`, `feast-ring/`); this feature makes the
device reachable, answers what is tapped on a push, and draws where the
timers ring.

## Layout

```
push/
  domain/         PURE DART
    push.dart                 PushForm · pushFormFor · PushAddress (FCM, Web
                              Push) · PushDeviceRow · alsoRingingOn · PushTap
    push_ports.dart           PushPlatform (the device's side) ·
                              PushDeviceIdStore
    push_device_repository.dart
  data/
    android_push_platform.dart    the `io.ansi.app/push` channel
                                  (PushBridge.kt, AnsiPushService.kt)
    web_push_platform(_web).dart  Web Push through `web/push/sw.js`
    push_device_repository_impl.dart   the two RPCs; the synced rows
    prefs_push_device_id_store.dart    `ansi.push.device`, swept on sign-out
    push_providers.dart           pushPlatform · pushDevices ·
                                  forgetPushDevice
  presentation/
    push_runner.dart          PushRunner (register; answer a tap) ·
                              a feast notification's buttons, pushed or
                              this device's own
    ring_here.dart            RingHereRow · AlsoRingingLine
```

## The rules

- **One row per device** (`push_device`, migration 0070), against its person
  in the home they live in, made and refreshed only through
  `push_device_register` (as a session settles, on resume at most hourly,
  and on a new token) and left through `push_device_forget` on sign-out. The
  row syncs without its token or keys; the device writes only `rings`.
- **Where push reaches.** Android when the build has Firebase
  (`google-services.json`; without it the token is null and nothing
  registers). A browser with push and a `VAPID_PUBLIC_KEY` define, and only
  once notifications are allowed: *Ring on this tablet* asks from its tap.
- **The kitchen's clock.** Each device reports its IANA zone; the server
  reads a feast's times in the zone of the home's most recently seen device.
- **Ringing twice is avoided on Android:** a phone that holds the timer (the
  feast open there) shows no push for it. A browser shows every push it is
  sent, as Safari requires.
- **The buttons.** *It's out* (or *Done*) ticks the task unless it is ticked
  already; *It's in* starts its timer unless someone has; *+1 min* makes it a
  minute longer everywhere, a whole minute from now once it is over. The same
  three answer this device's own feast notifications
  (`feastTimerRequestProvider`), and all go through `features/feast/data/
  feast_taps.dart`, which waits for the feast to sync after a cold start and
  says so if it never comes. A tap opens `/feasts/<id>`, or the push's `route`.
- **What is due and not in** rings too, once: *It's in* is on that push.
- ***Ring on this phone*** (*tablet*, *computer*: the noun follows the
  device) is shown only where push reaches: at the foot of the phone's
  Timers sheet, and under ***Also ringing on***, which names the home's
  other devices that ring, below the wide side column's timers. Off in a
  browser until tapped, since Safari asks only from a tap.
- **The words** are the server's (`feast-ring`): *Nut roast is done*, then
  the dish's next job.

## Tests

`test/features/push/`: the words and shapes (`push_test.dart`), the
repository on the real schema with a faked server (`push_device_repository_
impl_test.dart`), the buttons (`push_taps_test.dart`) and the two widgets
(`ring_here_test.dart`). The Kotlin service and the worker have no automated
test and have not run on a device.
