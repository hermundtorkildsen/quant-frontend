package com.quant.app.quant

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var transferChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        transferChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "quant/pizza_transfer"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method != "takeRecipe") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(takePizzaRecipe())
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == ACTION_IMPORT_PIZZA) {
            setIntent(intent)
            transferChannel?.invokeMethod("recipeAvailable", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        transferChannel?.setMethodCallHandler(null)
        transferChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun takePizzaRecipe(): ByteArray? {
        val incoming = intent ?: return null
        if (incoming.action != ACTION_IMPORT_PIZZA) return null
        val payload = incoming.getByteArrayExtra(EXTRA_PIZZA_RECIPE)
        incoming.removeExtra(EXTRA_PIZZA_RECIPE)
        return payload?.takeIf { it.isNotEmpty() && it.size <= 256 * 1024 }
    }

    private companion object {
        const val ACTION_IMPORT_PIZZA = "com.quant.app.quant.IMPORT_PIZZA_RECIPE"
        const val EXTRA_PIZZA_RECIPE = "com.quant.app.quant.PIZZA_RECIPE"
    }
}
