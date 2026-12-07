import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView
import FoxFour.Widgets 1.0

ColumnLayout {
    property alias statusGrid:  telemetryBar.factValueGrid
    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var _ekfStatus: _activeVehicle.autopilotPlugin.ekfStatus
    QGCPalette {
        id: qgcPal
        colorGroupEnabled: true
    }

    RowLayout{
        Layout.alignment: Qt.AlignRight
        spacing: 0
        Rectangle{
            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
            topLeftRadius: ScreenTools.defaultBorderRadius
            bottomLeftRadius: ScreenTools.defaultBorderRadius
            color: qgcPal.window
            opacity: 0.75
            width: ScreenTools.defaultFontPixelWidth * 2
            height: ScreenTools.defaultFontPixelHeight * 2
            QGCLabel {
                anchors.centerIn: parent
                text: valuesMeter.visible ? ">" : "<"
            }
            QGCMouseArea{
                anchors.fill: parent
                acceptedButtons:            Qt.LeftButton | Qt.RightButton
                propagateComposedEvents:    true
                onClicked: {
                    valuesMeter.visible = !valuesMeter.visible
                }
            }
        }
        Rectangle{
            id: valuesMeter
            Layout.alignment: Qt.AlignRight
            topLeftRadius: ScreenTools.defaultBorderRadius
            bottomLeftRadius: ScreenTools.defaultBorderRadius
            color: qgcPal.window
            opacity: 0.75
            implicitWidth: valueLayout.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
            implicitHeight: valueLayout.implicitHeight + ScreenTools.defaultFontPixelWidth * 2
            visible: false

            ColumnLayout {
                id:valueLayout
                anchors.fill: parent
                anchors.margins: ScreenTools.defaultFontPixelWidth

                QGCCheckBox {
                    text: qsTr("Show Vibrations")
                    checked: vibLayout.visible
                    onClicked: vibLayout.visible = checked
                }
                RowLayout {
                    id: vibLayout
                    // property real   _xValue:  _activeVehicle.vibration.xAxis.rawValue
                    // property real   _yValue:  _activeVehicle.vibration.yAxis.rawValue
                    // property real   _zValue:  _activeVehicle.vibration.zAxis.rawValue

                    Repeater {
                        model: [{name: "X", value: _activeVehicle.vibration.xAxis.rawValue},
                                {name: "Y", value: _activeVehicle.vibration.yAxis.rawValue},
                                {name: "Z", value: _activeVehicle.vibration.zAxis.rawValue}]
                        delegate:ValueBar {
                            required property var modelData
                            min: 0
                            max: 90
                            colors: [{value: 30, color: qgcPal.colorGreen},
                                {value: 60, color: qgcPal.colorYellow},
                                {value: 90, color: qgcPal.colorRed}]
                            value: modelData.value
                            name: qsTr(modelData.name + "\n" + value.toFixed(1))
                        }
                    }
                    Column {
                        QGCLabel {
                            text: qsTr("Clip count")
                        }

                        QGCLabel {
                            text: qsTr("Accel 1: %1").arg(_activeVehicle.vibration.clipCount1.rawValue)
                        }

                        QGCLabel {
                            text: qsTr("Accel 2: %1").arg(_activeVehicle.vibration.clipCount2.rawValue)
                        }

                        QGCLabel {
                            text: qsTr("Accel 3: %1").arg(_activeVehicle.vibration.clipCount3.rawValue)
                        }
                    }
                }


                QGCCheckBox {
                    text: qsTr("Show EKF Status")
                    checked: ekfLayout.visible
                    onClicked: ekfLayout.visible = checked
                }

                RowLayout {
                    id: ekfLayout
                    //indicators of the EKF variances
                    GridLayout{
                        Layout.fillWidth: true
                        columns: 3
                        rows: 3
                        //due to live update ,we do not map this by model.
                        Repeater{
                            model:[ {name: "Vel"  , value: _ekfStatus.velocity },
                                    {name: "PosH" , value: _ekfStatus.posHor },
                                    {name: "PosV" , value: _ekfStatus.posVert },
                                    {name: "Comp" , value: _ekfStatus.compass },
                                    {name: "TAlt" , value: _ekfStatus.terrainAlt },
                                    {name: "ASpd" , value: _ekfStatus.airspeed },]
                            delegate: ValueBar {
                                required property var modelData
                                name: modelData.name + "\n" + value.toFixed(1)
                                value: modelData.value
                            }
                        }
                    }
                    //drawing flag bitmask as a grre/red text
                    ColumnLayout {
                        Layout.fillWidth: true
                        property int flags: _ekfStatus.flags
                        // spacing: 0

                        Repeater {
                            model: [
                                { label: "ATTITUDE",          bit: 1},
                                { label: "VELOCITY_HORIZ",    bit: 2},
                                { label: "VELOCITY_VERT",     bit: 4},
                                { label: "POS_HORIZ_REL",     bit: 8},
                                { label: "POS_HORIZ_ABS",     bit: 16},
                                { label: "POS_VERT_ABS",      bit: 32},
                                { label: "POS_VERT_AGL",      bit: 64},
                                { label: "CONST_POS_MODE",    bit: 12},
                                { label: "PRED_POS_HORIZ_REL",bit: 256},
                                { label: "PRED_POS_HORIZ_ABS",bit: 512},
                                { label: "UNINITIALIZED",     bit: 1024},
                                { label: "GPS_GLITCHING",     bit: 32768}
                            ]

                            delegate: QGCLabel {
                                required property var modelData
                                Layout.fillWidth: true
                                font.pointSize: ScreenTools.smallFontPointSize
                                font.bold: true
                                text: qsTr(modelData.label)
                                color: (parent.flags & modelData.bit) ? qgcPal.colorGreen : qgcPal.colorRed
                            }
                        }
                    }
                }
            }


        }
    }

    TelemetryValuesBar {
        id: telemetryBar
        Layout.alignment:       Qt.AlignBottom
        extraWidth:             R.extraValuesWidth
        settingsGroup:          factValueGrid.telemetryBarSettingsGroup
        specificVehicleForCard: null // Tracks active vehicle
    }
}
