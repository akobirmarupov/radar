package uz.livemap.radar

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

/** Ushlangan xabarlarni serverga yuboradi. 401 bo'lsa refresh token bilan yangilaydi (bir marta). */
object MsgUploader {
    @Volatile private var lastRefresh = 0L

    fun upload(ctx: Context, cfg: ScreenConfig, items: JSONArray) {
        if (!cfg.hasToken || items.length() == 0) return
        val body = JSONObject().put("items", items).toString()
        var access = cfg.access
        var code = post(cfg.api, access, body)
        if (code == 401 && cfg.refresh.isNotEmpty()) {
            val fresh = refresh(cfg.api, cfg.refresh)
            if (fresh != null) {
                ScreenPrefs.setAccess(ctx, fresh)
                access = fresh
                code = post(cfg.api, access, body)
            }
        }
    }

    private fun post(api: String, access: String, body: String): Int {
        return try {
            val conn = URL("$api/api/v1/monitor/messages/").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 10000
            conn.readTimeout = 10000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("Authorization", "Bearer $access")
            OutputStreamWriter(conn.outputStream).use { it.write(body) }
            val c = conn.responseCode
            conn.disconnect()
            c
        } catch (_: Throwable) {
            -1
        }
    }

    private fun refresh(api: String, refreshToken: String): String? {
        val now = System.currentTimeMillis()
        if (now - lastRefresh < 5000) return null
        lastRefresh = now
        return try {
            val conn = URL("$api/api/v1/auth/token/refresh/").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 10000
            conn.readTimeout = 10000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            OutputStreamWriter(conn.outputStream).use {
                it.write(JSONObject().put("refresh", refreshToken).toString())
            }
            if (conn.responseCode != 200) {
                conn.disconnect(); return null
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            conn.disconnect()
            JSONObject(body).optString("access").ifEmpty { null }
        } catch (_: Throwable) {
            null
        }
    }
}
