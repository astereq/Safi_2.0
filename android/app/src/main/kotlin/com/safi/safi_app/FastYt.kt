package com.safi.safi_app

import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * مسار يوتيوب السريع: قراءة بيانات الفيديو مباشرة من واجهة InnerTube
 * (عميل ANDROID_VR) في جزء من الثانية، بدل تشغيل المحرك وانتظار yt-dlp.
 *
 * ده مسار إضافي مش بديل: أي شك أو نقص في الرد بيرجّع null، وYtdlpPlugin
 * بيكمّل على المحرك العادي زي الأول من غير ما المستخدم يحس بحاجة.
 */
object FastYt {

    private const val ENDPOINT =
        "https://www.youtube.com/youtubei/v1/player?key=AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w"
    private const val USER_AGENT =
        "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12; en_US)"
    private const val CONNECT_TIMEOUT_MS = 5_000
    private const val READ_TIMEOUT_MS = 5_000

    private val VIDEO_ID_REGEX = Regex("^[A-Za-z0-9_-]{11}$")
    private val CODECS_REGEX = Regex("codecs\\s*=\\s*\"([^\"]+)\"", RegexOption.IGNORE_CASE)
    private val PATH_PREFIXES = setOf("shorts", "embed", "live", "v")

    /**
     * بيرجّع JSON بنفس شكل `yt-dlp --dump-json` مع اسم العميل "innertube"،
     * أو null لو الرابط مش فيديو يوتيوب أو الرد مش مضمون. ما بيرميش استثناءات.
     */
    fun resolve(target: String): Pair<JSONObject, String>? {
        return try {
            val videoId = extractVideoId(target) ?: return null
            val response = fetchPlayer(videoId) ?: return null
            val normalized = buildDumpJson(videoId, response) ?: return null
            normalized to "innertube"
        } catch (_: Throwable) {
            null
        }
    }

    private fun extractVideoId(target: String): String? {
        val uri = Uri.parse(target.trim())
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "http" && scheme != "https") return null
        val host = uri.host?.lowercase()?.trimEnd('.') ?: return null
        val segments = uri.pathSegments ?: emptyList()

        val candidate = when {
            host == "youtu.be" || host == "www.youtu.be" ->
                if (segments.size == 1) segments[0] else null
            host == "youtube.com" || host.endsWith(".youtube.com") -> when {
                segments.size == 1 && segments[0] == "watch" -> uri.getQueryParameter("v")
                segments.size >= 2 && segments[0] in PATH_PREFIXES -> segments[1]
                else -> null
            }
            else -> null
        }?.trim() ?: return null

        return if (VIDEO_ID_REGEX.matches(candidate)) candidate else null
    }

    private fun fetchPlayer(videoId: String): JSONObject? {
        val client = JSONObject().apply {
            put("clientName", "ANDROID_VR")
            put("clientVersion", "1.60.19")
            put("androidSdkVersion", 32)
            put("osName", "Android")
            put("osVersion", "12")
            put("deviceMake", "Oculus")
            put("deviceModel", "Quest 3")
            put("hl", "en")
            put("gl", "US")
        }
        val bodyBytes = JSONObject().apply {
            put("context", JSONObject().put("client", client))
            put("videoId", videoId)
            put("contentCheckOk", true)
            put("racyCheckOk", true)
        }.toString().toByteArray(Charsets.UTF_8)

        val connection = (URL(ENDPOINT).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            instanceFollowRedirects = true
            doOutput = true
            setRequestProperty("Content-Type", "application/json; charset=utf-8")
            setRequestProperty("User-Agent", USER_AGENT)
        }
        return try {
            connection.outputStream.use { it.write(bodyBytes) }
            if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
            val text = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            if (text.isBlank()) return null
            JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }

    private fun buildDumpJson(videoId: String, response: JSONObject): JSONObject? {
        val playability = response.optJSONObject("playabilityStatus") ?: return null
        if (playability.optString("status") != "OK") return null

        val videoDetails = response.optJSONObject("videoDetails") ?: return null
        if (videoDetails.optBoolean("isLive", false)) return null
        val returnedId = videoDetails.optString("videoId").trim()
        if (returnedId.isNotEmpty() && returnedId != videoId) return null

        val streamingData = response.optJSONObject("streamingData") ?: return null
        val formats = JSONArray()
        appendFormats(streamingData.optJSONArray("formats"), formats)
        appendFormats(streamingData.optJSONArray("adaptiveFormats"), formats)
        if (formats.length() == 0) return null

        val duration = videoDetails.optString("lengthSeconds").trim().toDoubleOrNull()
            ?.takeIf { it.isFinite() && it >= 0.0 } ?: 0.0

        val out = JSONObject().apply {
            put("id", videoId)
            put("title", videoDetails.optString("title"))
            put("uploader", videoDetails.optString("author"))
            put("duration", duration)
            put("webpage_url", "https://www.youtube.com/watch?v=$videoId")
            put("extractor", "youtube")
            put("thumbnail", lastThumbnailUrl(videoDetails))
            put("formats", formats)
        }

        val captions = buildCaptions(response)
        if (captions != null && captions.length() > 0) {
            out.put("automatic_captions", captions)
        }
        return out
    }

    private fun lastThumbnailUrl(videoDetails: JSONObject): String {
        val list = videoDetails.optJSONObject("thumbnail")?.optJSONArray("thumbnails") ?: return ""
        for (index in list.length() - 1 downTo 0) {
            val url = list.optJSONObject(index)?.optString("url")?.trim().orEmpty()
            if (url.isNotEmpty()) return url
        }
        return ""
    }

    private fun appendFormats(source: JSONArray?, target: JSONArray) {
        if (source == null) return
        for (index in 0 until source.length()) {
            val raw = source.optJSONObject(index) ?: continue
            val url = raw.optString("url").trim()
            // الصيغ المشفّرة (signatureCipher) مافيهاش رابط مباشر، فبنعدّيها.
            if (url.isEmpty()) continue
            val formatId = raw.optString("itag").trim()
            if (formatId.isEmpty()) continue

            val mimeType = raw.optString("mimeType")
            val baseMime = mimeType.substringBefore(';').trim().lowercase()
            val isVideo = baseMime.startsWith("video/")
            val isAudio = baseMime.startsWith("audio/")
            if (!isVideo && !isAudio) continue

            val ext = when (baseMime) {
                "audio/mp4" -> "m4a"
                "audio/webm" -> "webm"
                "video/mp4" -> "mp4"
                "video/webm" -> "webm"
                else -> baseMime.substringAfter('/', "").ifEmpty { "mp4" }
            }

            val codecs = CODECS_REGEX.find(mimeType)?.groupValues?.getOrNull(1)
                ?.split(',')
                ?.map { it.trim() }
                ?.filter { it.isNotEmpty() }
                ?: emptyList()

            val vcodec: String
            val acodec: String
            if (isVideo) {
                vcodec = codecs.getOrNull(0) ?: ""
                acodec = if (codecs.size >= 2) codecs[1] else "none"
            } else {
                vcodec = "none"
                acodec = codecs.getOrNull(0) ?: ""
            }

            val bitrate = raw.optLong("bitrate", 0L)
            val tbr = if (bitrate > 0L) bitrate / 1000.0 else 0.0

            val entry = JSONObject().apply {
                put("format_id", formatId)
                put("url", url)
                put("ext", ext)
                put("vcodec", vcodec)
                put("acodec", acodec)
                put("height", raw.optInt("height", 0))
                put("width", raw.optInt("width", 0))
                put("fps", raw.optInt("fps", 0))
                put("tbr", tbr)
            }

            val contentLength = raw.optString("contentLength").trim().toLongOrNull()
                ?: raw.optLong("contentLength", -1L)
            if (contentLength > 0L) {
                entry.put("filesize", contentLength)
            }
            target.put(entry)
        }
    }

    private fun buildCaptions(response: JSONObject): JSONObject? {
        val tracks = response.optJSONObject("captions")
            ?.optJSONObject("playerCaptionsTracklistRenderer")
            ?.optJSONArray("captionTracks")
            ?: return null
        val captions = JSONObject()
        for (index in 0 until tracks.length()) {
            val track = tracks.optJSONObject(index) ?: continue
            val lang = track.optString("languageCode").trim()
            val baseUrl = track.optString("baseUrl").trim()
            if (lang.isEmpty() || baseUrl.isEmpty()) continue

            val vttUrl = if (baseUrl.contains("fmt=")) {
                baseUrl
            } else {
                val separator = if (baseUrl.contains('?')) "&" else "?"
                "$baseUrl${separator}fmt=vtt"
            }
            val nameObj = track.optJSONObject("name")
            val name = nameObj?.optString("simpleText")?.trim().orEmpty()
                .ifEmpty {
                    nameObj?.optJSONArray("runs")?.optJSONObject(0)?.optString("text")?.trim().orEmpty()
                }
                .ifEmpty { lang }

            val entry = JSONObject().apply {
                put("url", vttUrl)
                put("ext", "vtt")
                put("name", name)
            }
            val list = captions.optJSONArray(lang) ?: JSONArray().also { captions.put(lang, it) }
            list.put(entry)
        }
        return if (captions.length() > 0) captions else null
    }
}
