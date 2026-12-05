package kr.ac.handong.placehold

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.location.Location
import android.util.Log
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.CancellationTokenSource

/**
 * Google Play 서비스 지오펜싱 래퍼.
 *
 * - 지오펜스는 재부팅·앱 업데이트·위치 설정 끄기 시 사라지므로 [BootReceiver]에서 다시 등록한다.
 * - Android 8+ 백그라운드 제한 때문에 전환 알림은 보통 수십 초~몇 분 늦게 온다.
 *   그래서 앱을 열 때마다 [checkNow]로 현재 위치를 직접 확인해 보정한다.
 */
object GeofenceManager {
    private const val TAG = "GeofenceManager"

    private fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, GeofenceReceiver::class.java).setAction(GeofenceReceiver.ACTION)
        // 버전 분기: API 31+는 FLAG_MUTABLE 필수 (VersionPolicy 참고)
        return PendingIntent.getBroadcast(context, 0, intent, VersionPolicy.geofencePendingIntentFlags)
    }

    /** 저장된 장소로 지오펜스를 모두 다시 등록한다. 결과 설명 문자열을 콜백으로 돌려준다. */
    @SuppressLint("MissingPermission")
    fun registerAll(context: Context, done: (String) -> Unit = {}) {
        val app = context.applicationContext
        val perms = Permissions.status(app)
        if (perms["location"] == "denied") {
            done("위치 권한이 없어 지오펜스를 등록하지 않았어요"); return
        }
        val client = LocationServices.getGeofencingClient(app)
        val places = Store(app).places.filter { it.enabled }
        client.removeGeofences(pendingIntent(app)).addOnCompleteListener {
            if (places.isEmpty()) { done("등록할 장소가 없어요"); return@addOnCompleteListener }
            val fences = places.take(100).map { p ->
                Geofence.Builder()
                    .setRequestId(p.id)
                    .setCircularRegion(p.lat, p.lng, p.radius.toFloat())
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_ENTER or Geofence.GEOFENCE_TRANSITION_EXIT)
                    // 반응 지연 허용치. 작을수록 빠르지만 배터리를 더 쓴다.
                    .setNotificationResponsiveness(30_000)
                    .build()
            }
            val request = GeofencingRequest.Builder()
                .setInitialTrigger(
                    // EXIT도 함께: 재부팅 등으로 이탈을 놓쳤으면 다시 등록할 때 바로 정리된다
                    GeofencingRequest.INITIAL_TRIGGER_ENTER or GeofencingRequest.INITIAL_TRIGGER_EXIT
                )
                .addGeofences(fences)
                .build()
            try {
                client.addGeofences(request, pendingIntent(app))
                    .addOnSuccessListener { done("지오펜스 ${fences.size}개 등록됨") }
                    .addOnFailureListener { e ->
                        Log.w(TAG, "addGeofences failed", e)
                        // 대표적인 실패: 1000 = GEOFENCE_NOT_AVAILABLE
                        //  → 기기 위치 꺼짐, 백그라운드 위치 미허용, 또는 "Google 위치 정확도"가 꺼진 경우
                        //    (에뮬레이터는 기본으로 꺼져 있다). 이때도 앱을 열 때의 직접 위치 확인(checkNow)은 동작한다.
                        val code = (e as? com.google.android.gms.common.api.ApiException)?.statusCode
                        done(
                            if (code == 1000) "지오펜스 사용 불가(1000): 설정 → 위치 → 위치 서비스 → 'Google 위치 정확도'를 켜 주세요"
                            else "지오펜스 등록 실패: ${e.message}"
                        )
                    }
            } catch (e: SecurityException) {
                done("권한 부족으로 지오펜스 등록 실패")
            }
        }
    }

    /**
     * 기기가 마지막으로 알고 있던 위치를 바로 돌려준다 (GPS를 새로 켜지 않아 수십 ms 안에 끝난다).
     * 지도를 먼저 띄우는 용도이고, 정확한 위치는 [currentLocation]으로 이어서 받는다.
     */
    @SuppressLint("MissingPermission")
    fun lastLocation(context: Context, done: (Location?) -> Unit) {
        if (Permissions.status(context)["location"] == "denied") { done(null); return }
        try {
            LocationServices.getFusedLocationProviderClient(context.applicationContext).lastLocation
                .addOnSuccessListener { done(it) }
                .addOnFailureListener { done(null) }
        } catch (e: SecurityException) {
            done(null)
        }
    }

    /** 현재 위치를 한 번 받아 온다. GPS를 새로 잡아야 하면 몇 초 걸릴 수 있다. */
    @SuppressLint("MissingPermission")
    fun currentLocation(context: Context, done: (Location?) -> Unit) {
        if (Permissions.status(context)["location"] == "denied") { done(null); return }
        val client = LocationServices.getFusedLocationProviderClient(context.applicationContext)
        try {
            client.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, CancellationTokenSource().token)
                .addOnSuccessListener { loc ->
                    if (loc != null) done(loc)
                    else client.lastLocation.addOnSuccessListener { done(it) }.addOnFailureListener { done(null) }
                }
                .addOnFailureListener { done(null) }
        } catch (e: SecurityException) {
            done(null)
        }
    }

    /**
     * 현재 위치를 직접 확인해 활성 장소를 보정한다.
     * 테스트용으로 강제 진입한 상태(simulated)는 건드리지 않는다.
     */
    fun checkNow(context: Context, done: (Map<String, Any?>) -> Unit) {
        val app = context.applicationContext
        currentLocation(app) { loc ->
            val store = Store(app)
            if (loc == null) { done(mapOf("ok" to false)); return@currentLocation }
            fun where(p: Place): FocusRules.Where {
                val d = FloatArray(1)
                Location.distanceBetween(loc.latitude, loc.longitude, p.lat, p.lng, d)
                return FocusRules.where(d[0], loc.accuracy, p.radius)
            }
            val enabled = store.places.filter { it.enabled }
            val inside = enabled.firstOrNull { where(it) == FocusRules.Where.INSIDE }
            val active = enabled.firstOrNull { it.id == store.activePlaceId }
            if (!store.isSimulated) {
                when {
                    inside != null -> store.enterPlace(inside.id)
                    // 오차 때문에 애매하면 지금 장소에 그대로 있는 것으로 본다
                    active != null && where(active) == FocusRules.Where.UNSURE -> store.confirmInside()
                    store.activePlaceId != null -> store.exitPlace()
                }
            }
            Notifier.sync(app) // 앱을 열 때마다 알림 상태를 지금 상태에 맞춘다
            done(mapOf(
                "ok" to true,
                "lat" to loc.latitude,
                "lng" to loc.longitude,
                "accuracy" to loc.accuracy.toDouble(),
                "insidePlaceId" to inside?.id,
            ))
        }
    }
}
