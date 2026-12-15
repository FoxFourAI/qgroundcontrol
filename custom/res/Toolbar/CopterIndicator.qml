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
    }

    Component {
        id: flightModeSelection
        ColumnLayout {
            LabelledComboBox {
                Layout.fillWidth: true
                label: qsTr("Current Cancel flight mode: ");
                model: _vehicle.flightModes
                currentIndex: model.indexOf(root._cancelFlightMode.value)
                onCurrentTextChanged: root._cancelFlightMode.value = currentText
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
