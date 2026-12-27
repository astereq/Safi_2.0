package com.safi.safi_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * فحص التحديث في الخلفية.
 *
 * الفحص اللي في الواجهة بيشتغل والتطبيق مفتوح بس، فالإشعار ماكانش هييجي
 * أبدًا والتطبيق مقفول. هنا JobScheduler بيفحص كل ٦ ساعات من غير أي مكتبة
 * جديدة، وبيكمّل بعد إعادة تشغيل الجهاز (setPersisted + مستقبل الإقلاع).
 *
 * كل ٦ ساعات اختيار مقصود: أقل مدة مسموحة في أندرويد ١٥ دقيقة، وسقف GitHub
 * للطلبات من غير توكن ٦٠ في الساعة، فإحنا بعيد عن السقف بمسافة كبيرة.
 */
class UpdateCheckJob : JobService() {

    override fun onStartJob(params: JobParameters?): Boolean {
        Thread {
            try {
                check(this)
            } catch (t: Throwable) {
                // فحص فاشل مالوش لازمة يزعج حد.
            }
            jobFinished(params, false)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = false

    companion object {
        private const val JOB_ID = 7411
        private const val INTERVAL_MS = 6L * 60L * 60L * 1000L
        private const val RELEASES =
            "https://api.github.com/repos/gamalnasserr7-lang/Safi/releases/latest"
        private const val PREFS = "safi_updates"
        private const val KEY_NOTIFIED = "notified_version"

        private val versionPattern = Regex("versionCode:\\s*(\\d+)")

        /** بيتنادى عند كل فتح للتطبيق: إعادة الجدولة بنفس الرقم بتحدّث المهمة مش بتكرّرها. */
        fun schedule(context: Context) {
            try {
                val job = JobInfo.Builder(JOB_ID, ComponentName(context, UpdateCheckJob::class.java))
                    .setPeriodic(INTERVAL_MS)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build()
                val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
                scheduler.schedule(job)
            } catch (t: Throwable) {
                // بعض الأجهزة بترفض setPersisted: الفحص في الواجهة بيفضل شغّال.
            }
        }

        /** فحص واحد: بيقارن رقم الإصدار اللي في صفحة الإصدارات بالمثبّت. */
        fun check(context: Context) {
            if (!UpdateNotifications.canPost(context)) return
            val remote = versionCodeIn(fetch()) ?: return
            val current = installedVersionCode(context)
            if (remote <= current) {
                UpdateNotifications.clear(context)
                return
            }
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            // إشعار واحد لكل إصدار: الفحص بيلف كل ٦ ساعات، ومش عايزين إشعار
            // جديد كل مرة لنفس النسخة.
            if (prefs.getInt(KEY_NOTIFIED, 0) == remote) return
            prefs.edit().putInt(KEY_NOTIFIED, remote).apply()
            UpdateNotifications.showAvailable(context, remote)
        }

        private fun fetch(): String? {
            var connection: HttpURLConnection? = null
            return try {
                connection = (URL(RELEASES).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 15_000
                    readTimeout = 20_000
                    setRequestProperty("Accept", "application/vnd.github+json")
                    setRequestProperty("User-Agent", "Safi-Android")
                }
                if (connection.responseCode != 200) return null
                connection.inputStream.bufferedReader().use { it.readText() }
            } catch (t: Throwable) {
                null
            } finally {
                try {
                    connection?.disconnect()
                } catch (ignored: Throwable) {
                    // مفيش اتصال أصلًا.
                }
            }
        }

        private fun versionCodeIn(raw: String?): Int? {
            if (raw.isNullOrBlank()) return null
            return try {
                val body = JSONObject(raw).optString("body", "")
                versionPattern.find(body)?.groupValues?.get(1)?.toIntOrNull()
            } catch (t: Throwable) {
                null
            }
        }

        private fun installedVersionCode(context: Context): Int {
            return try {
                val info = context.packageManager.getPackageInfo(context.packageName, 0)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    info.longVersionCode.toInt()
                } else {
                    @Suppress("DEPRECATION")
                    info.versionCode
                }
            } catch (t: Throwable) {
                0
            }
        }
    }
}

/** بعد إعادة تشغيل الجهاز المهمة بتضيع، فبنجدولها تاني. */
class UpdateBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null) return
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        UpdateCheckJob.schedule(context)
    }
}
