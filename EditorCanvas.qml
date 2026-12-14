import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: canvas
    required property QtObject editor
    required property var document
    property bool showMask: true
    property bool cropMode: false
    property rect selection: Qt.rect(0, 0, 0, 0)
    property bool panMode: false
    property bool spacePan: false
    readonly property bool effectivePan: panMode || spacePan
    readonly property bool comparing: canvas.document.view === "compare"
    readonly property real fitScale: canvas.document.hasImage
                                     ? Math.max(0.01, Math.min((width - 64) / canvas.document.imageWidth,
                                                             (height - 56) / canvas.document.imageHeight, 1))
                                     : 1
    readonly property real displayScale: fitScale * zoom
    property real zoom: 1
    property real panX: 0
    property real panY: 0
    property real split: 0.5
    readonly property string resultSource: canvas.document.resultUrl
    property string gesture: ""
    property point previous: Qt.point(0, 0)
    property point firstPoint: Qt.point(0, 0)
    property point lastPoint: Qt.point(0, 0)
    property int hoveredBox: -1
    clip: true

    function resetZoom() {
        zoom = 1
        panX = 0
        panY = 0
    }

    function zoomToActual() {
        if (!canvas.document.hasImage)
            return
        zoom = Math.min(12, Math.max(0.25, 1 / fitScale))
        panX = 0
        panY = 0
        clampPan()
    }

    function clampPan() {
        if (!canvas.document.hasImage) {
            panX = 0
            panY = 0
            return
        }
        const boundX = Math.max(0, (canvas.document.imageWidth * displayScale - width) / 2 + 48)
        const boundY = Math.max(0, (canvas.document.imageHeight * displayScale - height) / 2 + 48)
        panX = Math.min(boundX, Math.max(-boundX, panX))
        panY = Math.min(boundY, Math.max(-boundY, panY))
    }

    function zoomAt(x, y, factor) {
        const next = Math.min(12, Math.max(0.25, zoom * factor))
        const ratio = next / zoom
        const dx = x - width / 2
        const dy = y - height / 2
        zoom = next
        panX = (panX - dx) * ratio + dx
        panY = (panY - dy) * ratio + dy
        clampPan()
    }

    function normalizedPoint(x, y) {
        return Qt.point(Math.min(1, Math.max(0, (x - imageLayer.x) / imageLayer.width)),
                        Math.min(1, Math.max(0, (y - imageLayer.y) / imageLayer.height)))
    }

    function boxIndexAt(nx, ny) {
        const boxes = canvas.document.boxes || []
        for (let i = boxes.length - 1; i >= 0; i--) {
            const b = boxes[i]
            if (nx >= b[0] && nx <= b[2] && ny >= b[1] && ny <= b[3])
                return i
        }
        return -1
    }

    onWidthChanged: clampPan()
    onHeightChanged: clampPan()
    onResultSourceChanged: split = 0.5

    Connections {
        target: canvas.editor
        function onSourceChanged() {
            canvas.gesture = ""
            canvas.panMode = false
            canvas.hoveredBox = -1
            canvas.resetZoom()
        }
    }

    Item {
        id: imageLayer
        objectName: "imageLayer"
        visible: canvas.document.hasImage
        x: Math.round((canvas.width - width) / 2 + canvas.panX)
        y: Math.round((canvas.height - height) / 2 + canvas.panY)
        width: canvas.document.imageWidth * canvas.displayScale
        height: canvas.document.imageHeight * canvas.displayScale

        // Soft outer elevation ring
        Rectangle {
            anchors.fill: parent
            anchors.margins: -6
            radius: 6
            color: "#38000000"
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            color: "#161922"
            border.color: "#2C3242"
            border.width: 1
        }

        Image {
            objectName: "resultPreview"
            anchors.fill: parent
            source: canvas.document.resultUrl
            visible: canvas.document.view !== "source"
            cache: false
            mipmap: true
            smooth: true
        }

        Item {
            width: canvas.comparing ? imageLayer.width * canvas.split : imageLayer.width
            height: parent.height
            visible: canvas.document.view !== "result"
            clip: canvas.comparing
            Image {
                objectName: "sourcePreview"
                width: imageLayer.width
                height: imageLayer.height
                source: canvas.document.sourceUrl
                cache: false
                mipmap: true
                smooth: true
            }
        }

        Image {
            anchors.fill: parent
            source: canvas.document.overlay || ""
            visible: canvas.showMask
            opacity: 0.72
            cache: false
            mipmap: true
        }

        // Committed selection boxes
        Repeater {
            model: canvas.document.view === "source" || canvas.document.view === "search" ? canvas.document.boxes : []
            delegate: Rectangle {
                id: boxItem
                required property var modelData
                required property int index
                readonly property bool isHovered: canvas.hoveredBox === index && !canvas.document.busy && canvas.gesture === ""

                x: modelData[0] * imageLayer.width
                y: modelData[1] * imageLayer.height
                width: (modelData[2] - modelData[0]) * imageLayer.width
                height: (modelData[3] - modelData[1]) * imageLayer.height
                color: canvas.document.overlay !== undefined ? "transparent" : isHovered ? "#38F16666" : "#2AF16666"
                border.color: canvas.document.overlay !== undefined ? "#8BAAFF" : isHovered ? "#FFB6AC" : "#FF8880"
                border.width: isHovered ? 2 : 1.5
                radius: 2

                // Outer dark hairline for visibility on bright anime backgrounds
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -1
                    color: "transparent"
                    border.color: "#70000000"
                    border.width: 1
                    radius: 3
                }

                // Subtle index tag on top-left when box is large enough
                Rectangle {
                    visible: boxItem.width >= 38 && boxItem.height >= 22
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 4
                    implicitWidth: idxText.implicitWidth + 8
                    implicitHeight: 16
                    radius: 4
                    color: "#CC141720"
                    Label {
                        id: idxText
                        anchors.centerIn: parent
                        text: "#" + (boxItem.index + 1)
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: "#F4F4F5"
                    }
                }
            }
        }

        Item {
            anchors.fill: parent
            visible: canvas.cropMode && canvas.selection.width > 0 && !draftBox.visible
            Rectangle {
                id: kept
                x: canvas.selection.x * canvas.displayScale
                y: canvas.selection.y * canvas.displayScale
                width: canvas.selection.width * canvas.displayScale
                height: canvas.selection.height * canvas.displayScale
                color: "transparent"
                border.color: "white"
            }
            Rectangle { width: parent.width; height: kept.y; color: "#99000000" }
            Rectangle { width: parent.width; y: kept.y + kept.height; height: parent.height - y; color: "#99000000" }
            Rectangle { width: kept.x; y: kept.y; height: kept.height; color: "#99000000" }
            Rectangle { x: kept.x + kept.width; width: parent.width - x; y: kept.y; height: kept.height; color: "#99000000" }
        }

        // Active drag box + live pixel dimensions pill
        Rectangle {
            id: draftBox
            visible: canvas.gesture === "box"
            x: Math.min(canvas.firstPoint.x, canvas.lastPoint.x) * imageLayer.width
            y: Math.min(canvas.firstPoint.y, canvas.lastPoint.y) * imageLayer.height
            width: Math.abs(canvas.lastPoint.x - canvas.firstPoint.x) * imageLayer.width
            height: Math.abs(canvas.lastPoint.y - canvas.firstPoint.y) * imageLayer.height
            color: canvas.cropMode ? "transparent" : "#38F16666"
            border.color: canvas.cropMode ? "white" : "#FFA198"
            border.width: 1.5
            radius: 2

            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                color: "transparent"
                border.color: "#70000000"
                border.width: 1
                radius: 3
            }

            Rectangle {
                readonly property int pxW: Math.round(Math.abs(canvas.lastPoint.x - canvas.firstPoint.x) * canvas.document.imageWidth)
                readonly property int pxH: Math.round(Math.abs(canvas.lastPoint.y - canvas.firstPoint.y) * canvas.document.imageHeight)
                visible: draftBox.visible && (pxW > 4 || pxH > 4)
                x: Math.max(0, Math.min(imageLayer.width - width - draftBox.x, (draftBox.width - width) / 2))
                y: draftBox.y + draftBox.height + 28 < imageLayer.height ? draftBox.height + 6 : -26
                implicitWidth: dimLabel.implicitWidth + 12
                implicitHeight: 20
                radius: 5
                color: "#E6141720"
                border.color: "#3B455E"
                border.width: 1
                Label {
                    id: dimLabel
                    anchors.centerIn: parent
                    text: parent.pxW + " × " + parent.pxH + " px"
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: "#E8EEFA"
                }
            }
        }

        // Before / After split divider
        Item {
            visible: canvas.comparing
            x: Math.round(imageLayer.width * canvas.split) - 1
            width: 2
            height: parent.height

            Rectangle {
                x: -1
                width: 4
                height: parent.height
                color: "#60000000"
            }
            Rectangle {
                anchors.fill: parent
                color: "#F4F6FA"
            }
            Rectangle {
                width: 34
                height: 34
                anchors.centerIn: parent
                radius: 17
                color: "#EB171B24"
                border.color: "#E8EDF7"
                border.width: 1.5
                VectorIcon {
                    anchors.centerIn: parent
                    name: "chevrons-lr"
                    color: "#F4F6FA"
                    implicitWidth: 16
                    implicitHeight: 16
                }
            }
        }
    }

    MouseArea {
        id: surface
        objectName: "imageInteraction"
        anchors.fill: parent
        enabled: canvas.document.hasImage
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: canvas.gesture === "pan" ? Qt.ClosedHandCursor
                   : canvas.effectivePan ? Qt.OpenHandCursor
                   : canvas.comparing ? Qt.SplitHCursor
                   : canvas.document.view === "source" && !canvas.document.busy ? Qt.CrossCursor
                   : Qt.ArrowCursor

        onPressed: mouse => {
            canvas.previous = Qt.point(mouse.x, mouse.y)
            if (mouse.button === Qt.MiddleButton || canvas.effectivePan) {
                canvas.gesture = "pan"
                return
            }
            if (mouse.x < imageLayer.x || mouse.x > imageLayer.x + imageLayer.width
                    || mouse.y < imageLayer.y || mouse.y > imageLayer.y + imageLayer.height) {
                mouse.accepted = false
                return
            }
            const point = canvas.normalizedPoint(mouse.x, mouse.y)
            if (mouse.button === Qt.RightButton) {
                if (!canvas.document.busy && canvas.document.view === "source") {
                    const hit = canvas.boxIndexAt(point.x, point.y)
                    if (hit >= 0) {
                        canvas.editor.removeBox(hit)
                        canvas.hoveredBox = -1
                    }
                }
                return
            }
            if (canvas.comparing) {
                canvas.gesture = "compare"
                canvas.split = point.x
            } else if (!canvas.document.busy && canvas.document.view === "source") {
                canvas.gesture = "box"
                canvas.firstPoint = point
                canvas.lastPoint = point
            }
        }

        onPositionChanged: mouse => {
            if (canvas.gesture === "pan") {
                canvas.panX += mouse.x - canvas.previous.x
                canvas.panY += mouse.y - canvas.previous.y
                canvas.previous = Qt.point(mouse.x, mouse.y)
                canvas.clampPan()
            } else if (canvas.gesture === "box") {
                canvas.lastPoint = canvas.normalizedPoint(mouse.x, mouse.y)
            } else if (canvas.gesture === "compare") {
                canvas.split = canvas.normalizedPoint(mouse.x, mouse.y).x
            } else if (canvas.document.view === "source" && !canvas.document.busy) {
                if (mouse.x >= imageLayer.x && mouse.x <= imageLayer.x + imageLayer.width
                        && mouse.y >= imageLayer.y && mouse.y <= imageLayer.y + imageLayer.height) {
                    const pt = canvas.normalizedPoint(mouse.x, mouse.y)
                    canvas.hoveredBox = canvas.boxIndexAt(pt.x, pt.y)
                } else {
                    canvas.hoveredBox = -1
                }
            }
        }

        onExited: canvas.hoveredBox = -1

        onReleased: mouse => {
            if (canvas.gesture === "box") {
                const end = canvas.normalizedPoint(mouse.x, mouse.y)
                if (canvas.cropMode) {
                    const x1 = Math.round(canvas.firstPoint.x * canvas.document.imageWidth)
                    const x2 = Math.round(end.x * canvas.document.imageWidth)
                    const y1 = Math.round(canvas.firstPoint.y * canvas.document.imageHeight)
                    const y2 = Math.round(end.y * canvas.document.imageHeight)
                    if (x1 !== x2 && y1 !== y2)
                        canvas.selection = Qt.rect(Math.min(x1, x2), Math.min(y1, y2),
                                                   Math.abs(x2 - x1), Math.abs(y2 - y1))
                } else {
                    canvas.editor.addBox(canvas.firstPoint.x, canvas.firstPoint.y, end.x, end.y)
                }
            }
            canvas.gesture = ""
        }

        onCanceled: canvas.gesture = ""

        onWheel: wheel => {
            const delta = wheel.angleDelta.y || wheel.pixelDelta.y * 3
            if (delta)
                canvas.zoomAt(wheel.x, wheel.y, Math.pow(1.2, delta / 120))
        }
    }

    // Floating hover delete button for hovered box (above MouseArea so it's clickable)
    Item {
        visible: canvas.document.hasImage && canvas.document.view === "source"
                 && !canvas.document.busy && canvas.gesture === "" && canvas.hoveredBox >= 0
                 && canvas.hoveredBox < canvas.document.boxes.length
        readonly property var box: visible ? canvas.document.boxes[canvas.hoveredBox] : [0, 0, 0, 0]
        x: imageLayer.x + box[2] * imageLayer.width - 11
        y: imageLayer.y + box[1] * imageLayer.height - 11
        width: 22
        height: 22

        Rectangle {
            anchors.fill: parent
            radius: 11
            color: delMouse.containsMouse ? "#EF4444" : "#E6181C26"
            border.color: delMouse.containsMouse ? "#FCA5A5" : "#4A556E"
            border.width: 1
            VectorIcon {
                anchors.centerIn: parent
                name: "close"
                color: "#FFFFFF"
                implicitWidth: 11
                implicitHeight: 11
            }
            MouseArea {
                id: delMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (canvas.hoveredBox >= 0) {
                        canvas.editor.removeBox(canvas.hoveredBox)
                        canvas.hoveredBox = -1
                    }
                }
            }
        }
    }

    // Floating comparison badges
    RowLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 18
        visible: canvas.comparing

        Rectangle {
            implicitWidth: beforeLabel.implicitWidth + 18
            implicitHeight: 26
            radius: 13
            color: "#D9151821"
            border.color: "#2F3545"
            border.width: 1
            opacity: canvas.split > 0.08 ? 1 : 0.35
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Label {
                id: beforeLabel
                anchors.centerIn: parent
                text: canvas.document.round > 1 ? "本轮底图" : "修复前"
                color: "#E6EAF2"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }
        Item { Layout.fillWidth: true }
        Rectangle {
            implicitWidth: afterLabel.implicitWidth + 18
            implicitHeight: 26
            radius: 13
            color: "#D9151821"
            border.color: "#3B5387"
            border.width: 1
            opacity: canvas.split < 0.92 ? 1 : 0.35
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Label {
                id: afterLabel
                anchors.centerIn: parent
                text: "修复后"
                color: "#B4CEFF"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }
    }

    // Floating GPU busy pill
    Rectangle {
        visible: canvas.document.busy
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 18
        implicitWidth: busyRow.implicitWidth + 24
        implicitHeight: 36
        radius: 18
        color: "#EB171B24"
        border.color: "#3D4F7A"
        border.width: 1

        RowLayout {
            id: busyRow
            anchors.centerIn: parent
            spacing: 10
            BusyIndicator {
                running: canvas.document.busy
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                palette.dark: "#6D9BFF"
            }
            Label {
                text: canvas.document.status
                color: "#EEF2FA"
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
    }
}
