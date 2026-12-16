package com.follow.clash

import com.follow.clash.common.BroadcastAction
import io.flutter.embedding.engine.FlutterEngine

object ServiceState {
    internal val machine = ServiceStateMachine(AndroidServiceStateHost)

    val runState = machine.runState

    val isRunRequested: Boolean
        get() = machine.isRunRequested

    fun attachFlutterEngine(engine: FlutterEngine) =
        AndroidServiceStateHost.attachFlutterEngine(engine)

    fun detachFlutterEngine(engine: FlutterEngine) =
        AndroidServiceStateHost.detachFlutterEngine(engine)

    fun handleToggleAction() = machine.handleToggleAction()

    fun handleStartAction() = machine.handleStartAction()

    fun handleStopAction() = machine.handleStopAction()

    fun handleBootCompleted() = machine.handleBootCompleted()

    fun handleBroadcast(action: BroadcastAction, extra: (String) -> Long?) =
        machine.handleBroadcast(action, extra)
}
