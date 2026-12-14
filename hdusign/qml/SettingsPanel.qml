import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Flickable {
    id: panel
    property real documentWidth: Math.min(1120, width - 96)
    clip: true
    contentWidth: width
    contentHeight: fields.y + fields.height + 40
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }


    component Choice: ComboBox {
        id: control
        height: 32
        font.family: Theme.body; font.pixelSize: 13
        opacity: enabled ? 1 : 0.6
        palette.text: Theme.text; palette.buttonText: Theme.text
        palette.window: Theme.surface; palette.windowText: Theme.text
        palette.highlight: Theme.selected; palette.highlightedText: Theme.accentInk
        background: Rectangle {
            radius: 7; color: control.hovered ? Theme.hover : Theme.surface
            border.color: control.visualFocus ? Theme.accent : Theme.outline
        }
        indicator: Icon {
            x: control.width - width - 10; anchors.verticalCenter: parent.verticalCenter
            name: "chevron"; width: 16; ink: Theme.muted
        }
    }

    component Section: Rectangle {
        id: section
        property string heading
        property string glyph
        default property alias contents: controls.data
        width: parent.width; height: controls.height + 44
        radius: 16; color: Theme.panel
        Column {
            id: controls
            x: 22; y: 22; width: parent.width - 44; spacing: 14
            Row {
                spacing: 11
                Rectangle {
                    width: 25; height: 25; color: Theme.accent; radius: 7
                    Icon { anchors.centerIn: parent; width: 18; name: section.glyph; ink: Theme.canvas }
                }
                UiText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: section.heading; font.pixelSize: 16; font.weight: Font.DemiBold
                }
            }
            Rectangle { width: parent.width; height: 1; color: Theme.border }
        }
    }

    readonly property var sections: [accounts, sound, assistance, speech, diagnostics, notifications, glass]
    readonly property int currentSection: {
        if (contentY + height >= contentHeight - 2) return sections.length - 1
        for (let i = sections.length - 1; i > 0; --i) {
            if (fields.y + sections[i].y <= contentY + tabs.height + 14) return i
        }
        return 0
    }
    function jump(index) {
        cancelFlick()
        contentY = index === 0 ? 0 : Math.max(0, Math.min(contentHeight - height,
            fields.y + sections[index].y - tabs.height - 8))
    }
    Rectangle {
        id: tabs
        x: fields.x; y: Math.max(fields.y + tabSlot.y, panel.contentY)
        width: fields.width; height: 59; z: 2; color: Theme.canvas
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 36; radius: 11; color: Theme.hover
            Row {
                width: parent.width - 6; x: 3; y: 3
                Repeater {
                    model: ["账号", "声音", "签到", "识别", "诊断", "通知", "外观"]
                    UiButton {
                        required property int index
                        required property string modelData
                        objectName: "jumpSection" + index
                        width: parent.width / 7; height: 30; text: modelData; fontPixelSize: 13
                        selected: panel.currentSection === index
                        ink: selected ? Theme.text : Theme.muted
                        background: Rectangle {
                            radius: 8; color: parent.selected ? Theme.surface : parent.hovered ? Theme.hover : "transparent"
                            border.color: parent.selected ? Theme.border : "transparent"
                        }
                        onClicked: panel.jump(index)
                    }
                }
            }
        }
    }

    Dialog {
        id: deleteAccountDialog
        property string account: ""
        title: "删除已保存账号"
        width: 420
        modal: true
        anchors.centerIn: Overlay.overlay
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label { text: "删除账号 " + deleteAccountDialog.account + " 的密码和浏览器登录状态？"; wrapMode: Text.Wrap }
        onAccepted: appController.deleteAccount(account)
    }

    Column {
        id: fields
        objectName: "settingsDocument"
        x: (panel.width - width) / 2; y: 0
        width: panel.documentWidth; spacing: 12
        Item { id: tabSlot; width: parent.width; height: 59 }
        Section {
            id: accounts; heading: "直播账号"; glyph: "person"
            Row {
                spacing: 8
                Choice {
                    id: savedAccountBox
                    objectName: "savedAccountBox"
                    width: Math.min(280, fields.width - 200)
                    model: appController.savedAccounts
                    currentIndex: -1
                    displayText: currentIndex < 0 ? "选择已保存账号" : currentText
                    enabled: accountManager !== null || !appController.state.busy
                    onActivated: appController.selectAccount(currentText)
                }
                UiButton { text: "新账号"; outline: true; enabled: accountManager !== null || !appController.state.busy; onClicked: { savedAccountBox.currentIndex = -1; appController.selectAccount("") } }
                UiButton {
                    text: "删除账号"; outline: true
                    enabled: !appController.state.busy && savedAccountBox.currentIndex >= 0
                    onClicked: { deleteAccountDialog.account = savedAccountBox.currentText; deleteAccountDialog.open() }
                }
            }
            UiText { width: parent.width; text: "登录成功后保存账号信息。修改学号会另存为新账号。"; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
            Toggle { caption: "记住此账号"; description: "登录成功后加密保存，下次自动填入。关闭时本次登录不更新已保存账号。"; fieldKey: "remember"; enabled: !appController.state.busy }
            Row {
                width: parent.width; spacing: 16
                Field { width: (parent.width - 16) / 2; viewport: panel; caption: "学号 / 账号"; fieldKey: "username"; enabled: !appController.state.busy }
                Field { width: (parent.width - 16) / 2; viewport: panel; caption: "密码"; fieldKey: "password"; secret: true; enabled: !appController.state.busy }
            }
            Row {
                spacing: 8
                UiButton { text: "登录并读取课程"; primary: true; enabled: !appController.state.busy; onClicked: appController.login(false) }
                UiButton { text: "单独登录直播账号"; outline: true; enabled: !appController.state.busy; onClicked: appController.login(true) }
            }
        }
        Section {
            id: sound; heading: "声音来源"; glyph: "headset"
            Toggle { objectName: "liveAudioToggle"; visible: accountManager === null; caption: "后台直播音频"; description: "选择课程后直接接收直播声音，关闭时使用电脑声音。"; fieldKey: "live" }
            UiText {
                objectName: "liveAudioOnlyNotice"
                visible: accountManager !== null
                width: parent.width; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13
                text: "后台直播音频：多账号界面直接接收各账号课程的直播声音。"
            }
            Field { viewport: panel; caption: "课程网址（选填）"; fieldKey: "url"; hint: "选课后自动填写，也可粘贴课程链接。" }
            UiButton { text: "打开课程页面 ↗"; outline: true; onClicked: appController.openCourse() }
        }
        Section {
            id: assistance; heading: "签到辅助"; glyph: "key"
            Toggle { objectName: "autoSignToggle"; caption: "自动签到"; description: "确认签到码后自动在当前账号的签到页面提交。"; fieldKey: "autoSign" }
            Row {
                width: parent.width; spacing: 12
                Field { width: (parent.width - 12) / 2; viewport: panel; caption: "纬度"; fieldKey: "latitude" }
                Field { width: (parent.width - 12) / 2; viewport: panel; caption: "经度"; fieldKey: "longitude" }
            }
            UiText { width: parent.width; text: appController.state.locationHint; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13 }
            Row {
                spacing: 8
                UiButton { objectName: "locateButton"; text: "获取当前位置"; outline: true; enabled: !appController.state.busy; onClicked: appController.runAction("locate") }
                UiButton { objectName: "signinButton"; text: "重新登录签到"; outline: true; enabled: !appController.state.busy; onClicked: appController.runAction("signin") }
            }
        }
        Section {
            id: speech; heading: "语音识别"; glyph: "wave"
            Toggle { caption: "语义辅助识别"; description: "使用本地语义模型辅助判断签到提示。"; fieldKey: "semantic" }
            Column {
                width: parent.width; spacing: 6
                UiText { text: "签到关键词（每行一项）"; color: Theme.muted; font.pixelSize: 13 }
                ScrollView {
                    width: parent.width; height: 132
                    TextArea {
                        objectName: "field_rules"
                        text: appController.form.rules
                        onTextChanged: if (activeFocus) appController.setField("rules", text)
                        color: Theme.text; font.family: Theme.body; font.pixelSize: 13
                        wrapMode: TextEdit.Wrap; selectByMouse: true
                        selectionColor: Theme.accentFill; selectedTextColor: Theme.text
                        background: Rectangle { color: Theme.surface; radius: 10; border.width: 1; border.color: parent.activeFocus ? Theme.accent : Theme.outline }
                    }
                }
            }
        }
        Section {
            id: diagnostics; heading: "诊断与日志"; glyph: "history"
            Toggle {
                objectName: "diagnosticToggle"
                caption: "启用启动音频诊断"; fieldKey: "diagnostic"
                description: "保存开课前 2 分钟至开课后 1 分钟的音频；中途启动保存起始 3 分钟。下次监听生效。"
                enabled: !appController.state.busy
            }
            UiText {
                width: parent.width; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                text: "完整监听日志按账号始终保存。诊断开启时，另存音量、识别耗时、实时草稿和最多约 3 分钟 WAV 音频；低音量不等于没有人声。"
            }
            UiButton { objectName: "openLogsButton"; text: "打开本账号日志目录"; outline: true; onClicked: appController.openLogs() }
        }
        Section {
            id: notifications; heading: "微信机器人"; glyph: "radar"
            Column {
                visible: accountManager !== null
                width: parent.width; spacing: 8
                UiText { text: "新增预约默认使用的机器人"; color: Theme.muted; font.pixelSize: 13 }
                Row {
                    spacing: 8
                    Choice {
                        id: webhookBox
                        objectName: "webhookBox"
                        width: Math.min(380, fields.width - 160)
                        model: accountManager ? accountManager.webhookChoices : []
                        textRole: "name"
                        currentIndex: accountManager ? Math.max(0, model.findIndex(item => item.identity === accountManager.webhookBinding)) : -1
                        enabled: !appController.state.busy
                        onActivated: accountManager.assignWebhook(model[currentIndex].identity)
                    }
                    UiButton {
                        text: "设为共用默认"; outline: true
                        enabled: !appController.state.busy && webhookBox.currentIndex > 0
                        onClicked: accountManager.setDefaultWebhook(webhookBox.model[webhookBox.currentIndex].identity)
                    }
                }
                UiText { width: parent.width; text: "每门预约独立绑定机器人；更改此处不影响已有预约。机器人被预约或监听占用时，需要另选空闲机器人。新名称或链接测试成功才保存。"; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 12 }
                Field { viewport: panel; caption: "机器人名称"; fieldKey: "webhookName"; enabled: !appController.state.busy }
            }
            Field { viewport: panel; caption: "企业微信 Webhook"; fieldKey: "webhook"; secret: true; enabled: !appController.state.busy }
            UiButton { objectName: "testWebhookButton"; text: accountManager ? "测试推送并保存机器人" : "测试推送"; outline: true; enabled: !appController.state.busy; onClicked: appController.runAction("webhook") }
        }
        Section {
            id: glass; heading: "全局玻璃外观"; glyph: "sun"
            Switch {
                id: glassSwitch
                objectName: "glassEnabledSwitch"
                text: "桌面透视玻璃"
                checked: appearance.values.enabled
                onToggled: appearance.setValue("enabled", checked)
                palette.windowText: Theme.text
                indicator: Rectangle {
                    implicitWidth: 32; implicitHeight: 18
                    x: glassSwitch.leftPadding; y: (glassSwitch.height - height) / 2
                    radius: 9; color: glassSwitch.checked ? Theme.accent : Theme.outline
                    Rectangle { x: glassSwitch.checked ? 16 : 2; y: 2; width: 14; height: 14; radius: 7; color: glassSwitch.checked ? Theme.canvas : "#ffffff" }
                }
            }
            UiText { width: parent.width; text: appearance.status; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
            component GlassSlider: Column {
                property string caption
                property string settingKey
                width: parent.width; spacing: 3
                UiText { text: parent.caption + " · " + appearance.values[parent.settingKey] + "%"; color: Theme.text; font.pixelSize: 13 }
                Slider {
                    id: glassSlider
                    objectName: "glassSlider_" + parent.settingKey
                    width: Math.min(420, parent.width)
                    from: 0; to: 100; stepSize: 1
                    value: appearance.values[parent.settingKey]
                    enabled: appearance.values.enabled
                    onMoved: appearance.setValue(parent.settingKey, value)
                    background: Rectangle {
                        x: glassSlider.leftPadding; y: glassSlider.topPadding + glassSlider.availableHeight / 2 - height / 2
                        width: glassSlider.availableWidth; height: 4; radius: 2; color: Theme.outline
                        Rectangle { width: glassSlider.visualPosition * parent.width; height: parent.height; radius: 2; color: Theme.accent }
                    }
                    handle: Rectangle {
                        x: glassSlider.leftPadding + glassSlider.visualPosition * (glassSlider.availableWidth - width)
                        y: glassSlider.topPadding + glassSlider.availableHeight / 2 - height / 2
                        width: 16; height: 16; radius: 8; color: "#ffffff"
                        border.width: 2; border.color: glassSlider.pressed ? Theme.accentHover : Theme.accent
                    }
                }
            }
            GlassSlider { caption: "背景透视程度"; settingKey: "transparency" }
            GlassSlider { caption: "玻璃着色浓度"; settingKey: "tint" }
            GlassSlider { caption: "液态边缘高光"; settingKey: "highlight" }
            UiText {
                width: parent.width; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                text: "即时预览，保存后对所有账号生效。系统负责桌面模糊，以上滑块调整透视、着色与高光；系统关闭透明效果时可能显示为实色。"
            }
            Row {
                spacing: 8
                UiButton { objectName: "saveGlassButton"; text: appearance.dirty ? "保存全局外观" : "外观已保存"; enabled: appearance.dirty; outline: true; onClicked: appearance.save() }
                UiButton { text: "恢复默认外观"; outline: true; onClicked: appearance.reset() }
            }
            UiText { width: parent.width; visible: appearance.feedback.length > 0; text: appearance.feedback; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
        }

        UiText { text: appController.state.version; color: Theme.subtle; font.pixelSize: 11 }
    }
}
