import QtQuick

Canvas {
    objectName: "welcomeArtwork"
    readonly property bool dark: Theme.dark
    onDarkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        const gradient = ctx.createLinearGradient(0, 0, width, 0)
        gradient.addColorStop(0, "rgba(82,157,203,0)")
        gradient.addColorStop(.16, "#17aaa6")
        gradient.addColorStop(.38, "#357ae6")
        gradient.addColorStop(.62, "#7051da")
        gradient.addColorStop(.84, "#ca75a4")
        gradient.addColorStop(1, "rgba(169,112,159,0)")
        ctx.strokeStyle = gradient
        ctx.lineWidth = 0.87
        ctx.globalAlpha = dark ? 0.62 : 0.43
        const mid = height / 2
        const step = width / 64
        const amplitude = mid * 0.6244
        for (let n = 0; n < 46; n++) {
            const k = n / 45
            ctx.beginPath()
            ctx.moveTo(0, mid)
            let y = mid
            for (let i = 0; i < 64; i++) {
                const phase = (i + 1) / 64 * Math.PI
                const a = Math.sin(4.5 * phase - 2.1 * k + 0.4 * Math.sin(phase * 3))
                const d = Math.sin(6.8 * phase + 3.2 * k - 2.5)
                const next = mid + amplitude * Math.sin(phase) * (a * .9 + d * .36 + (k - .5) * .48)
                ctx.quadraticCurveTo(i * step, y, (i + .5) * step, (y + next) / 2)
                y = next
            }
            ctx.lineTo(width, mid)
            ctx.stroke()
        }
    }
}
