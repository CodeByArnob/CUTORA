package com.arnobrazz.cutora.cutora

import com.arnobrazz.cutora.cutora.channels.CutoraMethodChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var cutoraChannel: CutoraMethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        cutoraChannel = CutoraMethodChannel(
            context = applicationContext,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        cutoraChannel?.onTrimMemory(level)
    }

    override fun onDestroy() {
        cutoraChannel?.dispose()
        cutoraChannel = null
        super.onDestroy()
    }
}
