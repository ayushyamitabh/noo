package dev.ayushya.noo

import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.withLock
import android.Manifest
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.view.DragEvent
import android.os.Bundle
import android.widget.Toast
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File
import java.util.concurrent.TimeUnit

// FlutterFragmentActivity (not the default FlutterActivity) is required by
// local_auth's Android implementation, which hosts its biometric/device
// credential prompt via a Fragment.
//
// Also hand-rolls "Share to Noo" intent handling instead of using the
// receive_sharing_intent plugin: that plugin resolves a shared content:// URI
// by synchronously copying the *entire* file into the app's cache dir on the
// main thread, during activity startup, before Flutter has even drawn its
// first frame - fine for a photo, but for a large video/archive it blocks
// long enough that Android decides this newly-launched activity failed to
// render and kills it (silently back to the home screen - no crash, no
// Dart-side error, since Dart never got a chance to run). Other file-manager
// apps show their destination picker instantly regardless of file size
// because they defer touching the file's actual bytes until the user picks
// a destination - `getInitialShare`/`onNewShare` only ever query cheap Uri
// metadata (name/size/mime, not content). The actual copy+upload then runs
// in ShareUploadService (see its own doc comment), not here, so it survives
// the app being closed right after the user confirms a destination.
class MainActivity : FlutterFragmentActivity() {
    private val shareIntentChannelName = "dev.ayushya.noo/share_intent"
    private val newShareChannelName = "dev.ayushya.noo/share_intent/new"
    private val uploadServiceChannelName = "dev.ayushya.noo/upload_service"
    private val downloadServiceChannelName = "dev.ayushya.noo/download_service"
    private val documentsChannelName = "dev.ayushya.noo/documents"
    private val pickIntentChannelName = "dev.ayushya.noo/pick_intent"
    private val newPickChannelName = "dev.ayushya.noo/pick_intent/new"
    private val syncStatusExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()
    @Volatile private var latestSyncStatus: SyncStatusBus.Status? = null
    private val syncEmitPending = java.util.concurrent.atomic.AtomicBoolean(false)
    private val syncServiceChannelName = "dev.ayushya.noo/sync_service"
    private val syncStatusChannelName = "dev.ayushya.noo/sync_service/status"
    private val uploadStatusChannelName = "dev.ayushya.noo/upload_service/status"
    private val notificationPermissionRequestCode = 4202
    // Lazy, not a field initializer - `packageName` reads through the
    // Activity's base Context, which isn't attached yet while this class's
    // fields are being constructed (crashes with an NPE if evaluated then).
    private val pickerFileProviderAuthority by lazy { "$packageName.picker.fileprovider" }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var dropPreparationSink: EventChannel.EventSink? = null
    private var preparingFileCount = 0
    private var newShareSink: EventChannel.EventSink? = null
    private var newPickSink: EventChannel.EventSink? = null
    private var syncStatusListener: ((SyncStatusBus.Status) -> Unit)? = null
    private var uploadCompletedListener: ((UploadEventBus.Completed) -> Unit)? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.setOnDragListener { _, event ->
            when (event.action) {
                DragEvent.ACTION_DRAG_STARTED -> newShareSink != null &&
                    event.clipDescription != null
                DragEvent.ACTION_DROP -> receiveDrop(event)
                else -> true
            }
        }
    }

    private fun receiveDrop(event: DragEvent): Boolean {
        if (newShareSink == null) return false
        val clip = event.clipData ?: return false
        val uris = (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
            .filter { it.scheme == "content" || it.scheme == "file" }
        if (uris.isEmpty()) return false
        // Drag grants expire with the activity. Stage off the UI thread before
        // opening the picker so the background upload owns durable sources.
        val permission = requestDragAndDropPermissions(event)
        preparingFileCount += uris.size
        dropPreparationSink?.success(preparingFileCount)
        Thread {
            val batch = File(cacheDir, "incoming_drops/${java.util.UUID.randomUUID()}")
            try {
                check(batch.mkdirs()) { "Could not prepare dropped files" }
                val files = uris.mapIndexed { index, uri ->
                    val metadata = uriMetadata(uri)
                    val name = File(metadata["name"] as String).name
                    val target = File(batch, index.toString())
                    contentResolver.openInputStream(uri)?.use { input ->
                        target.outputStream().use { output -> input.copyTo(output) }
                    } ?: error("Could not read $name")
                    metadata + mapOf("uri" to Uri.fromFile(target).toString(),
                        "name" to name, "size" to target.length())
                }
                mainHandler.post {
                    val sink = newShareSink
                    if (sink != null) sink.success(files) else batch.deleteRecursively()
                }
            } catch (error: Exception) {
                batch.deleteRecursively()
                mainHandler.post {
                    Toast.makeText(this, "Could not read dropped files: ${error.message}",
                        Toast.LENGTH_LONG).show()
                }
            } finally {
                permission?.release()
                mainHandler.post {
                    preparingFileCount = (preparingFileCount - uris.size).coerceAtLeast(0)
                    dropPreparationSink?.success(preparingFileCount)
                }
            }
        }.start()
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.ayushya.noo/drop_preparation")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    dropPreparationSink = events
                    events.success(preparingFileCount)
                }
                override fun onCancel(arguments: Any?) { dropPreparationSink = null }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareIntentChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialShare" -> result.success(extractShareMetadata(intent))
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, newShareChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    newShareSink = events
                }
                override fun onCancel(arguments: Any?) {
                    newShareSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, uploadServiceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startUpload" -> {
                        startUploadService(call, result)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, downloadServiceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startDownload" -> {
                        startDownloadService(call, result)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, documentsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "register" -> registerDocumentAccount(call, result)
                    "unregister" -> {
                        call.argument<String>("accountId")?.let {
                            DocumentAccounts.remove(applicationContext, it)
                        }
                        notifyDocumentRootsChanged()
                        result.success(null)
                    }
                    "openForEditing" -> openForEditing(call, result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pickIntentChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPickRequest" -> result.success(extractPickRequest(intent))
                    "finishPick" -> finishPick(call, result)
                    "cancelPick" -> cancelPick(result)
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, newPickChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    newPickSink = events
                }
                override fun onCancel(arguments: Any?) {
                    newPickSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, syncServiceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "reschedule" -> rescheduleSyncWork(call, result)
                    "cancel" -> cancelSyncWork(call, result)
                    "syncNow" -> syncNow(call, result)
                    "cancelSync" -> cancelSync(call, result)
                    "getSyncStatus" -> result.success(
                        syncStatusMap(SyncStatusBus.snapshot(), call.argument<String>("accountId")),
                    )
                    "resolveConflict" -> resolveConflict(call, result)
                    "removeAccountData" -> removeAccountData(call, result)
                    "removeLocalSync" -> removeLocalSync(call, result)
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, syncStatusChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    val listener: (SyncStatusBus.Status) -> Unit = { status ->
                        // Building a snapshot reads the whole synced-file state, and a
                        // big sync publishes twice per file - so bursts are coalesced
                        // (latest status wins) and built off the main thread.
                        latestSyncStatus = status
                        if (syncEmitPending.compareAndSet(false, true)) {
                            syncStatusExecutor.execute {
                                Thread.sleep(250)
                                syncEmitPending.set(false)
                                latestSyncStatus?.let { latest ->
                                    val map = syncStatusMap(latest)
                                    mainHandler.post { events.success(map) }
                                }
                            }
                        }
                    }
                    syncStatusListener = listener
                    SyncStatusBus.subscribe(listener)
                }
                override fun onCancel(arguments: Any?) {
                    syncStatusListener?.let { SyncStatusBus.unsubscribe(it) }
                    syncStatusListener = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, uploadStatusChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    val listener: (UploadEventBus.Completed) -> Unit = { completed ->
                        mainHandler.post {
                            events.success(
                                mapOf(
                                    "remoteFolder" to completed.remoteFolder,
                                    "succeeded" to completed.succeeded,
                                    "failed" to completed.failed,
                                ),
                            )
                        }
                    }
                    uploadCompletedListener = listener
                    UploadEventBus.subscribe(listener)
                }
                override fun onCancel(arguments: Any?) {
                    uploadCompletedListener?.let { UploadEventBus.unsubscribe(it) }
                    uploadCompletedListener = null
                }
            })
    }

    /// [accountIdOverride] is the account Dart is asking about - needed
    /// because [SyncStatusBus] only learns an account once a sync pass has
    /// run in this process, so on a fresh app start its `accountId` is null
    /// and the durable per-file synced state (which is what actually says
    /// "this file is mirrored") would otherwise be reported as empty.
    private fun syncStatusMap(
        status: SyncStatusBus.Status,
        accountIdOverride: String? = null,
    ): Map<String, Any?> {
        val accountId = accountIdOverride ?: status.accountId
        // Live syncing/conflict state on the bus belongs to whichever
        // account last synced - don't attribute it to a different one.
        val busMatches = status.accountId == null || status.accountId == accountId
        val syncedFileIds = accountId?.let {
            SyncEngine.loadState(applicationContext, it).keys.toList()
        } ?: emptyList()
        return mapOf(
            "accountId" to accountId,
            "syncing" to (busMatches && status.syncing),
            "syncingFileIds" to if (busMatches) status.syncingFileIds.toList() else emptyList(),
            "syncedFileIds" to syncedFileIds,
            "storageNeededBytes" to (if (busMatches) status.storageShortfall?.needed else null),
            "storageAvailableBytes" to (if (busMatches) status.storageShortfall?.available else null),
            "missingRoots" to (accountId?.let {
                SyncEngine.loadMissingRoots(applicationContext, it).toList()
            } ?: emptyList()),
            "conflicts" to (if (busMatches) status.conflicts else emptyList()).map {
                mapOf(
                    "accountId" to it.accountId,
                    "fileId" to it.fileId,
                    "remotePath" to it.remotePath,
                    "relPath" to it.relPath,
                    "name" to it.name,
                )
            },
        )
    }

    /// Stores the account's credentials where [NooDocumentsProvider] can reach
    /// them without Dart (see [DocumentAccounts]), then tells the system picker
    /// its list of roots changed.
    private fun registerDocumentAccount(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("accountId")
        val serverUrl = call.argument<String>("serverUrl")
        val username = call.argument<String>("username")
        val authHeader = call.argument<String>("authHeader")
        if (id == null || serverUrl == null || username == null || authHeader == null) {
            result.error("bad_args", "accountId/serverUrl/username/authHeader required", null)
            return
        }
        // Keystore + prefs I/O: keep it off the UI thread.
        Thread {
            try {
                DocumentAccounts.put(
                    applicationContext,
                    DocumentAccounts.Account(id, serverUrl, username, authHeader),
                )
                notifyDocumentRootsChanged()
                mainHandler.post { result.success(null) }
            } catch (e: Exception) {
                mainHandler.post { result.error("register_failed", e.message, null) }
            }
        }.start()
    }

    private fun notifyDocumentRootsChanged() {
        contentResolver.notifyChange(
            android.provider.DocumentsContract.buildRootsUri(
                NooDocumentsProvider.authority(packageName),
            ),
            null,
        )
    }

    /// Opens [path] in another app through [NooDocumentsProvider] with a
    /// read+write grant, so the app can save its edits straight back (the old
    /// path handed over a read-only cache copy). Fails with a PlatformException
    /// when no installed app handles the type, letting Dart fall back to the
    /// plain read-only open.
    private fun openForEditing(call: MethodCall, result: MethodChannel.Result) {
        val accountId = call.argument<String>("accountId")
        val path = call.argument<String>("path")
        val mimeType = call.argument<String>("mimeType") ?: "*/*"
        if (accountId == null || path == null) {
            result.error("bad_args", "accountId/path required", null)
            return
        }
        val uri = NooDocumentsProvider.documentUri(packageName, accountId, path)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeType)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    // Some editors only write back in place if they can keep the grant.
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        try {
            startActivity(intent)
            result.success(null)
        } catch (e: android.content.ActivityNotFoundException) {
            result.error("no_app", "No app can open this file", null)
        }
    }

    /// In-app conflict resolution (the header's "Keep local"/"Use server"
    /// buttons) - shares [ConflictResolveWorker.enqueue] with
    /// [SyncConflictReceiver], the only other caller, so there's one
    /// resolution code path regardless of whether it's triggered from a
    /// notification or from inside the app.
    private fun resolveConflict(call: MethodCall, result: MethodChannel.Result) {
        ConflictResolveWorker.enqueue(
            this,
            accountId = call.argument<String>("accountId"),
            serverUrl = call.argument<String>("serverUrl"),
            username = call.argument<String>("username"),
            authHeader = call.argument<String>("authHeader"),
            fileId = call.argument<String>("fileId"),
            remotePath = call.argument<String>("remotePath"),
            relPath = call.argument<String>("relPath"),
            resolution = call.argument<String>("resolution"),
        )
        result.success(null)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractShareMetadata(intent)
        if (shared.isNotEmpty()) {
            mainHandler.post { newShareSink?.success(shared) }
        }
        val pickRequest = extractPickRequest(intent)
        if (pickRequest != null) {
            mainHandler.post { newPickSink?.success(pickRequest) }
        }
    }

    /// Cheap Uri metadata only (display name / size / mime type) via a
    /// single ContentResolver query - never reads the file's actual bytes,
    /// so this is fast regardless of how large the shared file is.
    private fun extractShareMetadata(intent: Intent): List<Map<String, Any?>> {
        val uris: List<Uri> = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(intentStreamUri(intent))
            Intent.ACTION_SEND_MULTIPLE -> intentStreamUris(intent)
            else -> emptyList()
        }
        return uris.map { uriMetadata(it) }
    }

    @Suppress("DEPRECATION")
    private fun intentStreamUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    @Suppress("DEPRECATION")
    private fun intentStreamUris(intent: Intent): List<Uri> {
        val list = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
        }
        return list ?: emptyList()
    }

    private fun uriMetadata(uri: Uri): Map<String, Any?> {
        var name = uri.lastPathSegment ?: "shared_file"
        var size: Long? = null
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIdx >= 0) cursor.getString(nameIdx)?.let { name = it }
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) size = cursor.getLong(sizeIdx)
                }
            }
        } catch (_: Exception) {
            // Fall back to the Uri-derived name / unknown size below.
        }
        val mimeType = contentResolver.getType(uri)
        return mapOf("uri" to uri.toString(), "name" to name, "mimeType" to mimeType, "size" to size)
    }

    /// Starts ShareUploadService with everything it needs to run entirely on
    /// its own (see its doc comment) - the Intent extras are the full
    /// contract between this call and that service, kept in sync manually
    /// since they cross the Kotlin/Dart boundary as loosely-typed args.
    private fun startUploadService(call: MethodCall, result: MethodChannel.Result) {
        val filesJson = call.argument<String>("files")
        val serverUrl = call.argument<String>("serverUrl")
        val username = call.argument<String>("username")
        val authHeader = call.argument<String>("authHeader")
        val remoteFolder = call.argument<String>("remoteFolder")
        if (filesJson == null || serverUrl == null || username == null ||
            authHeader == null || remoteFolder == null
        ) {
            result.error("bad_args", "Missing required upload arguments", null)
            return
        }

        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            // Fire-and-forget: the service works fine even if this is denied,
            // it just won't be able to show progress/cancel in a notification.
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                notificationPermissionRequestCode,
            )
        }

        val serviceIntent = Intent(this, ShareUploadService::class.java).apply {
            putExtra(ShareUploadService.EXTRA_FILES, filesJson)
            putExtra(ShareUploadService.EXTRA_SERVER_URL, serverUrl)
            putExtra(ShareUploadService.EXTRA_USERNAME, username)
            putExtra(ShareUploadService.EXTRA_AUTH_HEADER, authHeader)
            putExtra(ShareUploadService.EXTRA_REMOTE_FOLDER, remoteFolder)
        }
        ContextCompat.startForegroundService(this, serviceIntent)
        result.success(null)
    }

    /// Starts DownloadService with everything it needs to run entirely on
    /// its own (see its doc comment) - same contract shape as
    /// [startUploadService], kept in sync manually for the same reason.
    private fun startDownloadService(call: MethodCall, result: MethodChannel.Result) {
        val filesJson = call.argument<String>("files")
        val serverUrl = call.argument<String>("serverUrl")
        val username = call.argument<String>("username")
        val authHeader = call.argument<String>("authHeader")
        if (filesJson == null || serverUrl == null || username == null || authHeader == null) {
            result.error("bad_args", "Missing required download arguments", null)
            return
        }

        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            // Fire-and-forget: the service works fine even if this is denied,
            // it just won't be able to show progress/cancel in a notification.
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                notificationPermissionRequestCode,
            )
        }

        val serviceIntent = Intent(this, DownloadService::class.java).apply {
            putExtra(DownloadService.EXTRA_FILES, filesJson)
            putExtra(DownloadService.EXTRA_SERVER_URL, serverUrl)
            putExtra(DownloadService.EXTRA_USERNAME, username)
            putExtra(DownloadService.EXTRA_AUTH_HEADER, authHeader)
        }
        ContextCompat.startForegroundService(this, serviceIntent)
        result.success(null)
    }

    /// Shared arg-parsing for `reschedule`/`syncNow` - both need the same
    /// account/credentials/folder-list shape, just enqueue differently.
    private fun syncWorkData(call: MethodCall, force: Boolean = false): androidx.work.Data? {
        val accountId = call.argument<String>("accountId")
        val serverUrl = call.argument<String>("serverUrl")
        val username = call.argument<String>("username")
        val authHeader = call.argument<String>("authHeader")
        val foldersJson = call.argument<String>("folders")
        if (accountId == null || serverUrl == null || username == null ||
            authHeader == null || foldersJson == null
        ) {
            return null
        }
        return workDataOf(
            SyncWorker.KEY_ACCOUNT_ID to accountId,
            SyncWorker.KEY_SERVER_URL to serverUrl,
            SyncWorker.KEY_USERNAME to username,
            SyncWorker.KEY_AUTH_HEADER to authHeader,
            SyncWorker.KEY_FOLDERS to foldersJson,
            SyncWorker.KEY_FORCE to force,
            SyncWorker.KEY_NOTIFY to (call.argument<Boolean>("notify") ?: true),
            SyncWorker.KEY_INCLUDE_EXTERNAL to (call.argument<Boolean>("includeExternal") ?: false),
        )
    }

    /// Re-enqueues (or cancels, if the folder list is now empty) the
    /// periodic device-sync job - called from Dart whenever the synced-
    /// folder list, active account, or Wi-Fi-only setting changes, since a
    /// periodic WorkRequest's input Data/constraints are fixed at enqueue
    /// time and can only be changed by cancelling and re-enqueueing.
    private fun rescheduleSyncWork(call: MethodCall, result: MethodChannel.Result) {
        val accountId = call.argument<String>("accountId")
        if (accountId == null) {
            result.error("bad_args", "Missing accountId", null)
            return
        }
        val data = syncWorkData(call)
        val foldersJson = call.argument<String>("folders")
        val wifiOnly = call.argument<Boolean>("wifiOnly") ?: true
        // Null = periodic background sync is off (Files Cache set to
        // "never"/"manual") - only foreground triggers and pull-to-refresh
        // sync then. See SyncStatusController's doc comment.
        val intervalMinutes = call.argument<Int>("intervalMinutes")
        val workManager = WorkManager.getInstance(this)
        // The single shared job from before per-account scheduling.
        workManager.cancelUniqueWork(SyncWorker.UNIQUE_PERIODIC_NAME)

        if (data == null || foldersJson == null || JSONArray(foldersJson).length() == 0 ||
            intervalMinutes == null
        ) {
            workManager.cancelUniqueWork(SyncWorker.periodicNameFor(accountId))
            result.success(null)
            return
        }

        val constraints = Constraints.Builder()
            .setRequiredNetworkType(if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED)
            .build()
        // Follows the Files Cache "refresh periodically" interval. Android
        // won't run periodic work more often than every 15 minutes, so
        // shorter intervals are clamped up (the app's own in-foreground
        // timer covers the shorter cadence while it's open).
        val request = PeriodicWorkRequestBuilder<SyncWorker>(
            maxOf(intervalMinutes, 15).toLong(),
            TimeUnit.MINUTES,
        )
            .setInputData(data)
            .setConstraints(constraints)
            .build()
        workManager.enqueueUniquePeriodicWork(
            SyncWorker.periodicNameFor(accountId),
            ExistingPeriodicWorkPolicy.UPDATE,
            request,
        )
        result.success(null)
    }

    /// Cancels one account's periodic job (e.g. when it's removed).
    private fun cancelSyncWork(call: MethodCall, result: MethodChannel.Result) {
        val accountId = call.argument<String>("accountId")
        val workManager = WorkManager.getInstance(this)
        if (accountId != null) {
            workManager.cancelUniqueWork(SyncWorker.periodicNameFor(accountId))
        }
        workManager.cancelUniqueWork(SyncWorker.UNIQUE_PERIODIC_NAME)
        result.success(null)
    }

    /// Deletes a path's local mirror once the user turns sync off for it -
    /// see [SyncEngine.removeLocalSync]. Runs off the main thread since it
    /// walks/deletes a directory tree; `result.success` is posted back via
    /// [mainHandler] since MethodChannel results must be delivered on the
    /// platform thread.
    private fun removeAccountData(call: MethodCall, result: MethodChannel.Result) {
        val accountId = call.argument<String>("accountId")
        if (accountId == null) {
            result.error("bad_args", "Missing accountId", null)
            return
        }
        Thread {
            try {
                val manager = WorkManager.getInstance(applicationContext)
                manager.cancelAllWorkByTag("noo_sync_account_$accountId").result.get()
                manager.cancelUniqueWork(SyncWorker.periodicNameFor(accountId)).result.get()
                manager.cancelUniqueWork(SyncWorker.oneOffNameFor(accountId)).result.get()
                manager.cancelUniqueWork(SyncWorker.UNIQUE_PERIODIC_NAME).result.get()
                runBlocking {
                    SyncEngine.syncLock.withLock {
                        SyncEngine.removeAccountData(applicationContext, accountId)
                        SyncStatusBus.clearAccount(accountId)
                    }
                }
                mainHandler.post { result.success(null) }
            } catch (error: Exception) {
                mainHandler.post { result.error("cleanup_failed", error.message, null) }
            }
        }.start()
    }

    private fun removeLocalSync(call: MethodCall, result: MethodChannel.Result) {
        val accountId = call.argument<String>("accountId")
        val path = call.argument<String>("path")
        val deleteFiles = call.argument<Boolean>("deleteFiles") ?: true
        if (accountId == null || path == null) {
            result.error("bad_args", "Missing required arguments", null)
            return
        }
        Thread {
            // Under the sync lock: a run that was just cancelled (this is how a
            // cancelled sync's partial files get dropped) is still saving its
            // state, and would otherwise write the removed entries straight back.
            runBlocking {
                SyncEngine.syncLock.withLock {
                    SyncEngine.removeLocalSync(applicationContext, accountId, path, deleteFiles)
                }
            }
            mainHandler.post { result.success(null) }
        }.start()
    }

    /// Stops the sync run in progress (the "Cancel" button, or "Sync
    /// everything" being turned off mid-run) and any one-off run still queued
    /// behind it. The run notices at its next check, saves what it already
    /// finished and ends; the periodic schedule is left alone.
    private fun cancelSync(call: MethodCall, result: MethodChannel.Result) {
        SyncEngine.cancelGeneration.incrementAndGet()
        call.argument<String>("accountId")?.let {
            WorkManager.getInstance(this).cancelUniqueWork(SyncWorker.oneOffNameFor(it))
        }
        result.success(null)
    }

    /// One-off immediate run (Settings' "Sync now"), independent of the
    /// periodic schedule.
    private fun syncNow(call: MethodCall, result: MethodChannel.Result) {
        // `force` = an explicit "Sync now" / newly-added path: full walk,
        // visible progress, and it supersedes any in-flight run. Otherwise
        // (pull-to-refresh, foreground timer, app resume) it's a quiet
        // check that never interrupts a run already in progress; those may
        // additionally respect the Wi-Fi-only setting (`wifiOnly` present).
        val force = call.argument<Boolean>("force") ?: true
        val data = syncWorkData(call, force)
        if (data == null) {
            result.error("bad_args", "Missing required sync arguments", null)
            return
        }
        val wifiOnly = call.argument<Boolean>("wifiOnly")
        val builder = OneTimeWorkRequestBuilder<SyncWorker>().setInputData(data)
        if (wifiOnly != null) {
            builder.setConstraints(
                Constraints.Builder()
                    .setRequiredNetworkType(
                        if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED,
                    )
                    .build(),
            )
        }
        WorkManager.getInstance(this).enqueueUniqueWork(
            // Per account so switching accounts doesn't let one account's
            // run replace/keep-out another's.
            SyncWorker.oneOffNameFor(call.argument<String>("accountId")!!),
            if (force) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP,
            builder.build(),
        )
        result.success(null)
    }

    /// Non-null only when this Activity was launched (or re-delivered a new
    /// Intent) as another app's GET_CONTENT picker - the mimeType filter and
    /// multi-select flag the caller asked for, plus a best-effort display
    /// name for the calling app to show in the "picking mode" banner.
    private fun extractPickRequest(intent: Intent): Map<String, Any?>? {
        if (intent.action != Intent.ACTION_GET_CONTENT) return null
        val mimeType = intent.type ?: "*/*"
        val allowMultiple = intent.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false)
        val callerPackage = callingPackage
        val callerLabel = callerPackage?.let {
            try {
                val appInfo = packageManager.getApplicationInfo(it, 0)
                packageManager.getApplicationLabel(appInfo).toString()
            } catch (_: PackageManager.NameNotFoundException) {
                it
            }
        }
        return mapOf(
            "mimeType" to mimeType,
            "allowMultiple" to allowMultiple,
            "callerLabel" to callerLabel,
        )
    }

    /// Hands the already-downloaded local files (see PickIntentService/
    /// ServerProvider.confirmPick - this Activity never touches the
    /// Nextcloud server itself) back to the caller as content:// Uris
    /// through this app's own FileProvider, then closes the picker.
    private fun finishPick(call: MethodCall, result: MethodChannel.Result) {
        val paths = call.argument<List<String>>("paths")
        val mimeTypes = call.argument<List<String>>("mimeTypes") ?: emptyList()
        if (paths.isNullOrEmpty()) {
            result.error("no_files", "No files to return to the caller", null)
            return
        }

        val uris = paths.map { path ->
            FileProvider.getUriForFile(this, pickerFileProviderAuthority, File(path))
        }
        val resultIntent = Intent().apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        // `Intent.setData()` and `.setType()` each silently null out the
        // other field if called separately (Android framework behavior) -
        // `setDataAndType` is the only way to have both survive on the same
        // Intent, which every GET_CONTENT caller expects for `data`.
        val firstMimeType = mimeTypes.getOrNull(0) ?: "*/*"
        if (uris.size == 1) {
            resultIntent.setDataAndType(uris[0], firstMimeType)
        } else {
            val clipMimeTypes = mimeTypes.ifEmpty { listOf("*/*") }.toTypedArray()
            val clipData = ClipData("Noo picked files", clipMimeTypes, ClipData.Item(uris[0]))
            for (i in 1 until uris.size) clipData.addItem(ClipData.Item(uris[i]))
            resultIntent.clipData = clipData
            // Some callers only read `data` even for a multi-item pick, so
            // this still points at the first file as a fallback.
            resultIntent.setDataAndType(uris[0], firstMimeType)
        }
        setResult(RESULT_OK, resultIntent)
        result.success(null)
        finish()
    }

    private fun cancelPick(result: MethodChannel.Result) {
        setResult(RESULT_CANCELED)
        result.success(null)
        finish()
    }
}
