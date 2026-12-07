package com.devsinntechnologies.iqraquran.wear

import android.app.Application
import com.devsinntechnologies.iqraquran.wear.data.Quran
import com.devsinntechnologies.iqraquran.wear.data.Store
import com.devsinntechnologies.iqraquran.wear.sync.Sync

class IqraWearApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Store.init(this)
        Quran.init(this)
        Sync.init(this)
    }
}
