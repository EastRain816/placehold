package kr.ac.handong.placehold

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent

/**
 * 포그라운드 앱이 바뀌는 순간(TYPE_WINDOW_STATE_CHANGED)을 감지해 차단 화면을 띄운다.
 *
 * 왜 접근성 서비스인가:
 *  - UsageStatsManager는 주기적으로 확인(polling)해야 해서 1~2초 늦고, 그동안 돌릴 포그라운드 서비스가 필요하다.
 *  - 접근성 서비스는 시스템이 바인딩하므로 프로세스가 살아 있고,
 *    "시스템이 바인딩한 서비스"는 Android 10+ 백그라운드 Activity 실행 제한의 예외라 차단 화면을 바로 띄울 수 있다.
 *  - 대신 Android 13+에서 APK 파일로 설치하면 "제한된 설정"을 먼저 풀어야 켤 수 있다.
 */
class BlockAccessibilityService : AccessibilityService() {
    private var lastPkg: String? = null
    private var lastAt = 0L
    private var lastBeat = 0L

    /**
     * 서비스가 켜지는 순간 호출된다. 온보딩에서 설정 화면으로 보낸 경우라면 앱으로 자동으로 돌려보낸다.
     * (접근성 서비스는 시스템이 바인딩하므로 백그라운드에서도 화면을 띄울 수 있다)
     */
    override fun onServiceConnected() {
        super.onServiceConnected()
        val store = Store(this)
        if (!store.awaitingAccessibility) return
        store.awaitingAccessibility = false
        // 런처 아이콘과 같은 인텐트로 띄우면 새 화면을 만들지 않고 기존 앱 태스크를 앞으로 가져온다
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED))
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        val wall = System.currentTimeMillis()
        if (wall - lastBeat > 60_000) { lastBeat = wall; Store(this).heartbeat(wall) }
        if (pkg == packageName || pkg in IGNORED) return

        val store = Store(this)
        val place = store.shouldBlock(pkg) ?: return

        // 같은 앱의 창 전환 이벤트가 연달아 오므로 짧은 시간 안의 중복은 무시한다
        val now = SystemClock.elapsedRealtime()
        if (pkg == lastPkg && now - lastAt < 1500) return
        lastPkg = pkg; lastAt = now

        store.incrementOpenCount()
        val label = place.apps.firstOrNull { it.pkg == pkg }?.label ?: pkg

        // 주의: 여기서 GLOBAL_ACTION_HOME을 먼저 보내면 홈 전환이 나중에 끝나면서 차단 화면을 덮는다.
        // 뒤로 가기/“집중으로 돌아가기”는 차단 화면(BlockedScreen)에서 홈으로 보내 처리한다.
        startActivity(
            Intent(this, BlockActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(BlockActivity.EXTRA_PKG, pkg)
                .putExtra(BlockActivity.EXTRA_LABEL, label)
        )
    }

    override fun onInterrupt() {}

    companion object {
        private val IGNORED = setOf("com.android.systemui", "android")
    }
}
