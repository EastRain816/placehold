package kr.ac.handong.placehold

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * 두 액티비티 모두 같은 브리지를 쓰므로 공통 부분을 여기에 둔다.
 */
abstract class BridgedActivity : FlutterFragmentActivity() {
    protected var bridge: NativeBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = NativeBridge(this, flutterEngine)
    }

    @Deprecated("FlutterFragmentActivity는 아직 Activity Result API를 쓰지 않는다")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        bridge?.onPermissionResult()
    }
}

class MainActivity : BridgedActivity() {
    /** 앱에서 나갈 때 홈 화면 위젯을 지금 기록으로 맞춘다 */
    override fun onStop() {
        super.onStop()
        FocusWidget.update(this)
    }
}

/** 차단된 앱을 열었을 때 보이는 화면 (Flutter 라우트 "/blocked") */
class BlockActivity : BridgedActivity() {
    override fun getInitialRoute(): String = "/blocked"

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bridge?.channel?.invokeMethod("blockInfoChanged", null)
    }

    companion object {
        const val EXTRA_PKG = "pkg"
        const val EXTRA_LABEL = "label"
    }
}
