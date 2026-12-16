package com.follow.clash

import android.app.Application
import android.content.Context
import com.follow.clash.common.GlobalState

class FlClashApplication : Application() {
    override fun attachBaseContext(base: Context?) {
        super.attachBaseContext(base)
        GlobalState.init(this)
    }

    override fun onCreate() {
        super.onCreate()
        // Upstream UsageCollector/UsageDatabase is replaced by our Concord
        // traffic_stats store, so skip the 60s background JNI wakeup loop.
    }
}
