package kr.ac.handong.placehold

import android.app.PendingIntent
import android.os.Build

/**
 * 버전별로 동작이 갈라지는 지점을 한 곳에 모아 둔 객체.
 *
 * 앱 전체에서 `Build.VERSION.SDK_INT` 비교는 가능하면 이 파일에서만 하고,
 * 나머지 코드는 여기 있는 이름 붙은 플래그를 사용한다.
 *
 *  API 24~28 (Android 7~9)  : 백그라운드 위치 권한이 따로 없다. 정확한 위치만 받으면 된다.
 *  API 29    (Android 10)   : ACCESS_BACKGROUND_LOCATION 등장. 정확한 위치와 함께 한 번에 요청할 수 있다.
 *  API 30+   (Android 11+)  : 백그라운드 위치는 반드시 따로 요청하고, 시스템이 설정 화면으로 보낸다.
 *  API 31+   (Android 12+)  : 사용자가 "대략적 위치"만 줄 수 있다. PendingIntent 변경 가능 여부를 명시해야 한다.
 *  API 33+   (Android 13+)  : 알림 권한(POST_NOTIFICATIONS) 런타임 요청. Geocoder 비동기 API.
 *                            파일로 직접 설치한 앱은 접근성 서비스가 "제한된 설정"으로 막힌다.
 *  API 34+   (Android 14+)  : 고정 알림도 밀어서 지울 수 있다 → 지워지면 장소 안일 때 다시 띄운다.
 *  API 35+   (Android 15+)  : edge-to-edge 강제(Flutter 쪽에서 SafeArea로 처리).
 *                            "제한된 설정"이 적용되는 설치 경로가 더 넓어졌다.
 */
object VersionPolicy {
    val sdk: Int get() = Build.VERSION.SDK_INT

    /** 백그라운드 위치 권한이 별도 권한으로 존재하는가 (API 29+) */
    val hasSeparateBackgroundLocation: Boolean get() = sdk >= Build.VERSION_CODES.Q

    /** 백그라운드 위치를 정확한 위치와 같은 다이얼로그에서 받을 수 있는가 (API 29만 해당) */
    val canRequestBackgroundWithForeground: Boolean get() = sdk == Build.VERSION_CODES.Q

    /** 사용자가 대략적 위치만 허용할 수 있는가 (API 31+) */
    val userCanChooseApproximate: Boolean get() = sdk >= Build.VERSION_CODES.S

    /** 알림 권한을 런타임에 요청해야 하는가 (API 33+) */
    val needsNotificationPermission: Boolean get() = sdk >= Build.VERSION_CODES.TIRAMISU

    /** 접근성 서비스가 "제한된 설정"에 걸릴 수 있는가 (API 33+) */
    val accessibilityMayBeRestricted: Boolean get() = sdk >= Build.VERSION_CODES.TIRAMISU

    /** Geocoder 비동기 리스너 API 사용 가능 여부 (API 33+) */
    val hasAsyncGeocoder: Boolean get() = sdk >= Build.VERSION_CODES.TIRAMISU

    /** 고정(ongoing) 알림도 사용자가 밀어서 지울 수 있는가 (API 34+, 포그라운드 서비스 알림 제외) */
    val ongoingNotificationDismissible: Boolean get() = sdk >= 34

    /** 알림 채널 필요 여부 (API 26+) */
    val needsNotificationChannel: Boolean get() = sdk >= Build.VERSION_CODES.O

    /**
     * 지오펜스용 PendingIntent 플래그.
     * Play 서비스가 전환 정보를 Intent extra에 채워 넣어야 하므로 API 31+에서는 FLAG_MUTABLE이 필수다.
     * API 31 미만에는 FLAG_MUTABLE 상수가 없으므로 UPDATE_CURRENT만 쓴다.
     */
    val geofencePendingIntentFlags: Int
        get() = if (sdk >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

    /** 내용이 바뀌지 않는 일반 PendingIntent(알림 탭 등) 플래그 */
    val immutablePendingIntentFlags: Int
        get() = if (sdk >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

    /** Flutter 화면에 보여 줄 "이 기기에 적용되는 분기" 목록 */
    fun describe(): Map<String, Any> = mapOf(
        "sdkInt" to sdk,
        "release" to (Build.VERSION.RELEASE ?: ""),
        "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
        "manufacturer" to Build.MANUFACTURER.lowercase(),
        "hasSeparateBackgroundLocation" to hasSeparateBackgroundLocation,
        "canRequestBackgroundWithForeground" to canRequestBackgroundWithForeground,
        "userCanChooseApproximate" to userCanChooseApproximate,
        "needsNotificationPermission" to needsNotificationPermission,
        "accessibilityMayBeRestricted" to accessibilityMayBeRestricted,
        "hasAsyncGeocoder" to hasAsyncGeocoder,
        "ongoingNotificationDismissible" to ongoingNotificationDismissible,
    )
}
