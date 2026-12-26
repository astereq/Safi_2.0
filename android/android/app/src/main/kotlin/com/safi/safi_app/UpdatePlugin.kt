package com.safi.safi_app

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * قناة صغيرة لتنزيل نسخة التحديث.
 *
 * قناة مستقلة عن قناة التنزيل العادية (`safi/ytdlp`) بقصد: مسار تنزيل
 * يوتيوب والمحرك مالوش أي علاقة بتحديث التطبيق، وخلطهم كان بيخلي أي غلط هنا
 * يلمس هناك.
 */
class UpdatePlugin(private val context: Context, messenger: BinaryMessenger) {

    private val channel = MethodChannel(messenger, "safi/update")

    fun register() {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> start(call.argument<String>("url"), result)
                "state" -> result.success(state())
                "cancel" -> {
                    UpdateDownloadService.cancel(context)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(rawUrl: String?, result: MethodChannel.Result) {
        val url = try {
            UrlValidator.check(rawUrl)
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        if (!url.startsWith("https://")) {
            result.error("BAD_URL", "تحديث التطبيق لازم يكون من https.", null)
            return
        }
        UpdateDownloadService.start(context, url)
        result.success(true)
    }

    private fun state(): Map<String, Any?> {
        val total = UpdateProgress.total
        val done = UpdateProgress.downloaded
        val fraction = if (total > 0) (done.toDouble() / total.toDouble()).coerceIn(0.0, 1.0) else null
        return mapOf(
            "phase" to UpdateProgress.phase,
            "downloaded" to done,
            "total" to total,
            "fraction" to fraction,
            "error" to UpdateProgress.error,
        )
    }
}
