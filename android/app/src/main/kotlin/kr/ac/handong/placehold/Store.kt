package kr.ac.handong.placehold

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

data class BlockedApp(val pkg: String, val label: String)

data class Place(
    val id: String,
    val name: String,
    val lat: Double,
    val lng: Double,
    val radius: Int,
    val enabled: Boolean,
    val address: String,
    val apps: List<BlockedApp>,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("name", name); put("lat", lat); put("lng", lng)
        put("radius", radius); put("enabled", enabled); put("address", address)
        put("apps", JSONArray().apply {
            apps.forEach { put(JSONObject().put("pkg", it.pkg).put("label", it.label)) }
        })
    }

    companion object {
        fun fromJson(o: JSONObject): Place {
            val arr = o.optJSONArray("apps") ?: JSONArray()
            val apps = (0 until arr.length()).map {
                val a = arr.getJSONObject(it)
                BlockedApp(a.getString("pkg"), a.optString("label", a.getString("pkg")))
            }
            return Place(
                id = o.getString("id"),
                name = o.optString("name"),
                lat = o.getDouble("lat"),
                lng = o.getDouble("lng"),
                radius = o.optInt("radius", 100),
                enabled = o.optBoolean("enabled", true),
                address = o.optString("address"),
                apps = apps,
            )
        }
    }
}

/**
 * 네이티브 쪽 단일 저장소. 지오펜스 리시버와 접근성 서비스는 Flutter 엔진 없이도 돌아가야 하므로
 * 장소 목록과 상태는 모두 여기(SharedPreferences)에 둔다. Flutter는 MethodChannel로 읽고 쓴다.
 */
class Store(context: Context) {
    private val ctx = context.applicationContext
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("placehold_store", Context.MODE_PRIVATE)

    init { migrateOldFocus() }

    // ---------- 장소 ----------
    var places: List<Place>
        get() {
            val raw = prefs.getString(KEY_PLACES, "[]") ?: "[]"
            val arr = JSONArray(raw)
            return (0 until arr.length()).map { Place.fromJson(arr.getJSONObject(it)) }
        }
        set(value) {
            val arr = JSONArray().apply { value.forEach { put(it.toJson()) } }
            prefs.edit().putString(KEY_PLACES, arr.toString()).apply()
        }

    fun placesJson(): String = prefs.getString(KEY_PLACES, "[]") ?: "[]"

    fun setPlacesJson(json: String) {
        // 형식 검증 겸 정규화
        val list = JSONArray(json).let { arr -> (0 until arr.length()).map { Place.fromJson(arr.getJSONObject(it)) } }
        // 지금 활성 장소가 삭제되었거나 꺼졌으면 상태를 정리한다 (이름을 기록에 남기려고 목록을 바꾸기 전에)
        val active = activePlaceId
        if (active != null && list.none { it.id == active && it.enabled }) exitPlace(active)
        places = list
        Notifier.sync(ctx) // 장소 이름·차단 앱 수가 바뀌었을 수 있다
    }

    // ---------- 현재 상태 ----------
    val activePlaceId: String? get() = prefs.getString(KEY_ACTIVE, null)

    val activePlace: Place? get() = activePlaceId?.let { id -> places.firstOrNull { it.id == id && it.enabled } }

    /** 테스트용으로 강제 진입시킨 장소인지 */
    val isSimulated: Boolean get() = prefs.getBoolean(KEY_SIMULATED, false)

    fun enterPlace(id: String, simulated: Boolean = false) {
        rollDay()
        if (activePlaceId == id) {
            if (simulated != isSimulated) prefs.edit().putBoolean(KEY_SIMULATED, simulated).apply()
            confirmInside()
            return
        }
        if (activePlaceId != null) accumulateFocus()
        prefs.edit()
            .putString(KEY_ACTIVE, id)
            .putLong(KEY_ENTERED_AT, System.currentTimeMillis())
            .putLong(KEY_CONFIRMED_AT, System.currentTimeMillis())
            .putBoolean(KEY_SIMULATED, simulated)
            .remove(KEY_PAUSED_UNTIL)
            .apply()
        Notifier.sync(ctx) // 도착 알림(고정) 표시
    }

    fun exitPlace(id: String? = null) {
        if (id != null && activePlaceId != id) return
        accumulateFocus()
        prefs.edit().remove(KEY_ACTIVE).remove(KEY_ENTERED_AT).remove(KEY_CONFIRMED_AT).remove(KEY_SIMULATED)
            .remove(KEY_PAUSED_UNTIL).apply()
        Notifier.sync(ctx) // 장소를 벗어나면 알림 제거
    }

    // ---------- 일시 해제 ----------
    val pausedUntil: Long get() = prefs.getLong(KEY_PAUSED_UNTIL, 0L)

    val isPaused: Boolean get() = pausedUntil > System.currentTimeMillis()

    fun pause(minutes: Int) {
        accumulateFocus()
        prefs.edit().putLong(KEY_PAUSED_UNTIL, System.currentTimeMillis() + minutes * 60_000L).apply()
    }

    fun resume() {
        prefs.edit().remove(KEY_PAUSED_UNTIL)
            .putLong(KEY_ENTERED_AT, System.currentTimeMillis()).apply()
    }

    /** 지금 이 패키지를 막아야 하는가 */
    fun shouldBlock(pkg: String): Place? {
        settlePause()
        val place = activePlace ?: return null
        if (isPaused) return null
        return if (place.apps.any { it.pkg == pkg }) place else null
    }

    // ---------- 통계 (오늘) ----------
    private fun today(): String = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())

    /** 열어본 횟수는 하루 단위로 0부터 다시 센다. 집중 시간은 FocusLog의 구간으로 계산하므로 여기서 지우지 않는다. */
    private fun rollDay() {
        val t = today()
        if (prefs.getString(KEY_DAY, null) != t) {
            prefs.edit().putString(KEY_DAY, t).putInt(KEY_OPEN_COUNT, 0).apply()
        }
    }

    private fun startOfToday(): Long {
        val c = java.util.Calendar.getInstance()
        c.set(java.util.Calendar.HOUR_OF_DAY, 0); c.set(java.util.Calendar.MINUTE, 0)
        c.set(java.util.Calendar.SECOND, 0); c.set(java.util.Calendar.MILLISECOND, 0)
        return c.timeInMillis
    }

    /** 진행 중인 구간을 [until]까지 기록으로 남기고, 시작점을 지금으로 옮긴다 */
    private fun accumulateFocus(until: Long = System.currentTimeMillis()) {
        settlePause()
        val id = activePlaceId ?: return
        val entered = prefs.getLong(KEY_ENTERED_AT, 0L)
        if (entered == 0L || isPaused) return
        FocusLog.get(ctx).add(id, places.firstOrNull { it.id == id }?.name ?: "", entered, liveEnd(entered, until))
        prefs.edit().putLong(KEY_ENTERED_AT, System.currentTimeMillis()).apply()
    }

    /** 진행 중인 구간을 어디까지 인정할지 (FocusRules: 마지막 확인 후 12시간까지) */
    private fun liveEnd(entered: Long, now: Long) =
        FocusRules.liveEnd(entered, prefs.getLong(KEY_CONFIRMED_AT, 0L), now)

    /** 장소 안에 있는 것이 다시 확인됨. 구간은 끊지 않고 이어서 센다. */
    fun confirmInside() {
        if (activePlaceId != null) prefs.edit().putLong(KEY_CONFIRMED_AT, System.currentTimeMillis()).apply()
    }

    /** 휴대폰이 켜져 있다는 표시 (접근성 이벤트 때마다, 1분에 한 번만 저장) */
    fun heartbeat(now: Long) {
        val prev = prefs.getLong(KEY_HEARTBEAT, 0L)
        prefs.edit().apply {
            // 켜진 뒤 첫 표시라면 "꺼지기 전 마지막 시각"을 따로 남긴다 (재부팅 알림보다 먼저 올 수 있다)
            if (prev < bootTime()) putLong(KEY_BEAT_BEFORE_BOOT, prev)
            putLong(KEY_HEARTBEAT, now)
        }.apply()
    }

    private fun bootTime() = System.currentTimeMillis() - android.os.SystemClock.elapsedRealtime()

    /** 재부팅 직후: 꺼져 있던 시간은 빼고, 마지막으로 켜져 있던 시각까지만 기록한다 */
    fun onBoot() {
        if (activePlaceId == null) return
        val entered = prefs.getLong(KEY_ENTERED_AT, 0L)
        val beat = prefs.getLong(KEY_HEARTBEAT, 0L)
        val lastOn = if (beat < bootTime()) beat else prefs.getLong(KEY_BEAT_BEFORE_BOOT, 0L)
        accumulateFocus(until = maxOf(entered, lastOn))
    }

    /** [since] 이후와 겹치는 집중 구간. 지금 진행 중인 구간도 포함한다. */
    fun focusSessions(since: Long): List<Pair<Long, Long>> {
        settlePause()
        val list = FocusLog.get(ctx).since(since).toMutableList()
        val entered = prefs.getLong(KEY_ENTERED_AT, 0L)
        if (activePlaceId != null && entered > 0L && !isPaused) {
            val end = liveEnd(entered, System.currentTimeMillis())
            if (end > entered && end > since) list += entered to end
        }
        return list
    }

    val focusMsToday: Long
        get() {
            val midnight = startOfToday()
            // 오늘 다른 폰에서 쌓고 이어받은 시간 (lib/cloud_sync.dart의 _carryOver)
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            val carry = if (kvGet("carry_day") == today) (kvGet("carry_sec")?.toLongOrNull() ?: 0L) * 1000 else 0L
            return carry + focusSessions(midnight).sumOf { (s, e) -> e - maxOf(s, midnight) }
        }

    /** 예전 버전의 "하루 합계" 하나를 기록으로 옮긴다 (한 번만). 정확한 시각은 없어서 그날 0시부터의 길이로 넣는다. */
    private fun migrateOldFocus() {
        if (prefs.getBoolean(KEY_FOCUS_MIGRATED, false)) return
        val ms = prefs.getLong(KEY_FOCUS_MS, 0L)
        val day = prefs.getString(KEY_DAY, null)
        if (ms > 0L && day != null) {
            val start = SimpleDateFormat("yyyyMMdd", Locale.US).parse(day)?.time
            if (start != null) FocusLog.get(ctx).add("", "이전 기록", start, start + ms)
        }
        prefs.edit().putBoolean(KEY_FOCUS_MIGRATED, true).remove(KEY_FOCUS_MS).apply()
    }

    val openCountToday: Int get() { rollDay(); return prefs.getInt(KEY_OPEN_COUNT, 0) }

    fun incrementOpenCount() {
        rollDay()
        prefs.edit().putInt(KEY_OPEN_COUNT, prefs.getInt(KEY_OPEN_COUNT, 0) + 1).apply()
    }

    // ---------- 사용자 설정 ----------
    var notificationsEnabled: Boolean
        get() = prefs.getBoolean(KEY_NOTI, true)
        set(v) {
            prefs.edit().putBoolean(KEY_NOTI, v).apply()
            Notifier.sync(ctx)
        }

    /**
     * 이 설치본의 고유 ID ("한 계정 한 기기" 판단용).
     * 클라우드 자동 백업으로 다른 폰에 복사되면 안 되므로 SharedPreferences가 아니라 noBackupFilesDir에 둔다.
     */
    val deviceId: String
        get() {
            val f = java.io.File(ctx.noBackupFilesDir, "device_id")
            if (!f.exists()) f.writeText(java.util.UUID.randomUUID().toString())
            return f.readText()
        }

    /** Flutter 쪽에서 쓰는 단순 문자열 저장 (계정 방식, 마지막 동기화 상태 등) */
    fun kvGet(key: String): String? = prefs.getString("kv_$key", null)
    fun kvSet(key: String, value: String?) {
        prefs.edit().apply { if (value == null) remove("kv_$key") else putString("kv_$key", value) }.apply()
    }

    /** 첫 실행 권한 안내를 끝냈는지 */
    var onboardingDone: Boolean
        get() = prefs.getBoolean(KEY_ONBOARDING, false)
        set(v) = prefs.edit().putBoolean(KEY_ONBOARDING, v).apply()

    /** 앱이 접근성 설정 화면으로 보냈고, 켜지면 앱으로 돌아와야 하는 상태인지 */
    var awaitingAccessibility: Boolean
        get() = prefs.getBoolean(KEY_AWAIT_A11Y, false)
        set(v) = prefs.edit().putBoolean(KEY_AWAIT_A11Y, v).apply()

    /** 일시 해제 시간이 지났으면 해제 상태를 지우고, 집중 구간을 해제가 끝난 시각부터 다시 센다 */
    private fun settlePause() {
        val until = prefs.getLong(KEY_PAUSED_UNTIL, 0L)
        if (until != 0L && until <= System.currentTimeMillis()) {
            prefs.edit().remove(KEY_PAUSED_UNTIL).apply {
                if (prefs.contains(KEY_ENTERED_AT)) putLong(KEY_ENTERED_AT, until)
            }.apply()
        }
    }

    fun statusMap(): Map<String, Any?> {
        settlePause()
        return mapOf(
            "activePlaceId" to activePlace?.id,
            "simulated" to isSimulated,
            "pausedUntil" to if (isPaused) pausedUntil else 0L,
            "focusMsToday" to focusMsToday,
            "openCountToday" to openCountToday,
            "notificationsEnabled" to notificationsEnabled,
            "onboardingDone" to onboardingDone,
        )
    }

    companion object {
        private const val KEY_PLACES = "places"
        private const val KEY_ACTIVE = "active_place"
        private const val KEY_ENTERED_AT = "entered_at"
        private const val KEY_SIMULATED = "simulated"
        private const val KEY_PAUSED_UNTIL = "paused_until"
        private const val KEY_DAY = "day"
        private const val KEY_FOCUS_MS = "focus_ms"
        private const val KEY_FOCUS_MIGRATED = "focus_migrated"
        private const val KEY_HEARTBEAT = "heartbeat"
        private const val KEY_BEAT_BEFORE_BOOT = "beat_before_boot"
        private const val KEY_CONFIRMED_AT = "confirmed_at"
        private const val KEY_OPEN_COUNT = "open_count"
        private const val KEY_NOTI = "notifications"
        private const val KEY_ONBOARDING = "onboarding_done"
        private const val KEY_AWAIT_A11Y = "await_accessibility"
    }
}
