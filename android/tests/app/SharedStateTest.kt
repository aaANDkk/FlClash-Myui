package com.follow.clash.models

import com.follow.clash.common.AccessControlMode
import com.follow.clash.sharedStateFrom
import com.follow.clash.usageRecordingFrom
import com.google.gson.Gson
import com.google.gson.JsonParser
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * `SharedState` is written by Flutter into `FlutterSharedPreferences` and read back here, so the
 * JSON spelling of every field is a cross-language contract rather than an implementation detail.
 */
class SharedStateTest {
    private val gson = Gson()

    @Test
    fun `only an old empty list on disk means both default routes`() {
        fun routes(fields: String) = sharedStateFrom("""{"vpnOptions":{$fields}}""").vpnOptions?.routeAddress

        assertEquals(listOf("0.0.0.0/0", "::/0"), routes(""""routeAddress":[]"""))
        assertEquals(listOf("10.0.0.0/8"), routes(""""routeAddress":["10.0.0.0/8"]"""))
        assertEquals(emptyList<String>(), routes(""""routes":[]"""))
        assertEquals(emptyList<String>(), routes(""""routes":[],"routeAddress":["::/0"]"""))
        assertNull(sharedStateFrom(null).vpnOptions)
        assertNull(sharedStateFrom("""{"vpnOptions":null}""").vpnOptions)
    }

    @Test
    fun `the adopted run reports the routes restored from disk`() {
        val sent = JsonParser.parseString(File("../../test/fixtures/vpn_routes.json").readText()).asJsonObject
        val options = sent["excluded"].asJsonObject
        options.add("routeAddress", options.remove("routes"))
        val restored = sharedStateFrom("""{"vpnOptions":$options}""").vpnOptions!!
        val reply = gson.toJsonTree(RunObservation(restored, 1234L))
        assertEquals(JsonParser.parseString(File("../../test/fixtures/vpn_run.json").readText()), reply)
    }

    @Test
    fun `setup params reach the Core exactly as Flutter wrote them`() {
        val params = """{"selected-map":{"GLOBAL":"auto"},"options":{"test-url":"t","skip-cert-verify":true},""" +
            """"host":{"externalController":"127.0.0.1:9090","secret":"s","hostCredential":"h:s"}}"""

        val state = gson.fromJson("""{"setupParams":$params}""", SharedState::class.java)

        assertEquals(params, gson.toJson(state.setupParams))
    }

    @Test
    fun `a full payload round-trips including nested vpn options`() {
        val json = """
            {
              "startTip": "Starting",
              "stopTip": "Stopping",
              "currentProfileName": "Work",
              "stopText": "Halt",
              "onlyStatisticsProxy": true,
              "showStopAction": false,
              "vpnOptions": {
                "enable": true,
                "port": 7890,
                "ipv6": false,
                "dnsHijacking": true,
                "accessControlProps": {
                  "enable": true,
                  "mode": "rejectSelected",
                  "acceptList": ["a.b"],
                  "rejectList": ["c.d"]
                },
                "allowBypass": false,
                "systemProxy": true,
                "bypassDomain": ["example.test"],
                "stack": "gvisor",
                "routes": ["0.0.0.0/0"]
              },
              "setupParams": {
                "test-url": "https://example.test/204",
                "selected-map": {"GLOBAL": "auto"}
              }
            }
        """.trimIndent()

        val state = gson.fromJson(json, SharedState::class.java)

        assertEquals("Starting", state.startTip)
        assertEquals("Work", state.currentProfileName)
        assertEquals(true, state.onlyStatisticsProxy)
        assertEquals(false, state.showStopAction)
        assertEquals(7890, state.vpnOptions?.port)
        assertEquals(
            AccessControlMode.REJECT_SELECTED,
            state.vpnOptions?.accessControlProps?.mode,
        )
        assertEquals(listOf("0.0.0.0/0"), state.vpnOptions?.routeAddress)
        assertEquals(
            "auto",
            state.setupParams?.getAsJsonObject("selected-map")?.get("GLOBAL")?.asString,
        )
    }

    @Test
    fun `the constructed default keeps every fallback Flutter relies on`() {
        val defaults = SharedState()

        assertEquals("FlClash", defaults.currentProfileName)
        assertEquals("Stop", defaults.stopText)
        assertEquals(false, defaults.onlyStatisticsProxy)
        assertEquals(true, defaults.showStopAction)
        assertNull(defaults.vpnOptions)
        assertNull(defaults.setupParams)
    }

    @Test
    fun `an empty document still yields the declared defaults`() {
        // Every SharedState parameter has a default, so Kotlin emits a no-arg constructor
        // that Gson uses instead of its Unsafe fallback. Losing a default on any one
        // parameter would silently turn the absent fields below into nulls.
        val state = gson.fromJson("{}", SharedState::class.java)

        assertNotNull(state)
        assertEquals("Starting VPN...", state.startTip)
        assertEquals("FlClash", state.currentProfileName)
        assertNull(state.vpnOptions)
        assertNull(state.setupParams)
    }

    @Test
    fun `the recording switch is the user's choice as Flutter saved it, on unless turned off`() {
        fun config(value: String) = """{"appSettingProps":{"trafficStatistics":$value}}"""

        assertEquals(true, usageRecordingFrom(config("true")))
        assertEquals(false, usageRecordingFrom(config("false")))
        assertEquals(true, usageRecordingFrom("""{"appSettingProps":{}}"""))
        assertEquals(true, usageRecordingFrom(null))
        assertEquals(true, usageRecordingFrom("{"))
    }

    @Test
    fun `a snapshot that still carries the switch reads as one without it`() {
        val state = gson.fromJson("""{"currentProfileName":"Work","trafficStatistics":false}""", SharedState::class.java)

        assertEquals(SharedState(currentProfileName = "Work"), state)
    }

    @Test
    fun `a partial document keeps defaults for the fields it omits`() {
        val state = gson.fromJson("""{"currentProfileName":"Work"}""", SharedState::class.java)

        assertEquals("Work", state.currentProfileName)
        assertEquals("Stop", state.stopText)
        assertEquals("Stopping VPN...", state.stopTip)
    }

    @Test
    fun `a null json document decodes to null so the caller can fall back`() {
        assertNull(gson.fromJson("null", SharedState::class.java))
        assertNull(gson.fromJson(null as String?, SharedState::class.java))
    }

    @Test
    fun `an access control payload without a matching mode decodes to null`() {
        val json = """
            {"vpnOptions":{"accessControlProps":{"mode":"unknownMode"}}}
        """.trimIndent()

        val state = gson.fromJson(json, SharedState::class.java)

        assertNull(state.vpnOptions?.accessControlProps?.mode)
    }
}
