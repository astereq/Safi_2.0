package com.safi.safi_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

/**
 * حالة تنزيل نسخة التحديث.
 *
 * الخدمة بتكتب فيها، والـplugin بيقراها لما الواجهة تسأل عن التقدّم. كائن واحد
 * مشترك أسهل من قناة أحداث: الواجهة بتسأل كل نص ثانية، والقراءة رخيصة.
 */
object UpdateProgress {
    const val IDLE = "idle"
    const val DOWNLOADING = "downloading"
    const val INSTALLING = "installing"
    const val PERMISSION = "permission"
    const val DONE = "done"
    const val FAILED = "failed"

    @Volatile
    var phase: String = IDLE

    @Volatile
    var downloaded: Long = 0

    @Volatile
    var total: Long = 0

    @Volatile
    var error: String? = null

    @Synchronized
    fun begin() {
        phase = DOWNLOADING
        downloaded = 0
        total = 0
        error = null
    }

    @Synchronized
    fun finish(next: String, message: String? = null) {
        phase = next
        error = message
    }

    @Synchronized
    fun reset() {
        phase = IDLE
        downloaded = 0
        total = 0
        error = null
    }
}

/**
 * خدمة أمامية صغيرة بتنزّل نسخة التحديث.
 *
 * سبب وجودها: تنزيل الـAPK كان شغّال على ثريد جوه التطبيق، فأول ما المستخدم
 * يخرج من التطبيق أو يقفل الشاشة النظام ممكن يقتل العملية والتنزيل يضيع من
 * غير ما حد يعرف. هنا التنزيل بيكمّل في خدمة أمامية، والإشعار بيوري النسبة
 * زي أي تنزيل عادي، ولما يخلص بنسلّم الملف لـInstallGate زي الأول بالظبط.
 */
class UpdateDownloadService : Service() {

    companion object {
        private const val CHANNEL_ID = "safi_update"
        private const val NOTIFICATION_ID = 4712

        private const val ACTION_START = "safi.update.START"
        private const val ACTION_CANCEL = "safi.update.CANCEL"
        private const val EXTRA_URL = "url"

        private val cancelled = AtomicBoolean(false)

        /** آخر نسبة اتبعتت للإشعار، عشان مانعملش notify مع كل بلوك. */
        private var lastPercent = -1
        private var lastNotifyAt = 0L

        fun start(context: Context, url: String) {
            UpdateProgress.begin()
            cancelled.set(false)
            val intent = Intent(context, UpdateDownloadService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_URL, url)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                UpdateProgress.finish(UpdateProgress.FAILED, "النظام رفض يبدأ التنزيل في الخلفية.")
            }
        }

        fun cancel(context: Context) {
            cancelled.set(true)
            try {
                context.startService(
                    Intent(context, UpdateDownloadService::class.java).apply { action = ACTION_CANCEL }
                )
            } catch (t: Throwable) {
                // لو الخدمة مش شغالة أصلًا، مفيش حاجة تتلغي.
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "تحديث التطبيق",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "تقدّم تنزيل نسخة التحديث"
                setShowBadge(false)
            }
            try {
                getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
            } catch (t: Throwable) {
                // القناة موجودة من قبل.
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val url = intent.getStringExtra(EXTRA_URL)
                if (url.isNullOrBlank()) {
                    UpdateProgress.finish(UpdateProgress.FAILED, "مفيش رابط للنسخة.")
                    stopSelf()
                    return START_NOT_STICKY
                }
                // لازم startForeground فورًا بعد startForegroundService، وإلا
                // النظام بيرمي استثناء وبيقتل الخدمة.
                startForeground(NOTIFICATION_ID, build(0, 0, 0))
                Thread { download(url) }.start()
            }
            ACTION_CANCEL -> {
                cancelled.set(true)
                UpdateProgress.finish(UpdateProgress.FAILED, "اتلغى التنزيل.")
                finish()
            }
        }
        return START_NOT_STICKY
    }

    private fun download(url: String) {
        var target: File? = null
        try {
            val dir = File(cacheDir, "updates").apply { mkdirs() }
            target = File(dir, "safi-update.apk")
            val connection = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 20_000
                readTimeout = 60_000
                instanceFollowRedirects = true
                requestMethod = "GET"
            }
            val length = connection.contentLengthLong
            UpdateProgress.total = if (length > 0) length else 0
            connection.inputStream.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var done = 0L
                    while (true) {
                        if (cancelled.get()) throw IllegalStateException("اتلغى التنزيل.")
                        val read = input.read(buffer)
                        if (read <= 0) break
                        output.write(buffer, 0, read)
                        done += read
                        UpdateProgress.downloaded = done
                        notifyProgress(done, UpdateProgress.total)
                    }
                }
            }
            connection.disconnect()
            if (!target.exists() || target.length() < 1_000_000L) {
                throw IllegalStateException("الملف اللي نزل مش نسخة تطبيق صالحة.")
            }
            // نفس مسار التثبيت القديم بالظبط: InstallGate بيتعامل مع إذن
            // «تثبيت تطبيقات غير معروفة» ويكمّل أول ما المستخدم يرجع.
            val status = InstallGate.install(this, target.absolutePath)
            UpdateProgress.finish(
                if (status == "permission") UpdateProgress.PERMISSION else if (status == "installing") UpdateProgress.INSTALLING else UpdateProgress.FAILED,
                if (status == "failed") "مش قادر أفتح شاشة التثبيت." else null,
            )
        } catch (t: Throwable) {
            val name = t.javaClass.simpleName.ifBlank { t.javaClass.name }
            UpdateProgress.finish(UpdateProgress.FAILED, "$name: ${t.message ?: "بدون تفاصيل"}")
        }
        finish()
    }

    /** الإشعار بياخد تحديث كل ~٤٠٠ مللي أو كل نسبة جديدة، مش مع كل بلوك. */
    private fun notifyProgress(done: Long, total: Long) {
        val percent = if (total > 0) ((done * 100) / total).toInt().coerceIn(0, 100) else 0
        val now = System.currentTimeMillis()
        if (percent == lastPercent && now - lastNotifyAt < 400) return
        lastPercent = percent
        lastNotifyAt = now
        try {
            getSystemService(NotificationManager::class.java)?.notify(
                NOTIFICATION_ID,
                build(percent, done, total),
            )
        } catch (t: Throwable) {
            // الإشعار مش أساسي للتنزيل.
        }
    }

    private fun build(percent: Int, done: Long, total: Long): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val cancelIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, UpdateDownloadService::class.java).apply { action = ACTION_CANCEL },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val sizes = if (total > 0) " · ${megabytes(done)} من ${megabytes(total)}" else ""
        builder
            .setContentTitle("Safi — بيتنزّل التحديث")
            .setContentText("$percent%$sizes")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(100, percent, total <= 0)
        if (percent < 100) {
            @Suppress("DEPRECATION")
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "إلغاء",
                    cancelIntent,
                ).build()
            )
        }
        return builder.build()
    }

    private fun megabytes(bytes: Long): String {
        val mb = bytes / (1024.0 * 1024.0)
        return String.format("%.1f م.ب", mb)
    }

    private fun finish() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (t: Throwable) {
            // تجاهل
        }
        lastPercent = -1
        lastNotifyAt = 0L
        stopSelf()
    }
}
