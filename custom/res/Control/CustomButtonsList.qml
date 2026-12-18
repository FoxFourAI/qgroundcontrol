import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id: root
    property var vehicle: globals.activeVehicle
    property var ap: vehicle ? vehicle.autopilotPlugin : null
    property var _buttonList: ap ? ap.buttonList : null
    visible: vehicle != undefined
    implicitWidth: dropList.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
    implicitHeight: dropList.implicitHeight + ScreenTools.defaultFontPixelWidth * 2
    color: Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.5)
    radius: ScreenTools.defaultFontPixelHeight / 2

    QGCPalette { id: qgcPal }

    ColumnLayout{
        id:dropList
        spacing: ScreenTools.defaultFontPixelWidth / 2
        anchors.fill: parent
        anchors.margins: ScreenTools.defaultFontPixelWidth

        Repeater{
            anchors.fill: parent
            model: _buttonList ? _buttonList.buttons : []
            delegate: Item {
                Layout.fillWidth: true
                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 2
                property var btn: modelData

                function processButtonPress() {
                    //changing flight
                    if (btn.type === 1) {
                        root.vehicle.flightMode = btn.flightModes[root.vehicle.flightMode === btn.flightModes[0] ? 1 : 0]
                        delayedButton.checked = false
                        delayedButton.progress = 0
                        return;
                    }

                    if (btn.type === 0) {
                        root.ap.setServo(btn.servoIndex,btn.activeValue)
                        statusButton.enabled = false
                        delayedButton.enabled = false
                        timeout.start()
                    }
                }

                function buttonName() {
                    if (btn.type === 1) {
                      return btn.name[root.vehicle.flightMode === btn.flightModes[0] ? 1 : 0]
                    }
                    return btn.name[0]
                }

                function buttonStatus() {
                    if (btn.type === 1) {
                        return root.vehicle.flightMode === btn.flightModes[0] ? 2 : 3
                    }
                    return 1
                }

                StatusRect{
                    visible: !btn.delayed
                    property var btn: parent.btn
                    anchors.fill: parent
                    id: statusButton
                    statusIndex: buttonStatus()
                    StatusLabel {
                        id:statusButtonText
                        anchors.centerIn: parent
                        statusIndex: statusButton.statusIndex
                        text:  buttonName()
                    }
                    QGCMouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onClicked: processButtonPress()
                    }
                }

                StatusDelayedButton{
                    statusIndex: buttonStatus()
                    id:delayedButton
                    visible: btn.delayed
                    anchors.fill: parent
                    text: buttonName()
                    onActivated:processButtonPress()
                }

                Timer{
                    id: timeout
                    interval: 500
                    repeat: false
                    onTriggered: {
                        root.ap.setServo(btn.servoIndex,btn.defaultValue)
                        statusButton.enabled = true
                        delayedButton.enabled = true
                    }
                }
            }
        }

        QGCButton{
            Layout.fillWidth: true
            text: qsTr("Manage buttons")
            onClicked: servoButtonEditor.createObject(mainWindow).open()
        }

        Component{
            id: servoButtonEditor

            QGCPopupDialog {
                title:      qsTr("Buttons configuration")
                buttons:    Dialog.Close
                property real _typeColWidth:   ScreenTools.defaultFontPixelWidth * 25
                property real _nameColWidth:   ScreenTools.defaultFontPixelWidth * 20
                property real _removeColWidth: ScreenTools.defaultFontPixelWidth * 8
                GridLayout {
                    id: buttonConfigGrid
                    columns: 4

                    QGCLabel {
                        text: qsTr("Type")
                        horizontalAlignment: Qt.AlignHCenter
                        Layout.preferredWidth: _typeColWidth
                    }

                    QGCLabel {
                        text: qsTr("Label")
                        horizontalAlignment: Qt.AlignHCenter
                        Layout.preferredWidth: _nameColWidth
                    }

                    QGCLabel {
                        text: qsTr("Config")
                        horizontalAlignment: Qt.AlignHCenter
                        Layout.fillWidth: true

                    }

                    QGCLabel {
                        text: qsTr("Remove")
                        horizontalAlignment: Qt.AlignHCenter
                        Layout.preferredWidth: _removeColWidth

                    }

                    Repeater {
                        model: _buttonList ? _buttonList.buttons : []
                        delegate : Item {
                            id: deleg
                            Layout.columnSpan: parent.columns
                            Layout.preferredHeight: row.implicitHeight + ScreenTools.defaultFontPixelWidth * 2
                            Layout.preferredWidth: row.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                            property var btn: modelData
                            property int type: btn.type

                            Rectangle {
                                anchors.fill: parent
                                color: index % 2 ? qgcPal.windowShade : qgcPal.window
                            }

                            RowLayout {
                                id: row
                                anchors.centerIn:parent

                                // type section
                                ColumnLayout {
                                    Layout.alignment: Qt.AlignTop
                                    Layout.preferredWidth: _typeColWidth
                                    QGCComboBox {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                                        model: _buttonList.knownButtonTypes()
                                        currentIndex: deleg.btn.type
                                        onActivated: (index) => deleg.btn.type = index
                                    }

                                    QGCCheckBoxSlider {
                                        Layout.leftMargin: ScreenTools.defaultFontPixelWidth // added margin by Denys request
                                        text: qsTr("Hold to activate")
                                        Layout.fillWidth:true
                                        checked: deleg.btn.delayed
                                        onCheckedChanged: {
                                            deleg.btn.delayed = checked
                                        }
                                    }
                                }


                                // name section
                                QGCTextField{
                                    Layout.alignment: Qt.AlignTop
                                    Layout.preferredWidth: _nameColWidth
                                    text: deleg.btn.name[0]
                                    onTextChanged: {
                                        let names = deleg.btn.name
                                        names[0] = text
                                        deleg.btn.name = names
                                    }
                                }




                                //configuration

                                Item {
                                    id:configGroup
                                    Layout.fillWidth: true
                                    property int type : deleg.type
                                    property real fieldWidth: ScreenTools.defaultFontPixelWidth * 18
                                    Layout.preferredWidth: Math.max(servoConfigGrid.implicitWidth, flightModeConfigGrid.implicitWidth)
                                    Layout.preferredHeight: Math.max(servoConfigGrid.implicitHeight, flightModeConfigGrid.implicitHeight)
                                    //servo Config
                                    ColumnLayout {
                                        id: servoConfigGrid
                                        anchors.fill:parent
                                        visible: parent.type == 0 // show servo index only when type is servo

                                        LabelledComboBox {
                                            comboBoxPreferredWidth: configGroup.fieldWidth
                                            Layout.fillWidth: true
                                            label: qsTr("Servo number")
                                            model: 31
                                            currentIndex: deleg.btn.servoIndex - 1
                                            onActivated: (index) => deleg.btn.servoIndex = index + 1
                                        }

                                        RowLayout {
                                            Layout.preferredWidth: parent.width
                                            QGCLabel {
                                                text: qsTr("Open PWM")
                                            }
                                            QGCTextField {
                                                text: deleg.btn.activeValue
                                                Layout.preferredWidth: configGroup.fieldWidth
                                                Layout.alignment: Qt.AlignRight
                                                onTextChanged: {deleg.btn.activeValue = text}
                                            }
                                        }

                                        RowLayout {
                                            Layout.preferredWidth: parent.width
                                            QGCLabel {
                                                text: qsTr("Closed PWM")
                                            }

                                            QGCTextField {
                                                text: deleg.btn.defaultValue
                                                Layout.preferredWidth: configGroup.fieldWidth
                                                Layout.alignment: Qt.AlignRight
                                                onTextChanged: {deleg.btn.defaultValue = text}
                                            }
                                        }
                                    }

                                    //flight mode Config
                                    ColumnLayout {
                                        id: flightModeConfigGrid
                                        anchors.fill:parent
                                        visible: parent.type == 1

                                        LabelledComboBox {
                                            comboBoxPreferredWidth: configGroup.fieldWidth
                                            label: qsTr("Target mode")
                                            Layout.fillWidth: true
                                            property string selectedMode: deleg.btn.flightModes[0] ?? ""

                                            model: {
                                                    const modes = root.vehicle ? Array.from(root.vehicle.flightModes) : []
                                                    if (selectedMode !== "" && modes.indexOf(selectedMode) === -1)
                                                        modes.push(selectedMode)      // keep the unsupported saved mode visible
                                                    return modes
                                                }
                                            currentIndex: model.indexOf(selectedMode)
                                            onActivated: (index) => {
                                                    deleg.btn.flightModes[0] = model[index]
                                            }
                                        }

                                        LabelledComboBox {
                                            comboBoxPreferredWidth: configGroup.fieldWidth
                                            label: qsTr("Alternate mode")
                                            Layout.fillWidth: true
                                            property string selectedMode: deleg.btn.flightModes[1] ?? ""

                                            model: {
                                                    const modes = root.vehicle ? Array.from(root.vehicle.flightModes) : []
                                                    if (selectedMode !== "" && modes.indexOf(selectedMode) === -1)
                                                        modes.push(selectedMode)      // keep the unsupported saved mode visible
                                                    return modes
                                                }
                                            currentIndex: model.indexOf(selectedMode)
                                            onActivated: (index) => {
                                                    deleg.btn.flightModes[1] = model[index]
                                            }
                                        }

                                        RowLayout {
                                            Layout.preferredWidth: parent.width

                                            QGCLabel {
                                                text: qsTr("Alternate label")
                                            }

                                            QGCTextField {
                                                Layout.alignment: Qt.AlignRight
                                                text: deleg.btn.name[1]
                                                Layout.preferredWidth: configGroup.fieldWidth
                                                onTextChanged: {
                                                                   let names = deleg.btn.name
                                                                   names[1] = text
                                                                   deleg.btn.name = names
                                                               }
                                            }
                                        }
                                    }
                                }
                                QGCButton {
                                    text: qsTr("X")
                                    pointSize: ScreenTools.largeFontPointSize
                                    fontWeight: Font.Bold
                                    textColor: qgcPal.alertText
                                    Layout.preferredWidth: _removeColWidth
                                    Layout.fillHeight: true
                                    backgroundColor: qgcPal.colorRed
                                    onClicked: {
                                        _buttonList.removeAt(index)
                                    }
                                }
                            }
                        }
                    }

                    QGCButton{
                        text:qsTr("Add")
                        Layout.columnSpan: parent.columns
                        Layout.fillWidth: true
                        onClicked: _buttonList.append()
                    }
                }
            }
        }
    }
}
