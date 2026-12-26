package win.huarun.huarunwin.proxy

import android.content.SharedPreferences
import android.os.SystemClock
import com.google.gson.JsonElement
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** Only daily byte counts are persisted. Live rates and session totals remain independent. */
internal class DailyTraffic(
    private val prefs: SharedPreferences,
    private val now: () -> Calendar = { Calendar.getInstance() },
) {
    private data class Total(var up: Long = 0, var down: Long = 0)
    private val week = linkedMapOf<String, Total>()
    private var recording = prefs.getBoolean("enabled", true)
    private var rates = emptyMap<String, Long>()
    private var lastSaved = 0L
    private var baseline: Total? = null
    private var today = ""

    init {
        val stored = prefs.all
        // Migrate the single-day format without counting it twice.
        val old = stored["day"] as? String
        roll()
        for ((key, value) in week) {
            val suffix = if (key == old) "" else "/$key"
            value.up = (stored["up$suffix"] as? Long ?: 0).coerceAtLeast(0)
            value.down = (stored["down$suffix"] as? Long ?: 0).coerceAtLeast(0)
        }
        if (stored.isNotEmpty()) persist()
    }

    /** Use local calendar dates, including days with 23 or 25 hours. */
    private fun roll() {
        val calendar = now().clone() as Calendar
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).apply { timeZone = calendar.timeZone }
        val day = format.format(calendar.time)
        if (day == today) return
        val previous = week.toMap()
        week.clear()
        calendar.add(Calendar.DAY_OF_MONTH, -6)
        repeat(7) {
            val key = format.format(calendar.time)
            week[key] = previous[key] ?: Total()
            calendar.add(Calendar.DAY_OF_MONTH, 1)
        }
        today = day
        if (previous.isNotEmpty()) persist()
    }

    @Synchronized
    fun record(data: JsonElement) {
        val reading = data.asJsonObject
        val up = reading["totalUp"].asLong
        val down = reading["totalDown"].asLong
        rates = mapOf("up" to reading["up"].asLong, "down" to reading["down"].asLong,
            "totalUp" to up, "totalDown" to down)
        if (!recording) return
        roll()
        val total = week.getValue(today)
        baseline?.let {
            total.up += (up - it.up).coerceAtLeast(0)
            total.down += (down - it.down).coerceAtLeast(0)
        }
        baseline = Total(up, down)
        val elapsed = SystemClock.elapsedRealtime()
        if (elapsed - lastSaved >= 15_000) {
            persist()
            lastSaved = elapsed
        }
    }

    @Synchronized
    fun finish() {
        rates = emptyMap()
        baseline = null
        persist()
    }

    private fun persist() {
        // Dedicated proxy-usage file. Remove expired and legacy keys on the same write.
        val editor = prefs.edit().clear().putBoolean("enabled", recording)
        for ((key, total) in week) {
            if (total.up != 0L) editor.putLong("up/$key", total.up)
            if (total.down != 0L) editor.putLong("down/$key", total.down)
        }
        editor.apply()
    }

    @Synchronized
    fun setRecording(enabled: Boolean): Map<String, Any> {
        if (enabled != recording) {
            recording = enabled
            baseline = null
            persist()
        }
        return snapshot()
    }

    @Synchronized
    fun clearHistory(): Map<String, Any> {
        baseline = null
        for (day in week.values) {
            day.up = 0
            day.down = 0
        }
        persist()
        return snapshot()
    }

    @Synchronized
    fun snapshot(): Map<String, Any> {
        roll()
        return mapOf(
            "traffic" to rates,
            "recording" to recording,
            "usage" to week.map { (date, total) ->
                mapOf("date" to date, "up" to total.up, "down" to total.down)
            },
        )
    }
}
