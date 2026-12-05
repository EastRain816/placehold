package kr.ac.handong.placehold

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Build
import java.io.ByteArrayOutputStream

/**
 * 설치된 앱 목록.
 *
 * 패키지 가시성(API 30+): 다른 앱 목록은 기본적으로 보이지 않는다.
 * QUERY_ALL_PACKAGES 대신 AndroidManifest의 <queries>에 "런처 아이콘이 있는 앱"만 선언해 두었다.
 * API 29 이하에서는 <queries>가 무시되고 원래부터 모든 앱이 보인다.
 */
object AppsRepository {
    private fun launcherIntent() = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)

    private fun queryLaunchers(pm: PackageManager): List<ResolveInfo> =
        // 버전 분기: API 33+는 flags를 ResolveInfoFlags로 넘기는 새 오버로드를 쓴다
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(launcherIntent(), PackageManager.ResolveInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(launcherIntent(), 0)
        }

    fun launchableApps(c: Context): List<Map<String, Any>> {
        val pm = c.packageManager
        return queryLaunchers(pm)
            .filter { it.activityInfo.packageName != c.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map {
                mapOf(
                    "pkg" to it.activityInfo.packageName,
                    "label" to it.loadLabel(pm).toString(),
                    "icon" to toPng(it.loadIcon(pm), 96),
                )
            }
            .sortedBy { it["label"] as String }
    }

    fun iconOf(c: Context, pkg: String): ByteArray? = try {
        toPng(c.packageManager.getApplicationIcon(pkg), 144)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    fun launch(c: Context, pkg: String): Boolean {
        val i = c.packageManager.getLaunchIntentForPackage(pkg) ?: return false
        c.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }

    private fun toPng(d: Drawable, size: Int): ByteArray {
        // Adaptive icon(API 26+) 등 BitmapDrawable이 아닌 경우도 있으므로 항상 캔버스에 그린다
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        d.setBounds(0, 0, size, size)
        d.draw(canvas)
        return ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    }
}
