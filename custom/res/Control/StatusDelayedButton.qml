import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

DelayButton {
    id:             control
    hoverEnabled:   !ScreenTools.isMobile
    topPadding:     _verticalPadding
    bottomPadding:  _verticalPadding
    leftPadding:    _horizontalPadding
    rightPadding:   _horizontalPadding
    focusPolicy:    Qt.ClickFocus
    font.family:    ScreenTools.normalFontFamily
    delay:          defaultDelay
    property int statusIndex: 0
    property alias tipText: helpText.text


    property bool   showBorder:     qgcPal.globalTheme === QGCPalette.Light
    property int    defaultDelay:   500

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    background: StatusRect {
        id:             backRect
        statusIndex:    control.statusIndex


        Rectangle {
            StatusColors{
                id:colors
            }
            id: progressRect
            color: colors.progress_palette[parent.statusIndex]
            radius: parent.radius
            anchors.margins: parent.border.width
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.top: parent.top
            width: control.pressed ? parent.width * control.progress : 0
        }

        StatusLabel {
            statusIndex:                parent.statusIndex
            id:                         helpText
            text:                       qsTr("Press and hold")
            anchors.bottom:             parent.bottom
            anchors.horizontalCenter:   parent.horizontalCenter
            font.pointSize:             ScreenTools.smallFontPointSize
        }
    }

    contentItem: StatusLabel {
        id:                     text
        horizontalAlignment:    Text.AlignHCenter
        text:                   control.text
        font.pointSize:         control.pointSize
        font.family:            control.font.family
        font.weight:            control.fontWeight
        statusIndex:            parent.statusIndex
    }
}
