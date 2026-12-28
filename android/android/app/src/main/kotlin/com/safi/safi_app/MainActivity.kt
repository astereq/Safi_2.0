package com.safi.safi_app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var shareChannel: MethodChannel? = null

    /// قناة صفحة الأدمن: التأكيد بيتعمل بقفل الشاشة نفسه، مش بكود جوه التطبيق.
    private var adminChannel: MethodChannel? = null
    private var pendingAdminResult: MethodChannel.Result? = null
    private val adminRequestCode = 4411

    /// مسار جاي مع فتح التطبيق (إشعار التحديث مثلًا) قبل ما Flutter يبقى جاهز.
    private var routeChannel: MethodChannel? = null

    /// نص مشترك وصل قبل ما Flutter يبقى جاهز (التطبيق كان مقفول).
    private var pendingSharedText: String? = null

    /// مسار فتح وصل قبل ما Flutter يبقى جاهز.
    private var pendingRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // أي انهيار غير ملتقط بيتكتب في ملف نصي، عشان يتبعت زي ما هو بدل
        // ما نخمّن سببه.
        CrashLog.install(applicationContext)
        // قناة سجل الانهيار: الواجهة بتقرا منه، وبتكتب فيه أخطاء Dart.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/crash",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "read" -> result.success(CrashLog.read(this))
                "write" -> {
                    val source = call.argument<String>("source") ?: "dart"
                    val text = call.argument<String>("text") ?: ""
                    CrashLog.write(this, "source: " + source + "\n" + text)
                    result.success(null)
                }
                "clear" -> {
                    CrashLog.clear(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // جسر التنزيل الوحيد: قناة أوامر وقناة أحداث للتقدّم.
        YtdlpPlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()
        // قناة تحديث التطبيق: تنزيل الـAPK في خدمة أمامية بتقدّم حقيقي.
        UpdatePlugin(this, flutterEngine.dartExecutor.binaryMessenger).register()

        // قناة حذف الملفات: حذف حقيقي من الميديا ستور مش إزالة من القائمة.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/files",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "delete" -> {
                    val path = call.argument<String>("path") ?: ""
                    result.success(MediaDeleter.delete(this, path))
                }
                else -> result.notImplemented()
            }
        }

        adminChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/admin",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "confirm" -> confirmAdmin(result)
                    else -> result.notImplemented()
                }
            }
        }

        shareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/share",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // النص اللي جه مع فتح التطبيق، مرة واحدة وبس.
                    "initialText" -> {
                        result.success(pendingSharedText)
                        pendingSharedText = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        pendingSharedText = sharedText(intent)

        // مسار الفتح: إشعار «فيه إصدار جديد» بيفتح التطبيق على صف التحديث.
        // نفس فكرة المشاركة: لو التطبيق كان مقفول بنحتفظ بالمسار لحد ما
        // الواجهة تسأل، ولو كان شغّال بنبعته على القناة على طول.
        routeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "safi/route",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialRoute" -> {
                        result.success(pendingRoute)
                        pendingRoute = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        pendingRoute = route(intent)

        // فحص التحديث الدوري في الخلفية: بيتجدول هنا عشان يبقى شغّال من أول
        // فتح، وبيتبعت كل مرة (نفس الرقم = تحديث للمهمة مش تكرار).
        UpdateCheckJob.schedule(this)
        UpdateNotifications.ensureChannel(this)
    }

    /// المستخدم رجع للتطبيق (مثلًا بعد ما سمح بتثبيت التطبيقات): لو فيه نسخة
    /// تحديث مستنية الإذن، التثبيت بيكمّل لوحده من غير ما يدوس تاني.
    override fun onResume() {
        super.onResume()
        InstallGate.resumeIfReady(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        deliverRoute(route(intent))
        val text = sharedText(intent)
        if (text != null) deliverSharedText(text)
    }

    private fun deliverRoute(route: String?) {
        if (route == null) return
        val channel = routeChannel
        if (channel == null) {
            pendingRoute = route
        } else {
            channel.invokeMethod("route", route)
        }
    }

    private fun deliverSharedText(text: String) {
        val channel = shareChannel
        if (channel == null) {
            pendingSharedText = text
        } else {
            channel.invokeMethod("shared", text)
        }
    }

    /// المسار اللي جه مع الـintent (لو فيه).
    private fun route(intent: Intent?): String? {
        return intent?.getStringExtra(UpdateNotifications.EXTRA_ROUTE)
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }

    /// بيطلب قفل الشاشة (PIN/بصمة/نمط) قبل ما صفحة الأدمن تفتح.
    ///
    /// الحماية هنا مش كود جوه التطبيق: أي حد بيفتح التطبيق على الجهاز ده
    /// لازم يعدّي قفل الشاشة الأول، وده اللي بيخلي الصفحة لصاحب الجهاز بس.
    private fun confirmAdmin(result: MethodChannel.Result) {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (keyguard == null || !keyguard.isDeviceSecure) {
            // مفيش قفل شاشة على الجهاز: مفيش حاجة نتأكد منها، والصفحة مابتفتحش.
            result.success(false)
            return
        }
        if (pendingAdminResult != null) {
            result.success(false)
            return
        }
        val intent = keyguard.createConfirmDeviceCredentialIntent(
            "\u0635\u0641\u062d\u0629 \u0627\u0644\u0623\u062f\u0645\u0646",
            "\u0623\u0643\u062f \u0625\u0646\u0643 \u0635\u0627\u062d\u0628 \u0627\u0644\u062c\u0647\u0627\u0632",
        )
        if (intent == null) {
            result.success(false)
            return
        }
        pendingAdminResult = result
        try {
            startActivityForResult(intent, adminRequestCode)
        } catch (t: Throwable) {
            pendingAdminResult = null
            result.success(false)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == adminRequestCode) {
            val result = pendingAdminResult
            pendingAdminResult = null
            result?.success(resultCode == Activity.RESULT_OK)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}
