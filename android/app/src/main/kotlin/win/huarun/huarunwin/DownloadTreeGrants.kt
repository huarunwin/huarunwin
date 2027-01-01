package win.huarun.huarunwin

import android.content.SharedPreferences
import android.net.Uri
import android.provider.DocumentsContract

/** Only release grants previously selected for download copies. All calls run on the copy worker. */
internal class DownloadTreeGrants(
    private val preferences: SharedPreferences,
    private val release: (Uri) -> Unit,
) {
    private fun pending() = preferences.getStringSet("pendingTreeReleases", emptySet()).orEmpty()

    fun select(tree: Uri?, label: String?): Boolean {
        val old = preferences.getString("treeUri", null)
        val retired = pending().toMutableSet()
        if (old != null) retired.add(old)
        if (tree != null) retired.remove(tree.toString())
        // Record the old tree in the same commit as the replacement. A restart
        // after this point must not strand its permission or revoke the new one.
        return preferences.edit()
            .putStringSet("pendingTreeReleases", retired)
            .putString("treeUri", tree?.toString())
            .putString("label", label)
            .putBoolean("enabled", tree != null)
            .commit()
    }

    fun releaseUnused(partials: Set<String>) {
        val current = preferences.getString("treeUri", null)
        val retired = pending().toMutableSet()
        // Older versions recorded the temporary document but not its tree.
        // Recover that ownership before the last such receipt is removed.
        val inUse = mutableSetOf<String>()
        for (partial in partials) {
            val document = Uri.parse(partial)
            if (document.scheme != "content" || !DocumentsContract.isTreeUri(document)) continue
            val tree = DocumentsContract.buildTreeDocumentUri(
                document.authority ?: continue, DocumentsContract.getTreeDocumentId(document)
            ).toString()
            inUse.add(tree)
            if (tree != current) retired.add(tree)
        }
        if (current != null) retired.remove(current)
        for (tree in retired - inUse) {
            try {
                release(Uri.parse(tree))
                retired.remove(tree)
            } catch (_: Exception) {
                // A transient system failure is retried on the next cleanup.
            }
        }
        if (retired != pending()) {
            preferences.edit().putStringSet("pendingTreeReleases", retired).commit()
        }
    }
}
