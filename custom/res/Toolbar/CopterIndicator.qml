import QtQuick
import QtQuick.Layouts
import QGroundControl.Controls
import QGroundControl

import FoxFour.Widgets 1.0

Item {
    id: root
    width: layout.implicitWidth
    property var _vehicle: globals.activeVehicle
    property var configurator: _vehicle?.autopilotPlugin.configurator
    property var currType: configurator?.currentType
    property var currMissn: currType?.currentMission
    property var _settingsManager:  QGroundControl.settingsManager
    property var _settings:         _settingsManager.foxFourSettings
    property Fact _cancelFlightMode

    RowLayout {
        id: layout
        anchors.fill: parent

        StatusButton{
            text: statusIndex != 0 ? root.currType.name + ' - ' + root.currMissn.name : "Unknown"
            statusIndex: (root.currType != undefined && root.currMissn != undefined) ? root.currType.status : 0
            id: statusButton
            Layout.preferredWidth: {
                return statusMetrics.advanceWidth("Wwwwww - Wwwwww Wwwww")
            }
            FontMetrics {
                id:   statusMetrics
                font: parent.textField.font
            }

            onClicked:{
                if (statusIndex == 0) {
                    root.configurator.refresh()
                } else {
                    root.currMissn.checkParameters()
                    mainWindow.showIndicatorDrawer(copterConfigPage, anchor)
                }
            }
        }

        StatusRect{
            id: flightModeSwitch
            Layout.fillHeight: true
            statusIndex: _vehicle.flightMode === "Guided" ? 2 : 3

            FontMetrics {
                id:   fontMetrics
                font: flightModeSwitchText.font
            }
            Layout.preferredWidth: {
                return Math.max(fontMetrics.advanceWidth("Guided"), fontMetrics.advanceWidth(_cancelFlightMode.value)) + ScreenTools.defaultFontPixelWidth * 2
            }

            StatusLabel {
                id:flightModeSwitchText
                anchors.centerIn: parent
                statusIndex: flightModeSwitch.statusIndex
                text: _vehicle.flightMode === "Guided" ? _cancelFlightMode.value : "Guided"


            }

            QGCMouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                onClicked: function (mouse) {
                    if (mouse.button === Qt.RightButton) {
                        mainWindow.showIndicatorDrawer(flightModeSelection, flightModeSwitch)
                        return
                    }

                    _vehicle.flightMode = _vehicle.flightMode === "Guided" ? root._cancelFlightMode.value : "Guided"
                }
            }
        }
    }

    Component {
        id: flightModeSelection
        ColumnLayout {
            QGCLabel {
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                text: qsTr("Current Cancel mode is \n " + root._cancelFlightMode.value)
            }

            Repeater {
                model: _vehicle.flightModes
                QGCButton {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    onClicked: {
                        root._cancelFlightMode.value = modelData
                        mainWindow.closeIndicatorDrawer()
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        _cancelFlightMode = _settings.quadrotorCancelFlightMode
        if (_vehicle.fixedWing) {
            _cancelFlightMode = _settings.fixedWingCancelFlightMode
        }
    }

    Item{
        id:anchor
        anchors.left: root.left
        width:0
    }

    Component {
        id: copterConfigPage
        CopterConfiguratorPage {}
    }
}
