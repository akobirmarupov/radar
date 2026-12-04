package uz.livemap.radar

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Bola telefonidagi ilxabar ilovasi (Telegram va b.) bildirishnomasini o'qib, kim+matnni
 * serverga (/api/v1/monitor/messages/) yuboradi. Faqat nazorat yoqilgan (monitorOn) va
 * token mavjud bo'lsa ishlaydi. Ota-ona bu xabarlarni o'z panelida ko'radi.
 *
 * Eslatma: faqat bildirishnoma chiqqan KIRUVCHI xabarlar tushadi (foydalanuvchining
 * o'zi yozgani, mute qilingan yoki allaqachon o'qilgan chatlar emas).
 */
class MsgListenerService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        sbn ?: return
        val app = APPS[sbn.packageName] ?: return

        val cfg = ScreenPrefs.read(this)
        if (!cfg.monitorOn || !cfg.hasToken) return

        val n = sbn.notification ?: return
        // Guruh sarlavhasi / doimiy (foreground) bildirishnomalarni tashlaymiz
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (sbn.isOngoing) return

        val extras = n.extras ?: return
        val sender = (extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: "").trim()
        var text = (extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: "").trim()
        val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim()
        if (!big.isNullOrEmpty()) text = big
        if (sender.isEmpty() && text.isEmpty()) return

        val dedup = "${sbn.packageName}:${sbn.postTime}:${sender.take(40)}"
        val item = JSONObject()
            .put("source_app", app)
            .put("sender", sender)
            .put("text", text)
            .put("posted_at", ISO.format(Date(sbn.postTime)))
            .put("dedup_key", dedup)

        Thread {
            try {
                MsgUploader.upload(applicationContext, cfg, JSONArray().put(item))
            } catch (_: Throwable) {
            }
        }.start()
    }

    companion object {
        // Qaysi ilovalar kuzatiladi (paket nomi -> yorliq)
        private val APPS = mapOf(
            "org.telegram.messenger" to "telegram",
            "org.telegram.messenger.web" to "telegram",
            "org.telegram.plus" to "telegram",
            "org.thunderdog.challegram" to "telegram",
            "com.whatsapp" to "whatsapp",
            "com.whatsapp.w4b" to "whatsapp",
            "com.instagram.android" to "instagram",
        )
        private val ISO = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssZ", Locale.US)
    }
}
