package com.safi.safi_app

import android.os.Handler
import android.os.Looper
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.localization.ContentCountry
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.VideoStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

object NativeYoutubeExtractor {

    private const val USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

    private val worker = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var ready = false

    private class HttpDownloader : Downloader() {
        override fun execute(request: Request): Response {
            val connection = (URL(request.url()).openConnection() as HttpURLConnection).apply {
                requestMethod = request.httpMethod()
                connectTimeout = 20_000
                readTimeout = 25_000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", USER_AGENT)
            }
            for ((name, values) in request.headers()) {
                for (value in values) {
                    connection.addRequestProperty(name, value)
                }
            }
            val body = request.dataToSend()
            if (body != null && body.isNotEmpty()) {
                connection.doOutput = true
                connection.outputStream.use { it.write(body) }
            }
            val code = connection.responseCode
            val message = connection.responseMessage ?: ""
            val headers = HashMap<String, List<String>>()
            for ((name, values) in connection.headerFields) {
                if (name == null) continue
                headers[name] = values ?: emptyList()
            }
            val stream = if (code >= 400) connection.errorStream else connection.inputStream
            val text = try {
                stream?.bufferedReader()?.use { it.readText() } ?: ""
            } catch (t: Throwable) {
                ""
            }
            return Response(code, message, headers, text, connection.url.toString())
        }
    }

    private fun ensureInit() {
        if (ready) return
        synchronized(this) {
            if (ready) return
            NewPipe.init(
                HttpDownloader(),
                Localization("ar", "EG"),
                ContentCountry("EG"),
            )
            ready = true
        }
    }

    fun probe(url: String, callback: (Map<String, Any?>?, String?) -> Unit) {
        worker.execute {
            var payload: Map<String, Any?>? = null
            var failure: String? = null
            try {
                ensureInit()
                val info = StreamInfo.getInfo(ServiceList.YouTube, url)
                payload = toPayload(info)
            } catch (t: Throwable) {
                failure = t.javaClass.simpleName + ": " + (t.message ?: "").take(300)
            }
            mainHandler.post { callback(payload, failure) }
        }
    }

    private fun resolutionHeight(resolution: String?): Int {
        val text = resolution ?: return 0
        return text.substringBefore('p').trim().toIntOrNull() ?: 0
    }

    private fun suffixOf(format: MediaFormat?): String =
        format?.suffix?.lowercase() ?: ""

    private fun toPayload(info: StreamInfo): Map<String, Any?> {
        var bestAudio: AudioStream? = null
        for (audio in info.audioStreams) {
            if (audio.content.isNullOrBlank()) continue
            val isM4a = suffixOf(audio.format) == "m4a"
            val bestM4a = bestAudio != null && suffixOf(bestAudio.format) == "m4a"
            if (bestAudio == null ||
                (isM4a && !bestM4a) ||
                (isM4a == bestM4a && audio.averageBitrate > bestAudio.averageBitrate)
            ) {
                bestAudio = audio
            }
        }
        val audioUrl = bestAudio?.content

        val byHeight = LinkedHashMap<Int, VideoStream>()
        for (video in info.videoStreams) {
            if (video.content.isNullOrBlank()) continue
            val height = resolutionHeight(video.resolution)
            if (height <= 0) continue
            byHeight[height] = video
        }
        for (video in info.videoOnlyStreams) {
            if (video.content.isNullOrBlank()) continue
            val height = resolutionHeight(video.resolution)
            if (height <= 0) continue
            if (byHeight.containsKey(height)) continue
            byHeight[height] = video
        }

        val formats = mutableListOf<Map<String, Any?>>()
        for (height in byHeight.keys.sortedDescending().take(8)) {
            val video = byHeight[height] ?: continue
            val hasAudio = !video.isVideoOnly
            val codec = suffixOf(video.format)
            val parts = mutableListOf("${height}p")
            if (codec.isNotEmpty()) parts.add(codec)
            formats.add(
                mapOf(
                    "id" to height.toString(),
                    "label" to "${height}p",
                    "sub" to parts.joinToString(" · "),
                    "kind" to "video",
                    "height" to height,
                    "formatId" to height.toString(),
                    "hasAudio" to hasAudio,
                    "playUrl" to if (hasAudio) video.content else null,
                    "streamUrl" to video.content,
                    "audioUrl" to if (hasAudio) null else audioUrl,
                    "userAgent" to USER_AGENT,
                ),
            )
        }

        formats.add(
            mapOf(
                "id" to "m4a",
                "label" to "M4A",
                "sub" to "بدون تحويل",
                "kind" to "audio",
                "audioFormat" to "m4a",
                "audioQuality" to "0",
                "streamUrl" to audioUrl,
                "userAgent" to USER_AGENT,
            ),
        )
        for (pair in listOf("320", "192", "128")) {
            formats.add(
                mapOf(
                    "id" to "mp3-$pair",
                    "label" to "MP3 $pair",
                    "sub" to "تحويل",
                    "kind" to "audio",
                    "audioFormat" to "mp3",
                    "audioQuality" to pair,
                    "streamUrl" to audioUrl,
                    "userAgent" to USER_AGENT,
                ),
            )
        }

        return mapOf(
            "title" to info.name,
            "uploader" to info.uploaderName,
            "source" to "youtube",
            "durationSeconds" to info.duration,
            "thumbnailUrl" to (info.thumbnails.lastOrNull()?.url ?: ""),
            "formats" to formats,
            "limited" to false,
            "client" to "newpipe",
            "subtitles" to emptyList<Map<String, Any?>>(),
            "captionsChecked" to true,
        )
    }
}
