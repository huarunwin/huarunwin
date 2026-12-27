package win.huarun.huarunwin.proxy

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.follow.clash.common.GlobalState
import com.follow.clash.core.Core
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class EmbeddedProxyTest {
    @Test
    fun backgroundStartsUseTheEmbeddedStore() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        assertTrue(GlobalState.embedded)
        assertEquals(File(context.filesDir, "flclash_module"), GlobalState.homeDirectory)
        assertEquals("flutter.flclash_module.", GlobalState.preferencePrefix)
        assertEquals(
            File(context.noBackupFilesDir, "flclash_module"),
            GlobalState.scopedDirectory(context.noBackupFilesDir),
        )
    }

    @Test
    fun loadsBundledNativeCore() {
        Core.load()
    }
}
