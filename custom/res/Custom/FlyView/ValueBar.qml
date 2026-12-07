import QtQuick
import QGroundControl
import QGroundControl.Controls
ColumnLayout {
    id: _root
    spacing: 0
    property real value: 0
    property real min: 0
    property real max: 1
    property string name: ""
    property bool showSeparations: true

    // {value, color}
    property var colors: [{value: 0.5, color: qgcPal.colorGreen}, {value: 0.8, color: qgcPal.colorYellow}, {value: 1, color: qgcPal.colorRed}]


    QGCPalette {
        id:qgcPal
        colorGroupEnabled: true
    }

    function getY(val, min, max, height) {
        return Math.max(0,Math.min(((val - min) * height) / (max - min), height))
    }

    //indicator itself
    Rectangle {
        id: base
        radius: ScreenTools.defaultBorderRadius
        color: qgcPal.button
        width: ScreenTools.defaultFontPixelWidth * 6
        height: ScreenTools.defaultFontPixelHeight * 6

        Rectangle {
            radius: ScreenTools.defaultBorderRadius
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: _root.getY(_root.value, _root.min, _root.max, base.height)
            color:{
                let val = _root.value
                let col = _root.colors
                for (let i = 0; i < col.length; i++) {
                    if (i == col.length - 1) {
                        return col[i].color
                    }

                    if (col[i].value >= val) {
                        return col[i].color
                    }
                }
            }
        }

        Repeater {
            model: _root.colors
            delegate: Rectangle {
                required property var modelData
                property real barPos: _root.getY(modelData.value, _root.min, _root.max, base.height)

                color: "red"
                anchors.left: parent.left
                anchors.right: parent.right
                y: parent.height - barPos
                height: 2
                visible: _root.showSeparations && (barPos > 0 && barPos < base.height)
            }
        }

        Rectangle {
            anchors.fill: parent
            border.color: qgcPal.text
            radius: ScreenTools.defaultBorderRadius
            color: "transparent"
        }
    }

    //name of the indicator
    QGCLabel {
        horizontalAlignment: Text.AlignHCenter
        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
        text: _root.name
    }
}

