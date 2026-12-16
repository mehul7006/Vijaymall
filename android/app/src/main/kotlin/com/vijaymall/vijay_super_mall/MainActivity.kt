package com.vijaymall.vijay_super_mall

import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /**
     * `vsm/install_referrer` → `get`: the referrer text Google Play kept for this install (for a refer-and-earn link it is
     * `ref=VSM...`), or null when the app was installed directly, from outside Play, or Play cannot be reached.
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vsm/install_referrer").setMethodCallHandler { call, result ->
            if (call.method != "get") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            var answered = false
            fun answer(value: String?) {
                if (answered) return
                answered = true
                runOnUiThread { result.success(value) }
            }
            try {
                val client = InstallReferrerClient.newBuilder(this).build()
                client.startConnection(object : InstallReferrerStateListener {
                    override fun onInstallReferrerSetupFinished(code: Int) {
                        val text = try {
                            if (code == InstallReferrerClient.InstallReferrerResponse.OK) client.installReferrer.installReferrer else null
                        } catch (e: Exception) {
                            null
                        }
                        try { client.endConnection() } catch (_: Exception) {}
                        answer(text)
                    }

                    override fun onInstallReferrerServiceDisconnected() { answer(null) }
                })
            } catch (e: Exception) {
                answer(null)
            }
        }
    }
}
