import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

ApplicationWindow {
    id: window
    objectName: "mainWindow"
    visible: true
    width: 1180; height: 760
    minimumWidth: 960; minimumHeight: 600
    flags: appearance.nativeSupported ? Qt.Window | Qt.FramelessWindowHint : Qt.Window
    // Keep the native title bar quiet; version and executable identity belong
    // in diagnostics/about information rather than the working surface.
    title: ""
    color: appearance.active ? "transparent" : Theme.canvas
    property bool glassDark: Theme.dark
    onGlassDarkChanged: appearance.setDark(glassDark)
    Component.onCompleted: appearance.setDark(glassDark)
    property bool collapsed: false
    readonly property bool welcomePage: welcome && !settingsVisible
    property bool settingsVisible: false
    property bool activityExpanded: false
    property bool followLogs: true
    readonly property bool compact: main.height < 700
    readonly property real pageMargin: Math.min(100, Math.max(38, main.width * 0.095))
    readonly property real pageWidth: Math.min(920, main.width - pageMargin * 2)
    readonly property string coursePageTitle: !appController.form.live ? "电脑声音" : appController.state.courseTitle || (appController.state.selectedUrl ? "直播课堂" : "课堂监控")
    readonly property bool courseProblem: appController.state.courseLoadState === "error"
    readonly property bool showCourseNotice: appController.form.live && !appController.state.monitoring && !appController.state.scheduled && (courseProblem || appController.state.needsLogin || !appController.state.selectedUrl)
    readonly property bool welcome: accountManager !== null && showCourseNotice && !appController.state.busy
        && !appController.form.username && appController.state.courseLoadState === "unloaded"
        && !appController.state.selectedUrl && appController.courses.count === 0
    readonly property string courseNoticeTitle: appController.state.busy ? appController.state.status
        : courseProblem ? "课程加载失败" : appController.state.needsLogin ? "请登录直播账号"
        : appController.state.courseLoadState === "empty" ? "今明暂无直播课程"
        : appController.courses.count > 0 ? "选择一节课程" : "读取你的直播课程"
    readonly property string courseNoticeHint: courseProblem ? appController.state.courseError
        : appController.state.needsLogin || appController.state.busy ? appController.state.courseHint
        : appController.courses.count > 0 ? "从左侧课程库选择课程，开始监控或预约。"
        : appController.state.courseLoadState === "empty" ? "可稍后刷新，也可在设置中填写课程网址。"
        : "读取今明课程；首次使用请先在设置中登录账号。"
    readonly property bool monitorEnabled: !appController.state.closing && !appController.state.stopping
        && (!appController.state.busy || appController.state.monitoring
            || (appController.state.accountMonitoring && appController.state.actionIcon === "clock"))
        && (appController.state.destructive || !appController.form.live || (!!appController.state.selectedUrl && !appController.state.needsLogin))
    onClosing: function(event) { event.accepted = accountManager ? accountManager.requestClose() : appController.requestClose() }
    Shortcut { sequence: "Ctrl+S"; onActivated: appController.save() }
    Shortcut { sequence: "Ctrl+Shift+L"; onActivated: appController.toggleTheme() }
    Shortcut { sequence: "Ctrl+\\"; onActivated: window.collapsed = !window.collapsed }
    Connections {
        target: appController
        function onNavigateSettings(key) { window.settingsVisible = true; window.collapsed = false }
        function onNavigateCourses() { window.settingsVisible = false; window.collapsed = false; documentScroll.contentY = 0 }
    }

    Rectangle {
        id: glassTitleBar
        z: 20
        objectName: "glassTitleBar"
        x: 0; y: 0; width: parent.width
        height: appearance.nativeSupported ? 34 : 0
        visible: height > 0
        color: "transparent"

        MouseArea {
            anchors.fill: parent; anchors.leftMargin: window.welcomePage ? 6 : sidebar.width + 10; anchors.rightMargin: 128
            onPressed: window.startSystemMove()
            onDoubleClicked: window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized()
        }
        Row {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            UiButton { objectName: "glassMinimize"; text: "−"; width: 42; height: 32; tooltip: "最小化"; onClicked: window.showMinimized() }
            UiButton { objectName: "glassMaximize"; text: window.visibility === Window.Maximized ? "❐" : "□"; width: 42; height: 32; tooltip: "最大化 / 还原"; onClicked: window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized() }
            UiButton { objectName: "glassClose"; text: "×"; width: 42; height: 32; tooltip: "关闭"; danger: true; onClicked: window.close() }
        }
    }

    Repeater {
        model: [
            {edges: Qt.LeftEdge, cursor: Qt.SizeHorCursor}, {edges: Qt.RightEdge, cursor: Qt.SizeHorCursor},
            {edges: Qt.TopEdge, cursor: Qt.SizeVerCursor}, {edges: Qt.BottomEdge, cursor: Qt.SizeVerCursor},
            {edges: Qt.LeftEdge | Qt.TopEdge, cursor: Qt.SizeFDiagCursor},
            {edges: Qt.RightEdge | Qt.BottomEdge, cursor: Qt.SizeFDiagCursor},
            {edges: Qt.RightEdge | Qt.TopEdge, cursor: Qt.SizeBDiagCursor},
            {edges: Qt.LeftEdge | Qt.BottomEdge, cursor: Qt.SizeBDiagCursor}
        ]
        delegate: MouseArea {
            required property var modelData
            readonly property bool leftEdge: !!(modelData.edges & Qt.LeftEdge)
            readonly property bool rightEdge: !!(modelData.edges & Qt.RightEdge)
            readonly property bool topEdge: !!(modelData.edges & Qt.TopEdge)
            readonly property bool bottomEdge: !!(modelData.edges & Qt.BottomEdge)
            x: leftEdge ? 0 : rightEdge ? window.width - 6 : 6
            y: topEdge ? 0 : bottomEdge ? window.height - 6 : 6
            width: leftEdge || rightEdge ? 6 : window.width - 12
            height: topEdge || bottomEdge ? 6 : window.height - 12
            z: 100
            enabled: appearance.nativeSupported && window.visibility !== Window.Maximized
            cursorShape: modelData.cursor
            onPressed: window.startSystemResize(modelData.edges)
        }
    }

    Rectangle {
        objectName: "desktopGlassTint"
        z: -1
        anchors.fill: parent
        visible: appearance.active
        color: Theme.dark ? Qt.rgba(0.045, 0.055, 0.075, 0.12 + (100 - appearance.values.transparency) * 0.0068)
                          : Qt.rgba(1, 1, 1, 0.35 + (100 - appearance.values.transparency) * 0.006)
        Rectangle {
            anchors.fill: parent
            color: Theme.dark ? Qt.rgba(0.08, 0.14, 0.23, appearance.values.tint * 0.003)
                              : Qt.rgba(0.86, 0.9, 0.96, appearance.values.tint * 0.003)
        }
        GlassFrame { anchors.fill: parent; cornerRadius: 0 }
    }

    Popup {
        id: robotDialog
        objectName: "robotConflictDialog"
        property string selectedIdentity: ""
        property string lastTicket: ""
        readonly property var promptData: accountManager ? accountManager.robotPrompt : ({visible: false, ticket: "", description: "", choices: []})
        visible: promptData.visible
        anchors.centerIn: Overlay.overlay
        width: Math.min(window.width - 60, 600)
        padding: 24; modal: true; focus: true
        closePolicy: Popup.NoAutoClose
        background: Rectangle {
            radius: appearance.active ? 14 : 6; color: Theme.surface
            border.color: Theme.border; border.width: 1
            GlassFrame { anchors.fill: parent; cornerRadius: parent.radius }
        }
        Connections {
            target: accountManager
            function onRobotPromptChanged() {
                var next = accountManager.robotPrompt
                if (robotDialog.lastTicket !== next.ticket || !next.choices.some(item => item.identity === robotDialog.selectedIdentity))
                    robotDialog.selectedIdentity = ""
                robotDialog.lastTicket = next.ticket
            }
        }
        contentItem: Column {
            spacing: 16
            UiText { text: "请选择课程机器人"; font.pixelSize: 20; font.weight: Font.DemiBold }
            UiText { width: parent.width; text: robotDialog.promptData.description; wrapMode: Text.Wrap; font.pixelSize: 14; color: Theme.muted }
            ComboBox {
                id: robotChoiceBox
                objectName: "availableRobotBox"
                width: parent.width
                model: robotDialog.promptData.choices
                textRole: "name"
                currentIndex: model.findIndex(item => item.identity === robotDialog.selectedIdentity)
                displayText: currentIndex < 0 ? "请选择空闲机器人" : currentText
                enabled: count > 0
                onActivated: robotDialog.selectedIdentity = model[currentIndex].identity
            }
            UiText {
                width: parent.width
                text: robotChoiceBox.count > 0 ? "已排除监听时间冲突的机器人（含课前、课后各两分钟）；时间不重叠可复用。" : "没有可用于本课程且测试成功的机器人。请先添加并测试新机器人，或取消本次操作。"
                wrapMode: Text.Wrap; font.pixelSize: 13; color: Theme.amber
            }
            RowLayout {
                width: parent.width; spacing: 8
                UiButton { objectName: "robotSettingsButton"; text: "添加机器人"; onClicked: accountManager.openRobotSettings(robotDialog.promptData.ticket) }
                Item { Layout.fillWidth: true }
                UiButton { objectName: "cancelRobotChoiceButton"; text: robotDialog.promptData.cancelText || "暂不处理"; outline: true; onClicked: accountManager.cancelRobotChoice(robotDialog.promptData.ticket) }
                UiButton { objectName: "confirmRobotChoiceButton"; text: "确认选择"; primary: true; enabled: robotChoiceBox.currentIndex >= 0; onClicked: accountManager.confirmRobotChoice(robotDialog.promptData.ticket, robotDialog.selectedIdentity) }
            }
        }
    }

    Rectangle {
        id: sidebar
        visible: !window.welcomePage
        width: window.collapsed ? 64 : 226
        radius: 0
        anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left
        color: !appearance.active ? Theme.sidebar : Theme.dark ? Qt.rgba(0.06, 0.075, 0.1, 0.38)
                                                               : Qt.rgba(0.95, 0.95, 0.96, 0.64)
        GlassFrame { anchors.fill: parent; cornerRadius: sidebar.radius }
        Column {
            id: navigation
            x: 12; y: 12; width: parent.width - 24; spacing: 4
            Item {
                width: parent.width; height: 44
                BrandMark {
                    x: window.collapsed ? 4 : 8; width: 30; height: 30
                    anchors.verticalCenter: parent.verticalCenter
                }
                UiText {
                    visible: !window.collapsed; x: 45; anchors.verticalCenter: parent.verticalCenter
                    text: "HDUSign"; font.family: timerFont; font.pixelSize: 19
                    font.weight: Font.DemiBold; font.letterSpacing: -0.6
                }
                UiButton {
                    visible: !window.collapsed; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32; iconName: "panel"; ink: Theme.subtle
                    tooltip: "收起侧栏"; onClicked: window.collapsed = !window.collapsed
                }
            }
            Item { width: 1; height: window.compact ? 3 : 12 }
            UiButton {
                visible: window.collapsed; width: parent.width; height: 36; iconName: "panel"
                tooltip: "展开侧栏"; onClicked: window.collapsed = false
            }
            UiButton {
                objectName: "navLive"
                width: parent.width; height: 36; text: window.collapsed ? "" : "直播课堂"; iconName: "camera"; iconSize: 19
                fontPixelSize: 14
                selected: !window.settingsVisible && !appController.state.selectedUrl; alignLeft: !window.collapsed
                ink: Theme.text; iconInk: Theme.muted
                tooltip: window.collapsed ? "直播" : ""
                onClicked: window.settingsVisible = false
            }
            UiButton {
                objectName: window.welcomePage ? "sidebarSettings" : "navSettings"
                width: parent.width; height: 36; text: window.collapsed ? "" : "偏好设置"; iconName: "settings"; iconSize: 19
                fontPixelSize: 14
                selected: window.settingsVisible; alignLeft: !window.collapsed
                ink: Theme.text; iconInk: Theme.muted
                tooltip: window.collapsed ? "设置" : ""
                onClicked: { window.settingsVisible = true; window.collapsed = false }
            }
            Column {
                visible: accountManager !== null && accountList.count > 0 && !window.collapsed
                width: parent.width; spacing: 4
                Item { width: 1; height: window.compact ? 2 : 10 }
                Item {
                    width: parent.width; height: 28
                    UiText { x: 10; text: "账号任务  ·  " + accountList.count; color: Theme.subtle; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    UiButton { anchors.right: parent.right; iconName: "plus"; width: 28; height: 26; tooltip: "添加账号"; onClicked: { accountManager.activate(""); window.settingsVisible = true; settingsPage.jump(0) } }
                }
                ListView {
                    id: accountList; objectName: "accountTaskList"
                    width: parent.width
                    height: 46 * Math.min(count, Math.max(2, Math.min(5, Math.floor((sidebar.height - 478) / 46))))
                    currentIndex: model.findIndex(row => row.active)
                    onCurrentIndexChanged: Qt.callLater(revealAccount)
                    onHeightChanged: Qt.callLater(revealAccount)
                    function revealAccount() {
                        if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                    }
                    clip: true
                    model: accountManager ? accountManager.accountRows : []
                    delegate: Item {
                        required property var modelData
                        width: ListView.view.width; height: 46
                        Rectangle {
                            objectName: "accountRowBackground_" + modelData.username
                            anchors.fill: parent; radius: 9
                            color: modelData.scheduled ? (modelData.active ? Theme.reservedSelected : Theme.reserved)
                                                      : modelData.active ? Theme.selected : taskMouse.containsMouse ? Theme.hover : "transparent"
                            border.width: 0
                            border.color: Theme.accent
                            GlassFrame { anchors.fill: parent; cornerRadius: parent.radius; visible: appearance.active && modelData.scheduled }
                        }
                        AccountAvatar {
                            x: 9; anchors.verticalCenter: parent.verticalCenter
                            width: 29; username: modelData.username
                            monitoring: modelData.monitoring
                            surround: modelData.active ? Theme.selected : taskMouse.containsMouse ? Theme.hover : Theme.sidebar
                        }
                        Column {
                            x: 47; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - (modelData.monitoring ? 36 : 8); spacing: 3
                            UiText { width: parent.width; text: modelData.name + " · " + modelData.status; elide: Text.ElideRight; font.pixelSize: 12; font.weight: modelData.active ? Font.Medium : Font.Normal; lineHeight: 1.05 }
                            UiText { width: parent.width; text: modelData.course || (modelData.name === modelData.username ? "未选择课程" : modelData.username); elide: Text.ElideRight; color: modelData.monitoring ? Theme.green : Theme.muted; font.pixelSize: 11; lineHeight: 1.05 }
                        }
                        MouseArea {
                            id: taskMouse
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: accountManager.activate(modelData.username)
                        }
                        UiButton {
                            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            width: 30; height: 30; iconName: "stop"; tooltip: "停止此账号"
                            visible: modelData.monitoring
                            onClicked: accountManager.stopAccount(modelData.username)
                        }
                    }
                    ScrollBar.vertical: ScrollBar {
                        policy: accountList.contentHeight > accountList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                    }
                }
                UiButton { visible: accountList.model.some(row => row.monitoring); text: "停止全部监听"; outline: true; width: parent.width; height: 28; onClicked: accountManager.stopAll() }
            }
        }
        Item {
            anchors.top: navigation.bottom; anchors.topMargin: window.compact ? 10 : 20
            anchors.bottom: actions.top; anchors.bottomMargin: 12
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 12; anchors.rightMargin: 12
            visible: !window.collapsed
            Column {
                id: coursesPanel
                anchors.fill: parent
                spacing: 2
                Item {
                    width: parent.width; height: 26
                    UiText { objectName: "courseLibraryHeading"; leftPadding: 10; text: "课程库"; color: Theme.subtle; font.pixelSize: 12; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    UiButton { iconName: "refresh"; width: 24; height: 24; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; tooltip: "刷新课程"; enabled: !appController.state.busy; onClicked: appController.refreshCourses() }
                }
                ListView {
                    id: courseList
                    objectName: "courseList"
                    width: parent.width
                    height: Math.min(contentHeight, Math.max(0, coursesPanel.height - 40))
                    clip: true; reuseItems: true; spacing: 5
                    model: appController.courses
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: ItemDelegate {
                        id: courseDelegate
                        required property var entry
                        readonly property bool current: appController.state.selectedUrl === entry.url
                        width: courseList.width
                        height: 58
                        padding: 0
                        enabled: !appController.state.busy || appController.state.accountMonitoring
                        hoverEnabled: true
                        Accessible.name: entry.title + " " + entry.time
                        ToolTip.visible: hovered
                        ToolTip.delay: 600
                        ToolTip.text: [entry.title, entry.fullTime, entry.summary, entry.detail].filter(Boolean).join("  ")
                        onClicked: { appController.selectCourse(entry.url); window.settingsVisible = false; documentScroll.contentY = 0 }
                        background: Rectangle {
                            radius: 10
                            color: courseDelegate.current && !window.settingsVisible ? Theme.selected : courseDelegate.hovered ? Theme.hover : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        contentItem: Item {
                            Icon {
                                x: 12; width: 19; anchors.verticalCenter: parent.verticalCenter
                                name: courseDelegate.entry.monitoring || courseDelegate.entry.active ? "wave" : courseDelegate.entry.reserved ? "clock" : "book"
                                ink: courseDelegate.current ? Theme.text : Theme.subtle
                            }
                            Column {
                                x: 42; width: parent.width - x - 10; anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                UiText {
                                    width: parent.width; text: courseDelegate.entry.title; elide: Text.ElideRight
                                    color: Theme.text
                                    font.pixelSize: 14; lineHeight: 1.2; font.weight: courseDelegate.current ? Font.Medium : Font.Normal
                                }
                                Row {
                                    spacing: 7
                                    UiText { text: courseDelegate.entry.time; font.pixelSize: 12; color: phase.color; lineHeight: 1.2; anchors.verticalCenter: parent.verticalCenter }
                                    Rectangle { width: 2; height: 2; radius: 1; anchors.verticalCenter: parent.verticalCenter; color: phase.color }
                                    UiText {
                                        id: phase
                                        text: courseDelegate.entry.monitoring ? "监听中" : courseDelegate.entry.reserved ? "已预约" : courseDelegate.entry.summary.split(" · ").slice(0, 2).reverse().join(" ")
                                        font.pixelSize: 11; lineHeight: 1.2
                                        color: courseDelegate.current ? Theme.muted : Theme.subtle
                                    }
                                }
                            }
                        }
                    }
                }
                Item { width: 1; height: 8 }
                UiText { id: courseHint; visible: appController.courses.count === 0; width: parent.width; leftPadding: 10; rightPadding: 6; text: appController.state.courseHint; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 12; lineHeight: 1.5 }
            }
        }
        Column {
            id: actions
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12
            x: 12; width: parent.width - 24; spacing: 9
            UiText {
                width: parent.width; visible: !window.collapsed && text.length > 0
                text: appController.state.feedback; color: appController.state.feedbackError ? Theme.red : Theme.subtle
                font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                leftPadding: 6
            }
            Rectangle { width: parent.width; height: 1; color: Theme.border }
            UiButton {
                id: profileButton
                objectName: "profileButton"
                readonly property string username: appController.form.username.trim()
                readonly property var account: accountList.model.find(row => row.active && row.username === username)
                readonly property string displayName: account && account.name !== username ? String(account.name).trim() : ""
                width: parent.width; height: 56
                tooltip: username ? "账号设置 · " + username : "账号设置"
                onClicked: { window.settingsVisible = true; window.collapsed = false; settingsPage.jump(0) }
                contentItem: Item {
                    AccountAvatar {
                        id: profileAvatar
                        objectName: "profileAvatar"
                        x: window.collapsed ? 0 : 6; anchors.verticalCenter: parent.verticalCenter
                        width: 40; username: profileButton.username
                        highlighted: profileButton.hovered || profileButton.visualFocus
                        monitoring: appController.state.accountMonitoring || appController.state.monitoring
                        surround: Qt.tint(Theme.sidebar, profileButton.background.color)
                    }
                    Column {
                        visible: !window.collapsed; anchors.verticalCenter: parent.verticalCenter
                        x: 57; width: Math.max(0, parent.width - x - 27); spacing: 2
                        UiText {
                            objectName: "profileName"
                            width: parent.width; elide: Text.ElideRight
                            text: profileButton.displayName || profileButton.username || "登录账号"
                            font.family: profileButton.displayName || !profileButton.username ? Theme.body : timerFont
                            font.weight: Font.DemiBold; font.pixelSize: 14; lineHeight: 1.15
                        }
                        UiText {
                            objectName: "profileDetail"
                            width: parent.width; elide: Text.ElideRight
                            text: profileButton.displayName ? profileButton.username : "账号设置"
                            color: Theme.muted; font.pixelSize: 12; lineHeight: 1.15
                        }
                    }
                    Icon {
                        name: "expand"; ink: profileButton.hovered ? Theme.text : Theme.subtle
                        width: 18; visible: !window.collapsed; anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right; anchors.rightMargin: profileButton.hovered ? 4 : 7
                        Behavior on anchors.rightMargin { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
                    }
                }
            }
        }
    }


    Item {
        id: main
        anchors.left: window.welcomePage ? parent.left : sidebar.right
        anchors.right: parent.right; anchors.top: glassTitleBar.bottom; anchors.bottom: parent.bottom
        Item {
            id: topbar
            Row {
                x: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                visible: window.welcomePage && documentScroll.contentY <= 82
                BrandMark { width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter }
                UiText {
                    text: "HDUSign"; font.family: timerFont; font.pixelSize: 19; font.weight: Font.DemiBold
                    font.letterSpacing: -0.6; anchors.verticalCenter: parent.verticalCenter
                }
            }
            height: window.compact ? 49 : 62; width: parent.width
            Rectangle { visible: (window.settingsVisible ? settingsPage.contentY : documentScroll.contentY) > 2; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
            UiButton {
                objectName: "pageBreadcrumb"
                visible: window.settingsVisible || documentScroll.contentY > 82
                x: 20; anchors.verticalCenter: parent.verticalCenter
                text: window.settingsVisible ? "设置" : window.coursePageTitle
                contentItem: UiText {
                    leftPadding: 10; objectName: "settingsHeading"
                    text: window.settingsVisible ? "偏好设置" : window.coursePageTitle; font.pixelSize: 16; font.weight: Font.Medium; elide: Text.ElideRight
                }
                width: Math.min(300, topActions.x - 24); height: 36
                onClicked: { if (window.settingsVisible) settingsPage.contentY = 0; else documentScroll.contentY = 0 }
            }
            Row {
                id: topActions
                UiButton {
                    objectName: window.welcomePage ? "navSettings" : "toolbarSettings"
                    visible: window.welcomePage; width: 34; height: 34; iconName: "settings"; iconSize: 20
                    tooltip: "偏好设置"; onClicked: { window.settingsVisible = true; window.collapsed = false }
                }
                anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                UiButton {
                    objectName: "ongoingAction"
                    visible: appController.state.destructive && (window.settingsVisible || documentScroll.contentY > 82)
                    text: appController.state.actionText; iconName: appController.state.actionIcon
                    danger: true; height: 34; enabled: window.monitorEnabled
                    onClicked: appController.toggleMonitor()
                }
                UiButton {
                    objectName: "savePreferences"
                    visible: window.settingsVisible; enabled: appController.state.dirty
                    text: enabled ? "保存设置" : "已保存"
                    iconName: enabled ? "" : "check"; height: 34; primary: enabled
                    tooltip: "Ctrl+S"; onClicked: appController.save()
                }
                UiButton {
                    objectName: "themeButton"; width: 34; height: 34; iconSize: 21
                    iconName: Theme.dark ? "sun" : "moon"
                    tooltip: Theme.dark ? "切换浅色外观" : "切换深色外观"
                    onClicked: appController.toggleTheme()
                }
                UiButton { objectName: "focusButton"; visible: !window.welcome; width: 34; height: 34; iconSize: 20; iconName: "focus"; tooltip: "聚焦页面"; onClicked: { window.collapsed = !window.collapsed } }
                UiButton { objectName: "activityButton"; visible: !window.welcomePage; width: 34; height: 34; iconSize: 21; iconName: "history"; tooltip: "活动记录"; onClicked: { window.settingsVisible = false; window.activityExpanded = true; Qt.callLater(function() { documentScroll.contentY = Math.min(activityToggle.y, Math.max(0, documentScroll.contentHeight - documentScroll.height)) }) } }
                UiButton {
                    id: moreButton
                    width: 34; height: 34; iconSize: 21; iconName: "more"; tooltip: "更多选项"; onClicked: moreMenu.open()
                    Popup {
                        id: moreMenu
                        x: moreButton.width - width; y: moreButton.height + 4; width: 200; padding: 4
                        background: Rectangle { color: Theme.surface; radius: 14; border.width: 1; border.color: Theme.border }
                        contentItem: Column {
                            UiButton { width: parent.width; text: window.collapsed ? "退出聚焦" : "聚焦页面"; alignLeft: true; iconName: "focus"; onClicked: { moreMenu.close(); window.collapsed = !window.collapsed } }
                            UiButton { width: parent.width; text: appController.state.dark ? "切换浅色外观" : "切换深色外观"; alignLeft: true; iconName: appController.state.dark ? "sun" : "moon"; onClicked: { moreMenu.close(); appController.toggleTheme() } }
                            UiButton { width: parent.width; text: "打开设置"; alignLeft: true; iconName: "settings"; onClicked: { moreMenu.close(); window.settingsVisible = true; window.collapsed = false } }
                        }
                    }
                }
            }
        }
        Flickable {
            id: documentScroll
            objectName: "documentScroll"
            anchors.top: topbar.bottom; anchors.bottom: parent.bottom; width: parent.width
            visible: !window.settingsVisible
            clip: true; contentWidth: width; contentHeight: document.y + document.height + 16
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            Column {
                id: document
                objectName: "document"
                x: (parent.width - width) / 2; y: window.compact ? 10 : 22
                width: window.pageWidth
                spacing: 0
                UiText {
                    visible: window.welcomePage && appController.state.feedbackError
                    width: parent.width; wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    text: appController.state.feedback; color: Theme.red
                    bottomPadding: 10
                }
                RowLayout {
                    id: courseHeading
                    visible: !window.settingsVisible && !window.welcome
                    width: parent.width
                    spacing: 20
                    Column {
                        Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 7
                        UiText {
                            objectName: "pageTitle"
                            width: parent.width
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: window.coursePageTitle
                            font.family: Theme.heading; font.pixelSize: window.compact ? 32 : 40; font.weight: Font.Bold; font.letterSpacing: -1.2
                            lineHeight: 1.2; elide: Text.ElideRight
                            ToolTip.text: text; ToolTip.visible: truncated && headingHover.hovered
                            HoverHandler { id: headingHover }
                        }
                        UiText {
                            objectName: "pageSubtitle"
                            width: parent.width
                            text: !appController.form.live ? "转写电脑正在播放的课堂声音"
                                : appController.state.courseSubtitle || (appController.state.selectedUrl ? "使用设置中的课程网址" : "课程、实时转写与签到提醒")
                            color: Theme.subtle; font.pixelSize: 13; elide: Text.ElideRight
                        }
                    }
                    UiButton {
                        objectName: "monitorButton"
                        Layout.preferredHeight: 38; Layout.preferredWidth: 116
                        text: appController.state.actionText
                        iconName: appController.state.actionIcon
                        danger: appController.state.destructive; primary: !danger
                        ink: primary ? Theme.canvas : Theme.text
                        iconInk: danger ? Theme.red : ink
                        background: Rectangle {
                            radius: height / 2
                            color: parent.primary ? (parent.hovered ? Theme.accentHover : Theme.accent)
                                : parent.hovered ? Theme.hover : Theme.inset
                            border.color: parent.visualFocus ? Theme.accentInk : "transparent"
                        }
                        enabled: window.monitorEnabled
                        tooltip: !enabled && !appController.state.busy ? "请先登录并选择课程，或在设置中切换声音来源" : ""
                        onClicked: appController.toggleMonitor()
                    }
                }
                CourseHero {
                    width: parent.width; compact: window.compact; welcome: window.welcome
                    welcomeWidth: main.width
                    visible: window.welcome || !window.showCourseNotice
                    onOpenAccount: { window.collapsed = false; window.settingsVisible = true; settingsPage.jump(0) }
                }
                Item { width: 1; height: window.compact ? 14 : 23 }
                UiButton {
                    objectName: "returnToMonitor"
                    visible: appController.state.accountMonitoring && !appController.state.monitoring
                    text: "正在监听：" + appController.state.runningTitle + " · 点击返回"
                    iconName: "camera"; width: parent.width; alignLeft: true
                    onClicked: appController.selectCourse(appController.state.runningUrl)
                }
                Rectangle {
                    objectName: "courseNotice"
                    visible: window.showCourseNotice && !window.welcome
                    width: parent.width; height: noticeBody.height + 36; radius: 16
                    color: Theme.panel; border.color: Theme.border
                    RowLayout {
                        id: noticeBody
                        x: 20; y: 18; width: parent.width - 40; spacing: 14
                        Rectangle {
                            width: 42; height: 42; radius: 13; color: Theme.accentFill
                            Icon { name: "calendar"; width: 22; ink: Theme.accentInk; anchors.centerIn: parent }
                        }
                        Column {
                            Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 4
                            UiText { objectName: "courseNoticeTitle"; width: parent.width; text: window.courseNoticeTitle; font.pixelSize: 16; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
                            UiText { width: parent.width; text: window.courseNoticeHint; font.pixelSize: 13; color: window.courseProblem ? Theme.red : Theme.muted; wrapMode: Text.Wrap }
                        }
                        UiButton {
                            objectName: "retryCoursesButton"
                            visible: !appController.state.needsLogin && appController.courses.count === 0
                            text: window.courseProblem ? "重试读取" : "刷新课程"; iconName: "refresh"; outline: true
                            enabled: !appController.state.busy && !appController.state.closing
                            onClicked: appController.refreshCourses()
                        }
                        UiButton {
                            text: "账号设置"; primary: true
                            onClicked: { window.settingsVisible = true; settingsPage.contentY = 0 }
                        }
                    }
                }
                Item { width: 1; height: 16; visible: window.showCourseNotice && !window.welcome }
                LivePanels {
                    visible: !window.showCourseNotice
                    width: parent.width; compact: window.compact
                }
                Item { width: 1; height: window.compact ? 4 : 10 }
                UiButton {
                    objectName: "runningRobotButton"
                    visible: accountManager !== null && appController.state.accountMonitoring
                    text: "课程通知  ·  " + (appController.state.runningRobotName || "仅本地提醒") + (appController.state.runningRobotPending ? " · 点击选择" : "")
                    iconName: "radar"; fontPixelSize: 12; ink: appController.state.runningRobotPending ? Theme.amber : Theme.muted
                    opacity: 1
                    width: parent.width; alignLeft: true; enabled: appController.state.runningRobotPending
                    onClicked: accountManager.chooseReservationRobot(appController.form.username, appController.state.runningUrl)
                }
                Column {
                    objectName: "reservationPanel"
                    width: parent.width; spacing: 8
                    visible: appController.state.reservationCount > 0
                    UiText { text: "本账号预约 · " + appController.state.reservationCount + " 门"; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Repeater {
                        model: appController.reservations
                        delegate: RowLayout {
                            required property var modelData
                            width: parent.width; spacing: 8
                            Column {
                                Layout.fillWidth: true; spacing: 3
                                UiText { width: parent.width; text: modelData.title; elide: Text.ElideRight; font.pixelSize: 13 }
                                UiText { text: modelData.fullTime; color: Theme.muted; font.pixelSize: 12 }
                                UiText { width: parent.width; text: "机器人：" + (modelData.robotName || "未绑定"); elide: Text.ElideRight; color: modelData.robotPending ? Theme.amber : Theme.muted; font.pixelSize: 12 }
                            }
                            UiButton { text: "选择机器人"; height: 28; visible: accountManager !== null && (modelData.robotPending || modelData.robotName === "仅本地提醒"); onClicked: accountManager.chooseReservationRobot(appController.form.username, modelData.url) }
                            UiButton { text: "查看"; height: 28; enabled: !appController.state.busy || appController.state.accountMonitoring; onClicked: appController.selectCourse(modelData.url) }
                            UiButton { text: "取消"; height: 28; danger: true; enabled: !appController.state.closing; onClicked: appController.cancelReservation(modelData.url) }
                        }
                    }
                    UiText { width: parent.width; text: "到点自动依次监听，请保持软件运行。查看其他课程不影响预约。"; wrapMode: Text.Wrap; color: Theme.subtle; font.pixelSize: 12 }
                    Item { width: 1; height: 12 }
                }
                UiButton {
                    id: activityToggle
                    visible: !window.welcome
                    objectName: "activityToggle"
                    width: parent.width; height: window.compact ? 44 : 56; alignLeft: true
                    tooltip: window.activityExpanded ? "收起活动记录" : "展开活动记录"
                    onClicked: window.activityExpanded = !window.activityExpanded
                    background: Rectangle {
                        radius: 10; border.color: activityToggle.visualFocus ? Theme.accentInk : "transparent"
                        color: activityToggle.hovered ? Theme.hover : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 10
                        Icon { name: "history"; ink: Theme.muted; Layout.preferredWidth: 19; Layout.preferredHeight: 19 }
                        UiText { text: "活动记录"; font.pixelSize: 13; color: Theme.muted }
                        Rectangle {
                            visible: appController.activity.count > 0
                            radius: 10; width: 23; height: 20; color: Theme.inset
                            UiText { anchors.centerIn: parent; text: appController.activity.count; font.pixelSize: 12; color: Theme.muted }
                        }
                        Item { Layout.fillWidth: true }

                        Icon {
                            name: "chevron"; ink: Theme.muted; Layout.preferredWidth: 17; Layout.preferredHeight: 17
                            rotation: window.activityExpanded ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 130 } }
                        }
                    }
                }
                Loader {
                    id: activityContent
                    active: window.activityExpanded && activityToggle.visible
                    width: parent.width
                    sourceComponent: Column {
                    width: parent.width; spacing: 12
                    Item { width: 1; height: 4 }
                    UiText { visible: appController.activity.count === 0; text: "暂无签到记录"; color: Theme.subtle; x: 26 }
                    ListView {
                        id: activityList
                        x: 26; width: parent.width - 26; height: Math.min(contentHeight, 240)
                        model: appController.activity
                        clip: true; reuseItems: true; spacing: 8
                        onCountChanged: if (window.followLogs) Qt.callLater(positionViewAtEnd)
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Rectangle {
                            required property var entry
                            width: activityList.width; height: activityBody.height + 20; radius: 12
                            color: "transparent"; border.width: 1; border.color: Theme.border
                            Column {
                                id: activityBody; x: 12; y: 10; width: parent.width - 24; spacing: 6
                                UiText { text: entry.time; font.family: Theme.mono; font.pixelSize: 11; color: Theme.subtle }
                                UiText { width: parent.width; text: entry.text; wrapMode: Text.Wrap; color: entry.kind === "error" ? Theme.red : Theme.text }
                            }
                        }
                    }
                    Row {
                        anchors.right: parent.right; spacing: 12
                        Row {
                            height: 24; spacing: 8
                            anchors.verticalCenter: parent.verticalCenter
                            UiText { text: "自动滚动"; color: Theme.muted; font.pixelSize: 13; height: 24; verticalAlignment: Text.AlignVCenter }
                            AbstractButton {
                                id: followToggle
                                objectName: "followToggle"
                                width: 30; height: 18; checkable: true; checked: window.followLogs
                                anchors.verticalCenter: parent.verticalCenter
                                hoverEnabled: true; Accessible.name: "自动滚动"
                                onToggled: window.followLogs = checked
                                background: Rectangle {
                                    radius: 9
                                    color: followToggle.checked ? Theme.accent : followToggle.hovered ? Theme.outline : Theme.border
                                    Behavior on color { ColorAnimation { duration: 90 } }
                                    Rectangle {
                                        x: followToggle.checked ? 14 : 2; y: 2; width: 14; height: 14; radius: 7
                                        color: followToggle.checked ? Theme.canvas : "#ffffff"
                                        Behavior on x { NumberAnimation { duration: 90 } }
                                    }
                                }
                            }
                        }
                        UiButton { text: "清空"; outline: true; onClicked: appController.clearActivity() }
                    }
                    ListView {
                        id: logList
                        objectName: "logList"
                        x: 26; width: parent.width - 26; height: 240
                        model: appController.logs
                        clip: true; reuseItems: true
                        onCountChanged: if (window.followLogs) Qt.callLater(positionViewAtEnd)
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Item {
                            required property var entry
                            width: logList.width; height: Math.max(20, logText.implicitHeight) + 12
                            UiText { id: logTime; x: 4; y: 6; text: entry.time; font.family: Theme.mono; font.pixelSize: 11; color: Theme.subtle }
                            UiText { id: logText; x: 76; y: 6; width: parent.width - x - 8; text: entry.text; wrapMode: Text.Wrap; color: entry.kind === "error" ? Theme.red : entry.kind === "warning" ? Theme.amber : Theme.muted }
                        }
                        UiText { visible: appController.logs.count === 0; anchors.centerIn: parent; text: "监控开始后，活动记录会显示在这里"; color: Theme.subtle }
                    }
                    }
                }
            }
        }
        SettingsPanel {
            id: settingsPage
            objectName: "settingsPage"
            documentWidth: window.pageWidth
            anchors.top: topbar.bottom; anchors.bottom: parent.bottom
            width: parent.width
            visible: window.settingsVisible
        }
    }
}
