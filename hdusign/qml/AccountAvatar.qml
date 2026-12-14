import QtQuick

Rectangle {
    id: avatar
    property string username: ""
    property bool monitoring: false
    property bool highlighted: false
    property color surround: Theme.sidebar
    readonly property var swatches: ["#a7d7c6", "#afcaf0", "#f2c39e", "#c7b9ed", "#edb5bd", "#ead58f"]
    readonly property color tint: {
        let index = 0
        for (let i = 0; i < username.length; ++i)
            index = (index * 31 + username.charCodeAt(i)) % swatches.length
        return swatches[index]
    }
    height: width
    radius: width / 2
    antialiasing: true
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.tint(avatar.tint, Theme.dark ? "#32ffffff" : "#85ffffff") }
        GradientStop { position: 1; color: Theme.dark ? Qt.darker(avatar.tint, 1.16) : avatar.tint }
    }
    Image {
        anchors.centerIn: parent
        width: parent.width * 0.90; height: width
        source: "image://icons/listener/black"
        sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
        smooth: true; mipmap: true
        rotation: avatar.highlighted ? 11 : 0
        Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        visible: avatar.monitoring
        anchors.right: parent.right; anchors.bottom: parent.bottom
        width: Math.round(parent.width * 0.32); height: width; radius: width / 2
        color: Theme.dark ? Theme.green : "#28b568"
        border.width: 2; border.color: avatar.surround
        antialiasing: true
    }
}
