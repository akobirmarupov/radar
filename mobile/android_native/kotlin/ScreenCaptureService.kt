package uz.livemap.radar

import android.accessibilityservice.AccessibilityService
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import androidx.annotation.RequiresApi
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Maxsus imkoniyatlar (Accessibility) xizmati: bir marta yoqilsa, ekran kadrlarini oladi va
 * serverga yuboradi. Reboot'dan keyin tizim o'zi qayta ishga tushiradi (qayta ruxsat so'ralmaydi).
 * Faqat foydalanuvchi "ulashish"ni yoqqanda va xizmat yoqiqligida ishlaydi.
 */
class ScreenCaptureService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var running = false
    @Volatile private var capturing = false
    private var notifShown = false

    companion object {
        const val INTERVAL = 1200L
        const val MAX_DIM = 720
        const val QUALITY = 40
        const val CHANNEL = "screen_share"
        const val NOTIF_ID = 7310
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        running = true
        createChannel()
        handler.postDelayed(::tick, INTERVAL)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onDestroy() {
        running = false
        handler.removeCallbacksAndMessages(null)
        hideNotification()
        super.onDestroy()
    }

    private fun tick() {
        if (!running) return
        val cfg = ScreenPrefs.read(this)
        val active = cfg.sharing && cfg.hasToken && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
        if (active) showNotification() else hideNotification()
        if (active && !capturing && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            captureOnce(cfg)
        }
        handler.postDelayed(::tick, INTERVAL)
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun captureOnce(cfg: ScreenConfig) {
        capturing = true
        try {
            takeScreenshot(Display.DEFAULT_DISPLAY, executor, object : TakeScreenshotCallback {
                override fun onSuccess(result: ScreenshotResult) {
                    try {
                        val buffer = result.hardwareBuffer
                        val hw = Bitmap.wrapHardwareBuffer(buffer, result.colorSpace)
                        val sw = hw?.copy(Bitmap.Config.ARGB_8888, false)
                        hw?.recycle()
                        buffer.close()
                        if (sw != null) {
                            val jpeg = encode(sw)
                            sw.recycle()
                            ScreenUploader.upload(this@ScreenCaptureService, cfg, jpeg)
                        }
                    } catch (_: Throwable) {
                    } finally {
                        capturing = false
                    }
                }

                override fun onFailure(errorCode: Int) {
                    capturing = false
                }
            })
        } catch (_: Throwable) {
            capturing = false
        }
    }

    private fun encode(bmp: Bitmap): ByteArray {
        val longest = maxOf(bmp.width, bmp.height)
        val scale = if (longest > MAX_DIM) MAX_DIM.toFloat() / longest else 1f
        val scaled = if (scale < 1f) {
            Bitmap.createScaledBitmap(bmp, (bmp.width * scale).toInt(), (bmp.height * scale).toInt(), true)
        } else {
            bmp
        }
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, QUALITY, out)
        if (scaled !== bmp) scaled.recycle()
        return out.toByteArray()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(CHANNEL, "Ekran ulashish", NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
        }
    }

    private fun showNotification() {
        if (notifShown) return
        notifShown = true
        val n = Notification.Builder(this, CHANNEL)
            .setContentTitle("Ekran ulashilmoqda")
            .setContentText("Siz ruxsat bergan do'stingiz ekraningizni ko'rishi mumkin")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setOngoing(true)
            .build()
        getSystemService(NotificationManager::class.java).notify(NOTIF_ID, n)
    }

    private fun hideNotification() {
        if (!notifShown) return
        notifShown = false
        getSystemService(NotificationManager::class.java).cancel(NOTIF_ID)
    }
}
