package kr.ac.handong.placehold

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 장소 안에 있는 동안 약 30분마다 현재 위치로 "아직 안에 있는지" 확인한다.
 * 확인되면 집중 시간이 이어지고(FocusRules), 확실히 밖이면 이탈 처리한다.
 * 정확한 알람이 아니라서 화면이 꺼진 절전 상태에서는 시스템이 몰아서 늦게 실행할 수 있다.
 */
class FocusCheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val finished = AtomicBoolean(false)
        val finish = { if (finished.compareAndSet(false, true)) pending.finish() }
        Handler(Looper.getMainLooper()).postDelayed(finish, 25_000) // 위치를 못 받아도 오래 붙잡지 않는다
        GeofenceManager.checkNow(context) { finish() }
    }

    companion object {
        private fun intent(c: Context, flags: Int) = PendingIntent.getBroadcast(
            c, 3, Intent(c, FocusCheckReceiver::class.java), VersionPolicy.immutablePendingIntentFlags or flags,
        )

        /** 장소 안이면 주기 확인을 켜고, 밖이면 끈다. 이미 켜져 있으면 일정을 다시 잡지 않는다. */
        fun sync(context: Context, inside: Boolean) {
            val app = context.applicationContext
            val am = app.getSystemService(AlarmManager::class.java) ?: return
            val existing = intent(app, PendingIntent.FLAG_NO_CREATE)
            if (!inside) {
                existing?.let { am.cancel(it); it.cancel() }
                return
            }
            if (existing != null) return
            am.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_HALF_HOUR,
                AlarmManager.INTERVAL_HALF_HOUR,
                intent(app, 0),
            )
        }
    }
}
