package app.lumenfocus.lumen_focus

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import app.lumenfocus.lumen_focus.recurring.LumenRecurringRemindersPlugin
import app.lumenfocus.timer_guard.LumenTimerGuardPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private companion object {
        const val UPDATE_CHANNEL = "app.lumenfocus/app_update"
        const val PACKAGE_MIME_TYPE = "application/vnd.android.package-archive"
    }

    // Widget launches may create a new FlutterActivity process. Select the
    // focus branch as the engine's initial route in that case; an already
    // running activity is routed from onNewIntent below.
    override fun getInitialRoute(): String =
        if (intent?.getBooleanExtra(LumenTimerGuardPlugin.EXTRA_SHOW_FOCUS, false) == true) {
            "/focus"
        } else {
            super.getInitialRoute() ?: "/"
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(LumenRecurringRemindersPlugin::class.java)) {
            flutterEngine.plugins.add(LumenRecurringRemindersPlugin())
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> {
                        val allowed =
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                                packageManager.canRequestPackageInstalls()
                        result.success(allowed)
                    }
                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        // Highlight this app's row so the user is not hunting.
                        val intent =
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                                .setData(Uri.parse("package:$packageName"))
                        try {
                            // Keep settings in this activity's back stack so
                            // Back resumes the existing update sheet.
                            startActivity(intent)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "update_install_permission",
                                "Unable to open install permission settings",
                                null,
                            )
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error(
                                "update_invalid_path",
                                "Missing package path",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            installApk(File(path))
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "update_install_failed",
                                error.message,
                                null,
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Hands a downloaded package to the system installer. The package must be
    /// signed with the same key as the installed app, otherwise the system
    /// refuses the upgrade.
    private fun installApk(file: File) {
        if (!file.isFile) {
            throw IllegalArgumentException("Update package is missing")
        }
        val uri: Uri =
            FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent =
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, PACKAGE_MIME_TYPE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        startActivity(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // The timer's explicit return signal only selects the focus branch.
        // Automatic Intent.data deeplinks are disabled in the manifest so
        // Flutter cannot also inject an unrelated route during task re-entry.
        if (intent.getBooleanExtra(LumenTimerGuardPlugin.EXTRA_SHOW_FOCUS, false)) {
            flutterEngine?.navigationChannel?.pushRouteInformation("/focus")
        }
    }
}
