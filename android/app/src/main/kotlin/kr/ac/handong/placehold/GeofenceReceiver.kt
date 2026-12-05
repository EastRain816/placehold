package kr.ac.handong.placehold

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent

/** 지오펜스 진입/이탈 이벤트를 받아 저장소 상태를 바꾸고 알림을 띄운다. */
class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) {
            Log.w("GeofenceReceiver", "geofence error ${event.errorCode}")
            return
        }
        val store = Store(context)
        if (store.isSimulated) return // 테스트 모드 중에는 실제 위치 이벤트를 무시한다
        val ids = event.triggeringGeofences?.map { it.requestId } ?: return
        val places = store.places
        when (event.geofenceTransition) {
            Geofence.GEOFENCE_TRANSITION_ENTER -> {
                val place = places.firstOrNull { it.id in ids && it.enabled } ?: return
                store.enterPlace(place.id) // 도착 알림은 Store → Notifier.sync가 띄운다
            }
            Geofence.GEOFENCE_TRANSITION_EXIT -> {
                val active = store.activePlaceId ?: return
                if (active !in ids) return
                store.exitPlace(active) // 벗어나면 고정 알림이 사라진다
            }
        }
    }

    companion object {
        const val ACTION = "kr.ac.handong.placehold.GEOFENCE_EVENT"
    }
}

/** 재부팅·앱 업데이트 후 지오펜스를 다시 등록한다 (Play 서비스가 지오펜스를 지우기 때문). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (intent.action == Intent.ACTION_BOOT_COMPLETED) Store(context).onBoot()
                GeofenceManager.registerAll(context)
                Notifier.sync(context) // 재부팅·업데이트로 사라진 고정 알림 복구
            }
        }
    }
}
