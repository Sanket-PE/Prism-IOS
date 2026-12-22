package com.prismmusic.prism_music

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.PresetReverb
import com.prismmusic.prism_music.wear.WearOsBridge
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val CHANNEL = "com.prismmusic/audio_effects"
    private val DEEP_LINK_CHANNEL = "com.prismmusic/deep_link"
    private var bassBoost: BassBoost? = null
    private var reverbPreset: PresetReverb? = null
    private var equalizer: Equalizer? = null
    private var audioSessionId: Int = 0

    private var initialDeepLink: String? = null
    private var initialDeepLinkConsumed: Boolean = false
    private var deepLinkChannel: MethodChannel? = null
    private var audioEffectsChannel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null
    private var appInstallerChannel: MethodChannel? = null
    private var wearOsBridge: WearOsBridge? = null
    private var lastBandGainsDb: List<Double> = emptyList()
    private var trebleLevel: Double = 0.5

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        deepLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEEP_LINK_CHANNEL)
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                val link = if (initialDeepLinkConsumed) null else (initialDeepLink ?: extractLinkFromIntent(intent))
                initialDeepLink = null
                initialDeepLinkConsumed = true
                result.success(link)
            } else {
                result.notImplemented()
            }
        }

        if (!initialDeepLinkConsumed && initialDeepLink == null) {
            initialDeepLink = extractLinkFromIntent(intent)
        }

        audioEffectsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        audioEffectsChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialize" -> {
                        val newSessionId = call.argument<Int>("audioSessionId") ?: 0
                        if (newSessionId != 0 && newSessionId != audioSessionId) {
                            releaseEffects()
                            audioSessionId = newSessionId
                        } else if (newSessionId != 0) {
                            audioSessionId = newSessionId
                        }
                        val supported = if (audioSessionId != 0) {
                            try {
                                if (equalizer == null) {
                                    equalizer = Equalizer(1, audioSessionId)
                                }
                                equalizer?.numberOfBands?.toInt()?.let { it > 0 } ?: false
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "Audio effect probe failed: ${e.javaClass.simpleName}")
                                releaseEffects()
                                false
                            }
                        } else {
                            false
                        }
                        result.success(supported)
                    }
                    "setBassBoost" -> {
                        val level = call.argument<Double>("level") ?: 0.5
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setBassBoost(level, enabled)
                        result.success(null)
                    }
                    "setTreble" -> {
                        val level = call.argument<Double>("level") ?: 0.5
                        setTreble(level)
                        result.success(null)
                    }
                    "setBandGains" -> {
                        val gains = call.argument<List<Double>>("gains") ?: emptyList()
                        setBandGains(gains)
                        result.success(null)
                    }
                    "setReverb" -> {
                        val preset = call.argument<String>("preset") ?: "NONE"
                        setReverb(preset)
                        result.success(null)
                    }
                    "release" -> {
                        releaseEffects()
                        audioSessionId = 0
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.prismmusic/widget")
        widgetChannel?.setMethodCallHandler { call, result ->
                if (call.method == "updateWidget") {
                    val title = call.argument<String>("title") ?: "Prism Music"
                    val artist = call.argument<String>("artist") ?: ""
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val artworkPath = call.argument<String>("artworkPath")
                    val artworkBytes = call.argument<ByteArray>("artworkBytes")
                    PrismAppWidgetProvider.updateWidget(this, title, artist, isPlaying, artworkPath, artworkBytes)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }

        appInstallerChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.prismmusic/app_installer")
        appInstallerChannel?.setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrEmpty()) {
                        result.error("INVALID_PATH", "File path cannot be empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val updatesRoot = java.io.File(cacheDir, "app_updates").canonicalFile
                        val file = java.io.File(filePath).canonicalFile
                        val rootPrefix = updatesRoot.path + java.io.File.separator
                        if (!file.path.startsWith(rootPrefix) || !file.name.lowercase().endsWith(".apk")) {
                            result.error("INVALID_PATH", "APK path outside allowed updates directory", null)
                            return@setMethodCallHandler
                        }
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "APK file does not exist", null)
                            return@setMethodCallHandler
                        }
                        val verificationError = verifyUpdateApk(file)
                        if (verificationError != null) {
                            file.delete()
                            result.error("SIGNATURE_INVALID", verificationError, null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val settingsIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:${applicationContext.packageName}")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                            result.error(
                                "PERMISSION_REQUIRED",
                                "Allow Prism Music to install unknown apps in Settings, then tap Install again.",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        val contentUri = androidx.core.content.FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            file
                        )
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(contentUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(installIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_ERROR", e.localizedMessage, null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        wearOsBridge = WearOsBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    private fun setBassBoost(level: Double, enabled: Boolean) {
        try {
            if (!enabled) {
                bassBoost?.enabled = false
                bassBoost?.release()
                bassBoost = null
                return
            }

            if (bassBoost == null && audioSessionId != 0) {
                bassBoost = BassBoost(0, audioSessionId)
            }

            // Convert 0.0-1.0 range to 0-1000 range for Android BassBoost API
            val clamped = if (level.isFinite()) level.coerceIn(0.0, 1.0) else 0.0
            val strength = (clamped * 1000.0).toInt().toShort()
            bassBoost?.setStrength(strength)
            if (bassBoost?.enabled != true) {
                bassBoost?.enabled = true
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Audio effect error: ${e.javaClass.simpleName}")
        }
    }

    private fun setBandGains(gains: List<Double>) {
        if (gains.isEmpty()) return
        lastBandGainsDb = gains.map { if (it.isFinite()) it.coerceIn(-12.0, 12.0) else 0.0 }
        applyEqualizerBands()
    }

    /**
     * Treble shaping via the platform Equalizer effect: 0.5 is neutral
     * (0 dB), below 0.5 cuts and above 0.5 boosts the highest band as an
     * additive offset on top of the band gain curve so setBandGains never erases it.
     */
    private fun setTreble(level: Double) {
        trebleLevel = if (level.isFinite()) level.coerceIn(0.0, 1.0) else 0.5
        applyEqualizerBands()
    }

    private fun applyEqualizerBands() {
        try {
            if (equalizer == null && audioSessionId != 0) {
                equalizer = Equalizer(1, audioSessionId)
                equalizer?.enabled = true
            }
            val eq = equalizer ?: return
            val bands = eq.numberOfBands.toInt()
            if (bands <= 0) return

            val range = eq.bandLevelRange
            val uiCentersHz = doubleArrayOf(
                31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
            )
            val maxBands = minOf(lastBandGainsDb.size, uiCentersHz.size)
            val trebleSpanMb = minOf((range[1] - range[0]).toDouble(), 1200.0)
            val trebleOffsetMb = (trebleLevel - 0.5) * trebleSpanMb

            for (b in 0 until bands) {
                val bandFreqHz = (eq.getCenterFreq(b.toShort()) / 1000.0).coerceAtLeast(1.0)
                val logBand = kotlin.math.ln(bandFreqHz)
                var baseMb = 0.0
                if (maxBands > 0) {
                    var bestIdx = 0
                    var bestDist = kotlin.math.abs(logBand - kotlin.math.ln(uiCentersHz[0]))
                    for (i in 1 until maxBands) {
                        val dist = kotlin.math.abs(logBand - kotlin.math.ln(uiCentersHz[i]))
                        if (dist < bestDist) {
                            bestDist = dist
                            bestIdx = i
                        }
                    }
                    baseMb = lastBandGainsDb[bestIdx] * 100.0
                }
                val extraMb = if (b == bands - 1) trebleOffsetMb else 0.0
                val millibels = (baseMb + extraMb)
                    .coerceIn(range[0].toDouble(), range[1].toDouble())
                    .toInt()
                    .toShort()
                eq.setBandLevel(b.toShort(), millibels)
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Audio effect error: ${e.javaClass.simpleName}")
        }
    }

    private fun setReverb(preset: String) {
        try {
            if (preset == "NONE") {
                reverbPreset?.enabled = false
                reverbPreset?.release()
                reverbPreset = null
                return
            }

            if (reverbPreset == null && audioSessionId != 0) {
                reverbPreset = PresetReverb(1, audioSessionId)
            }

            val presetValue: Short = when (preset) {
                "SMALLROOM" -> PresetReverb.PRESET_SMALLROOM
                "MEDIUMROOM" -> PresetReverb.PRESET_MEDIUMROOM
                "LARGEROOM" -> PresetReverb.PRESET_LARGEROOM
                "MEDIUMHALL" -> PresetReverb.PRESET_MEDIUMHALL
                "LARGEHALL" -> PresetReverb.PRESET_LARGEHALL
                "PLATE" -> PresetReverb.PRESET_PLATE
                else -> PresetReverb.PRESET_NONE
            }

            reverbPreset?.enabled = false
            reverbPreset?.preset = presetValue
            reverbPreset?.enabled = true
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Audio effect error: ${e.javaClass.simpleName}")
        }
    }

    private fun releaseEffects() {
        try {
            bassBoost?.enabled = false
            bassBoost?.release()
            bassBoost = null

            reverbPreset?.enabled = false
            reverbPreset?.release()
            reverbPreset = null

            equalizer?.enabled = false
            equalizer?.release()
            equalizer = null
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Audio effect error: ${e.javaClass.simpleName}")
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractLinkFromIntent(intent)
        if (link != null) {
            deepLinkChannel?.invokeMethod("onDeepLink", link)
        }
    }

    private fun extractLinkFromIntent(intent: Intent?): String? {
        if (intent == null) return null
        val raw = when {
            intent.action == Intent.ACTION_VIEW -> intent.dataString
            intent.action == Intent.ACTION_SEND && intent.type == "text/plain" ->
                intent.getStringExtra(Intent.EXTRA_TEXT)
            else -> null
        } ?: return null
        return if (raw.length > 65536) null else raw
    }

    private fun getSigningCertDigests(pkgInfo: android.content.pm.PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pkgInfo.signingInfo ?: return emptySet()
            if (info.hasMultipleSigners()) {
                info.apkContentsSigners
            } else {
                val history = info.signingCertificateHistory
                if (history != null && history.isNotEmpty()) arrayOf(history.last()) else emptyArray()
            }
        } else {
            @Suppress("DEPRECATION")
            pkgInfo.signatures
        } ?: return emptySet()

        val md = java.security.MessageDigest.getInstance("SHA-256")
        return signatures.map { sig ->
            md.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
        }.toSet()
    }

    private fun getVersionCodeCompat(pkgInfo: android.content.pm.PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkgInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            pkgInfo.versionCode.toLong()
        }
    }

    private fun verifyUpdateApk(file: java.io.File): String? {
        val pm = packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            android.content.pm.PackageManager.GET_SIGNATURES
        }

        val archiveInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(
                file.absolutePath,
                android.content.pm.PackageManager.PackageInfoFlags.of(flags.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageArchiveInfo(file.absolutePath, flags)
        } ?: return "Invalid or corrupted APK archive"

        if (archiveInfo.packageName != applicationContext.packageName) {
            return "APK package name mismatch"
        }

        val installedInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(
                applicationContext.packageName,
                android.content.pm.PackageManager.PackageInfoFlags.of(flags.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(applicationContext.packageName, flags)
        }

        if (getVersionCodeCompat(archiveInfo) <= getVersionCodeCompat(installedInfo)) {
            return "Refusing APK downgrade or identical versionCode"
        }

        val installedCerts = getSigningCertDigests(installedInfo)
        val archiveCerts = getSigningCertDigests(archiveInfo)
        if (installedCerts.isEmpty() || archiveCerts.isEmpty() || !archiveCerts.all { it in installedCerts }) {
            return "APK signing certificate does not match installed app"
        }
        return null
    }

    override fun onDestroy() {
        deepLinkChannel?.setMethodCallHandler(null)
        audioEffectsChannel?.setMethodCallHandler(null)
        widgetChannel?.setMethodCallHandler(null)
        appInstallerChannel?.setMethodCallHandler(null)
        releaseEffects()
        wearOsBridge?.unregisterReceiver()
        super.onDestroy()
    }
}
