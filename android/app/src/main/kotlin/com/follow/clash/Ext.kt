package com.follow.clash

import android.app.Application
import android.content.Context.MODE_PRIVATE
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import androidx.core.graphics.drawable.toBitmap
import com.follow.clash.common.GlobalState
import com.follow.clash.models.SharedState
import com.google.gson.Gson
import com.google.gson.JsonParser
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

private val Application.flutterPreferences
    get() = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)

val Application.sharedState: SharedState
    get() = try {
        sharedStateFrom(flutterPreferences.getString("flutter.sharedState", null))
    } catch (_: Exception) {
        SharedState()
    }

internal fun sharedStateFrom(stored: String?): SharedState {
    val state = stored?.let(JsonParser::parseString)?.takeIf { it.isJsonObject }?.asJsonObject
        ?: return SharedState()
    val vpn = state.get("vpnOptions")?.takeIf { it.isJsonObject }?.asJsonObject
    if (vpn != null && !vpn.has("routes")) {
        val legacy = vpn.getAsJsonArray("routeAddress")?.takeIf { it.size() > 0 }
        vpn.add("routes", legacy ?: JsonParser.parseString("""["0.0.0.0/0","::/0"]"""))
    }
    return Gson().fromJson(state, SharedState::class.java)
}

val Application.usageRecording: Boolean
    get() = usageRecordingFrom(runCatching { flutterPreferences.getString("flutter.config", null) }.getOrNull())

internal fun usageRecordingFrom(config: String?): Boolean = runCatching {
    JsonParser.parseString(config).asJsonObject.getAsJsonObject("appSettingProps")?.get("trafficStatistics")?.asBoolean
}.getOrNull() ?: true

private var lastToast: Toast? = null

fun Application.showToast(text: String?) {
    if (text.isNullOrEmpty()) return
    Handler(Looper.getMainLooper()).post {
        lastToast?.cancel()
        lastToast = Toast.makeText(this, text, Toast.LENGTH_LONG).apply {
            show()
        }
    }
}

fun PackageManager.getPackageLabel(packageName: String): String? =
    runCatching { getPackageInfo(packageName, 0).applicationInfo?.loadLabel(this)?.toString() }.getOrNull()

// A directory per package, so a new version replaces only that package's icon
// file; `icons` holds the flat layout of earlier releases.
private val packageIconDir by lazy {
    val cacheDir = GlobalState.application.cacheDir
    File(cacheDir, "icons").deleteRecursively()
    File(cacheDir, "package_icons")
}

suspend fun PackageManager.getPackageIconPath(packageName: String): String =
    withContext(Dispatchers.IO) {
        val iconDir = packageIconDir.apply { mkdirs() }
        return@withContext try {
            val lastUpdateTime = getPackageInfo(packageName, 0).lastUpdateTime
            val packageDir = File(iconDir, packageName)
            val iconFile = File(packageDir, "$lastUpdateTime.webp")
            if (iconFile.exists()) {
                return@withContext iconFile.absolutePath
            }
            packageDir.deleteRecursively()
            packageDir.mkdirs()

            val icon = getApplicationIcon(packageName)
            saveDrawableToFile(icon, iconFile)
            iconFile.absolutePath
        } catch (_: Exception) {
            val defaultIconFile = File(iconDir, "default_icon.webp")
            if (!defaultIconFile.exists()) {
                saveDrawableToFile(defaultActivityIcon, defaultIconFile)
            }
            defaultIconFile.absolutePath
        }
    }

private suspend fun saveDrawableToFile(drawable: Drawable, file: File) {
    val bitmap = withContext(Dispatchers.Default) {
        drawable.toBitmap(width = 128, height = 128)
    }
    // Callers trust any file that exists, so only a complete one may take its name.
    val partial = File.createTempFile(file.name, ".tmp", file.parentFile)
    try {
        @Suppress("DEPRECATION")
        val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            Bitmap.CompressFormat.WEBP
        }
        val written = FileOutputStream(partial).use { fos ->
            bitmap.compress(format, 90, fos)
        }
        if (!written || !partial.renameTo(file)) {
            throw IOException("could not write ${file.name}")
        }
    } finally {
        partial.delete()
        if (!bitmap.isRecycled) bitmap.recycle()
    }
}

inline fun <reified T : FlutterPlugin> FlutterEngine.plugin(): T? {
    return plugins.get(T::class.java) as T?
}
