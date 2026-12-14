import QtQuick

Canvas {
    id: trace
    objectName: "audioTrace"
    property bool listening: false
    property string levels: ""
    property var owner: appController
    property color ink: Theme.muted
    property color quiet: Theme.dark ? "#555965" : "#c9d1de"
    property double received: 0
    Accessible.role: Accessible.Graphic
    Accessible.name: "近期音量"
    onOwnerChanged: levels = ""
    onListeningChanged: { if (!listening) levels = ""; requestPaint() }
    onLevelsChanged: requestPaint()
    onQuietChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Timer {
        running: trace.visible && trace.listening && Qt.application.state !== Qt.ApplicationSuspended
        repeat: true; interval: 50; triggeredOnStart: true
        property string previous: ""
        onRunningChanged: if (!running) previous = ""
        onTriggered: {
            const snapshot = trace.owner.audioLevels()
            if (previous !== snapshot) {
                previous = snapshot
                trace.levels = snapshot
                trace.received = Date.now()
            } else if (Date.now() - trace.received > 1500) {
                trace.levels = ""
            }
        }
    }
    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        const count = 48
        const step = width / count
        const weight = Math.max(1.5, step * 0.46)
        ctx.lineCap = "round"
        ctx.lineWidth = weight
        for (let i = 0; i < count; ++i) {
            const x = (i + 0.5) * step
            const offset = levels.length - 2 * (count - i)
            const amplitude = levels ? parseInt(levels.slice(offset, offset + 2), 16) / 255 : 0
            const half = Math.max(0.18, amplitude * (height - weight) / 2.2)
            ctx.strokeStyle = amplitude > 0.015 ? ink : quiet
            ctx.globalAlpha = Math.min(1, 0.14 + Math.min(i, count - 1 - i) / 6)
            ctx.beginPath()
            ctx.moveTo(x, height / 2 - half)
            ctx.lineTo(x, height / 2 + half)
            ctx.stroke()
        }
    }
}
