package com.example.civilhand

import android.accounts.AccountManager
import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.civilconnect/google_accounts"
        private const val REQUEST_CODE_PICK_ACCOUNT = 4109
    }

    private var pendingAccountResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLoggedInGoogleAccounts" -> {
                        try {
                            val manager = AccountManager.get(this)
                            val accounts = manager.getAccountsByType("com.google")
                                .map { it.name }
                                .distinct()
                            result.success(accounts)
                        } catch (e: Exception) {
                            result.success(emptyList<String>())
                        }
                    }
                    "pickGoogleAccount" -> {
                        if (pendingAccountResult != null) {
                            result.error("BUSY", "Account picker already active", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingAccountResult = result
                            val intent = AccountManager.newChooseAccountIntent(
                                null,
                                null,
                                arrayOf("com.google"),
                                null,
                                null,
                                null,
                                null
                            )
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQUEST_CODE_PICK_ACCOUNT)
                        } catch (e: Exception) {
                            pendingAccountResult = null
                            result.error("PICKER_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_CODE_PICK_ACCOUNT) {
            val callback = pendingAccountResult
            pendingAccountResult = null
            if (callback != null) {
                if (resultCode == Activity.RESULT_OK && data != null) {
                    val accountName = data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME)
                    callback.success(accountName)
                } else {
                    callback.success(null)
                }
            }
        }
    }
}
