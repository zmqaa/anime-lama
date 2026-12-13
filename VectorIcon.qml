import QtQuick

Canvas {
    id: icon
    property string name: ""
    property color color: "#e6eaf2"
    property real strokeWidth: 1.85

    implicitWidth: 15
    implicitHeight: 15
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onNameChanged: requestPaint()
    onColorChanged: requestPaint()
    onStrokeWidthChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (!name || width <= 0 || height <= 0)
            return

        ctx.scale(width / 24, height / 24)
        ctx.strokeStyle = icon.color
        ctx.fillStyle = icon.color
        ctx.lineWidth = icon.strokeWidth
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        ctx.beginPath()
        switch (name) {
        case "open":
            ctx.moveTo(3, 7)
            ctx.lineTo(3, 18)
            ctx.quadraticCurveTo(3, 20, 5, 20)
            ctx.lineTo(19, 20)
            ctx.quadraticCurveTo(21, 20, 21, 18)
            ctx.lineTo(21, 9)
            ctx.quadraticCurveTo(21, 7, 19, 7)
            ctx.lineTo(12.2, 7)
            ctx.lineTo(10.2, 4.6)
            ctx.quadraticCurveTo(9.7, 4, 9, 4)
            ctx.lineTo(5, 4)
            ctx.quadraticCurveTo(3, 4, 3, 6)
            ctx.closePath()
            ctx.stroke()
            break

        case "paste":
            ctx.roundedRect(5, 5, 14, 16, 2.2, 2.2)
            ctx.stroke()
            ctx.beginPath()
            ctx.roundedRect(9, 2.5, 6, 4, 1.3, 1.3)
            ctx.stroke()
            break

        case "tools":
            ctx.moveTo(4, 7); ctx.lineTo(20, 7)
            ctx.moveTo(4, 12); ctx.lineTo(20, 12)
            ctx.moveTo(4, 17); ctx.lineTo(20, 17)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(9, 7, 2.1, 0, Math.PI * 2); ctx.fill()
            ctx.beginPath()
            ctx.arc(15.5, 12, 2.1, 0, Math.PI * 2); ctx.fill()
            ctx.beginPath()
            ctx.arc(10.5, 17, 2.1, 0, Math.PI * 2); ctx.fill()
            break

        case "chevron-down":
            ctx.moveTo(6.5, 9.5)
            ctx.lineTo(12, 15)
            ctx.lineTo(17.5, 9.5)
            ctx.stroke()
            break

        case "sparkles":
            ctx.moveTo(12, 3)
            ctx.quadraticCurveTo(12, 11, 20, 12)
            ctx.quadraticCurveTo(12, 13, 12, 21)
            ctx.quadraticCurveTo(12, 13, 4, 12)
            ctx.quadraticCurveTo(12, 11, 12, 3)
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(18.5, 3.5); ctx.lineTo(18.5, 7.5)
            ctx.moveTo(16.5, 5.5); ctx.lineTo(20.5, 5.5)
            ctx.stroke()
            break

        case "download":
            ctx.moveTo(12, 4); ctx.lineTo(12, 15)
            ctx.moveTo(7.5, 11); ctx.lineTo(12, 15.5); ctx.lineTo(16.5, 11)
            ctx.moveTo(4.5, 17.5); ctx.lineTo(4.5, 19)
            ctx.quadraticCurveTo(4.5, 20.5, 6, 20.5)
            ctx.lineTo(18, 20.5)
            ctx.quadraticCurveTo(19.5, 20.5, 19.5, 19)
            ctx.lineTo(19.5, 17.5)
            ctx.stroke()
            break

        case "copy":
            ctx.roundedRect(9, 9, 11, 11, 2, 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(6, 15)
            ctx.lineTo(5.5, 15)
            ctx.quadraticCurveTo(4, 15, 4, 13.5)
            ctx.lineTo(4, 5.5)
            ctx.quadraticCurveTo(4, 4, 5.5, 4)
            ctx.lineTo(13.5, 4)
            ctx.quadraticCurveTo(15, 4, 15, 5.5)
            ctx.lineTo(15, 6)
            ctx.stroke()
            break

        case "box":
            // Selection marquee corners
            ctx.moveTo(4, 8.5); ctx.lineTo(4, 5.5); ctx.quadraticCurveTo(4, 4, 5.5, 4); ctx.lineTo(8.5, 4)
            ctx.moveTo(15.5, 4); ctx.lineTo(18.5, 4); ctx.quadraticCurveTo(20, 4, 20, 5.5); ctx.lineTo(20, 8.5)
            ctx.moveTo(20, 15.5); ctx.lineTo(20, 18.5); ctx.quadraticCurveTo(20, 20, 18.5, 20); ctx.lineTo(15.5, 20)
            ctx.moveTo(8.5, 20); ctx.lineTo(5.5, 20); ctx.quadraticCurveTo(4, 20, 4, 18.5); ctx.lineTo(4, 15.5)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(9, 12); ctx.lineTo(15, 12)
            ctx.moveTo(12, 9); ctx.lineTo(12, 15)
            ctx.stroke()
            break

        case "pan":
            ctx.moveTo(12, 3.5); ctx.lineTo(12, 20.5)
            ctx.moveTo(3.5, 12); ctx.lineTo(20.5, 12)
            ctx.moveTo(9.2, 6.2); ctx.lineTo(12, 3.5); ctx.lineTo(14.8, 6.2)
            ctx.moveTo(9.2, 17.8); ctx.lineTo(12, 20.5); ctx.lineTo(14.8, 17.8)
            ctx.moveTo(6.2, 9.2); ctx.lineTo(3.5, 12); ctx.lineTo(6.2, 14.8)
            ctx.moveTo(17.8, 9.2); ctx.lineTo(20.5, 12); ctx.lineTo(17.8, 14.8)
            ctx.stroke()
            break

        case "undo":
            ctx.moveTo(9, 6); ctx.lineTo(4.5, 10.5); ctx.lineTo(9, 15)
            ctx.moveTo(5, 10.5); ctx.lineTo(14.5, 10.5)
            ctx.arc(14.5, 15, 4.5, -Math.PI / 2, Math.PI / 2, false)
            ctx.lineTo(11, 19.5)
            ctx.stroke()
            break

        case "redo":
            ctx.moveTo(15, 6); ctx.lineTo(19.5, 10.5); ctx.lineTo(15, 15)
            ctx.moveTo(19, 10.5); ctx.lineTo(9.5, 10.5)
            ctx.arc(9.5, 15, 4.5, -Math.PI / 2, Math.PI / 2, true)
            ctx.lineTo(13, 19.5)
            ctx.stroke()
            break

        case "trash":
            ctx.moveTo(4.5, 6.5); ctx.lineTo(19.5, 6.5)
            ctx.moveTo(9, 6.5); ctx.lineTo(9, 4.5); ctx.quadraticCurveTo(9, 3.5, 10, 3.5)
            ctx.lineTo(14, 3.5); ctx.quadraticCurveTo(15, 3.5, 15, 4.5); ctx.lineTo(15, 6.5)
            ctx.moveTo(6.5, 6.5); ctx.lineTo(7.4, 19); ctx.quadraticCurveTo(7.5, 20.5, 9, 20.5)
            ctx.lineTo(15, 20.5); ctx.quadraticCurveTo(16.5, 20.5, 16.6, 19); ctx.lineTo(17.5, 6.5)
            ctx.moveTo(10.2, 10.5); ctx.lineTo(10.2, 16.5)
            ctx.moveTo(13.8, 10.5); ctx.lineTo(13.8, 16.5)
            ctx.stroke()
            break

        case "minus":
            ctx.moveTo(5.5, 12); ctx.lineTo(18.5, 12)
            ctx.stroke()
            break

        case "plus":
            ctx.moveTo(12, 5.5); ctx.lineTo(12, 18.5)
            ctx.moveTo(5.5, 12); ctx.lineTo(18.5, 12)
            ctx.stroke()
            break

        case "continue":
            ctx.moveTo(4, 12); ctx.lineTo(14, 12)
            ctx.moveTo(10, 8); ctx.lineTo(14.5, 12); ctx.lineTo(10, 16)
            ctx.moveTo(16.5, 6); ctx.lineTo(19, 6); ctx.quadraticCurveTo(20, 6, 20, 7)
            ctx.lineTo(20, 17); ctx.quadraticCurveTo(20, 18, 19, 18); ctx.lineTo(16.5, 18)
            ctx.stroke()
            break

        case "check":
            ctx.moveTo(5.5, 12.5); ctx.lineTo(10, 17); ctx.lineTo(19, 7.5)
            ctx.stroke()
            break

        case "close":
            ctx.moveTo(6.5, 6.5); ctx.lineTo(17.5, 17.5)
            ctx.moveTo(17.5, 6.5); ctx.lineTo(6.5, 17.5)
            ctx.stroke()
            break

        case "chevrons-lr":
            ctx.moveTo(9.5, 7.5); ctx.lineTo(5, 12); ctx.lineTo(9.5, 16.5)
            ctx.moveTo(14.5, 7.5); ctx.lineTo(19, 12); ctx.lineTo(14.5, 16.5)
            ctx.stroke()
            break

        case "batch":
            ctx.roundedRect(4, 4, 7, 7, 1.5, 1.5)
            ctx.roundedRect(13, 4, 7, 7, 1.5, 1.5)
            ctx.roundedRect(4, 13, 7, 7, 1.5, 1.5)
            ctx.roundedRect(13, 13, 7, 7, 1.5, 1.5)
            ctx.stroke()
            break

        case "bookmark":
            ctx.moveTo(6.5, 4.5)
            ctx.quadraticCurveTo(6.5, 3.5, 7.5, 3.5)
            ctx.lineTo(16.5, 3.5)
            ctx.quadraticCurveTo(17.5, 3.5, 17.5, 4.5)
            ctx.lineTo(17.5, 20)
            ctx.lineTo(12, 16.5)
            ctx.lineTo(6.5, 20)
            ctx.closePath()
            ctx.stroke()
            break

        case "refresh":
            ctx.arc(12, 12, 7.2, -Math.PI * 0.78, Math.PI * 0.85, false)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(15.5, 4.2); ctx.lineTo(19.2, 5.6); ctx.lineTo(17.8, 9.2)
            ctx.stroke()
            break
        }
    }
}
