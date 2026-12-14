import QtQuick

Item {
    id: mark
    Repeater {
        model: [12, 21, 27, 18, 10]
        Rectangle {
            required property int index
            required property int modelData
            width: mark.width * 0.123; height: mark.height * modelData / 30
            x: mark.width * (2 + 5 * index) / 30
            anchors.verticalCenter: parent.verticalCenter
            radius: width / 2; rotation: 15; color: Theme.text
        }
    }
}
