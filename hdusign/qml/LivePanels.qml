import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

Item {
    id: panels
    property bool compact: false
    property int readingSize: 24
    readonly property var view: appController.state
    height: speechPanel.height + codeCard.height

    Item {
        id: speechPanel
        objectName: "speechPanel"
        width: parent.width
        height: Math.max(panels.compact ? 197 : 282, body.y + body.height + (panels.compact ? 18 : 24))
        readonly property bool canCopy: panels.view.transcriptFinal ||
            (panels.view.transcript.length > 0 && !panels.view.transcriptHint)
        Rectangle { width: parent.width; height: 1; color: Theme.border }
        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            y: panels.compact ? 12 : 19
            width: parent.width; spacing: 8

            UiText { text: "实时转写"; font.pixelSize: 14; font.weight: Font.Medium }
            UiText {
                objectName: "transcriptPhase"; Layout.fillWidth: true; Layout.leftMargin: 4
                text: panels.view.transcriptFinal ? "已定稿" : speechPanel.canCopy ? "识别中" : ""
                font.pixelSize: 12; color: Theme.subtle
            }
            UiButton {
                objectName: "fontSmaller"; text: "A"; fontPixelSize: 13; width: 30; height: 30
                tooltip: "缩小转写字号"; enabled: panels.readingSize > 16
                onClicked: panels.readingSize -= 2
            }
            UiButton {
                objectName: "fontLarger"; text: "A"; width: 30; height: 30; fontPixelSize: 18
                tooltip: "放大转写字号"; enabled: panels.readingSize < 32
                onClicked: panels.readingSize += 2
            }
            Rectangle { width: 1; height: 15; color: Theme.outline }
            UiButton {
                objectName: "copyTranscript"; width: 32; height: 30
                iconName: copyFeedback.running ? "check" : "copy"; iconSize: 18
                ink: copyFeedback.running ? Theme.green : Theme.muted
                enabled: speechPanel.canCopy
                tooltip: copyFeedback.running ? "已复制" : "复制当前转写"
                onClicked: { appController.copyTranscript(); copyFeedback.restart() }
                Timer { id: copyFeedback; interval: 1400 }
            }
        }
        Column {
            id: body
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            y: panels.compact ? 52 : 71; spacing: panels.compact ? 8 : 16
            UiText {
                objectName: "previousTranscript"
                readonly property bool interrupted: panels.view.interruptedText.length > 0
                visible: text.length > 0
                text: interrupted ? "中断前 · 未定稿　" + panels.view.interruptedText : panels.view.previousTranscript
                maximumLineCount: 2; elide: Text.ElideRight
                color: Theme.subtle; font.pixelSize: panels.readingSize - 4; font.family: readingFont
                width: parent.width; lineHeight: 1.2; wrapMode: Text.Wrap
            }
            Item {
                objectName: "quoteBlock"
                width: parent.width
                // Never cut through the top line when following a long utterance.
                readonly property real lineStep: transcript.contentHeight / Math.max(1, transcript.lineCount)
                readonly property int previewLines: Math.max(2, Math.floor(144 / Math.max(1, lineStep)))
                height: Math.max(28, panels.view.transcriptFinal
                    ? transcript.contentHeight : Math.min(previewLines * lineStep, transcript.contentHeight)) + 8
                clip: transcript.height > height - 8
                TextEdit {
                    id: transcript
                    objectName: "transcript"
                    y: Math.min(4, parent.height - height - 4)
                    width: parent.width
                    height: contentHeight
                    text: panels.view.statusKind === "idle" && panels.view.transcript === "等待开始"
                        ? "开始监控后，课堂转写会出现在这里。" : panels.view.transcript
                    horizontalAlignment: TextEdit.AlignLeft
                    textFormat: TextEdit.PlainText
                    color: speechPanel.canCopy ? Theme.text : Theme.muted
                    font.family: speechPanel.canCopy ? readingFont : Theme.body
                    font.pixelSize: speechPanel.canCopy ? panels.readingSize : 17
                    renderType: Text.QtRendering
                    readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
                    selectionColor: Theme.accentFill; selectedTextColor: Theme.text
                }
            }
            UiText {
                visible: text.length > 0 && panels.view.transcript !== "等待开始"; width: parent.width
                text: panels.view.transcriptHint
                color: panels.view.statusKind === "error" ? Theme.red : Theme.muted
                font.pixelSize: 14; wrapMode: Text.Wrap
            }
        }
    }

    Rectangle {
        id: codeCard
        objectName: "codeCard"
        readonly property bool hasCode: panels.view.code.length === 4
        width: parent.width; height: panels.compact ? 64 : 80
        anchors.top: speechPanel.bottom
        color: "transparent"
        Rectangle { width: parent.width; height: 1; color: Theme.border }
        Rectangle { width: parent.width; height: 1; color: Theme.border; anchors.bottom: parent.bottom }
        RowLayout {
            anchors.centerIn: parent; width: parent.width - 4; spacing: 12
            UiText { text: "签到码"; font.pixelSize: 14; color: Theme.muted }
            UiText {
                objectName: "codeValue"; Layout.leftMargin: 10
                text: codeCard.hasCode ? panels.view.code : "等待识别"
                color: codeCard.hasCode ? Theme.text : Theme.subtle
                font.family: codeCard.hasCode ? timerFont : Theme.body
                font.pixelSize: codeCard.hasCode ? 28 : 14; font.letterSpacing: codeCard.hasCode ? 2 : 0
                font.weight: codeCard.hasCode ? Font.DemiBold : Font.Normal
                lineHeight: 1.1
            }
            UiButton {
                objectName: "copyButton"; width: 32; height: 32
                enabled: codeCard.hasCode; ink: panels.view.copied ? Theme.green : Theme.subtle
                tooltip: panels.view.copied ? "已复制" : "复制签到码"
                iconName: panels.view.copied ? "check" : "copy"
                onClicked: appController.copyCode()
            }
            Item { Layout.fillWidth: true }
        }
    }
}
