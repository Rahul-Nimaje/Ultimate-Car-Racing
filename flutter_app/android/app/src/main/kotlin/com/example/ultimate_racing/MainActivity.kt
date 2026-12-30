package com.example.ultimate_racing

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Opens RaceActivity (Godot) for a race and returns its result to Dart. See docs/bridge.md. */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    /** A result that arrived after Android recreated this process, so no Dart call awaits it. */
    private var undelivered: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ultimate_racing/engine")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(hasGame())
                    "takeUndelivered" -> {
                        result.success(undelivered ?: takeKept())
                        undelivered = null
                    }
                    "share" -> {
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                        startActivity(Intent.createChooser(send, null))
                        result.success(null)
                    }
                    "race" -> race(call.arguments as String, result)
                    else -> result.notImplemented()
                }
            }
    }

    /** Each result is handed over once. */
    private fun takeKept(): String? {
        val file = RaceActivity.keptResult(this)
        return if (file.exists()) file.readText().also { file.delete() } else null
    }

    /** False when the app was built without running tools/export_game.sh. */
    private fun hasGame() = assets.list("")?.contains("project.binary") == true

    @Suppress("DEPRECATION") // FlutterActivity is not a ComponentActivity, so no ActivityResultLauncher.
    private fun race(payload: String, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("BUSY", "A race is already running", null)
            return
        }
        pending = result
        startActivityForResult(Intent(this, RaceActivity::class.java).putExtra(RaceActivity.EXTRA_PAYLOAD, payload), RACE_REQUEST)
    }

    @Deprecated("Deprecated in Java")
    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != RACE_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        // Anything but RESULT_OK means the player backed out or the engine process died.
        // A race that was already finished counts all the same.
        val kept = takeKept()
        val outcome = if (resultCode == Activity.RESULT_OK) data?.getStringExtra(RaceActivity.EXTRA_RESULT) else kept
        pending?.success(outcome) ?: run { undelivered = outcome }
        pending = null
    }

    private companion object {
        const val RACE_REQUEST = 7001
    }
}
