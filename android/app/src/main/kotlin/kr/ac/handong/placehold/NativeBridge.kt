package kr.ac.handong.placehold

import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Flutter ↔ 네이티브 MethodChannel("placehold/native") 처리기. 두 액티비티가 함께 쓴다. */
class NativeBridge(private val activity: FlutterFragmentActivity, engine: FlutterEngine) :
    MethodChannel.MethodCallHandler {

    val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "placehold/native")
    private val main = Handler(Looper.getMainLooper())
    private val store get() = Store(activity)
    private var pendingPermission: MethodChannel.Result? = null

    init { channel.setMethodCallHandler(this) }

    private fun MethodChannel.Result.post(value: Any?) = main.post { success(value) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = activity.applicationContext
        when (call.method) {
            // ---- 기기 / 권한 ----
            "getDeviceInfo" -> result.success(VersionPolicy.describe())
            "getPermissions" -> result.success(Permissions.status(ctx))
            "requestLocation" -> { pendingPermission = result; Permissions.requestLocation(activity) }
            "requestBackground" -> {
                pendingPermission = result
                if (!Permissions.requestBackground(activity)) { pendingPermission = null; result.success(Permissions.status(ctx)) }
            }
            "requestNotifications" -> {
                if (VersionPolicy.needsNotificationPermission) {
                    pendingPermission = result; Permissions.requestNotifications(activity)
                } else {
                    Permissions.requestNotifications(activity); result.success(Permissions.status(ctx))
                }
            }
            "openAccessibilitySettings" -> { Permissions.openAccessibilitySettings(activity); result.success(null) }
            "openAppDetails" -> { Permissions.openAppDetails(activity); result.success(null) }
            "openLocationSettings" -> { Permissions.openLocationSettings(activity); result.success(null) }
            "requestBatteryUnrestricted" -> { Permissions.requestBatteryUnrestricted(activity); result.success(null) }

            // ---- 장소 ----
            "getPlaces" -> result.success(store.placesJson())
            "savePlaces" -> {
                store.setPlacesJson(call.arguments as String)
                GeofenceManager.registerAll(ctx) { msg -> result.post(msg) }
            }
            "registerGeofences" -> GeofenceManager.registerAll(ctx) { msg -> result.post(msg) }
            "checkNow" -> GeofenceManager.checkNow(ctx) { result.post(it) }
            "lastLocation" -> GeofenceManager.lastLocation(ctx) { loc ->
                result.post(loc?.let { mapOf("lat" to it.latitude, "lng" to it.longitude, "accuracy" to it.accuracy.toDouble()) })
            }
            "currentLocation" -> GeofenceManager.currentLocation(ctx) { loc ->
                result.post(loc?.let { mapOf("lat" to it.latitude, "lng" to it.longitude, "accuracy" to it.accuracy.toDouble()) })
            }
            "reverseGeocode" -> GeocoderHelper.reverse(ctx, call.argument<Double>("lat")!!, call.argument<Double>("lng")!!) {
                result.post(it)
            }
            "searchAddress" -> GeocoderHelper.search(ctx, call.arguments as String) { result.post(it) }

            // ---- 상태 ----
            "getStatus" -> result.success(store.statusMap())
            // [시작, 끝, 시작, 끝, ...] (밀리초)
            "getFocusSessions" -> result.success(
                store.focusSessions((call.arguments as Number).toLong()).flatMap { listOf(it.first, it.second) }
            )
            "pause" -> { store.pause(call.arguments as Int); result.success(store.statusMap()) }
            "resume" -> { store.resume(); result.success(store.statusMap()) }
            "setNotificationsEnabled" -> { store.notificationsEnabled = call.arguments as Boolean; result.success(null) }
            "setOnboardingDone" -> { store.onboardingDone = call.arguments as Boolean; result.success(null) }
            // 홈 화면에 위젯 놓기 (API 26+, 런처가 지원할 때만 true)
            "pinWidget" -> {
                val m = android.appwidget.AppWidgetManager.getInstance(ctx)
                val ok = android.os.Build.VERSION.SDK_INT >= 26 && m.isRequestPinAppWidgetSupported
                result.success(
                    ok && m.requestPinAppWidget(android.content.ComponentName(ctx, FocusWidget::class.java), null, null)
                )
            }
            "getDeviceId" -> result.success(store.deviceId)
            "kvGet" -> result.success(store.kvGet(call.arguments as String))
            "kvSet" -> { store.kvSet(call.argument<String>("key")!!, call.argument<String>("value")); result.success(null) }

            // ---- 앱 ----
            "getInstalledApps" -> Thread { result.post(AppsRepository.launchableApps(ctx)) }.start()
            "getAppIcon" -> result.success(AppsRepository.iconOf(ctx, call.arguments as String))
            "launchApp" -> result.success(AppsRepository.launch(ctx, call.arguments as String))
            "goHome" -> {
                activity.startActivity(
                    Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                result.success(null)
            }
            "finish" -> { activity.finish(); result.success(null) }
            "getBlockInfo" -> {
                val i = activity.intent
                result.success(mapOf(
                    "pkg" to i.getStringExtra(BlockActivity.EXTRA_PKG),
                    "label" to i.getStringExtra(BlockActivity.EXTRA_LABEL),
                ))
            }
            else -> result.notImplemented()
        }
    }

    /** 액티비티의 onRequestPermissionsResult에서 호출 */
    fun onPermissionResult() {
        val r = pendingPermission ?: return
        pendingPermission = null
        r.success(Permissions.status(activity))
        // 권한이 새로 생겼을 수 있으니 지오펜스를 다시 등록해 둔다
        GeofenceManager.registerAll(activity)
    }
}
