package kr.ac.handong.placehold

import kr.ac.handong.placehold.FocusRules.Where
import org.junit.Assert.assertEquals
import org.junit.Test

class FocusRulesTest {
    private val h = 60 * 60 * 1000L

    @Test fun `하루 종일 머물면 끊기지 않고 센다`() {
        // 0시에 들어와 확인이 이어지면 21시간 뒤에도 그대로 21시간
        assertEquals(21 * h, FocusRules.liveEnd(entered = 0, confirmed = 20 * h, now = 21 * h))
    }

    @Test fun `예전 16시간 한도에 걸리던 경우`() {
        // 들어온 뒤 17시간이 지났어도 최근에 확인됐으면 17시간 전부
        assertEquals(17 * h, FocusRules.liveEnd(entered = 0, confirmed = 16 * h + 30 * 60_000, now = 17 * h))
    }

    @Test fun `오래 확인되지 않으면 마지막 확인 후 12시간까지만`() {
        assertEquals(15 * h, FocusRules.liveEnd(entered = 0, confirmed = 3 * h, now = 40 * h))
    }

    @Test fun `일시 해제가 끝난 뒤처럼 확인보다 시작이 늦으면 시작 기준`() {
        assertEquals(14 * h, FocusRules.liveEnd(entered = 2 * h, confirmed = 1 * h, now = 30 * h))
    }

    @Test fun `오차 범위까지 밖이어야 이탈`() {
        assertEquals(Where.INSIDE, FocusRules.where(distance = 40f, accuracy = 5f, radius = 50))
        assertEquals(Where.UNSURE, FocusRules.where(distance = 80f, accuracy = 60f, radius = 50)) // 실내 Wi-Fi 위치
        assertEquals(Where.OUTSIDE, FocusRules.where(distance = 300f, accuracy = 30f, radius = 50))
    }
}
