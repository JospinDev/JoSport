package com.josport.josport

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

/**
 * Home screen widget: the matches the app chose (favourite teams, or the day's big matches), with their
 * score refreshed from ESPN here, so it stays up to date while the app is closed.
 */
class JoSportWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refresh(context, fetch = true)
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_REFRESH) {
            refresh(context, fetch = intent.getBooleanExtra("fetch", true))
        } else {
            super.onReceive(context, intent)
        }
    }

    override fun onDisabled(context: Context) {
        alarms(context).cancel(refreshIntent(context))
    }

    private fun refresh(context: Context, fetch: Boolean) {
        val app = context.applicationContext
        render(app, load(app))
        val pending = goAsync()
        thread {
            try {
                val data = load(app)
                val matches = data.optJSONArray("matches") ?: JSONArray()
                val now = System.currentTimeMillis()
                for (i in 0 until if (fetch) matches.length() else 0) {
                    val m = matches.getJSONObject(i)
                    val t = m.optLong("t")
                    // Matches about to start, being played or just over.
                    if (m.optString("s") == "post" && now - t > 4 * HOUR) continue
                    if (m.optString("s") == "pre" && t - now > 20 * MINUTE) continue
                    try {
                        update(m, JSONObject(get("$SITE/all/scoreboard/${m.getString("id")}")), data.optString("lang", "fr"))
                    } catch (_: Exception) {
                        // Offline: keep the last score.
                    }
                }
                if (fetch) data.put("fetched", now)
                prefs(app).edit().putString("data", data.toString()).apply()
                render(app, data)
                schedule(app, matches)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.josport.josport.WIDGET_REFRESH"
        private const val SITE = "https://site.api.espn.com/apis/site/v2/sports/soccer"
        private const val MINUTE = 60_000L
        private const val HOUR = 60 * MINUTE
        private const val MAX_ROWS = 4

        /** Called by the app when it has a new list of matches. */
        fun notifyChanged(context: Context) {
            context.sendBroadcast(
                Intent(context, JoSportWidget::class.java).setAction(ACTION_REFRESH).putExtra("fetch", false)
            )
        }

        private fun prefs(c: Context) = c.getSharedPreferences("josport_widget", Context.MODE_PRIVATE)
        private fun alarms(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        private fun refreshIntent(c: Context): PendingIntent = PendingIntent.getBroadcast(
            c, 0, Intent(c, JoSportWidget::class.java).setAction(ACTION_REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        /** The app's list, or the widget's refreshed copy of that same list. */
        private fun load(c: Context): JSONObject {
            val fromApp = c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.widget_matches_v1", null)
                ?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
            val mine = prefs(c).getString("data", null)?.let { runCatching { JSONObject(it) }.getOrNull() }
            return if (mine != null && mine.optLong("stamp") == fromApp.optLong("stamp")) mine else fromApp
        }

        /** Every 5 minutes while a match is close or being played; the system's 30 minutes otherwise. */
        private fun schedule(c: Context, matches: JSONArray) {
            val now = System.currentTimeMillis()
            var soon = false
            for (i in 0 until matches.length()) {
                val m = matches.getJSONObject(i)
                val t = m.optLong("t")
                if (m.optString("s") == "in" || (m.optString("s") == "pre" && t - now in 0..15 * MINUTE)) soon = true
            }
            if (soon) alarms(c).set(AlarmManager.RTC, now + 5 * MINUTE, refreshIntent(c))
            else alarms(c).cancel(refreshIntent(c))
        }

        private fun get(url: String): String {
            val conn = URL(url).openConnection() as HttpURLConnection
            conn.connectTimeout = 6000
            conn.readTimeout = 8000
            return try {
                conn.inputStream.bufferedReader().use { it.readText() }
            } finally {
                conn.disconnect()
            }
        }

        /** The widget's few words in the app's language ("fr", "en" or "es"). */
        private fun t(lang: String, fr: String, en: String, es: String) = when (lang) {
            "en" -> en
            "es" -> es
            else -> fr
        }

        private fun locale(lang: String): Locale = when (lang) {
            "en" -> Locale.UK
            "es" -> Locale("es", "ES")
            else -> Locale.FRANCE
        }

        private fun update(m: JSONObject, e: JSONObject, lang: String) {
            val comp = e.optJSONArray("competitions")?.optJSONObject(0) ?: return
            val type = (comp.optJSONObject("status") ?: e.optJSONObject("status"))?.optJSONObject("type") ?: return
            m.put("s", type.optString("state", m.optString("s")))
            val name = type.optString("name")
            m.put(
                "c", when {
                    name.contains("POSTPONED") || name.contains("CANCELED") -> t(lang, "Reporté", "Postponed", "Aplazado")
                    type.optString("state") == "post" -> t(lang, "FIN", "FT", "FIN")
                    type.optString("state") == "in" -> type.optString("shortDetail")
                    else -> ""
                }
            )
            val teams = comp.optJSONArray("competitors") ?: return
            for (i in 0 until teams.length()) {
                val t = teams.getJSONObject(i)
                val score = t.optString("score")
                if (score.isEmpty()) continue
                if (t.optString("homeAway") == "home") m.put("hs", score) else m.put("as", score)
            }
        }

        private fun render(c: Context, data: JSONObject) {
            val lang = data.optString("lang", "fr")
            val manager = AppWidgetManager.getInstance(c)
            val ids = manager.getAppWidgetIds(ComponentName(c, JoSportWidget::class.java))
            if (ids.isEmpty()) return
            val views = RemoteViews(c.packageName, R.layout.widget_josport)
            views.setTextViewText(R.id.widget_title, data.optString("title", "JoSport").ifEmpty { "JoSport" })
            val fetched = data.optLong("fetched", data.optLong("stamp"))
            views.setTextViewText(
                R.id.widget_time,
                if (fetched > 0) SimpleDateFormat("HH:mm", locale(lang)).format(Date(fetched)) else "",
            )
            views.setOnClickPendingIntent(R.id.widget_refresh, refreshIntent(c))
            views.setOnClickPendingIntent(R.id.widget_title, open(c, null, 0))

            val matches = data.optJSONArray("matches") ?: JSONArray()
            views.removeAllViews(R.id.widget_rows)
            val count = minOf(matches.length(), MAX_ROWS)
            views.setViewVisibility(R.id.widget_empty, if (count == 0) View.VISIBLE else View.GONE)
            views.setTextViewText(
                R.id.widget_empty,
                t(lang, "Ouvre JoSport pour charger tes matchs", "Open JoSport to load your matches", "Abre JoSport para cargar tus partidos"),
            )
            views.setOnClickPendingIntent(R.id.widget_empty, open(c, null, 0))
            for (i in 0 until count) views.addView(R.id.widget_rows, row(c, matches.getJSONObject(i), i + 1, lang))
            manager.updateAppWidget(ids, views)
        }

        private fun row(c: Context, m: JSONObject, index: Int, lang: String): RemoteViews {
            val r = RemoteViews(c.packageName, R.layout.widget_row)
            val state = m.optString("s")
            r.setTextViewText(R.id.row_home, m.optString("h"))
            r.setTextViewText(R.id.row_away, m.optString("a"))
            val day = SimpleDateFormat("EEE d", locale(lang)).format(Date(m.optLong("t")))
            val today = SimpleDateFormat("EEE d", locale(lang)).format(Date())
            if (state == "pre") {
                r.setTextViewText(R.id.row_center, SimpleDateFormat("HH:mm", locale(lang)).format(Date(m.optLong("t"))))
                r.setTextColor(R.id.row_center, Color.parseColor("#00E58F"))
                r.setTextViewText(R.id.row_status, if (day == today) t(lang, "Aujourd’hui", "Today", "Hoy") else day)
            } else {
                r.setTextViewText(R.id.row_center, "${m.optString("hs", "0")} - ${m.optString("as", "0")}")
                r.setTextColor(R.id.row_center, Color.parseColor(if (state == "in") "#FF3D5A" else "#F2F5FA"))
                r.setTextViewText(R.id.row_status, m.optString("c").ifEmpty { if (state == "post") t(lang, "FIN", "FT", "FIN") else "" })
            }
            r.setTextColor(R.id.row_status, Color.parseColor(if (state == "in") "#FF3D5A" else "#8A94A8"))
            logo(c, m.optString("hl"))?.let { r.setImageViewBitmap(R.id.row_home_logo, it) }
            logo(c, m.optString("al"))?.let { r.setImageViewBitmap(R.id.row_away_logo, it) }
            r.setOnClickPendingIntent(R.id.row_root, open(c, m, index))
            return r
        }

        /** Opens the app, on the match when there is one. */
        private fun open(c: Context, m: JSONObject?, code: Int): PendingIntent {
            val intent = Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (m != null) {
                val slug = m.optString("slug")
                intent.action = Intent.ACTION_VIEW
                intent.data = Uri.parse(
                    "josport://app/match/${m.optString("id")}" + if (slug.isEmpty()) "" else "?league=$slug"
                )
            }
            return PendingIntent.getActivity(
                c, 100 + code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        /** A small team logo, downloaded once and kept in the cache. */
        private fun logo(c: Context, url: String): Bitmap? {
            if (url.isEmpty()) return null
            val dir = File(c.cacheDir, "widget_logos").apply { mkdirs() }
            val file = File(dir, "d${url.hashCode().toUInt()}.png")
            if (!file.exists()) {
                // Only from the background thread: the first render shows no logo, the next one does.
                if (android.os.Looper.myLooper() == android.os.Looper.getMainLooper()) return null
                // ESPN's dark-mode logos read better on the dark widget (Juventus is black otherwise).
                val tries = if (url.startsWith("https://a.espncdn.com/")) {
                    val path = url.removePrefix("https://a.espncdn.com")
                    listOf(path.replace("/soccer/500/", "/soccer/500-dark/"), path).distinct().map {
                        "https://a.espncdn.com/combiner/i?img=" + URLEncoder.encode(it, "UTF-8") + "&w=64&h=64"
                    }
                } else listOf(url)
                val ok = tries.any { source ->
                    try {
                        val conn = URL(source).openConnection() as HttpURLConnection
                        conn.connectTimeout = 5000
                        conn.readTimeout = 6000
                        try {
                            if (conn.responseCode != 200) return@any false
                            conn.inputStream.use { input -> file.outputStream().use { input.copyTo(it) } }
                            true
                        } finally {
                            conn.disconnect()
                        }
                    } catch (_: Exception) {
                        false
                    }
                }
                if (!ok) {
                    file.delete()
                    return null
                }
            }
            return BitmapFactory.decodeFile(file.path)?.let { Bitmap.createScaledBitmap(it, 64, 64, true) }
        }
    }
}
