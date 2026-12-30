package com.example.ultimate_racing

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import org.godotengine.godot.Godot
import org.godotengine.godot.GodotActivity
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import org.json.JSONException
import org.json.JSONObject
import java.io.File

/**
 * Runs the Godot game exported to assets by tools/export_game.sh.
 *
 * Lives in its own process (see the manifest): the engine's memory is freed after each race, and a
 * crash in it cannot take the Flutter app down.
 */
class RaceActivity : GodotActivity() {
    private var payload = ""
    private var cover: View? = null
    private var fans: FanVoices? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before Godot starts, because the game asks for it in its first frame.
        payload = intent.getStringExtra(EXTRA_PAYLOAD).orEmpty()
        super.onCreate(savedInstanceState)
        nameToCheer()?.let { fans = FanVoices(this, it) }
        cover = loadingCover().also { addContentView(it, LayoutParams(MATCH_PARENT, MATCH_PARENT)) }
    }

    override fun onDestroy() {
        fans?.close()
        super.onDestroy()
    }

    /** The racer's name, unless this is the showroom or the player turned the calls off. */
    private fun nameToCheer(): String? = try {
        val launch = JSONObject(payload)
        val wanted = launch.optJSONObject("controls")?.optBoolean("cheerName", true) ?: true
        launch.optString("racerName").replace('_', ' ').trim()
            .takeIf { wanted && launch.optString("mode") != "view" && it.isNotEmpty() }
    } catch (_: JSONException) {
        null
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) useWholeScreen()
    }

    /** Hides the system bars, and keeps thumbs on the steering from being taken for the Back gesture. */
    private fun useWholeScreen() {
        val view = window.decorView
        WindowCompat.getInsetsController(window, view).apply {
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            hide(WindowInsetsCompat.Type.systemBars())
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            view.post {
                val edge = (48 * resources.displayMetrics.density).toInt()
                // Android honours at most 200 dp on each side; the controls are at the bottom.
                val top = view.height - (200 * resources.displayMetrics.density).toInt()
                view.systemGestureExclusionRects = listOf(
                    Rect(0, top, edge, view.height),
                    Rect(view.width - edge, top, view.width, view.height),
                )
            }
        }
    }

    /** Hides the empty view while the engine starts and prepares its shaders. */
    private fun loadingCover() = FrameLayout(this).apply {
        val fonts = "flutter_assets/assets/fonts"
        val look = if (payload.contains("\"scene\":\"night\"")) "night" else "day"
        val showing = payload.contains("\"mode\":\"view\"")
        // Thumbs may already rest on the controls underneath; the buttons at the top stay out of reach.
        setOnTouchListener { cover, touch -> touch.getY(touch.actionIndex) < cover.height * 0.3f }
        setBackgroundColor(Color.rgb(9, 10, 28))
        addView(ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            alpha = 0.6f
            setImageBitmap(assets.open("flutter_assets/assets/scenes/$look/finish.webp").use(BitmapFactory::decodeStream))
        }, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        addView(LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            addView(TextView(context).apply {
                text = if (showing) "Bringing the car out" else "Getting the grid ready"
                textSize = 40f
                gravity = Gravity.CENTER
                setTextColor(Color.rgb(241, 239, 233))
                typeface = Typeface.createFromAsset(assets, "$fonts/BarlowCondensed-ExtraBoldItalic.ttf")
            })
            addView(TextView(context).apply {
                text = if (showing) "One moment" else "The first race after an install takes a little longer."
                textSize = 16f
                gravity = Gravity.CENTER
                setTextColor(Color.rgb(241, 239, 233))
                typeface = Typeface.createFromAsset(assets, "$fonts/Barlow-Medium.ttf")
            })
            addView(ProgressBar(context).apply {
                indeterminateTintList = android.content.res.ColorStateList.valueOf(Color.rgb(255, 176, 32))
                setPadding(0, 40, 0, 0)
            })
        }, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER))
    }

    override fun getHostPlugins(engine: Godot): Set<GodotPlugin> = setOf(RaceBridge(engine))

    /** What bridge.gd sees as the `RaceBridge` singleton. */
    inner class RaceBridge(godot: Godot) : GodotPlugin(godot) {
        override fun getPluginName() = "RaceBridge"

        @UsedByGodot
        fun getPayload(): String = payload

        /** Paths of finished recordings of the racer's name, one per line. */
        @UsedByGodot
        fun getCheers(): String = fans?.ready?.joinToString("\n").orEmpty()

        /** Speaks over the loudspeakers of the award ceremony, if the phone has a voice of its own. */
        @UsedByGodot
        fun announce(words: String) {
            fans?.announce(words)
        }

        /** The race is on screen. */
        @UsedByGodot
        fun shown() {
            runOnUiThread {
                val view = cover ?: return@runOnUiThread
                cover = null
                view.animate().alpha(0f).setDuration(300).withEndAction { view.visibility = View.GONE }
            }
        }

        /** The race is over. What follows is only a show, and must not cost the result if it fails. */
        @UsedByGodot
        fun keep(result: String) = keptResult(this@RaceActivity).writeText(result)

        @UsedByGodot
        fun finish(result: String) {
            runOnUiThread {
                setResult(RESULT_OK, Intent().putExtra(EXTRA_RESULT, result))
                this@RaceActivity.finish()
            }
        }
    }

    companion object {
        /** A finished race that has not reached the app yet; both processes can read it. */
        fun keptResult(context: Context) = File(context.noBackupFilesDir, "finished_race.json")

        const val EXTRA_PAYLOAD = "usr_payload"
        const val EXTRA_RESULT = "usr_result"
    }
}
