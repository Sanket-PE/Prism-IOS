package com.prismmusic.prism_music

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.view.KeyEvent
import android.widget.RemoteViews
import java.io.File

class PrismAppWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_PLAY_PAUSE = "com.prismmusic.prism_music.ACTION_PLAY_PAUSE"
        const val ACTION_NEXT = "com.prismmusic.prism_music.ACTION_NEXT"
        const val ACTION_PREVIOUS = "com.prismmusic.prism_music.ACTION_PREVIOUS"

        private var lastTitle: String = "Prism Music"
        private var lastArtist: String = "No song playing"
        private var lastIsPlaying: Boolean = false
        private var lastArtworkBitmap: Bitmap? = null
        private const val PREFS_NAME = "prism_widget_prefs"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_IS_PLAYING = "is_playing"
        private const val KEY_ARTWORK_PATH = "artwork_path"

        private fun restoreStateIfNeeded(context: Context) {
            if (lastTitle == "Prism Music" && lastArtist == "No song playing" && lastArtworkBitmap == null) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                lastTitle = prefs.getString(KEY_TITLE, "Prism Music") ?: "Prism Music"
                lastArtist = prefs.getString(KEY_ARTIST, "No song playing") ?: "No song playing"
                lastIsPlaying = prefs.getBoolean(KEY_IS_PLAYING, false)
                val savedPath = prefs.getString(KEY_ARTWORK_PATH, null)
                if (!savedPath.isNullOrEmpty() && isAllowedArtworkPath(context, savedPath)) {
                    lastArtworkBitmap = decodeSampledBitmapFromFile(savedPath, 256, 256)
                }
            }
        }

        private fun isAllowedArtworkPath(context: Context, path: String): Boolean {
            return try {
                val target = File(path).canonicalFile
                val allowedRoots = listOfNotNull(
                    context.cacheDir?.canonicalFile,
                    context.filesDir?.canonicalFile,
                    context.getExternalFilesDir(null)?.canonicalFile,
                    context.externalCacheDir?.canonicalFile
                )
                allowedRoots.any { root ->
                    target.path.startsWith(root.path + File.separator)
                }
            } catch (_: Exception) {
                false
            }
        }

        fun updateWidget(
            context: Context,
            title: String,
            artist: String,
            isPlaying: Boolean,
            artworkPath: String? = null,
            artworkBytes: ByteArray? = null
        ) {
            lastTitle = title.ifEmpty { "Prism Music" }
            lastArtist = artist.ifEmpty { "No song playing" }
            lastIsPlaying = isPlaying
            var persistedPath: String? = null

            if (artworkBytes != null && artworkBytes.isNotEmpty()) {
                val old = lastArtworkBitmap
                lastArtworkBitmap = decodeSampledBitmapFromByteArray(artworkBytes, 256, 256)
                if (old != null && old !== lastArtworkBitmap) old.recycle()
            } else if (!artworkPath.isNullOrEmpty() && isAllowedArtworkPath(context, artworkPath)) {
                val file = File(artworkPath)
                val old = lastArtworkBitmap
                if (file.exists()) {
                    lastArtworkBitmap = decodeSampledBitmapFromFile(file.absolutePath, 256, 256)
                    persistedPath = file.absolutePath
                } else {
                    lastArtworkBitmap = null
                }
                if (old != null && old !== lastArtworkBitmap) old.recycle()
            } else if (title.isEmpty() || title == "Prism Music") {
                lastArtworkBitmap?.recycle()
                lastArtworkBitmap = null
            }

            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_TITLE, lastTitle)
                .putString(KEY_ARTIST, lastArtist)
                .putBoolean(KEY_IS_PLAYING, lastIsPlaying)
                .putString(KEY_ARTWORK_PATH, persistedPath)
                .apply()

            val appWidgetManager = AppWidgetManager.getInstance(context)
            val thisWidget = ComponentName(context, PrismAppWidgetProvider::class.java)
            val allWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)

            for (widgetId in allWidgetIds) {
                val views = buildRemoteViews(context, lastTitle, lastArtist, lastIsPlaying, lastArtworkBitmap)
                appWidgetManager.updateAppWidget(widgetId, views)
            }
        }

        private fun decodeSampledBitmapFromFile(path: String, reqWidth: Int, reqHeight: Int): Bitmap? {
            return try {
                val options = BitmapFactory.Options().apply {
                    inJustDecodeBounds = true
                }
                BitmapFactory.decodeFile(path, options)
                if (options.outWidth <= 0 || options.outHeight <= 0) return null
                options.inSampleSize = calculateInSampleSize(options, reqWidth, reqHeight)
                options.inJustDecodeBounds = false
                BitmapFactory.decodeFile(path, options)
            } catch (e: Exception) {
                null
            }
        }

        private fun decodeSampledBitmapFromByteArray(data: ByteArray, reqWidth: Int, reqHeight: Int): Bitmap? {
            return try {
                val options = BitmapFactory.Options().apply {
                    inJustDecodeBounds = true
                }
                BitmapFactory.decodeByteArray(data, 0, data.size, options)
                if (options.outWidth <= 0 || options.outHeight <= 0) return null
                options.inSampleSize = calculateInSampleSize(options, reqWidth, reqHeight)
                options.inJustDecodeBounds = false
                BitmapFactory.decodeByteArray(data, 0, data.size, options)
            } catch (e: Exception) {
                null
            }
        }

        private fun calculateInSampleSize(options: BitmapFactory.Options, reqWidth: Int, reqHeight: Int): Int {
            val (height: Int, width: Int) = options.outHeight to options.outWidth
            var inSampleSize = 1
            if (height > reqHeight || width > reqWidth) {
                val halfHeight: Int = height / 2
                val halfWidth: Int = width / 2
                while ((halfHeight / inSampleSize) >= reqHeight && (halfWidth / inSampleSize) >= reqWidth) {
                    inSampleSize *= 2
                }
            }
            return inSampleSize
        }

        private fun buildRemoteViews(
            context: Context,
            title: String,
            artist: String,
            isPlaying: Boolean,
            artworkBitmap: Bitmap?
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.prism_playback_widget)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)

            if (artworkBitmap != null) {
                views.setImageViewBitmap(R.id.widget_artwork, artworkBitmap)
            } else {
                views.setImageViewResource(R.id.widget_artwork, R.mipmap.ic_launcher)
            }

            val playPauseIcon = if (isPlaying) {
                android.R.drawable.ic_media_pause
            } else {
                android.R.drawable.ic_media_play
            }
            views.setImageViewResource(R.id.widget_btn_play_pause, playPauseIcon)

            // Open app on widget tap
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingLaunch = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_container, pendingLaunch)

            // Previous intent (routed to non-exported WidgetActionReceiver)
            val prevIntent = Intent(context, WidgetActionReceiver::class.java).apply {
                action = ACTION_PREVIOUS
                setPackage(context.packageName)
            }
            val pendingPrev = PendingIntent.getBroadcast(
                context,
                3,
                prevIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_previous, pendingPrev)

            // Play/Pause intent
            val playPauseIntent = Intent(context, WidgetActionReceiver::class.java).apply {
                action = ACTION_PLAY_PAUSE
                setPackage(context.packageName)
            }
            val pendingPlayPause = PendingIntent.getBroadcast(
                context,
                1,
                playPauseIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_play_pause, pendingPlayPause)

            // Next intent
            val nextIntent = Intent(context, WidgetActionReceiver::class.java).apply {
                action = ACTION_NEXT
                setPackage(context.packageName)
            }
            val pendingNext = PendingIntent.getBroadcast(
                context,
                2,
                nextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_btn_next, pendingNext)

            return views
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        restoreStateIfNeeded(context)
        for (widgetId in appWidgetIds) {
            val views = buildRemoteViews(context, lastTitle, lastArtist, lastIsPlaying, lastArtworkBitmap)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        // SEC-05: Playback button intents are routed exclusively to the non-exported
        // WidgetActionReceiver. Never accept ACTION_PREVIOUS / PLAY_PAUSE / NEXT on
        // this exported AppWidgetProvider.
        super.onReceive(context, intent)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        lastArtworkBitmap?.recycle()
        lastArtworkBitmap = null
    }
}
