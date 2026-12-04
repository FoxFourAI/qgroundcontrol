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
                        delegate:ValueIndicator {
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
                }


                QGCCheckBox {
                    text: qsTr("Show EKF Status")
                    checked: ekfLayout.visible
                    onClicked: ekfLayout.visible = checked
                }

                ColumnLayout {
                    id: ekfLayout

                    //drawing flag bitmask as a grre/red text
                    GridLayout {
                        Layout.fillWidth: true
                        property int flags: _ekfStatus.flags
                        rows: 2
                        columns: 6

                        Repeater {
                            model: [
                                { label: "ATT",    bit: 1,     tip: "EKF_ATTITUDE" },
                                { label: "VH",     bit: 2,     tip: "EKF_VELOCITY_HORIZ" },
                                { label: "VV",     bit: 4,     tip: "EKF_VELOCITY_VERT" },
                                { label: "PHREL",  bit: 8,     tip: "EKF_POS_HORIZ_REL" },
                                { label: "PHABS",  bit: 16,    tip: "EKF_POS_HORIZ_ABS" },
                                { label: "PVABS",  bit: 32,    tip: "EKF_POS_VERT_ABS" },
                                { label: "PVAGL",  bit: 64,    tip: "EKF_POS_VERT_AGL" },
                                { label: "CPM",    bit: 128,   tip: "EKF_CONST_POS_MODE" },
                                { label: "PPHR",   bit: 256,   tip: "EKF_PRED_POS_HORIZ_REL" },
                                { label: "PPHA",   bit: 512,   tip: "EKF_PRED_POS_HORIZ_ABS" },
                                { label: "UNINIT", bit: 1024,  tip: "EKF_UNINITIALIZED" },
                                { label: "GPSG",   bit: 32768, tip: "EKF_GPS_GLITCHING" }
                            ]

                            delegate: QGCLabel {
                                required property var modelData

                                text: qsTr(modelData.label)
                                color: (parent.flags & modelData.bit) ? qgcPal.colorGreen : qgcPal.colorRed
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    ToolTip {
                                        visible: parent.containsMouse
                                        text: qsTr(modelData.tip)
                                    }
                                }
                            }
                        }
                    }

                    //indicators of the EKF variances
                    RowLayout{
                        Layout.fillWidth: true
                        //due to live update ,we do not map this by model.
                        Repeater{
                            model:[ {name: "Vel"  , value: _ekfStatus.velocity },
                                    {name: "PosH" , value: _ekfStatus.posHor },
                                    {name: "PosV" , value: _ekfStatus.posVert },
                                    {name: "Comp" , value: _ekfStatus.compass },
                                    {name: "TAlt" , value: _ekfStatus.terrainAlt },
                                    {name: "ASpd" , value: _ekfStatus.airspeed },]
                            delegate: ValueIndicator {
                                required property var modelData
                                name: modelData.name + "\n" + value.toFixed(1)
                                value: modelData.value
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
