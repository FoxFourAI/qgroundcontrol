import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

Item {
    id: control
    width: 70

    property real _margins: ScreenTools.defaultFontPixelWidth
    property real _spacing: ScreenTools.defaultFontPixelWidth / 2
    property var _settingsManager: QGroundControl.settingsManager
    property var _settings: _settingsManager.foxFourSettings
    property var _autoPilot: globals.activeVehicle.autopilotPlugin
    property var _videoSource: QGroundControl.settingsManager.videoSettings.videoSource.rawValue
    property var _camera: globals.activeVehicle ? globals.activeVehicle.cameraManager.currentCameraInstance : null


    Image {
        id: foxFourLogo
        anchors.fill: parent
        source: _outdoorPalette ? "/custom/img/FoxFourTextLogo_dark.svg" : "/custom/img/FoxFourTextLogo_light.svg"
        mipmap: true
        fillMode: Image.PreserveAspectFit
        property bool _outdoorPalette: qgcPal.globalTheme === QGCPalette.Light
        QGCMouseArea {
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            anchors.fill: parent
            onClicked: (mouse) =>{
                           if (mouse.button === Qt.LeftButton) {
                               mainWindow.showVehicleConfigParametersPage()
                           } else {
                               mainWindow.showIndicatorDrawer(foxFourControlPanel, foxFourLogo)
                           }
                       }
        }
    }

    Component {
        id: foxFourControlPanel
        ToolIndicatorPage {
            showExpand: true
            contentComponent: controlPanelComponent
            expandedComponent: extendedComponent
        }
    }

    Component {
        id: extendedComponent
        SettingsGroupLayout {
            spacing: 0
            id: shortcutGroup
            heading: qsTr("Shortcuts")
            Repeater {
                model: globalShortcuts
                delegate: LabelledLabel {
                    label: description
                    labelText: sequence
                }
            }
        }
    }

    Component {
        id: controlPanelComponent

        ColumnLayout {
            id: mainLayout
            spacing: _spacing

            QGCLabel {
                font.pointSize: ScreenTools.largeFontPointSize
                text: qsTr("FoxFour Configuration")
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            SettingsGroupLayout {
                heading: qsTr("General")
                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    fact: control._settings.minimalMode
                    text: fact.label

                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }

                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    fact: control._settings.useFTP
                    text: fact.label
                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }

                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    fact: control._settings.directVGM
                    text: fact.label
                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }

                LabelledFactTextField {
                    Layout.fillWidth: true
                    label: fact.label
                    fact: control._settings.trackingRate
                    textField.numericValuesOnly: true
                    textFieldShowUnits: true
                    textFieldUnitsLabel: qsTr("Hz")
                    visible: true
                }
                // FactCheckBoxSlider {
                //     text: fact.label
                //     Layout.fillWidth: true
                //     fact: control._settings.cacheVehicleParameters

                //     ToolTip {
                //         visible: parent.hovered
                //         text: parent.fact.shortDescription
                //     }
                // }
            }

            SettingsGroupLayout {
                heading: qsTr("Video")
                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    text: fact.label
                    fact: control._settings.autoConfigureStream

                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }

                SettingsGroupLayout {
                    id: bitrateGroup
                    heading: qsTr("Bitrate")
                    Layout.fillWidth: true
                    showDividers: false
                    visible: _camera?.bitrate != null

                    function toKbps(value) {
                        return value / 1000
                    }
                    function fromKbps(value) {
                        return value * 1000
                    }

                    RowLayout{
                        Layout.fillWidth: true
                        FactCheckBoxSlider {
                            id: bitrateAutoConfigSlider
                            Layout.fillWidth: true
                            property int optimalKbps: -1
                            property string optimalKbpsStr: ""
                            fact: control._settings.bitrateAutoConfigure
                            onCheckedChanged: {
                                calculateOptimal()
                                if (!checked || optimalKbps === -1) {
                                    text = "Auto"
                                    return
                                }
                                text = optimalKbpsStr
                                let bps = bitrateGroup.fromKbps(optimalKbps)
                                control._settings.bitrateMin.value = Math.round(bps * 0.8)
                                control._settings.bitrateMax.value = Math.round(bps * 1.2)
                                _camera.bitrate.value = bps
                            }

                            Component.onCompleted: {
                                calculateOptimal()
                                text = checked ? optimalKbpsStr : "Auto"
                            }
                            function calculateOptimal() {
                                let streamInstance = _camera.currentStreamInstance
                                if (!streamInstance) {
                                    optimalKbps = -1
                                    optimalKbpsStr = "No video detected!"
                                    return
                                }
                                //value for H265 codec
                                let BPP = 0.07
                                if (_videoSource === "UDP h.264 Video Stream") {
                                    BPP = 0.1
                                }

                                let res = streamInstance.resolution
                                let fps = streamInstance.framerate
                                optimalKbps = Math.round(bitrateGroup.toKbps(res.width * res.height * fps * BPP))
                                optimalKbpsStr = qsTr("%1x%2@%3: %4 kbps")
                                            .arg(res.width)
                                            .arg(res.height)
                                            .arg(fps)
                                            .arg(optimalKbps)
                            }
                        }
                        QGCColoredImage {
                            visible: !bitrateAutoConfigSlider.checked
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            source:                 "/res/gear-black.svg"
                            mipmap: true
                            Layout.preferredHeight: bitrateAutoConfigSlider.height
                            Layout.preferredWidth:  Layout.preferredHeight
                            color: qgcPal.text
                            fillMode: Image.PreserveAspectFit
                            QGCMouseArea {
                                fillItem: parent
                                onClicked: {
                                    bitrateSliderLimits.editable = !bitrateSliderLimits.editable
                                }
                            }
                        }
                    }

                    QGCSlider {
                        id: bitrateSlider
                        visible: !bitrateAutoConfigSlider.checked
                        Layout.fillWidth: true
                        from: bitrateGroup.toKbps(control._settings.bitrateMin.value)
                        to: bitrateGroup.toKbps(control._settings.bitrateMax.value)
                        stepSize: (to - from) / 20
                        value: bitrateGroup.toKbps(_camera.bitrate.value)
                        onValueChanged: _camera.bitrate.value = bitrateGroup.fromKbps(value)
                    }

                    RowLayout {
                        id: bitrateSliderLimits
                        visible: !bitrateAutoConfigSlider.checked
                        Layout.fillWidth: true

                        property bool editable: false
                        property var  settings: control._settings
                        property real sideWidth: ScreenTools.defaultFontPixelWidth * 10

                        EditableFactValue {
                            Layout.fillWidth:      bitrateSliderLimits.editable
                            Layout.preferredWidth: bitrateSliderLimits.editable ? 1 : bitrateSliderLimits.sideWidth
                            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                            textAlignment: Text.AlignLeft
                            fact: bitrateSliderLimits.settings.bitrateMin
                            edit: bitrateSliderLimits.editable
                            to:   bitrateGroup.toKbps(bitrateSliderLimits.settings.bitrateMax.value)
                        }

                        QGCLabel {
                            visible: !bitrateSliderLimits.editable
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            horizontalAlignment: Text.AlignHCenter
                            text: bitrateSlider.value.toFixed(1) + " kbps"
                        }

                        EditableFactValue {
                            Layout.fillWidth:      bitrateSliderLimits.editable
                            Layout.preferredWidth: bitrateSliderLimits.editable ? 1 : bitrateSliderLimits.sideWidth
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            textAlignment: Text.AlignRight
                            fact: bitrateSliderLimits.settings.bitrateMax
                            edit: bitrateSliderLimits.editable
                            from: bitrateGroup.toKbps(bitrateSliderLimits.settings.bitrateMin.value)
                        }
                    }

                    component EditableFactValue: ColumnLayout {
                        id: efv
                        required property Fact fact
                        property bool edit: false
                        property int  from: bitrateGroup.toKbps(fact.min)
                        property int  to:   bitrateGroup.toKbps(fact.max)
                        property int  textAlignment: Text.AlignLeft

                        SpinBox {
                            id: spin
                            Layout.fillWidth: true
                            visible: efv.edit
                            from: efv.from
                            to: efv.to
                            stepSize: 100
                            editable: true
                            value: bitrateGroup.toKbps(efv.fact.value)
                            onValueModified: efv.fact.value = bitrateGroup.fromKbps(value)

                            readonly property real btnWidth: ScreenTools.defaultFontPixelWidth * 4
                            leftPadding:  btnWidth + 4
                            rightPadding: btnWidth + 4

                            down.indicator: Rectangle {
                                x: 0
                                height: spin.height
                                implicitWidth: spin.btnWidth
                                color: spin.down.pressed ? qgcPal.buttonHighlight : qgcPal.button
                                QGCLabel { anchors.centerIn: parent; text: "−" }
                            }
                            up.indicator: Rectangle {
                                x: spin.width - width
                                height: spin.height
                                implicitWidth: spin.btnWidth
                                color: spin.up.pressed ? qgcPal.buttonHighlight : qgcPal.button
                                QGCLabel { anchors.centerIn: parent; text: "+" }
                            }
                        }

                        QGCLabel {
                            Layout.fillWidth: true
                            visible: !efv.edit
                            horizontalAlignment: efv.textAlignment
                            text: bitrateGroup.toKbps(efv.fact.value).toFixed(1) + " kbps"
                        }
                    }
                }

                FactCheckBoxSlider {
                    id: bgImgFact
                    Layout.fillWidth: true
                    text: fact.label
                    fact: control._settings.videoBGImage

                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }

                LabelledFactTextField {
                    Layout.fillWidth: true
                    label: fact.label
                    fact: control._settings.videoBGColor
                    visible: !bgImgFact.checked
                }

                SettingsGroupLayout {
                    id: hudGroup
                    property bool showFull: control._settings.hudVisible.value
                    heading: qsTr("HUD")
                    FactCheckBoxSlider{
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudVisible
                    }
                    LabelledFactTextField {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        label: fact.label
                        fact: control._settings.hudColor
                    }

                    LabelledFactValueSlider {
                        visible: hudGroup.showFull
                        fact: _settings.hudOpacity
                    }

                    FactCheckBoxSlider {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudShadow
                    }
                    FactCheckBoxSlider {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudCompass
                    }
                    FactCheckBoxSlider {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudRoll
                    }
                    FactCheckBoxSlider {
                        id:speedTape
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudSpeed
                    }
                    FactCheckBoxSlider {
                        visible: hudGroup.showFull && speedTape.checked
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudSpeedSwap
                    }
                    FactCheckBoxSlider {
                        id:altTape
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudAltitude
                    }
                    FactCheckBoxSlider {
                        visible: hudGroup.showFull && altTape.checked
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudAltitudeSwap
                    }
                    FactCheckBoxSlider {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudHorizon
                    }

                    SettingsGroupLayout {
                        heading: qsTr("Heading settings")
                        id: horizonConfig
                        visible: control._settings.hudHorizon.value

                        //Bird facts
                        FactCheckBoxSlider {
                            Layout.fillWidth: true
                            text: fact.label
                            fact: control._settings.hudHorizonShowBird
                        }
                        LabelledFactValueSlider {
                            visible: control._settings.hudHorizonShowBird.value
                            fact: control._settings.hudHorizonBirdWidth
                        }

                        //Pitch facts
                        FactCheckBoxSlider {
                            Layout.fillWidth: true
                            text: fact.label
                            fact: control._settings.hudHorizonShowPitch
                        }

                        LabelledFactValueSlider {
                            visible: control._settings.hudHorizonShowPitch.value
                            fact: control._settings.hudHorizonPitchGap
                        }

                        LabelledFactValueSlider {
                            visible: control._settings.hudHorizonShowPitch.value
                            fact: control._settings.hudHorizonPitchLength
                        }
                    }

                    FactCheckBoxSlider {
                        id: fpiEnable
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudFpi
                    }
                    LabelledFactTextField {
                        visible: fpiEnable.checked
                        Layout.fillWidth: true
                        label: fact.label
                        fact: control._settings.fpiColor
                    }

                    FactCheckBoxSlider {
                        visible: hudGroup.showFull
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.hudLevel
                    }

                    LabelledFactValueSlider {
                        fact: control._settings.hudHorMargins
                        visible: hudGroup.showFull
                    }

                    component LabelledFactValueSlider: RowLayout {
                        Layout.fillWidth: true
                        required property var fact
                        QGCLabel {
                            text: fact.label
                        }
                        QGCSlider {
                            Layout.fillWidth: true
                            from: fact.min
                            to: fact.max
                            value: fact.value
                            onValueChanged: {console.log(value);fact.value = value}
                            stepSize: fact.increment
                        }
                    }
                }
            }

            SettingsGroupLayout {
                heading: qsTr("Map")

                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    text: fact.label
                    fact: control._settings.showGPSTrajectory
                }

                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    text: fact.label
                    fact: control._settings.disableVehicleTracking
                }

                LabelledFactTextField {
                    Layout.fillWidth: true
                    label: fact.label
                    fact: control._settings.mapMatchingPointsCnt
                    textField.numericValuesOnly: true
                }


                SettingsGroupLayout {
                    heading: qsTr("Detections")
                    FactCheckBoxSlider {
                        Layout.fillWidth: true
                        text: fact.label
                        fact: control._settings.showDetections
                    }
                    QGCButton {
                        Layout.fillWidth: true
                        text: qsTr("Clear")
                        onClicked: _autoPilot.dialectHandler.clearDetections()
                    }
                }

            }

            SettingsGroupLayout {
                heading: qsTr("VGM")

                FactCheckBoxSlider {
                    Layout.fillWidth: true
                    text: fact.label
                    fact: control._settings.enableVGMDialect

                    ToolTip {
                        visible: parent.hovered
                        text: parent.fact.shortDescription
                    }
                }
            }
        }
    }
}
