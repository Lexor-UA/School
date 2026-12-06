package city.swim.school

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    companion object {
        private const val BRIGHTNESS_CHANNEL = "city.swim.school/screen_brightness"
    }

    private var priorBrightness: Float = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
    private var isBrightnessBoosted: Boolean = false

    override fun getRenderMode(): RenderMode {
        return RenderMode.texture
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BRIGHTNESS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "boostMax" -> {
                        val lp = window.attributes
                        if (!isBrightnessBoosted) {
                            priorBrightness = lp.screenBrightness
                        }
                        lp.screenBrightness = 1.0f
                        window.attributes = lp
                        isBrightnessBoosted = true
                        result.success(true)
                    }
                    "restore" -> {
                        val lp = window.attributes
                        lp.screenBrightness = if (isBrightnessBoosted) {
                            priorBrightness
                        } else {
                            WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        }
                        window.attributes = lp
                        isBrightnessBoosted = false
                        priorBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        result.success(true)
                    }
                    "getBrightness" -> {
                        result.success(window.attributes.screenBrightness.toDouble())
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
