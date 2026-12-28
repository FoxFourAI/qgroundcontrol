pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

Item {
    id: _root

    // style
    property OSDStyle _style: OSDStyle{
        color:_settings.hudColor.value

    }
    opacity: _settings.hudOpacity.value
    FactPanelController { id: controller
        onMissingParametersAvailable: {
            if(parameterExists(-1, "AIRSPEED_MIN")) {
                const param = getParameterFact(-1, "AIRSPEED_MIN")
                spdTape.sectors.push({from: 0, to: param.value})
            }

        }
    }
    visible: active && _settings.hudVisible.value
    // settings
    property var _settingsManager:  QGroundControl.settingsManager
    property var _settings:         _settingsManager.foxFourSettings

    // status providers
    property var _activeVehicle:    globals.activeVehicle
    property var _autopilot:        _activeVehicle.autopilotPlugin
    property var _videoManager:     QGroundControl.videoManager
    property var _cameraManager:             _activeVehicle.cameraManager
    property var _camera:                    _cameraManager.currentCameraInstance
    property var activeGroup:       _activeVehicle ? _activeVehicle.vehicle : null
    // status grid for telemetry
    property bool active: true
    property var statusGrid:        null
    property bool debug: true
    property real dummy: 0
    property real incr: 100

    property real roll: activeGroup ? activeGroup.roll.rawValue : NaN
    property real pitch: activeGroup ? activeGroup.pitch.rawValue : NaN
    property real heading: activeGroup ? activeGroup.heading.rawValue : NaN
    CameraModel {
        calib: _autopilot.dialectHandler ? _autopilot.dialectHandler.camCalibration : null
        id: cameraModel
        roll:         _root.roll
        pitch:        _root.pitch
        fallbackHfov: (_videoManager && _videoManager.hfov > 5) ? _videoManager.hfov : 115
        viewSize:     Qt.size(_root.width,_root.height)
        //TODO: translate camera pitch level if needed
        mountTilt:    0
    }

    layer.enabled: _settings.hudShadow.value
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: _style.shadowColor
        shadowHorizontalOffset: _style.shadowOffset
        shadowVerticalOffset: _style.shadowOffset
        shadowBlur: _style.shadowBlur
    }

    OSDCompass {
        id: compass
        visible:_settings.hudCompass.value
        style: _style
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: _style.fontPadding
        width: parent.width / 7
        height: width / 2
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        heading: _root.heading
    }

    Item {
        id:frontOSD
        anchors.fill: parent
        visible: (_camera.streamIndex  < 2) || !_cameraManager.hasRealCameras


        OSDRoll{
            id: roll
            visible:_settings.hudRoll.value
            anchors.top: parent.top
            style: _style
            anchors.topMargin: _style.fontPadding
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width / 3
            height: width / 4
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            roll: _root.roll

            Text {
                anchors.centerIn: parent
                font.pixelSize: parent.style.titleFontSize
                color: parent.style.color
                text: qsTr("H %1").arg(activeGroup.heading.value)
            }
        }

        OSDLadder {
            readonly property double airSpeed: activeGroup.airSpeed.value
            readonly property double groundSpeed: activeGroup.groundSpeed.value
            readonly property bool swapped: _settings.hudSpeedSwap.value
            readonly property real currMainValue: swapped ? airSpeed : groundSpeed

            id: spdTape
            visible:_settings.hudSpeed.value
            style: _style
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: _settings.hudHorMargins.value * parent.width / 4
            value: currMainValue
            height: parent.height * 0.5
            width: style.currentValueFontSize * 5 + style.majorFontSize * 2
            from: 0

            Connections{
                target: activeGroup.airSpeedSetpoint
                onValueChanged: {
                    spdTape.targetValue = airSpeed + (airSpeed - activeGroup.airSpeedSetpoint.value) / 100 //ardupilot joke. see https://github.com/ArduPilot/ardupilot/pull/7933
                }
            }

            header: qsTr(swapped ? "AS" : "GS")
            footer: qsTr(swapped ? "GS %1" : "AS %1").arg(activeGroup.groundSpeed.value.toFixed(0))
        }

        OSDLadder {
            readonly property double asl: activeGroup.altitudeAMSL.value
            readonly property double agl: activeGroup.altitudeRelative.value
            readonly property bool swapped: _settings.hudAltitudeSwap.value
            readonly property real currMainValue: swapped ? agl : asl
            id: altTape
            visible:_settings.hudAltitude.value
            style: _style
            mirrored: true
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: _settings.hudHorMargins.value * parent.width / 4
            tickStep: 10
            majorEvery: 20
            tickSpacing: height / 10
            height: parent.height * 0.5
            value: currMainValue
            width: style.currentValueFontSize * 5 + style.majorFontSize * 2


            Connections{
                target: activeGroup.altitudeTuningSetpoint
                onValueChanged: {
                    altTape.targetValue = altTape.currMainValue + (altTape.currMainValue - activeGroup.altitudeTuningSetpoint.value)
                }
            }

            header: qsTr(swapped ? "AGL" : "ASL")
            footer: qsTr(swapped ? "ASL %1":"AGL %1").arg( swapped ? asl.toFixed(1) : agl.toFixed(1) )
        }

        OSDHorizon {
            playerSize: Qt.size(_root.width,_root.height)
            cam:cameraModel
            id:horizon
            visible:_settings.hudHorizon.value
            style: _style
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: spdTape.visible ? spdTape.right : parent.left
            anchors.right: altTape.visible ? altTape.left : parent.right
            showPitch: _settings.hudHorizonShowPitch.value
            showBird: _settings.hudHorizonShowBird.value
            pitchGap: _settings.hudHorizonPitchGap.value * width / 2
            birdWidth: _settings.hudHorizonBirdWidth.value * 5
            pitchLength: _settings.hudHorizonPitchLength.value

            height: {
                let hReduce = Math.max(compass.visible ? compass.height : 0,
                                       roll.visible ? roll.height : 0) + _style.fontPadding * 2
                return parent.height - hReduce
            }
            roll: _root.roll
            pitch: _root.pitch
            heading: _root.heading
        }

        OSDFPI {
            visible: _settings.hudFpi.value
            color: _settings.fpiColor.value
            anchors.fill: parent
            cam: cameraModel
            radius: ScreenTools.defaultFontPixelWidth * 2
            roll:  _root.roll
            pitch: _root.pitch
            heading:   _root.heading
            vn:    _activeVehicle ? _activeVehicle.localPosition.vx.rawValue : NaN
            ve:    _activeVehicle ? _activeVehicle.localPosition.vy.rawValue : NaN
            vd:    _activeVehicle ? _activeVehicle.localPosition.vz.rawValue : NaN

        }
    }

    Item {
        id:bottomOSD
        visible: !frontOSD.visible
        anchors.fill: parent

        OSDLevel {
            visible: _settings.hudLevel.value
            anchors.fill: parent
            roll: _root.roll
            pitch: _root.pitch
            gap: Math.min(Math.max(1, _camera.zoomLevel) * height / 5, width / 1.3)
        }
    }
}
