package com.example.call_guard

import android.Manifest
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "com.example.call_guard/native"
        const val REQ_ROLE = 4201
        const val REQ_CALL_LOG = 4202
    }

    private var pendingRole: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(buildState())
                    "requestScreeningRole" -> requestScreeningRole(result)
                    "requestCallLogPermission" -> requestCallLogPermission(result)
                    "saveRules" -> saveRules(call.arguments, result)
                    "clearLog" -> {
                        RuleStore.clearLog(this)
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ),
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun roleManager(): RoleManager? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            getSystemService(RoleManager::class.java)
        } else {
            null
        }

    private fun buildState(): HashMap<String, Any> {
        val manager = roleManager()
        val rules = RuleStore.loadRules(this)
        return hashMapOf(
            "sdk" to Build.VERSION.SDK_INT,
            "roleAvailable" to
                (manager?.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) == true),
            "roleHeld" to
                (manager?.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) == true),
            "callLogGranted" to hasCallLogPermission(),
            "rules" to rules.map { it.toMap() },
            "log" to RuleStore.loadLog(this).map { it.toMap() },
        )
    }

    private fun requestScreeningRole(result: MethodChannel.Result) {
        val manager = roleManager()
        if (manager == null ||
            !manager.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING)
        ) {
            result.success(false)
            return
        }
        if (manager.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(true)
            return
        }
        if (pendingRole != null) {
            result.error("already_running", "Đang chờ cấp quyền.", null)
            return
        }
        pendingRole = result
        startActivityForResult(
            manager.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
            REQ_ROLE,
        )
    }

    private fun hasCallLogPermission(): Boolean =
        checkSelfPermission(Manifest.permission.READ_CALL_LOG) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestCallLogPermission(result: MethodChannel.Result) {
        if (hasCallLogPermission()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.error("already_running", "Đang chờ cấp quyền.", null)
            return
        }
        pendingPermission = result
        requestPermissions(
            arrayOf(Manifest.permission.READ_CALL_LOG),
            REQ_CALL_LOG,
        )
    }

    private fun saveRules(arguments: Any?, result: MethodChannel.Result) {
        val args = arguments as? List<*>
        if (args == null) {
            result.error("bad_arguments", "Thiếu danh sách quy tắc.", null)
            return
        }
        val rules = mutableListOf<BlockRule>()
        for (item in args) {
            val map = item as? Map<*, *> ?: continue
            val id = (map["id"] as? String)
                .orEmpty()
                .takeIf { it.isNotBlank() }
                ?: System.currentTimeMillis().toString()
            val label = (map["label"] as? String).orEmpty().takeIf { it.isNotBlank() }
                ?: (map["prefix"] as? String).orEmpty()
            val prefix = (map["prefix"] as? String)
                .orEmpty()
                .filter { it in '0'..'9' }
                .take(6)
            if (prefix.isEmpty()) {
                result.error("bad_prefix", "Quy tắc $label thiếu tiền tố số.", null)
                return
            }
            val digits = ((map["digits"] as? Number)?.toInt() ?: 11)
                .coerceIn(2, 15)
            val allowlist = (map["allowlist"] as? List<*>)
                ?.filterIsInstance<String>()
                ?.map { SpamRules.normalize(it) }
                ?.filter { it.isNotEmpty() }
                ?.toSet()
                ?: emptySet()
            val prefixAllowlist = (map["prefixAllowlist"] as? List<*>)
                ?.filterIsInstance<String>()
                ?.map { it.filter { c -> c in '0'..'9' }.take(11) }
                ?.filter { it.isNotEmpty() }
                ?.toSet()
                ?: emptySet()
            rules.add(
                BlockRule(
                    id = id,
                    label = label,
                    enabled = map["enabled"] as? Boolean ?: true,
                    prefix = prefix,
                    digits = digits,
                    allowlist = allowlist,
                    prefixAllowlist = prefixAllowlist,
                ),
            )
        }
        RuleStore.saveRules(this, rules)
        result.success(true)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_CALL_LOG) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.success(granted)
            pendingPermission = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_ROLE) {
            val held = roleManager()
                ?.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) == true
            pendingRole?.success(held)
            pendingRole = null
        }
    }
}
