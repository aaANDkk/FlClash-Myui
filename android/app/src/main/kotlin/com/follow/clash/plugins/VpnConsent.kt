package com.follow.clash.plugins

import com.follow.clash.VpnConsentRequest

internal enum class VpnPreparation {
    GRANTED,
    SHOWN,
    UNAVAILABLE,
}

/**
 * One system VPN consent dialog at a time; its answer is for the request that opened it, and the
 * newest request that arrived meanwhile then asks the system itself. Main thread only.
 */
internal class VpnConsent(private val prepare: () -> VpnPreparation) {
    /** The request the dialog on screen answers; a withdrawn one still stands for that dialog. */
    private var asked: VpnConsentRequest? = null
    private var waiting: VpnConsentRequest? = null

    fun request(request: VpnConsentRequest) {
        if (!request.isLive) return
        if (asked != null) {
            waiting = request
            return
        }
        when (prepare()) {
            VpnPreparation.GRANTED -> request.settle(true)
            VpnPreparation.SHOWN -> asked = request
            VpnPreparation.UNAVAILABLE -> request.settle(false)
        }
    }

    fun onResult(granted: Boolean) {
        val answered = asked ?: return
        asked = null
        answered.settle(granted)
        waiting?.also { waiting = null }?.let(::request)
    }

    // The activity is going away, so nothing can be asked again.
    fun cancelAll() {
        val abandoned = listOfNotNull(asked, waiting)
        asked = null
        waiting = null
        abandoned.forEach { it.settle(false) }
    }
}
