package uz.livemap.radar

import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "uz.livemap.radar/screen"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                "isAccessibilityEnabled" -> result.success(isAccessibilityEnabled())
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "setConfig" -> {
                    ScreenPrefs.setConfig(
                        this,
                        call.argument<String>("api") ?: "",
                        call.argument<String>("access") ?: "",
                        call.argument<String>("refresh") ?: "",
                    )
                    result.success(true)
                }
                "setSharing" -> {
                    ScreenPrefs.setSharing(this, call.argument<Boolean>("on") ?: false)
                    result.success(true)
                }
                "isSharing" -> result.success(ScreenPrefs.read(this).sharing)
                else -> result.notImplemented()
            }
        }
    }

    private fun isAccessibilityEnabled(): Boolean {
        val services = Settings.Secure.getString(
            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        return services.contains("$packageName/.ScreenCaptureService") ||
            services.contains("$packageName/$packageName.ScreenCaptureService")
    }
}
