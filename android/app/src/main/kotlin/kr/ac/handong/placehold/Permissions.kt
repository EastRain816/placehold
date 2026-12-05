package kr.ac.handong.placehold

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.widget.Toast
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * 권한 상태 조회와 요청. 버전별 분기가 가장 많이 몰리는 곳이다.
 *
 * 위치 권한 흐름:
 *   API 24~28 : [FINE, COARSE]만 요청 → 허용되면 백그라운드에서도 동작
 *   API 29    : [FINE, COARSE, BACKGROUND]를 한 번에 요청 → 다이얼로그에 "항상 허용"이 바로 나온다
 *   API 30+   : 1단계 [FINE, COARSE] → 2단계 [BACKGROUND] 따로 요청 (시스템이 설정 화면으로 이동)
 *   API 31+   : 사용자가 "대략적 위치"만 줄 수 있다 → status에서 approximate로 구분해 다시 요청하게 한다
 */
object Permissions {
    const val REQ_LOCATION = 1001
    const val REQ_BACKGROUND = 1002
    const val REQ_NOTIFICATION = 1003

    private fun granted(c: Context, p: String) =
        ContextCompat.checkSelfPermission(c, p) == PackageManager.PERMISSION_GRANTED

    fun status(c: Context): Map<String, Any> {
        val fine = granted(c, Manifest.permission.ACCESS_FINE_LOCATION)
        val coarse = granted(c, Manifest.permission.ACCESS_COARSE_LOCATION)
        val background = if (VersionPolicy.hasSeparateBackgroundLocation) {
            granted(c, Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        } else {
            fine || coarse // API 28 이하: 포그라운드 위치 권한이 곧 백그라운드 권한
        }
        val location = when {
            !fine && !coarse -> "denied"
            !fine && coarse -> "approximate" // API 31+에서만 발생
            !background -> "foreground"
            else -> "always"
        }

        val notifications = when {
            VersionPolicy.needsNotificationPermission ->
                if (granted(c, Manifest.permission.POST_NOTIFICATIONS)) "granted" else "denied"
            // API 32 이하: 권한은 자동 허용. 사용자가 시스템 설정에서 끈 경우만 구분한다
            NotificationManagerCompat.from(c).areNotificationsEnabled() -> "granted"
            else -> "blocked"
        }

        val pm = c.getSystemService(Context.POWER_SERVICE) as PowerManager
        return mapOf(
            "location" to location,
            "backgroundGranted" to background,
            "locationServicesOn" to isLocationServicesOn(c),
            "notifications" to notifications,
            "accessibility" to isAccessibilityEnabled(c),
            "batteryUnrestricted" to pm.isIgnoringBatteryOptimizations(c.packageName),
        )
    }

    private fun isLocationServicesOn(c: Context): Boolean {
        val lm = c.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        // 버전 분기: isLocationEnabled()는 API 28+
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            lm.isLocationEnabled
        } else {
            @Suppress("DEPRECATION")
            Settings.Secure.getInt(c.contentResolver, Settings.Secure.LOCATION_MODE, 0) !=
                Settings.Secure.LOCATION_MODE_OFF
        }
    }

    fun isAccessibilityEnabled(c: Context): Boolean {
        val expected = ComponentName(c, BlockAccessibilityService::class.java)
        val enabled = Settings.Secure.getString(
            c.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == expected }
    }

    // ---------------- 요청 ----------------

    /** 1단계: 포그라운드(정확한) 위치. API 29에서는 백그라운드까지 한 번에 요청한다. */
    fun requestLocation(a: Activity) {
        val perms = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
        if (VersionPolicy.canRequestBackgroundWithForeground) {
            perms += Manifest.permission.ACCESS_BACKGROUND_LOCATION
        }
        ActivityCompat.requestPermissions(a, perms.toTypedArray(), REQ_LOCATION)
    }

    /**
     * 2단계: 백그라운드 위치 (API 29+).
     * API 30+에서는 다이얼로그 대신 시스템 설정 화면이 열린다.
     * 이미 두 번 거부했다면 시스템이 아무것도 띄우지 않으므로 false를 돌려 앱 설정 화면으로 안내한다.
     */
    fun requestBackground(a: Activity): Boolean {
        if (!VersionPolicy.hasSeparateBackgroundLocation) return false
        ActivityCompat.requestPermissions(
            a, arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION), REQ_BACKGROUND
        )
        return true
    }

    /** API 33+ 알림 권한. 그 이하는 앱 알림 설정 화면을 연다. */
    fun requestNotifications(a: Activity) {
        if (VersionPolicy.needsNotificationPermission) {
            ActivityCompat.requestPermissions(
                a, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATION
            )
        } else {
            openNotificationSettings(a)
        }
    }

    private fun openNotificationSettings(a: Activity) {
        val i = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, a.packageName)
        } else {
            appDetailsIntent(a)
        }
        a.startActivity(i)
    }

    /**
     * 접근성 설정 열기 — 사용자가 헤매지 않도록 가능한 한 "PlaceHold 앱 잠금" 바로 앞까지 데려간다.
     *
     *  1) 이 앱의 접근성 상세 화면(켜기 스위치가 있는 화면)으로 바로 이동. 지원하지 않는 기기면 예외가 난다.
     *  2) 안 되면 접근성 목록을 열고, 지원하는 설정 앱에서는 우리 항목을 강조 표시한다.
     *
     * 설정은 새 태스크로 연다. 그래야 서비스가 켜졌을 때 앱 태스크만 앞으로 가져와 자동으로 돌아올 수 있다
     * (BlockAccessibilityService.onServiceConnected 참고).
     */
    fun openAccessibilitySettings(a: Activity) {
        Store(a).awaitingAccessibility = true
        val component = ComponentName(a, BlockAccessibilityService::class.java).flattenToString()
        val opened = try {
            a.startActivity(
                Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS")
                    .putExtra(Intent.EXTRA_COMPONENT_NAME, component)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (_: Exception) {
            false
        }
        if (!opened) {
            val highlight = Bundle().apply { putString(":settings:fragment_args_key", component) }
            a.startActivity(
                Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    .putExtra(":settings:fragment_args_key", component)
                    .putExtra(":settings:show_fragment_args", highlight)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
        Toast.makeText(
            a,
            if (opened) "'PlaceHold 앱 잠금'을 켜 주세요. 켜면 자동으로 돌아와요"
            else "'PlaceHold 앱 잠금'을 찾아 켜 주세요. 켜면 자동으로 돌아와요",
            Toast.LENGTH_LONG,
        ).show()
    }

    /** "제한된 설정 허용"(API 33+)과 거부된 권한 재설정은 앱 정보 화면에서 한다 */
    fun openAppDetails(a: Activity) = a.startActivity(appDetailsIntent(a))

    private fun appDetailsIntent(c: Context) =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", c.packageName, null))

    fun openLocationSettings(a: Activity) =
        a.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))

    @android.annotation.SuppressLint("BatteryLife")
    fun requestBatteryUnrestricted(a: Activity) {
        try {
            a.startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${a.packageName}"))
            )
        } catch (_: Exception) {
            a.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }
}
