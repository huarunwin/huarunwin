package win.huarun.huarunwin.proxy

import android.content.Context
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.gson.JsonObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

@RunWith(AndroidJUnit4::class)
class DailyTrafficTest {
    @Suppress("UNCHECKED_CAST")
    private fun days(meter: DailyTraffic) = meter.snapshot()["usage"] as List<Map<String, Any>>

    @Test
    fun calendarRetentionPauseAndClear() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "proxy-test-" + System.nanoTime()
        val prefs = context.getSharedPreferences(name, Context.MODE_PRIVATE)
        val clock = GregorianCalendar(TimeZone.getTimeZone("America/New_York")).apply {
            set(2026, Calendar.MARCH, 7, 23, 59, 59)
        }
        try {
            prefs.edit().putString("day", "2026-03-07").putLong("up", 5).putLong("down", 10).apply()
            val meter = DailyTraffic(prefs) { clock }
            fun send(up: Long, down: Long) = meter.record(JsonObject().apply {
                addProperty("up", 7)
                addProperty("down", 10)
                addProperty("totalUp", up)
                addProperty("totalDown", down)
            })
            send(100, 500)
            send(107, 510)
            assertEquals(12L, days(meter).last()["up"])
            assertEquals(20L, days(meter).last()["down"])
            clock.add(Calendar.SECOND, 1)
            send(110, 515)
            assertEquals(7, days(meter).size)
            assertEquals("2026-03-08", days(meter).last()["date"])
            assertEquals(3L, days(meter).last()["up"])
            assertEquals(5L, days(meter).last()["down"])
            meter.setRecording(false)
            send(500, 1000)
            assertEquals(3L, days(meter).last()["up"])
            assertEquals(500L, (meter.snapshot()["traffic"] as Map<*, *>)["totalUp"])
            assertEquals(false, DailyTraffic(prefs) { clock }.snapshot()["recording"])
            meter.setRecording(true)
            send(600, 1200)
            send(612, 1230)
            assertEquals(15L, days(meter).last()["up"])
            assertEquals(35L, days(meter).last()["down"])
            meter.finish()
            clock.add(Calendar.DAY_OF_MONTH, 6)
            val restored = DailyTraffic(prefs) { clock }
            assertEquals("2026-03-08", days(restored).first()["date"])
            assertEquals(15L, days(restored).first()["up"])
            assertFalse(prefs.contains("up/2026-03-07"))
            assertFalse(prefs.contains("day"))
            assertEquals(7, days(restored).map { it["date"] }.distinct().size)
            restored.clearHistory()
            assertEquals(setOf("enabled"), prefs.all.keys)
            assertTrue(days(DailyTraffic(prefs) { clock }).all { it["up"] == 0L && it["down"] == 0L })
        } finally {
            context.deleteSharedPreferences(name)
        }
    }
}
