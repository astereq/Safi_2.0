package com.safi.safi_app

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer

/// دمج الصورة مع الصوت في ملف mp4 من غير إعادة ترميز، بمكوّنات أندرويد نفسها.
///
/// ليه مش ffmpeg: المكتبة بتفك أرشيف على أندرويد ١٠+ مافيهوش ملف ffmpeg
/// تنفيذي خالص (usr/bin فاضي)، والملف الوحيد الموجود libffmpeg.so في مجلد
/// مكتبات التطبيق، ومش بيتشغّل كعملية عادية على كل الأجهزة. النتيجة إن الدمج
/// بـffmpeg بيفشل دايمًا على الجهاز ده.
///
/// MediaMuxer بياخد تراك الصورة وتراك الصوت من الملفين زي ما هما وينسخهم في
/// حاوية واحدة. مفيش فك ولا ترميز، فالوقت ثواني مش دقايق، والجودة زي ما هي.
object FastMediaMuxer {

    /// بيرجّع true لو الملف اتعمل وبقى فيه بيانات.
    fun muxMp4(video: File, audio: File, out: File): Boolean {
        if (!video.isFile || video.length() <= 0L) return false
        if (!audio.isFile || audio.length() <= 0L) return false
        if (out.exists()) out.delete()
        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var started = false
        try {
            videoExtractor.setDataSource(video.absolutePath)
            audioExtractor.setDataSource(audio.absolutePath)
            val videoTrack = firstTrack(videoExtractor, "video/")
            val audioTrack = firstTrack(audioExtractor, "audio/")
            if (videoTrack < 0 || audioTrack < 0) return false
            val videoFormat = videoExtractor.getTrackFormat(videoTrack)
            val audioFormat = audioExtractor.getTrackFormat(audioTrack)
            muxer = MediaMuxer(out.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outVideo = muxer.addTrack(videoFormat)
            val outAudio = muxer.addTrack(audioFormat)
            muxer.start()
            started = true
            copyTrack(videoExtractor, videoTrack, muxer, outVideo)
            copyTrack(audioExtractor, audioTrack, muxer, outAudio)
            muxer.stop()
            started = false
            muxer.release()
            muxer = null
            return out.isFile && out.length() > 0L
        } catch (t: Throwable) {
            return false
        } finally {
            if (started) {
                try {
                    muxer?.stop()
                } catch (t: Throwable) {
                    // لو وقف من غير بيانات بيرمي، وده مش مشكلة.
                }
            }
            try {
                muxer?.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            try {
                videoExtractor.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            try {
                audioExtractor.release()
            } catch (t: Throwable) {
                // خلاص.
            }
            if (!out.isFile || out.length() <= 0L) {
                try {
                    out.delete()
                } catch (t: Throwable) {
                    // خلاص.
                }
            }
        }
    }

    private fun firstTrack(extractor: MediaExtractor, prefix: String): Int {
        for (index in 0 until extractor.trackCount) {
            val mime = try {
                extractor.getTrackFormat(index).getString(MediaFormat.KEY_MIME)
            } catch (t: Throwable) {
                null
            }
            if (mime != null && mime.startsWith(prefix)) return index
        }
        return -1
    }

    private fun copyTrack(extractor: MediaExtractor, track: Int, muxer: MediaMuxer, outTrack: Int) {
        extractor.selectTrack(track)
        val format = extractor.getTrackFormat(track)
        val declared = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
            format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
        } else {
            0
        }
        val size = declared.coerceAtLeast(1024 * 1024)
        val buffer = ByteBuffer.allocateDirect(size)
        val info = MediaCodec.BufferInfo()
        while (true) {
            val read = extractor.readSampleData(buffer, 0)
            if (read < 0) break
            info.offset = 0
            info.size = read
            info.presentationTimeUs = extractor.sampleTime
            info.flags = if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
                MediaCodec.BUFFER_FLAG_KEY_FRAME
            } else {
                0
            }
            muxer.writeSampleData(outTrack, buffer, info)
            if (!extractor.advance()) break
        }
        extractor.unselectTrack(track)
    }
}
