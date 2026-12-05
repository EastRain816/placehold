package kr.ac.handong.placehold

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * 장소 상태 알림 — 장소 안에 있는 동안만 떠 있는 고정 알림 하나.
 *
 *  - 장소에 들어가면: "OO에 도착했어요 · 앱 N개가 잠겼어요" (밀어서 지울 수 없음)
 *  - 장소를 벗어나면: 알림이 사라진다
 *  - 앱 아이콘 숫자(배지)는 표시하지 않는다
 *
 * 상태가 바뀌는 모든 곳(진입·이탈, 장소 수정·삭제, 알림 설정, 재부팅)은 [sync]만 부른다.
 * sync는 지금 상태를 보고 알림을 띄우거나 지우므로 몇 번을 불러도 결과가 같다.
 */
object Notifier {
    /** 숫자 표시를 끈 새 채널. Android는 만든 채널의 배지 설정을 앱에서 바꿀 수 없어서 새 ID로 만든다. */
    private const val CHANNEL_ID = "place_status"
    private const val OLD_CHANNEL_ID = "place_events"
    private const val NOTIFICATION_ID = 1001

    fun sync(context: Context) {
        val app = context.applicationContext
        FocusWidget.update(app) // 홈 화면 위젯도 같은 시점에 갱신
        val store = Store(app)
        val place = store.activePlace
        FocusCheckReceiver.sync(app, inside = place != null) // 장소 안에 있는 동안만 30분마다 확인
        val nm = NotificationManagerCompat.from(app)
        if (place == null || !store.notificationsEnabled || !canPost(app)) {
            nm.cancel(NOTIFICATION_ID)
            return
        }
        ensureChannel(app)

        val open = PendingIntent.getActivity(
            app, 0,
            Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            VersionPolicy.immutablePendingIntentFlags,
        )
        val builder = NotificationCompat.Builder(app, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_lock)
            .setContentTitle("${place.name}에 도착했어요")
            .setContentText("앱 ${place.apps.size}개가 잠겼어요")
            .setContentIntent(open)
            .setOngoing(true)        // 밀어서 지울 수 없음 (Android 13 이하)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)  // 내용만 바뀔 때는 소리·진동을 다시 내지 않는다
            .setShowWhen(false)
            .setNumber(0)
            .setBadgeIconType(NotificationCompat.BADGE_ICON_NONE)
            .setCategory(NotificationCompat.CATEGORY_STATUS)

        // 버전 분기: Android 14+는 고정 알림도 사용자가 밀어서 지울 수 있다(포그라운드 서비스 제외).
        // 지워지면 DismissReceiver가 받아서, 아직 장소 안이면 다시 띄운다.
        if (VersionPolicy.ongoingNotificationDismissible) {
            builder.setDeleteIntent(
                PendingIntent.getBroadcast(
                    app, 1,
                    Intent(app, NotificationDismissReceiver::class.java),
                    VersionPolicy.immutablePendingIntentFlags,
                )
            )
        }
        try {
            nm.notify(NOTIFICATION_ID, builder.build())
        } catch (_: SecurityException) {
        }
    }

    /** API 33+: 알림 권한 / 그 이하: 사용자가 앱 알림을 꺼 두지 않았는지 */
    private fun canPost(c: Context): Boolean {
        if (VersionPolicy.needsNotificationPermission &&
            ContextCompat.checkSelfPermission(c, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return NotificationManagerCompat.from(c).areNotificationsEnabled()
    }

    /** API 26+: 알림 채널 (숫자 배지 끔). 예전 채널과 그 채널에 남은 알림은 정리한다. */
    private fun ensureChannel(c: Context) {
        if (!VersionPolicy.needsNotificationChannel) return
        val nm = c.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "장소 상태", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "등록한 장소 안에 있는 동안 표시돼요"
                setShowBadge(false)
            }
        )
        if (nm.getNotificationChannel(OLD_CHANNEL_ID) != null) {
            nm.cancelAll()
            nm.deleteNotificationChannel(OLD_CHANNEL_ID)
        }
    }
}

/** Android 14+에서 사용자가 고정 알림을 밀어서 지웠을 때: 아직 장소 안이면 다시 띄운다 */
class NotificationDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Notifier.sync(context)
}
