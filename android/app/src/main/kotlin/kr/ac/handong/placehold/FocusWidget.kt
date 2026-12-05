package kr.ac.handong.placehold

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * 홈 화면 위젯: 오늘 집중 시간 + 최근 5주 잔디.
 *
 * 앱이 꺼져 있어도 그려야 해서 Flutter 없이 Store(SQLite)를 직접 읽는다.
 * 갱신 시점: 장소 진입·이탈 등 상태 변화(Notifier.sync), 앱에서 나갈 때, 그리고 30분마다.
 * 색 단계와 "폰·계정 중 긴 쪽" 규칙은 lib/focus_stats.dart와 같아야 한다.
 */
class FocusWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = update(context)

    companion object {
        private const val WEEKS = 5
        private val LEVELS = longArrayOf(0xFFF1F3F6, 0xFFD3DDFB, 0xFFA3B8F6, 0xFF6A8AF0, 0xFF2F5BEA, 0xFF17307F)

        fun update(context: Context) {
            val app = context.applicationContext
            val manager = AppWidgetManager.getInstance(app) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(app, FocusWidget::class.java))
            if (ids.isEmpty()) return
            val store = Store(app)
            val today = midnight(Calendar.getInstance())
            val first = (today.clone() as Calendar).apply {
                add(Calendar.DATE, -(get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY) - 7 * (WEEKS - 1))
            }
            val seconds = days(store, first, today)
            val minutes = seconds.last() / 60
            val views = RemoteViews(app.packageName, R.layout.focus_widget).apply {
                setTextViewText(R.id.widget_time, if (minutes < 60) "${minutes}분" else "${minutes / 60}시간 ${minutes % 60}분")
                val place = store.activePlace
                setTextViewText(R.id.widget_place, when {
                    place == null -> "등록한 장소 밖"
                    store.isPaused -> "${place.name} · 일시 해제"
                    else -> place.name
                })
                setImageViewBitmap(R.id.widget_grid, grid(seconds))
                setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(
                    app, 2, Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    VersionPolicy.immutablePendingIntentFlags,
                ))
            }
            manager.updateAppWidget(ids, views)
        }

        private fun midnight(c: Calendar) = c.apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }

        /** [first]부터 [today]까지 날짜별 집중 시간(초) */
        private fun days(store: Store, first: Calendar, today: Calendar): List<Long> {
            val signedIn = store.kvGet("account_mode") == "signedIn"
            val since = if (signedIn) store.kvGet("records_since")?.toLongOrNull() ?: 0L else 0L
            val cloud = JSONObject((if (signedIn) store.kvGet("cloud_days") else null) ?: "{}")
            val sessions = store.focusSessions(maxOf(first.timeInMillis, since))
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val out = mutableListOf<Long>()
            val day = first.clone() as Calendar
            while (!day.after(today)) {
                val start = maxOf(day.timeInMillis, since)
                val key = fmt.format(day.time)
                day.add(Calendar.DATE, 1)
                val end = day.timeInMillis
                var sec = sessions.sumOf { (s, e) -> maxOf(0L, minOf(e, end) - maxOf(s, start)) } / 1000
                if (signedIn && store.kvGet("carry_day") == key) sec += store.kvGet("carry_sec")?.toLongOrNull() ?: 0L
                out += maxOf(sec, cloud.optLong(key, 0L))
            }
            return out
        }

        private fun level(sec: Long) = if (sec < 600) 0 else minOf(5, (sec / 7200 + 1).toInt())

        private fun grid(seconds: List<Long>): Bitmap {
            val w = 60f; val h = 44f; val gap = 8f
            val bmp = Bitmap.createBitmap(((w + gap) * 7 - gap).toInt(), ((h + gap) * WEEKS - gap).toInt(), Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            seconds.forEachIndexed { i, sec ->
                paint.color = LEVELS[level(sec)].toInt()
                val x = (i % 7) * (w + gap); val y = (i / 7) * (h + gap)
                canvas.drawRoundRect(x, y, x + w, y + h, 12f, 12f, paint)
            }
            return bmp
        }
    }
}
