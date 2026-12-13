import QtQuick

Rectangle {
    id: mark
    implicitWidth: 30
    implicitHeight: 30
    radius: Math.round(width * 0.28)
    property color accentStart: "#5E8BFF"
    property color accentEnd: "#4168E8"
    property color ink: "#FFFFFF"
    property bool subtle: false

    gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: mark.subtle ? "#1D2230" : mark.accentStart }
        GradientStop { position: 1.0; color: mark.subtle ? "#161923" : mark.accentEnd }
    }
    border.width: 1
    border.color: mark.subtle ? "#2B3245" : "#80A6FF"

    Canvas {
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const near = width * 0.24
            const far = width * 0.76
            const arm = width * 0.145
            ctx.lineWidth = Math.max(1.6, width * 0.055)
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.strokeStyle = mark.ink
            ctx.beginPath()
            for (let h = 0; h < 2; h++) {
                for (let v = 0; v < 2; v++) {
                    const x = h ? far : near
                    const y = v ? far : near
                    ctx.moveTo(x + (h ? -arm : arm), y)
                    ctx.lineTo(x, y)
                    ctx.lineTo(x, y + (v ? -arm : arm))
                }
            }
            ctx.stroke()

            // Center four-point spark
            const cx = width * 0.5
            const cy = height * 0.5
            const r = width * 0.155
            ctx.fillStyle = mark.ink
            ctx.beginPath()
            ctx.moveTo(cx, cy - r)
            ctx.quadraticCurveTo(cx, cy, cx + r, cy)
            ctx.quadraticCurveTo(cx, cy, cx, cy + r)
            ctx.quadraticCurveTo(cx, cy, cx - r, cy)
            ctx.quadraticCurveTo(cx, cy, cx, cy - r)
            ctx.closePath()
            ctx.fill()
        }
    }
}
