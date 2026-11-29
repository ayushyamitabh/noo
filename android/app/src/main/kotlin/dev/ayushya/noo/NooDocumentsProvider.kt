package dev.ayushya.noo

import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.DocumentsContract.Root
import android.provider.DocumentsProvider
import android.util.Log
import android.webkit.MimeTypeMap
import android.widget.Toast
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.io.FileNotFoundException
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Exposes each signed-in Nextcloud account to the rest of the device through
 * Android's Storage Access Framework, so another app can open **and save
 * back** a Nextcloud file. That is the whole point: the old "open externally"
 * path (`OpenFile.open` on a downloaded cache file) handed the other app a
 * read-only copy it had no way to write back to, and nothing would have
 * uploaded an edit anyway.
 *
 * How an edit round-trips:
 * 1. The other app calls [openDocument] with a write mode ("w", "wt", "rw").
 *    We keep a local copy under `cache/documents/<account>/<hash>/<name>`
 *    (downloaded first unless the app is truncating it), remember the server
 *    etag the copy was taken from, and return a file descriptor onto it.
 * 2. When the app closes the descriptor, [onWriteClosed] runs. If the copy
 *    changed, it is PUT back with `If-Match: "<etag it was based on>"`.
 * 3. A `412` means the file changed on the server meanwhile. The edit is
 *    never lost and never overwrites the newer server version: it is saved
 *    next to the original as "<name> (conflict <timestamp>)". Any other
 *    failure toasts - see "Known gaps" in server.md.
 *
 * Credentials come from [DocumentAccounts] (pushed by Dart on login) because
 * this class can be woken by another app with no Flutter engine running.
 * Document ids are `<accountId>:<absolute path>`; the account id is a slug of
 * `[a-z0-9_]` (`SavedAccount.makeId`), so the first ':' always splits it.
 *
 * Every method here runs on a binder thread, so blocking network calls are
 * fine; uploads on descriptor close run on [writeHandler]'s own thread.
 */
class NooDocumentsProvider : DocumentsProvider() {
    companion object {
        private const val TAG = "NooDocuments"
        private val ROOT_PROJECTION = arrayOf(
            Root.COLUMN_ROOT_ID, Root.COLUMN_FLAGS, Root.COLUMN_ICON, Root.COLUMN_TITLE,
            Root.COLUMN_SUMMARY, Root.COLUMN_DOCUMENT_ID, Root.COLUMN_MIME_TYPES,
        )
        private val DOCUMENT_PROJECTION = arrayOf(
            Document.COLUMN_DOCUMENT_ID, Document.COLUMN_MIME_TYPE, Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_LAST_MODIFIED, Document.COLUMN_FLAGS, Document.COLUMN_SIZE,
        )

        private const val LOCK_RETRIES = 3
        private const val LOCK_RETRY_DELAY_MS = 3000L

        fun authority(packageName: String) = "$packageName.documents"

        /** The `content://` Uri another app is given to open [path] of [accountId]. */
        fun documentUri(packageName: String, accountId: String, path: String): Uri =
            DocumentsContract.buildDocumentUri(authority(packageName), docId(accountId, path))

        private fun normalize(path: String): String {
            val withLead = if (path.startsWith("/")) path else "/$path"
            return if (withLead.length > 1) withLead.trimEnd('/').ifEmpty { "/" } else "/"
        }

        private fun docId(accountId: String, path: String) = "$accountId:${normalize(path)}"
        private fun parentOf(path: String) = normalize(path).substringBeforeLast('/').ifEmpty { "/" }
        private fun nameOf(path: String) = normalize(path).substringAfterLast('/')
        private fun child(parent: String, name: String) =
            if (normalize(parent) == "/") "/$name" else "${normalize(parent)}/$name"
    }

    private data class Ref(val accountId: String, val path: String)

    private val http = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .build()
    private val locks = ConcurrentHashMap<String, Any>()
    private val io = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val writeHandler by lazy {
        Handler(HandlerThread("noo-documents-writes").apply { start() }.looper)
    }

    override fun onCreate() = true

    private val authority get() = authority(context!!.packageName)

    private fun parse(documentId: String): Ref {
        val split = documentId.indexOf(':')
        if (split <= 0) throw FileNotFoundException("Bad document id: $documentId")
        return Ref(documentId.substring(0, split), normalize(documentId.substring(split + 1)))
    }

    private fun account(ref: Ref): DocumentAccounts.Account =
        DocumentAccounts.get(context!!, ref.accountId)
            ?: throw FileNotFoundException("Not signed in to ${ref.accountId}")

    // ---- Roots / queries ---------------------------------------------------

    override fun queryRoots(projection: Array<out String>?): Cursor {
        val cursor = MatrixCursor(projection ?: ROOT_PROJECTION)
        for (account in DocumentAccounts.all(context!!)) {
            cursor.newRow()
                .add(Root.COLUMN_ROOT_ID, account.id)
                .add(
                    Root.COLUMN_FLAGS,
                    Root.FLAG_SUPPORTS_CREATE or Root.FLAG_SUPPORTS_IS_CHILD,
                )
                .add(Root.COLUMN_ICON, R.mipmap.ic_launcher)
                .add(Root.COLUMN_TITLE, "Noo")
                .add(Root.COLUMN_SUMMARY, "${account.username}@${Uri.parse(account.serverUrl).host}")
                .add(Root.COLUMN_DOCUMENT_ID, docId(account.id, "/"))
                .add(Root.COLUMN_MIME_TYPES, "*/*")
        }
        return cursor
    }

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor =
        traced("looking up the file") { queryDocumentImpl(documentId, projection) }

    private fun queryDocumentImpl(documentId: String, projection: Array<out String>?): Cursor {
        val ref = parse(documentId)
        val account = account(ref)
        val cursor = MatrixCursor(projection ?: DOCUMENT_PROJECTION)
        if (ref.path == "/") {
            addRow(cursor, ref.accountId, "/", account.username, isFolder = true, 0L, 0L)
            return cursor
        }
        val entry = remote { SyncEngine.propfindSelf(account.serverUrl, account.username, account.authHeader, ref.path) }
            ?: throw FileNotFoundException(documentId)
        addRow(cursor, ref.accountId, ref.path, nameOf(ref.path), entry.isFolder, entry.size, entry.lastModified)
        return cursor
    }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?,
    ): Cursor = traced("listing the folder") { queryChildDocumentsImpl(parentDocumentId, projection) }

    private fun queryChildDocumentsImpl(parentDocumentId: String, projection: Array<out String>?): Cursor {
        val ref = parse(parentDocumentId)
        val account = account(ref)
        val cursor = MatrixCursor(projection ?: DOCUMENT_PROJECTION)
        cursor.setNotificationUri(
            context!!.contentResolver,
            DocumentsContract.buildChildDocumentsUri(authority, parentDocumentId),
        )
        try {
            val entries = SyncEngine.propfindChildren(
                account.serverUrl, account.username, account.authHeader, ref.path,
            )
            for (entry in entries) {
                addRow(cursor, ref.accountId, entry.path, nameOf(entry.path), entry.isFolder, entry.size, entry.lastModified)
            }
        } catch (e: SyncEngine.RemoteUnavailableException) {
            Log.w(TAG, "Listing ${ref.path} failed", e)
            // Shown by the picker as an error row instead of an empty folder.
            cursor.setExtras(
                Bundle().apply {
                    putString(DocumentsContract.EXTRA_ERROR, "Couldn't reach your Nextcloud server")
                },
            )
        }
        return cursor
    }

    private fun addRow(
        cursor: MatrixCursor,
        accountId: String,
        path: String,
        name: String,
        isFolder: Boolean,
        size: Long,
        lastModified: Long,
    ) {
        var flags = Document.FLAG_SUPPORTS_DELETE or Document.FLAG_SUPPORTS_RENAME
        if (isFolder) flags = flags or Document.FLAG_DIR_SUPPORTS_CREATE
        else flags = flags or Document.FLAG_SUPPORTS_WRITE
        if (normalize(path) == "/") flags = Document.FLAG_DIR_SUPPORTS_CREATE
        cursor.newRow()
            .add(Document.COLUMN_DOCUMENT_ID, docId(accountId, path))
            .add(Document.COLUMN_DISPLAY_NAME, name)
            .add(Document.COLUMN_MIME_TYPE, if (isFolder) Document.MIME_TYPE_DIR else mimeFor(name))
            .add(Document.COLUMN_SIZE, if (isFolder) null else size)
            .add(Document.COLUMN_LAST_MODIFIED, lastModified.takeIf { it > 0 })
            .add(Document.COLUMN_FLAGS, flags)
    }

    private fun mimeFor(name: String): String =
        MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase(Locale.ROOT))
            ?: "application/octet-stream"

    /** [block] with "unreachable" mapped to the one exception binder callers expect. */
    private fun <T> remote(block: () -> T): T = try {
        block()
    } catch (e: SyncEngine.RemoteUnavailableException) {
        throw FileNotFoundException(describe(e))
    }

    /**
     * The real reason a request failed (HTTP status, or the exception that
     * was thrown), with the server's host stripped so it's safe to show in
     * a toast someone might screenshot.
     */
    private fun describe(e: SyncEngine.RemoteUnavailableException): String {
        val cause = e.cause?.let { "${it.javaClass.simpleName}: ${it.message}" }
        return "Nextcloud request failed (${cause ?: e.message})"
            .replace(Regex("https?://[^/\\s)]+"), "")
    }

    override fun isChildDocument(parentDocumentId: String, documentId: String): Boolean {
        val parent = parse(parentDocumentId)
        val doc = parse(documentId)
        if (parent.accountId != doc.accountId) return false
        return if (parent.path == "/") doc.path != "/" else doc.path.startsWith(parent.path + "/")
    }

    // ---- Opening / saving --------------------------------------------------

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?,
    ): ParcelFileDescriptor =
        traced("opening the file") { openDocumentImpl(documentId, mode) }

    private fun openDocumentImpl(documentId: String, mode: String): ParcelFileDescriptor {
        val ref = parse(documentId)
        val account = account(ref)
        val writing = mode.contains('w') || mode.contains('a')
        val truncate = mode.contains('t')
        Log.i(TAG, "open ${ref.path} mode=$mode")

        val local: File
        val baseEtag: String
        synchronized(locks.getOrPut(documentId) { Any() }) {
            val prepared = prepareLocalCopy(account, ref, writing, truncate)
            local = prepared.first
            baseEtag = prepared.second
        }
        val bits = ParcelFileDescriptor.parseMode(mode)
        if (writing) toast("Noo: ${nameOf(ref.path)} opened for editing (mode $mode)")
        if (!writing) return ParcelFileDescriptor.open(local, bits)

        val openedMtime = local.lastModified()
        val openedLength = local.length()
        return ParcelFileDescriptor.open(local, bits, writeHandler) { error ->
            if (error != null) {
                Log.w(TAG, "Writer for ${ref.path} closed with an error", error)
                return@open
            }
            val changed = local.lastModified() != openedMtime || local.length() != openedLength
            Log.i(TAG, "close ${ref.path} changed=$changed size=${local.length()}")
            if (!changed) {
                toast("Noo: ${nameOf(ref.path)} closed with no changes")
                return@open
            }
            synchronized(locks.getOrPut(documentId) { Any() }) {
                saveBack(account, ref, local, baseEtag)
            }
        }
    }

    private fun cacheDir(ref: Ref): File {
        val hash = MessageDigest.getInstance("SHA-1").digest(ref.path.toByteArray())
            .joinToString("") { "%02x".format(it) }
        return File(context!!.cacheDir, "documents/${ref.accountId}/$hash")
    }

    /**
     * Makes sure the cache holds the version of [ref] the caller should see,
     * returning the file and the server etag it corresponds to. A cached copy
     * is reused only while its recorded etag still matches the server's.
     */
    private fun prepareLocalCopy(
        account: DocumentAccounts.Account,
        ref: Ref,
        writing: Boolean,
        truncate: Boolean,
    ): Pair<File, String> {
        val dir = cacheDir(ref).apply { mkdirs() }
        val local = File(dir, nameOf(ref.path))
        val etagFile = File(dir, ".etag")
        val cachedEtag = if (etagFile.exists()) etagFile.readText() else null

        val remote = try {
            SyncEngine.propfindSelf(account.serverUrl, account.username, account.authHeader, ref.path)
                ?: throw FileNotFoundException(ref.path)
        } catch (e: SyncEngine.RemoteUnavailableException) {
            // Offline: reading a copy we already have is still useful; writing
            // would only fail to upload later, so refuse up front.
            if (!writing && local.exists()) return local to (cachedEtag ?: "")
            throw FileNotFoundException(describe(e))
        }
        if (remote.isFolder) throw FileNotFoundException("${ref.path} is a folder")

        if (truncate) {
            local.outputStream().use { }
        } else if (!local.exists() || cachedEtag != remote.etag) {
            val ok = SyncEngine.downloadFile(
                account.serverUrl, account.username, account.authHeader, ref.path, local,
            )
            if (!ok) throw FileNotFoundException("Couldn't download ${ref.path}")
        }
        etagFile.writeText(remote.etag)
        return local to remote.etag
    }

    private fun saveBack(
        account: DocumentAccounts.Account,
        ref: Ref,
        local: File,
        baseEtag: String,
    ) {
        val name = nameOf(ref.path)
        val headers = if (baseEtag.isNotEmpty()) mapOf("If-Match" to "\"$baseEtag\"") else emptyMap()
        fun put() = DavTransfer.putForStatus(
            SyncEngine.davUrl(account.serverUrl, account.username, ref.path),
            account.authHeader, local, mimeFor(name), extraHeaders = headers,
        )
        var status = put()
        // 423 Locked: something else (Nextcloud Office, the Files lock app, a
        // stale lock) holds the file. Many locks clear on their own, so wait
        // and retry before giving up.
        var attempt = 0
        while (status == 423 && attempt < LOCK_RETRIES) {
            attempt++
            if (attempt == 1) toast("$name is locked on the server - retrying…")
            Log.w(TAG, "PUT ${ref.path} -> 423, retry $attempt/$LOCK_RETRIES")
            Thread.sleep(LOCK_RETRY_DELAY_MS * attempt)
            status = put()
        }
        when {
            status in 200..299 -> {
                Log.i(TAG, "PUT ${ref.path} -> $status")
                toast("Saved $name to Noo")
                val fresh = runCatching {
                    SyncEngine.propfindSelf(account.serverUrl, account.username, account.authHeader, ref.path)
                }.getOrNull()
                File(local.parentFile, ".etag").writeText(fresh?.etag ?: "")
                notifyChildrenChanged(ref.accountId, parentOf(ref.path))
            }
            // 412: changed on the server since we opened it. 423: still locked
            // after the retries. Either way the edit is never dropped and never
            // overwrites the server's version - it's kept as a sibling copy.
            status == 412 || status == 423 -> {
                val why = if (status == 412) "changed on the server" else "locked on the server"
                Log.w(TAG, "PUT ${ref.path} -> $status ($why), saving a copy")
                val copyPath = uniqueSibling(
                    account, parentOf(ref.path),
                    conflictName(name), isFolder = false,
                ) ?: run { toast("Couldn't save $name to Nextcloud (conflict, no free name)"); return }
                val copyStatus = DavTransfer.putForStatus(
                    SyncEngine.davUrl(account.serverUrl, account.username, copyPath),
                    account.authHeader, local, mimeFor(name),
                    extraHeaders = mapOf("If-None-Match" to "*"),
                )
                if (copyStatus in 200..299) {
                    notifyChildrenChanged(ref.accountId, parentOf(ref.path))
                    toast("$name $why - your edit was saved as ${nameOf(copyPath)}")
                } else {
                    toast("Couldn't save $name to Nextcloud ($why; copy: ${statusText(copyStatus)})")
                }
            }
            else -> {
                Log.w(TAG, "PUT ${ref.path} -> $status")
                toast("Couldn't save $name to Nextcloud (${statusText(status)})")
            }
        }
    }

    private fun statusText(status: Int) = if (status < 0) "no response" else "HTTP $status"

    private fun conflictName(name: String): String {
        val stamp = SimpleDateFormat("yyyy-MM-dd HHmm", Locale.US).format(Date())
        val dot = name.lastIndexOf('.')
        return if (dot > 0) "${name.substring(0, dot)} (conflict $stamp)${name.substring(dot)}"
        else "$name (conflict $stamp)"
    }

    /**
     * Runs [block] on one of our own threads and waits for it. Android carries
     * the *caller's* StrictMode policy across a binder call, and an app's main
     * thread forbids network access - so when Sheets/Excel query this provider
     * from their UI thread, any network call made directly on the binder thread
     * throws NetworkOnMainThreadException. A fresh thread has no such policy.
     */
    private fun <T> onIo(block: () -> T): T {
        val future = io.submit(Callable { block() })
        try {
            return future.get()
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        }
    }

    /**
     * Runs [block], and on any failure logs it and shows the reason as a
     * toast before rethrowing. Testing aid: failures here otherwise surface
     * only as the other app's vague "unknown file" / "couldn't save", with
     * no device logs to hand. Remove (or gate on a debug flag) once the
     * provider is proven on real editors.
     */
    private fun <T> traced(what: String, block: () -> T): T = try {
        onIo(block)
    } catch (e: Exception) {
        Log.w(TAG, "$what failed", e)
        toast("Noo: $what failed - ${e.message ?: e.javaClass.simpleName}")
        throw e
    }

    private fun toast(message: String) {
        mainHandler.post { Toast.makeText(context, message, Toast.LENGTH_LONG).show() }
    }

    private fun notifyChildrenChanged(accountId: String, parentPath: String) {
        context!!.contentResolver.notifyChange(
            DocumentsContract.buildChildDocumentsUri(authority, docId(accountId, parentPath)),
            null,
        )
    }

    // ---- Mutations ---------------------------------------------------------

    override fun createDocument(parentDocumentId: String, mimeType: String, displayName: String): String =
        traced("creating the file") { createDocumentImpl(parentDocumentId, mimeType, displayName) }

    private fun createDocumentImpl(parentDocumentId: String, mimeType: String, displayName: String): String {
        val parent = parse(parentDocumentId)
        val account = account(parent)
        val created = uniqueSibling(
            account, parent.path, displayName.replace('/', '_'),
            isFolder = mimeType == Document.MIME_TYPE_DIR, create = true,
        ) ?: throw FileNotFoundException("Couldn't create $displayName")
        notifyChildrenChanged(parent.accountId, parent.path)
        return docId(parent.accountId, created)
    }

    /**
     * Finds a name in [parentPath] that isn't taken, trying "name", "name (1)",
     * "name (2)", ... The server is the arbiter: a file is created with
     * `If-None-Match: *` and a folder with MKCOL, both of which refuse to
     * replace something that exists, so there is no check-then-create race.
     * With [create] false only the *name* is reserved by returning it - the
     * caller then does its own `If-None-Match: *` PUT (the conflict copy).
     * Returns the full path, or null if nothing worked.
     */
    private fun uniqueSibling(
        account: DocumentAccounts.Account,
        parentPath: String,
        wantedName: String,
        isFolder: Boolean,
        create: Boolean = false,
    ): String? {
        val dot = wantedName.lastIndexOf('.')
        for (i in 0..99) {
            val candidate = if (i == 0) wantedName else if (dot > 0 && !isFolder) {
                "${wantedName.substring(0, dot)} ($i)${wantedName.substring(dot)}"
            } else "$wantedName ($i)"
            val path = child(parentPath, candidate)
            if (!create) {
                val exists = runCatching {
                    SyncEngine.propfindSelf(account.serverUrl, account.username, account.authHeader, path)
                }.getOrNull()
                if (exists == null) return path
                continue
            }
            val url = SyncEngine.davUrl(account.serverUrl, account.username, path).toString()
            val request = Request.Builder().url(url).header("Authorization", account.authHeader)
            if (isFolder) request.method("MKCOL", null)
            else request.header("If-None-Match", "*").put(ByteArray(0).toRequestBody(null))
            val code = runCatching { http.newCall(request.build()).execute().use { it.code } }
                .getOrDefault(-1)
            when (code) {
                200, 201, 204 -> return path
                405, 412 -> continue // already exists
                else -> return null
            }
        }
        return null
    }

    override fun deleteDocument(documentId: String) =
        traced("deleting the file") { deleteDocumentImpl(documentId) }

    private fun deleteDocumentImpl(documentId: String) {
        val ref = parse(documentId)
        val account = account(ref)
        val request = Request.Builder()
            .url(SyncEngine.davUrl(account.serverUrl, account.username, ref.path).toString())
            .header("Authorization", account.authHeader)
            .delete()
            .build()
        val code = runCatching { http.newCall(request).execute().use { it.code } }.getOrDefault(-1)
        if (code !in 200..299 && code != 404) throw FileNotFoundException("Couldn't delete ${ref.path}")
        cacheDir(ref).deleteRecursively()
        notifyChildrenChanged(ref.accountId, parentOf(ref.path))
    }

    override fun renameDocument(documentId: String, displayName: String): String? =
        traced("renaming the file") { renameDocumentImpl(documentId, displayName) }

    private fun renameDocumentImpl(documentId: String, displayName: String): String? {
        val ref = parse(documentId)
        val account = account(ref)
        val newPath = child(parentOf(ref.path), displayName.replace('/', '_'))
        val request = Request.Builder()
            .url(SyncEngine.davUrl(account.serverUrl, account.username, ref.path).toString())
            .header("Authorization", account.authHeader)
            .header("Destination", SyncEngine.davUrl(account.serverUrl, account.username, newPath).toString())
            .header("Overwrite", "F")
            .method("MOVE", null)
            .build()
        val code = runCatching { http.newCall(request).execute().use { it.code } }.getOrDefault(-1)
        if (code !in 200..299) throw FileNotFoundException("Couldn't rename ${ref.path}")
        cacheDir(ref).deleteRecursively()
        notifyChildrenChanged(ref.accountId, parentOf(ref.path))
        return docId(ref.accountId, newPath)
    }
}
