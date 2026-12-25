package io.ansi.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import org.json.JSONArray

/**
 * A push from the server (`supabase/functions/_shared/push.ts`), shown by the
 * app itself whether Ansi is open or not: every push is an FCM *data* message,
 * so this service, not the system tray, draws it, with its buttons.
 *
 * A feast's timer (`kind = feast_timer`) rings on the timers' own alarm
 * channel, insistent for a minute, with +1 min and what ends it (`does`:
 * *It's out*; *Stop* when the push does not say), under the same
 * notification id the app's local timer would use, so the two can never
 * both show. It is skipped when this phone holds that timer itself (the feast
 * open here schedules its own ring) and when nobody is signed in. Anything
 * else is an ordinary notification whose tap opens its `route`; something due
 * to go in (`kind = feast_start`) has its one button, *It's in*, on it.
 *
 * A tap or a button opens [MainActivity], which hands it to Dart
 * (`features/push`), which writes it, so it holds everywhere.
 */
class AnsiPushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        PushNotifier.show(applicationContext, message.data)
    }

    override fun onNewToken(token: String) {
        PushBridge.tokenChanged(token)
    }
}

object PushNotifier {
    /** The local timers' channel (flutter_local_notifications made it the same). */
    private const val DUE_CHANNEL = "ansi_timer_due"
    private const val GENERAL_CHANNEL = "ansi_push"
    private const val FEAST_TIMER = "feast_timer"
    private const val FEAST_START = "feast_start"

    /** Set by the app while someone is signed in and this phone is registered. */
    private const val SIGNED_IN_KEY = "flutter.ansi.push.device"
    private const val TIMERS_KEY = "flutter.ansi.cook_timers.v1"
    private const val PREFS = "FlutterSharedPreferences"

    const val EXTRA_ACTION = "io.ansi.app.push.action"
    const val EXTRA_DATA = "io.ansi.app.push.data"
    const val EXTRA_NOTIFICATION = "io.ansi.app.push.notification"

    fun show(context: Context, data: Map<String, String>) {
        val kind = data["kind"] ?: return
        val title = data["title"] ?: return
        val body = data["body"] ?: ""
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getString(SIGNED_IN_KEY, null) == null) return
        if (context.checkSelfPermission("android.permission.POST_NOTIFICATIONS") !=
            PackageManager.PERMISSION_GRANTED && Build.VERSION.SDK_INT >= 33
        ) {
            return
        }
        val timer = kind == FEAST_TIMER
        val does = data["does"]?.takeIf { it.isNotBlank() }
        if (timer && holdsTimer(prefs.getString(TIMERS_KEY, null), data)) return
        val tag = data["tag"] ?: kind
        val id = notificationIdFor(tag)
        val manager = context.getSystemService(NotificationManager::class.java)
        ensureChannels(manager)

        fun intent(action: String): PendingIntent {
            val open = Intent(context, MainActivity::class.java).apply {
                this.action = "io.ansi.app.PUSH.$action"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_ACTION, action)
                putExtra(EXTRA_DATA, HashMap(data))
                putExtra(EXTRA_NOTIFICATION, id)
            }
            // Told apart by their Intent actions, so one request code serves.
            return PendingIntent.getActivity(
                context,
                id,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        val builder = Notification.Builder(context, if (timer) DUE_CHANNEL else GENERAL_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_timer)
            .setContentTitle(title)
            .setContentText(body)
            .apply { data["feast_name"]?.let { setSubText(it) } }
            .setAutoCancel(true)
            .setContentIntent(intent("open"))
        if (timer) {
            builder
                .setCategory(Notification.CATEGORY_ALARM)
                // The ring is a minute; the timer stays due in the app after.
                .setTimeoutAfter(60_000)
                .addAction(Notification.Action.Builder(null, "+1 min", intent("add_minute")).build())
                .addAction(Notification.Action.Builder(null, does ?: "Stop", intent("stop")).build())
        } else if (kind == FEAST_START && does != null) {
            builder.addAction(Notification.Action.Builder(null, does, intent("start")).build())
        }
        val notification = builder.build()
        if (timer) notification.flags = notification.flags or Notification.FLAG_INSISTENT
        manager.notify(id, notification)
    }

    /** Whether the app's own timers hold [data]'s timer, so it rings itself. */
    private fun holdsTimer(stored: String?, data: Map<String, String>): Boolean {
        val feast = data["feast_id"] ?: return false
        val task = data["task_id"] ?: return false
        if (stored == null) return false
        return try {
            val timers = JSONArray(stored)
            (0 until timers.length()).any { i ->
                val f = timers.getJSONObject(i).optJSONObject("feast")
                f != null && f.optString("feastId") == feast && f.optString("taskId") == task
            }
        } catch (e: Exception) {
            false
        }
    }

    private fun ensureChannels(manager: NotificationManager) {
        if (manager.getNotificationChannel(DUE_CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(DUE_CHANNEL, "Timer done", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "A kitchen timer reaching zero."
                    setSound(
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
                    )
                },
            )
        }
        if (manager.getNotificationChannel(GENERAL_CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(GENERAL_CHANNEL, "From the kitchen", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "A feast's news: a question, or its plan ready."
                },
            )
        }
    }

    /**
     * The app's own id for a timer's notification (`notificationIdFor` in
     * `local_timer_platform.dart`): FNV-1a over the UTF-16 code units, kept
     * clear of the ongoing notification's id.
     */
    fun notificationIdFor(key: String): Int {
        var hash = 0x811c9dc5L
        for (unit in key) {
            hash = ((hash xor unit.code.toLong()) * 0x01000193L) and 0xffffffffL
        }
        return 1000 + (hash and 0x3fffffffL).toInt()
    }
}
