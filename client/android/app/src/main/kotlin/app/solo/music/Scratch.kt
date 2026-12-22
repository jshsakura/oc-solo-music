package app.solo.music

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.min
import kotlin.random.Random

/** 판을 손으로 돌릴 때의 소리입니다. 계산은 web/scratch-worklet.js 와 같습니다. */
class Scratch(messenger: BinaryMessenger) {
    private companion object {
        const val RATE = 22050
        const val CHUNK = RATE * 10
        const val OUT = 48000
        const val BLOCK = 240
    }

    private val chunks = ConcurrentHashMap<Int, ShortArray>()
    private val lock = Any()
    private var pos = 0.0
    private var aim = 0.0
    private var v = 0.0
    private var aimV = 0.0
    private var age = 0
    private var cruise = false
    private var on = false
    private var level = 0f
    private var pop = 0f
    private var low = 0f
    private var running = false

    init {
        MethodChannel(messenger, "solo/scratch").setMethodCallHandler { call, result ->
            when (call.method) {
                "chunk" -> {
                    val bytes = call.argument<ByteArray>("pcm")!!
                    val pcm = ShortArray(bytes.size / 2)
                    ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(pcm)
                    chunks[call.argument<Int>("n")!!] = pcm
                }
                "clear" -> chunks.clear()
                "end" -> synchronized(lock) { on = false }
                "tick" -> synchronized(lock) {
                    pop += .5f
                    if (!on) level = maxOf(level, .6f)
                    run()
                }
                "move" -> synchronized(lock) {
                    aim = call.argument<Double>("secs")!! * RATE
                    if (!on) {
                        pos = aim
                        v = 0.0
                    }
                    aimV = call.argument<Double>("speed")!!
                    cruise = call.argument<Boolean>("cruise")!!
                    age = 0
                    on = true
                    run()
                }
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
    }

    /** 소리가 필요할 때만 스레드를 띄우고, 다 잦아들면 스스로 끝납니다. */
    private fun run() {
        if (running) return
        running = true
        thread(name = "scratch", priority = Thread.MAX_PRIORITY) {
            val format = AudioFormat.Builder().setSampleRate(OUT)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build()
            val size = AudioTrack.getMinBufferSize(OUT, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build(),
                )
                .setAudioFormat(format).setBufferSizeInBytes(size)
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY).build()
            val block = ShortArray(BLOCK)
            try {
                track.play()
                while (fill(block)) if (track.write(block, 0, BLOCK) < 0) break
            } finally {
                synchronized(lock) { running = false }
                track.release()
            }
        }
    }

    private fun at(i: Int): Float {
        if (i < 0) return 0f
        val c = chunks[i / CHUNK] ?: return 0f
        return (c.getOrNull(i % CHUNK) ?: 0) / 32768f
    }

    /** 한 토막을 채웁니다. 더 낼 소리가 없으면 false 입니다. */
    private fun fill(out: ShortArray): Boolean = synchronized(lock) {
        val step = RATE.toDouble() / OUT
        val ease = 1 - exp(-1 / (OUT * .005))
        val fade = 1f / (OUT * .03f)
        for (i in out.indices) {
            if (!cruise && ++age > OUT * .05) aimV = 0.0
            aim += aimV * step
            val want = (aimV + (aim - pos) / RATE * 14).coerceIn(-10.0, 10.0)
            v += (want - v) * ease
            pos += v * step
            val whole = floor(pos).toInt()
            val f = (pos - whole).toFloat()
            val fast = abs(v).toFloat()
            val song = (at(whole) * (1 - f) + at(whole + 1) * f) * min(1f, fast * 3)
            val rub = min(1.6f, fast) * min(1f, abs(v - 1).toFloat() * 2)
            val hiss = Random.nextFloat() * 2 - 1
            low += (hiss - low) * .35f
            if (Random.nextFloat() < rub * 26 / OUT) pop += (Random.nextFloat() - .5f) * .7f
            pop *= .93f
            level += ((if (on) 1f else 0f) - level).coerceIn(-fade, fade)
            val y = (song * .95f + (hiss - low) * .045f * rub + pop * .5f) * level
            out[i] = (y.coerceIn(-1f, 1f) * 32767).toInt().toShort()
        }
        on || level > 0f
    }
}
