import QtQuick
import QtQuick.Layouts

Item {
    id: hero
    objectName: "statusRow"
    property real welcomeWidth: width
    property bool compact: false
    property bool welcome: false
    signal openAccount()
    readonly property var view: appController.state
    readonly property bool active: view.statusKind === "active"
    readonly property real startTime: view.courseStart
    readonly property real endTime: view.courseEnd
    readonly property bool timed: appController.form.live && endTime > startTime
    property real now: Date.now() / 1000
    readonly property real progress: timed ? Math.max(0, Math.min(1, (now - startTime) / (endTime - startTime))) : 0
    readonly property color statusColor: active ? Theme.green : view.statusKind === "waiting"
        ? Theme.amber : view.statusKind === "error" ? Theme.red : Theme.subtle
    height: welcome ? (compact ? 432 : 562) : (compact ? 50 : 65)
    function stamp(seconds) { return new Date((seconds + 8 * 3600) * 1000).toISOString().slice(11, 16) }
    onStartTimeChanged: now = Date.now() / 1000
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: hero.visible && hero.timed && Qt.application.state !== Qt.ApplicationSuspended
        onTriggered: hero.now = Date.now() / 1000
    }
    Column {
        visible: hero.welcome; anchors.centerIn: parent; spacing: 12
        Loader {
            active: hero.welcome
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(hero.welcomeWidth, 1520); height: hero.compact ? 145 : 206
            sourceComponent: WelcomeArt {}
        }
        Item { width: 1; height: 2 }
        UiText { anchors.horizontalCenter: parent.horizontalCenter; text: "欢迎使用 HDUSign"; font.pixelSize: 31; font.weight: Font.DemiBold }
        UiText {
            horizontalAlignment: Text.AlignHCenter; anchors.horizontalCenter: parent.horizontalCenter
            text: "登录后选择一节课，\n即可查看实时转写并接收签到提醒。"; font.pixelSize: 15; color: Theme.muted
        }
        Item { width: 1; height: 6 }
        UiButton {
            anchors.horizontalCenter: parent.horizontalCenter; objectName: "welcomeLogin"
            text: "登录直播账号"; primary: true; width: 172; height: 38
            onClicked: hero.openAccount()
        }
    }
    RowLayout {
        visible: !hero.welcome
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width; spacing: 10; height: 24
        Rectangle {
            id: statusDot
            width: 7; height: 7; radius: 4; color: hero.statusColor
            SequentialAnimation on opacity {
                running: hero.visible && hero.view.monitoring && hero.view.statusKind === "waiting"
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.32; duration: 620; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.32; to: 1; duration: 620; easing.type: Easing.InOutSine }
                onStopped: statusDot.opacity = 1
            }
        }
        UiText { text: hero.view.scheduled ? hero.view.timerLabel : hero.view.status; font.pixelSize: 13; color: Theme.muted }
        UiText {
            objectName: "courseTimer"
            text: hero.view.elapsed; font.pixelSize: 14
            font.family: timerFont; font.features: { "tnum": 1 }
            Accessible.name: hero.view.timerLabel + " " + text
        }
        AudioTrace {
            listening: hero.view.monitoring
            Layout.leftMargin: 8; Layout.preferredWidth: Math.min(206, hero.width * .28); Layout.preferredHeight: 32
        }
        Item { Layout.fillWidth: true }
        UiText { visible: hero.timed; text: hero.stamp(hero.startTime); color: Theme.subtle; font.pixelSize: 12 }
        Rectangle {
            visible: hero.timed; Layout.preferredWidth: hero.width * .16; height: 2; radius: 1; color: Theme.selected
            Accessible.role: Accessible.ProgressBar
            Accessible.name: "课表进度 " + Math.round(hero.progress * 100) + "%"
            Rectangle {
                objectName: "courseProgress"
                width: parent.width * hero.progress; height: parent.height; radius: 1; color: Theme.muted
            }
        }
        UiText { visible: hero.timed; text: hero.stamp(hero.endTime); color: Theme.subtle; font.pixelSize: 12 }
    }
}
