package uz.livemap.radar

import android.content.Context

data class ScreenConfig(
    val api: String,
    var access: String,
    val refresh: String,
    val sharing: Boolean,
    val monitorOn: Boolean = false,
) {
    val hasToken: Boolean get() = api.isNotEmpty() && access.isNotEmpty()
}

object ScreenPrefs {
    private const val NAME = "screen_prefs"

    fun read(ctx: Context): ScreenConfig {
        val p = ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE)
        return ScreenConfig(
            p.getString("api", "") ?: "",
            p.getString("access", "") ?: "",
            p.getString("refresh", "") ?: "",
            p.getBoolean("sharing", false),
            p.getBoolean("monitor", false),
        )
    }

    fun setConfig(ctx: Context, api: String, access: String, refresh: String) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putString("api", api.trimEnd('/'))
            .putString("access", access)
            .putString("refresh", refresh)
            .apply()
    }

    fun setAccess(ctx: Context, access: String) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().putString("access", access).apply()
    }

    fun setSharing(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().putBoolean("sharing", on).apply()
    }

    fun setMonitoring(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().putBoolean("monitor", on).apply()
    }
}
