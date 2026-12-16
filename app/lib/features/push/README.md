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
                              stopPushedFeastTimer · addPushedFeastMinute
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
- **The buttons.** *Stop* ticks the job unless it is ticked already, and
  stops this device's timer for it. *+1 min* is this device's: a minute on
  the timer it holds, or a fresh one-minute timer for the job (and the feast
  armed here, so stopping it ticks). A tap opens `/feasts/<id>`, or the
  push's `route`.
- ***Ring on this phone*** is the foot of the phone's Timers sheet, shown
  only where push reaches; ***Also ringing on*** names the home's other
  devices that ring, under the wide side column's timers.

## Tests

`test/features/push/`: the words and shapes (`push_test.dart`), the
repository on the real schema with a faked server (`push_device_repository_
impl_test.dart`), the buttons (`push_taps_test.dart`) and the two widgets
(`ring_here_test.dart`). The Kotlin service and the worker have no automated
test and have not run on a device.
