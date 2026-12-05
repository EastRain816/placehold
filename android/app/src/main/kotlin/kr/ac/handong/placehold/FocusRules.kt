package kr.ac.handong.placehold

/**
 * 집중 시간 계산 규칙 (Android에 의존하지 않는 순수 함수, src/test의 FocusRulesTest에서 검증).
 *
 * 장소 안에 있는 동안은 끊지 않고 센다. 다만 이탈 이벤트를 놓쳐 며칠씩 쌓이는 것을 막으려고,
 * "마지막으로 장소 안임을 확인한 때"로부터 [STALE_MS]가 지나도록 다시 확인되지 않으면 그 뒤는 세지 않는다.
 * 나중에 여전히 안에 있음이 확인되면 그 사이도 다시 인정한다 (그동안 이탈 신호가 없었으므로).
 * 확인은 지오펜스 진입, 앱을 열 때, 그리고 장소 안에 있는 동안 약 30분마다(FocusCheckReceiver) 한다.
 */
object FocusRules {
    const val STALE_MS = 12 * 60 * 60 * 1000L

    /** 진행 중인 구간을 [now]까지 어디까지 인정할지 */
    fun liveEnd(entered: Long, confirmed: Long, now: Long): Long =
        minOf(now, maxOf(entered, confirmed) + STALE_MS)

    enum class Where { INSIDE, OUTSIDE, UNSURE }

    /**
     * 위치 한 번으로 장소 안팎을 판단한다. 실내에서는 오차가 수십~수백 m라
     * 오차 범위까지 모두 반경 밖일 때만 "밖"으로 본다 (그렇지 않으면 머무는 중에 잘못 이탈 처리된다).
     */
    fun where(distance: Float, accuracy: Float, radius: Int): Where = when {
        distance <= radius -> Where.INSIDE
        distance - accuracy > radius -> Where.OUTSIDE
        else -> Where.UNSURE
    }
}
