// Ansi's push worker (exec plan 0070, slice 8): shows what the server pushes
// (`supabase/functions/_shared/push.ts`) when no tab of Ansi is in front, and
// hands a tap back to the app.
//
// It lives in its own folder and is registered with that folder as its scope
// (`features/push/data/web_push_platform_web.dart`), so it controls no page:
// Flutter's loader, which replaces any worker it finds on the page's scope
// with one that unregisters itself, never sees it. A push reaches a
// registration whatever it controls.
//
// The payload is one flat JSON object of strings: `kind`, `title`, `body`,
// `tag`, and the push's own data (`feast_id`, `task_id`, `route`, ...).
// A feast's timer carries +1 min and what ends it (`does`: It's out), and
// something due to go in the one tap that says it is (It's in); a browser that
// draws no buttons (Safari) still shows it, and a tap opens the feast.

"use strict";

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

self.addEventListener("push", (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {
    data = {};
  }
  const title = typeof data.title === "string" ? data.title : "Ansi";
  const timer = data.kind === "feast_timer";
  const does = typeof data.does === "string" ? data.does : "";
  const options = {
    body: typeof data.body === "string" ? data.body : "",
    tag: typeof data.tag === "string" ? data.tag : data.kind,
    renotify: true,
    requireInteraction: timer,
    icon: new URL("../icons/Icon-192.png", self.registration.scope).href,
    data,
  };
  if (timer) {
    options.actions = [
      { action: "add_minute", title: "+1 min" },
      { action: "stop", title: does || "Stop" },
    ];
  } else if (data.kind === "feast_start" && does) {
    options.actions = [{ action: "start", title: does }];
  }
  // A browser must show every push it is sent (Safari ends the subscription
  // otherwise), so this always shows, even with Ansi open: the tab's own
  // timer, if it holds this one, rings beside it.
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", (event) => {
  const data = event.notification.data || {};
  const action = ["stop", "start", "add_minute"].includes(event.action)
    ? event.action
    : "open";
  event.notification.close();
  event.waitUntil(handOver(action, data));
});

/** Tells an open Ansi tab, or opens one that reads it from its address. */
async function handOver(action, data) {
  const base = new URL("..", self.registration.scope);
  const windows = await self.clients.matchAll({
    type: "window",
    includeUncontrolled: true,
  });
  const open = windows.find((w) => w.url.startsWith(base.href));
  if (open) {
    open.postMessage({ ansiPush: { action, data } });
    if ("focus" in open) await open.focus();
    return;
  }
  const url = new URL(base.href);
  url.searchParams.set("push_action", action);
  // Only what the app acts on: the tap's ids, never the words shown.
  const keep = {};
  for (const key of ["kind", "tag", "feast_id", "task_id", "route"]) {
    if (typeof data[key] === "string") keep[key] = data[key];
  }
  url.searchParams.set("push_data", JSON.stringify(keep));
  const route = typeof data.route === "string" && data.route.startsWith("/")
    ? data.route
    : "/";
  url.hash = route;
  await self.clients.openWindow(url.href);
}
