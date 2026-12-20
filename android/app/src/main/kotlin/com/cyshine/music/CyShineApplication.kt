package com.cyshine.music

import android.app.Application
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

class CyShineApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AndroidCrashHandler.install(this)
        restoreLauncherIcon()
    }

    /**
     * 1.1.16 去掉了多图标切换，旧版本可能把经典白别名设成 DISABLED 或把别的
     * 别名设成 ENABLED（那些别名已删除）。这里把经典白别名恢复启用，保证桌面
     * 一定有一个启动图标，并清掉旧的切换记录。
     */
    private fun restoreLauncherIcon() {
        val packageManager = packageManager
        val alias = ComponentName(this, "${packageName}.ClassicIconAlias")
        try {
            if (packageManager.getComponentEnabledSetting(alias) !=
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            ) {
                packageManager.setComponentEnabledSetting(
                    alias,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        } catch (_: Exception) {
            // 个别 ROM 会拒绝修改组件状态，启动图标仍按清单的 enabled 生效。
        }
        getSharedPreferences("launcher_icon", Context.MODE_PRIVATE)
            .edit()
            .clear()
            .apply()
    }
}
