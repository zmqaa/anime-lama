import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

ApplicationWindow {
    id: window
    required property QtObject editor
    readonly property var ui: editor.state
    readonly property bool canRepair: !ui.busy && ui.boxes.length > 0
    readonly property bool canExport: !ui.busy && ui.hasResult
    readonly property color bgBase: "#141416"
    readonly property color bgChrome: "#1D1D20"
    readonly property color bgElevated: "#252528"
    readonly property color borderSubtle: "#303034"
    readonly property color borderStrong: "#3A3A40"
    readonly property color textPrimary: "#E7E7EB"
    readonly property color textSecondary: "#B5B5BD"
    readonly property color textMuted: "#9999A3"
    readonly property color accent: "#8BAAFF"

    property string toastText: ""
    property bool toastVisible: false

    width: 1280
    height: 800
    minimumWidth: 880
    minimumHeight: 580
    visible: true
    title: ui.hasImage ? ui.fileName + " — Anime LaMa" : "Anime LaMa"
    color: bgBase
    font.family: "Microsoft YaHei UI"
    palette.window: "#252528"
    palette.base: "#252528"
    palette.text: "#E7E7EB"
    palette.windowText: "#E7E7EB"
    palette.buttonText: "#E7E7EB"
    palette.highlight: "#34466C"
    palette.highlightedText: "#FFFFFF"

    onClosing: close => { close.accepted = editor.canClose() }
    onActiveChanged: {
        if (!active)
            canvas.spacePan = false
    }

    function chooseOutput() {
        if (canExport) {
            saveDialog.selectedFile = editor.suggestedOutput()
            saveDialog.open()
        }
    }

    function showToast(text) {
        if (!text)
            return
        toastText = text
        toastVisible = true
        toastTimer.restart()
    }

    Timer {
        id: toastTimer
        interval: 2400
        onTriggered: window.toastVisible = false
    }

    // Global keyboard shortcuts
    Shortcut { sequence: "Ctrl+O"; enabled: !window.ui.busy; onActivated: openDialog.open() }
    Shortcut { sequence: "Ctrl+V"; enabled: !window.ui.busy; onActivated: window.editor.paste() }
    Shortcut { sequences: ["Return", "Enter"]; enabled: window.canRepair; onActivated: window.editor.run() }
    Shortcut { sequence: "Ctrl+Z"; enabled: !window.ui.busy && window.ui.canUndo; onActivated: window.editor.undo() }
    Shortcut {
        sequences: ["Ctrl+Y", "Ctrl+Shift+Z"]
        enabled: !window.ui.busy && window.ui.canRedo
        onActivated: window.editor.redo()
    }
    Shortcut { sequence: "Ctrl+C"; enabled: window.ui.canCopy; onActivated: window.editor.copy() }
    Shortcut { sequence: "Ctrl+S"; enabled: window.canExport; onActivated: window.chooseOutput() }
    Shortcut { sequence: "Ctrl+0"; enabled: window.ui.hasImage; onActivated: canvas.resetZoom() }
    Shortcut { sequence: "Ctrl+1"; enabled: window.ui.hasImage; onActivated: canvas.zoomToActual() }
    Shortcut { sequence: "1"; enabled: window.ui.hasResult; onActivated: window.editor.setView("source") }
    Shortcut { sequence: "2"; enabled: window.ui.hasResult; onActivated: window.editor.setView("compare") }
    Shortcut { sequence: "3"; enabled: window.ui.hasResult; onActivated: window.editor.setView("result") }
    Shortcut {
        sequence: "B"
        enabled: window.ui.hasImage && window.ui.view === "source"
        onActivated: canvas.panMode = false
    }
    Shortcut {
        sequence: "H"
        enabled: window.ui.hasImage && window.ui.view === "source"
        onActivated: canvas.panMode = true
    }
    Shortcut {
        sequence: "Left"
        enabled: canvas.comparing
        onActivated: canvas.split = Math.max(0, canvas.split - 0.05)
    }
    Shortcut {
        sequence: "Right"
        enabled: canvas.comparing
        onActivated: canvas.split = Math.min(1, canvas.split + 0.05)
    }

    // Dialogs
    FileDialog {
        id: openDialog
        title: "打开图片"
        nameFilters: ["图片 (*.png *.jpg *.jpeg *.webp *.bmp)", "所有文件 (*)"]
        onAccepted: window.editor.openFile(selectedFile)
    }
    FileDialog {
        id: saveDialog
        title: "导出修复结果"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "png"
        nameFilters: ["PNG (*.png)"]
        onAccepted: window.editor.save(selectedFile)
    }
    FileDialog {
        id: batchDialog
        property bool subtitles: true
        title: subtitles ? "选择图片 · 未检测到字幕时保留原图" : "选择图片 · 每张均修复整个框选区域"
        fileMode: FileDialog.OpenFiles
        nameFilters: openDialog.nameFilters
        onAccepted: batchDestination.open()
    }
    FolderDialog {
        id: batchDestination
        title: "选择批量输出目录"
        onAccepted: window.editor.batch(batchDialog.selectedFiles, selectedFolder, batchDialog.subtitles)
    }
    Popup {
        id: batchProgress
        readonly property var task: window.ui.batch
        anchors.centerIn: Overlay.overlay
        visible: !!task.total
        modal: true
        focus: true
        closePolicy: Popup.NoAutoClose
        width: 420
        padding: 22
        background: Rectangle {
            color: window.bgElevated
            border.color: window.borderStrong
            radius: 7
        }
        contentItem: ColumnLayout {
            spacing: 14
            RowLayout {
                Label {
                    Layout.fillWidth: true
                    text: batchProgress.task.mode || ""
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: window.textPrimary
                }
                Label {
                    text: (batchProgress.task.done || 0) + " / " + (batchProgress.task.total || 0)
                    color: window.textSecondary
                }
            }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: batchProgress.task.name || ""
                color: window.textSecondary
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color: window.borderStrong
                Rectangle {
                    width: parent.width * (batchProgress.task.done || 0) / (batchProgress.task.total || 1)
                    height: parent.height
                    radius: 2
                    color: window.accent
                }
            }
            RowLayout {
                Label {
                    Layout.fillWidth: true
                    text: batchProgress.task.counts || ""
                    color: window.textSecondary
                }
                EditorButton {
                    text: batchProgress.task.stopping ? "当前图片完成后停止" : "取消"
                    emphasis: "outline"
                    enabled: !batchProgress.task.stopping
                    onClicked: window.editor.cancelBatch()
                }
            }
        }
    }
    MessageDialog {
        id: notice
        buttons: MessageDialog.Ok
    }
    Connections {
        target: window.editor
        function onMessage(title, message) {
            notice.title = title
            notice.text = message
            notice.open()
        }
        function onToast(text) {
            window.showToast(text)
        }
    }

    // Hold Space to temporarily pan the canvas
    Item {
        id: keyCatcher
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space && !event.isAutoRepeat && window.ui.hasImage) {
                canvas.spacePan = true
                event.accepted = true
            }
        }
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Space && !event.isAutoRepeat) {
                canvas.spacePan = false
                event.accepted = true
            }
        }
    }

    component Divider: Rectangle {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 16
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        color: window.borderStrong
    }

    component ToolEntry: MenuItem {
        id: entry
        implicitHeight: 32
        hoverEnabled: true
        indicator: null
        contentItem: RowLayout {
            spacing: 10
            VectorIcon {
                name: entry.checkable ? (entry.checked ? "check" : "") : entry.icon.name
                color: entry.checked ? window.accent : window.textSecondary
                implicitWidth: 16
                implicitHeight: 16
            }
            Label {
                Layout.fillWidth: true
                text: entry.text
                font.pixelSize: 13
                color: window.textPrimary
            }
            opacity: entry.enabled ? 1 : 0.45
        }
        background: Rectangle {
            radius: 4
            color: entry.highlighted && entry.enabled ? window.borderStrong : "transparent"
        }
    }

    header: Rectangle {
        visible: window.ui.hasImage || window.ui.presetCount > 0
        height: 46
        color: window.bgChrome
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: window.borderSubtle
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 3
            RowLayout {
                visible: window.ui.hasImage
                spacing: 2
                EditorButton {
                    compact: true
                    text: window.width < 1000 ? "" : "打开"
                    iconName: "open"
                    tooltip: "打开本地图片 (Ctrl+O)"
                    enabled: !window.ui.busy
                    onClicked: openDialog.open()
                }

                EditorButton {
                    compact: true
                    text: window.width < 1000 ? "" : "粘贴"
                    iconName: "paste"
                    tooltip: "从剪贴板粘贴截图 (Ctrl+V)"
                    enabled: !window.ui.busy
                    onClicked: window.editor.paste()
                }
                Divider {}
            }
            RowLayout {
                visible: window.ui.hasResult
                spacing: 2
                EditorButton {
                    compact: true
                    text: window.ui.round > 1 ? "底图" : "原图"
                    tooltip: "快捷键 1"
                    checked: window.ui.view === "source"
                    onClicked: window.editor.setView("source")
                }
                EditorButton {
                    compact: true
                    text: "对比"
                    tooltip: "快捷键 2 · 左右键微调分界"
                    checked: window.ui.view === "compare"
                    onClicked: window.editor.setView("compare")
                }
                EditorButton {
                    compact: true
                    text: "结果"
                    tooltip: "快捷键 3"
                    checked: window.ui.view === "result"
                    onClicked: window.editor.setView("result")
                }
            }
            Divider { visible: window.ui.hasResult && window.ui.view === "source" }
            RowLayout {
                visible: window.ui.hasImage && window.ui.view === "source"
                spacing: 2
                EditorButton {
                    compact: true
                    text: "框选"
                    iconName: "box"
                    tooltip: "框选字幕区域 (B) · 右键框内可删除"
                    checked: !canvas.effectivePan
                    onClicked: canvas.panMode = false
                }
                EditorButton {
                    compact: true
                    text: "平移"
                    iconName: "pan"
                    tooltip: "平移画布 (H 或按住 Space)"
                    checked: canvas.effectivePan
                    onClicked: canvas.panMode = true
                }
                Divider {}
                EditorButton {
                    compact: true
                    iconName: "undo"
                    tooltip: "撤销 (Ctrl+Z)"
                    enabled: !window.ui.busy && window.ui.canUndo
                    onClicked: window.editor.undo()
                }
                EditorButton {
                    compact: true
                    iconName: "redo"
                    tooltip: "重做 (Ctrl+Y)"
                    enabled: !window.ui.busy && window.ui.canRedo
                    onClicked: window.editor.redo()
                }
                EditorButton {
                    compact: true
                    iconName: "trash"
                    emphasis: "danger"
                    tooltip: "清空所有框选"
                    enabled: window.canRepair
                    onClicked: window.editor.clear()
                }
            }

            Item { Layout.fillWidth: true }
            EditorButton {
                objectName: "repairMode"
                visible: window.ui.hasImage && !window.ui.hasResult
                enabled: !window.ui.busy
                compact: true
                text: window.ui.subtitleMode ? "字幕消除" : "区域消除"
                trailingIcon: "chevron-down"
                checked: modeMenu.visible
                tooltip: window.ui.subtitleMode ? "优先提取浅色字幕，识别失败时修复整框" : "修复整个矩形选区"
                onClicked: modeMenu.open()
                Menu {
                    id: modeMenu
                    x: parent.width - width
                    y: parent.height + 6
                    width: 205
                    padding: 6
                    background: Rectangle {
                        color: window.bgElevated
                        border.color: window.borderStrong
                        radius: 6
                    }
                    ToolEntry {
                        text: "字幕消除（提取文字）"
                        checkable: true
                        checked: window.ui.subtitleMode
                        onTriggered: window.editor.setSubtitleMode(true)
                    }
                    ToolEntry {
                        text: "区域消除（整个选区）"
                        checkable: true
                        checked: !window.ui.subtitleMode
                        onTriggered: window.editor.setSubtitleMode(false)
                    }
                }
            }
            EditorButton {
                id: toolsBtn
                text: "工具"
                compact: true
                trailingIcon: "chevron-down"
                checked: toolsMenu.visible
                onClicked: toolsMenu.open()

                Menu {
                    id: toolsMenu
                    x: parent.width - width
                    y: parent.height + 6
                    width: 244
                    padding: 6
                    background: Rectangle {
                        color: window.bgElevated
                        border.color: window.borderStrong
                        border.width: 1
                        radius: 6
                    }

                    ToolEntry {
                        text: "保存当前框选为预设"
                        icon.name: "bookmark"
                        enabled: window.canRepair
                        onTriggered: window.editor.savePreset()
                    }
                    ToolEntry {
                        text: window.ui.presetCount ? "新图复用预设 · " + window.ui.presetCount + " 处" : "新图复用预设"
                        enabled: !window.ui.busy && window.ui.presetCount > 0
                        checkable: true
                        checked: window.ui.usePreset
                        onTriggered: window.editor.setUsePreset(checked)
                    }
                    ToolEntry {
                        text: "批量字幕消除…"
                        icon.name: "batch"
                        enabled: window.canRepair || (!window.ui.busy && window.ui.presetCount > 0)
                        onTriggered: {
                            batchDialog.subtitles = true
                            batchDialog.open()
                        }
                    }
                    ToolEntry {
                        text: "批量区域消除（整框）…"
                        icon.name: "batch"
                        enabled: window.canRepair || (!window.ui.busy && window.ui.presetCount > 0)
                        onTriggered: {
                            batchDialog.subtitles = false
                            batchDialog.open()
                        }
                    }
                    MenuSeparator {
                        padding: 4
                        topPadding: 5
                        bottomPadding: 5
                        contentItem: Rectangle {
                            implicitWidth: 220
                            implicitHeight: 1
                            color: window.borderStrong
                        }
                    }
                    ToolEntry {
                        text: "复制结果"
                        icon.name: "copy"
                        enabled: window.ui.canCopy
                        onTriggered: window.editor.copy()
                    }
                    ToolEntry {
                        text: "重新修复"
                        icon.name: "refresh"
                        enabled: window.canExport && window.canRepair
                        onTriggered: window.editor.run()
                    }
                    ToolEntry {
                        visible: window.ui.hasResult
                        text: window.ui.subtitleMode ? "改用区域消除重修" : "改用字幕消除重修"
                        icon.name: "refresh"
                        enabled: window.canExport && window.canRepair
                        onTriggered: {
                            window.editor.setSubtitleMode(!window.ui.subtitleMode)
                            window.editor.run()
                        }
                    }
                }
            }
            RowLayout {
                visible: window.ui.hasResult
                spacing: 2
                EditorButton {
                    compact: true
                    text: "继续修复"
                    iconName: "continue"
                    tooltip: "以当前结果为底图进行下一轮补修"
                    enabled: window.canExport
                    onClicked: window.editor.continueRepair()
                }
                EditorButton {
                    compact: true
                    iconName: "copy"
                    text: window.width < 1000 ? "" : "复制"
                    tooltip: "复制结果 (Ctrl+C)"
                    enabled: window.ui.canCopy
                    onClicked: window.editor.copy()
                }

            }
            EditorButton {
                objectName: "primaryAction"
                visible: window.ui.hasImage
                compact: true
                Layout.leftMargin: 6
                Layout.preferredWidth: 84
                text: window.ui.busy ? "处理中…" : window.ui.hasResult ? "导出 PNG" : "修复"
                tooltip: window.ui.hasResult ? "导出 PNG (Ctrl+S)" : "修复选区 (Enter)"
                emphasis: "primary"
                enabled: window.canRepair || window.canExport
                onClicked: window.ui.hasResult ? window.chooseOutput() : window.editor.run()
            }
        }
    }

    EditorCanvas {
        id: canvas
        objectName: "editorCanvas"
        anchors.fill: parent
        clip: true
        editor: window.editor
        document: window.ui
    }

    ColumnLayout {
        visible: !window.ui.hasImage && !fileDrop.containsDrag
        anchors.centerIn: parent
        spacing: 20
        Label {
            Layout.alignment: Qt.AlignHCenter
            text: "将图片拖到此处"
            color: window.textPrimary
            font.pixelSize: 19
            font.weight: Font.Medium
        }
        RowLayout {
            spacing: 12
            EditorButton {
                text: "打开图片"
                iconName: "open"
                hint: "Ctrl+O"
                emphasis: "outline"
                enabled: !window.ui.busy
                onClicked: openDialog.open()
            }
            EditorButton {
                text: "粘贴截图"
                iconName: "paste"
                hint: "Ctrl+V"
                emphasis: "outline"
                enabled: !window.ui.busy
                onClicked: window.editor.paste()
            }
        }
    }

    // File drop zone overlay
    DropArea {
        id: fileDrop
        anchors.fill: parent
        enabled: !window.ui.busy
        onEntered: drag => {
            drag.accepted = drag.hasUrls && drag.urls.length > 0 && String(drag.urls[0]).startsWith("file:")
        }
        onDropped: drop => {
            if (drop.hasUrls && drop.urls.length > 0) {
                window.editor.openFile(drop.urls[0])
                drop.acceptProposedAction()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 12
        visible: fileDrop.containsDrag
        color: "#285B88FF"
        border.color: "#7AA4FF"
        border.width: 2
        radius: 6

        Rectangle {
            anchors.centerIn: parent
            implicitWidth: dropLabel.implicitWidth + 32
            implicitHeight: 42
            radius: 6
            color: "#EB141822"
            border.color: "#6D9BFF"
            border.width: 1
            Label {
                id: dropLabel
                anchors.centerIn: parent
                text: "松开鼠标以载入图片"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: "#EEF2FA"
            }
        }
    }

    footer: Rectangle {
        visible: window.ui.hasImage || window.ui.busy || window.toastVisible
                 || window.ui.status !== "首次修复时加载模型" || window.ui.usePreset
        height: 30
        color: window.bgChrome

        Rectangle {
            width: parent.width
            height: 1
            color: window.borderSubtle
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12
            Label {
                Layout.fillWidth: true
                text: window.toastVisible ? window.toastText : window.ui.status
                color: window.toastVisible || window.ui.busy ? window.accent : window.textSecondary
                font.pixelSize: 12
                elide: Text.ElideRight
            }
            Label {
                visible: window.ui.round > 1
                text: "第 " + window.ui.round + " 轮"
                color: window.textSecondary
                font.pixelSize: 12
            }
            Label {
                visible: window.ui.usePreset && window.ui.presetCount > 0
                text: "预设 " + window.ui.presetCount + " 处"
                color: window.textSecondary
                font.pixelSize: 12
            }
            Label {
                visible: window.ui.hasImage && window.ui.boxes.length > 0
                text: window.ui.boxes.length + " 处框选"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: window.textSecondary
            }

            Label {
                visible: window.ui.hasImage
                text: window.ui.imageWidth + " × " + window.ui.imageHeight
                font.family: "Segoe UI"
                font.pixelSize: 12
                color: window.textMuted
            }

            Label {
                visible: window.ui.inference !== ""
                text: window.ui.inference
                font.pixelSize: 12
                color: window.textMuted
            }
            RowLayout {
                visible: window.ui.hasImage
                spacing: 0
                // Zoom controls
                EditorButton {
                    compact: true
                    implicitHeight: 26
                    iconName: "minus"
                    Accessible.name: "缩小"
                    tooltip: "缩小"
                    enabled: canvas.zoom > 0.25
                    onClicked: canvas.zoomAt(canvas.width / 2, canvas.height / 2, 1 / 1.25)
                }
                EditorButton {
                    compact: true
                    implicitHeight: 26
                    text: Math.round(canvas.displayScale * 100) + "%"
                    Accessible.name: text + " · 恢复适合窗口"
                    tooltip: "点击适合窗口 (Ctrl+0) · 100% 原始尺寸 (Ctrl+1)"
                    implicitWidth: 58
                    onClicked: canvas.resetZoom()
                }
                EditorButton {
                    compact: true
                    implicitHeight: 26
                    iconName: "plus"
                    Accessible.name: "放大"
                    tooltip: "放大"
                    enabled: canvas.zoom < 12
                    onClicked: canvas.zoomAt(canvas.width / 2, canvas.height / 2, 1.25)
                }
            }
        }
    }
}
