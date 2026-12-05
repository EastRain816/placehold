package kr.ac.handong.placehold

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/**
 * 집중 기록 (Android 내장 SQLite).
 *
 * 하루 합계가 아니라 "들어간 시각 ~ 나간 시각" 구간을 그대로 저장한다.
 * 날짜별 합계는 읽을 때 계산하므로(lib/focus_stats.dart) 나중에 기준이 바뀌어도 지난 기록에 다시 적용할 수 있다.
 */
class FocusLog private constructor(context: Context) :
    SQLiteOpenHelper(context, "focus_log.db", null, 1) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, place_id TEXT NOT NULL, " +
                "place_name TEXT NOT NULL, start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL)"
        )
        db.execSQL("CREATE INDEX idx_sessions_end ON sessions(end_ms)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {}

    fun add(placeId: String, placeName: String, start: Long, end: Long) {
        if (end <= start) return
        writableDatabase.insert("sessions", null, ContentValues().apply {
            put("place_id", placeId); put("place_name", placeName)
            put("start_ms", start); put("end_ms", end)
        })
    }

    /** [since] 이후와 겹치는 구간들 (시작, 끝) */
    fun since(since: Long): List<Pair<Long, Long>> {
        val out = mutableListOf<Pair<Long, Long>>()
        readableDatabase.rawQuery(
            "SELECT start_ms, end_ms FROM sessions WHERE end_ms > ? ORDER BY start_ms", arrayOf(since.toString())
        ).use { c -> while (c.moveToNext()) out += c.getLong(0) to c.getLong(1) }
        return out
    }

    companion object {
        @Volatile private var instance: FocusLog? = null
        fun get(context: Context): FocusLog = instance ?: synchronized(this) {
            instance ?: FocusLog(context.applicationContext).also { instance = it }
        }
    }
}
