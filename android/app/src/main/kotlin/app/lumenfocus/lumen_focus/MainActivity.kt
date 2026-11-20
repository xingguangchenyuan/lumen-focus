package app.lumenfocus.lumen_focus

import android.content.Intent
import app.lumenfocus.timer_guard.LumenTimerGuardPlugin
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(LumenTimerGuardPlugin.EXTRA_SHOW_FOCUS, false)) {
            flutterEngine?.navigationChannel?.pushRouteInformation("/focus")
        }
    }
}
