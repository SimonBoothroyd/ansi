package io.ansi.app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.provider.Settings
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

/**
 * The `io.ansi.app/push` channel: Ansi's whole use of Firebase
 * (`features/push`). Dart asks for this phone's FCM token, its time zone,
 * the push that launched the app and whether notifications are on (and
 * opens their settings); this side tells Dart of a tap or a button on a
 * pushed notification, and of a new token.
 *
 * With no `google-services.json` in the build there is no Firebase app:
 * `token` answers null and the app skips push quietly.
 */
object PushBridge {
    private var channel: MethodChannel? = null

    /** A tap that arrived before Dart asked for it: the one that launched the app. */
    private var pending: Map<String, Any?>? = null

    fun attach(messenger: BinaryMessenger, context: Context) {
        channel = MethodChannel(messenger, "io.ansi.app/push").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "token" -> withMessaging(result) { messaging ->
                        messaging.token
                            .addOnSuccessListener { result.success(it) }
                            .addOnFailureListener { result.success(null) }
                    }
                    "forget" -> withMessaging(result) { messaging ->
                        messaging.deleteToken()
                            .addOnCompleteListener { result.success(null) }
                    }
                    "timeZone" -> result.success(TimeZone.getDefault().id)
                    "notificationsAllowed" -> result.success(
                        context.getSystemService(NotificationManager::class.java)
                            .areNotificationsEnabled(),
                    )
                    "openNotificationSettings" -> {
                        context.startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        result.success(null)
                    }
                    "takeLaunch" -> {
                        result.success(pending)
                        pending = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    /**
     * Hands a pushed notification's tap or button to Dart, and clears it. One
     * that [launched] the app waits for Dart to ask (`takeLaunch`): Dart is
     * not listening yet.
     */
    fun handle(context: Context, intent: Intent?, launched: Boolean) {
        val action = intent?.getStringExtra(PushNotifier.EXTRA_ACTION) ?: return
        @Suppress("UNCHECKED_CAST", "DEPRECATION")
        val data = intent.getSerializableExtra(PushNotifier.EXTRA_DATA) as? HashMap<String, String>
            ?: return
        val id = intent.getIntExtra(PushNotifier.EXTRA_NOTIFICATION, 0)
        if (id != 0) context.getSystemService(NotificationManager::class.java).cancel(id)
        // Handled once: a recreated activity must not act on it again.
        intent.removeExtra(PushNotifier.EXTRA_ACTION)
        val tap = mapOf("action" to action, "data" to data)
        val live = channel
        if (launched || live == null) {
            pending = tap
        } else {
            live.invokeMethod("action", tap)
        }
    }

    fun tokenChanged(token: String) {
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            channel?.invokeMethod("token", token)
        }
    }

    /** Runs [block] with Firebase, or answers null when the build has none. */
    private fun withMessaging(result: MethodChannel.Result, block: (FirebaseMessaging) -> Unit) {
        val messaging = try {
            FirebaseMessaging.getInstance()
        } catch (e: IllegalStateException) {
            null
        }
        if (messaging == null) result.success(null) else block(messaging)
    }
}
