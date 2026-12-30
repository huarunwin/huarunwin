package win.huarun.huarunwin

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class DownloadTreeGrantsTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val preferences = context.getSharedPreferences("test-copy-grants", Context.MODE_PRIVATE)
    private val released = mutableListOf<Uri>()
    private val grants = DownloadTreeGrants(preferences) { released.add(it) }
    private val a = DocumentsContract.buildTreeDocumentUri("fixture", "primary:A")
    private val b = DocumentsContract.buildTreeDocumentUri("fixture", "primary:AB")
    private val partial = DocumentsContract.buildDocumentUriUsingTree(a, "primary:A/copy.apk").toString()

    @After fun clean() {
        preferences.edit().clear().commit()
    }

    @Test fun restartAndCleanupOnlyReleaseTheTreeWhoseLastCopyFinished() {
        assertTrue(grants.select(a, "A"))
        assertTrue(grants.select(b, "B"))
        grants.releaseUnused(setOf(partial))
        assertTrue(released.isEmpty())
        assertTrue(grants.select(null, null))
        grants.releaseUnused(setOf(partial))
        assertEquals(listOf(b), released)
        val restarted = DownloadTreeGrants(preferences) { released.add(it) }
        restarted.releaseUnused(emptySet())
        restarted.releaseUnused(emptySet())
        assertEquals(listOf(b, a), released)
    }

    @Test fun reselectingAnOldTreeKeepsItsGrant() {
        grants.select(a, "A")
        grants.select(b, "B")
        grants.releaseUnused(setOf(partial))
        grants.select(a, "A")
        grants.releaseUnused(emptySet())
        assertEquals(listOf(b), released)
    }

    @Test fun legacyReceiptAndFailedReleaseAreRetried() {
        grants.select(b, "B")
        grants.releaseUnused(setOf(partial))
        DownloadTreeGrants(preferences) { throw SecurityException("temporary") }
            .releaseUnused(emptySet())
        grants.releaseUnused(emptySet())
        assertEquals(listOf(a), released)
    }
}
