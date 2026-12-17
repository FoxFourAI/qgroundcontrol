/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtPositioning
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

import FoxFour.Widgets

Rectangle {
    id:root
    implicitWidth:      mainLayout.width + (_smallMargins * 2)
    implicitHeight:     mainLayout.height + (_smallMargins * 2)
    color:      Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.5)
    radius:     _margins
    visible:    _camera.capturesVideo || _camera.capturesPhotos || _camera.hasTracking || _camera.hasVideoStream

    property real   _margins:                   ScreenTools.defaultFontPixelHeight / 2
    property real   _smallMargins:              ScreenTools.defaultFontPixelWidth / 2
    property var    _activeVehicle:             globals.activeVehicle
    property var    _buttonList:                _activeVehicle.autopilotPlugin.buttonList
    property var    _cameraManager:             _activeVehicle.cameraManager
    property var    _camera:                    _cameraManager.currentCameraInstance
    property bool   _cameraInPhotoMode:         false
    property bool   _cameraInVideoMode:         true
    property bool _videoCaptureIdle: _camera.captureVideoState === MavlinkCameraControlInterface.CaptureVideoStateIdle
    property bool _photoCaptureIdle: _camera.capturePhotosState === MavlinkCameraControlInterface.CapturePhotosStateIdle

    /*
    // Used for testing camera ui options. Set _camera to testCamera to use.
    QtObject {
        id: testCamera

        property bool capturesVideo: false
        property bool capturesPhotos: true
        property bool hasModes: true
        property bool hasZoom: true
        property bool hasTracking: true
        property string modelName: "Test Camera"
        property int cameraMode: MavlinkCameraControl.CAM_MODE_PHOTO
        property int videoCaptureStatus: MavlinkCameraControl.VIDEO_CAPTURE_STATUS_STOPPED
        property int photoCaptureStatus: MavlinkCameraControl.PHOTO_CAPTURE_IDLE
        property int zoomLevel: 0
        property int photoCaptureMode: MavlinkCameraControl.PHOTO_CAPTURE_SINGLE
        property int photoLapse: 5
        property int thermalMode: MavlinkCameraControl.THERMAL_OFF
        property int thermalOpacity: 50
        property int storageStatus: MavlinkCameraControl.STORAGE_READY
        property int batteryRemaining: 75
        property int recordTime: 0
        property string storageFreeStr: "32 GB"
        property string batteryRemainingStr: "75 %"
        property string recordTimeStr: "00:00:00"
        property bool trackingEnabled: false

        function setCameraModeVideo() {
            cameraMode = MavlinkCameraControl.CAM_MODE_VIDEO;
            videoCaptureStatus = MavlinkCameraControl.VIDEO_CAPTURE_STATUS_STOPPED;
            photoCaptureStatus = MavlinkCameraControl.PHOTO_CAPTURE_IDLE;
        }

        function setCameraModePhoto() {
            cameraMode = MavlinkCameraControl.CAM_MODE_PHOTO;
            videoCaptureStatus = MavlinkCameraControl.VIDEO_CAPTURE_STATUS_STOPPED;
            photoCaptureStatus = MavlinkCameraControl.PHOTO_CAPTURE_IDLE;
        }
    }
*/

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    DeadMouseArea { anchors.fill: parent }

    ColumnLayout{
        id:                 mainLayout
        anchors.margins:    _smallMargins
        anchors.top:        parent.top
        anchors.left:       parent.left
        spacing:            ScreenTools.defaultFontPixelHeight

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth:  true
                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 7
                spacing:            0

                QGCColoredImage {
                    Layout.alignment:       Qt.AlignHCenter
                    source:                 "/res/gear-black.svg"
                    mipmap:                 true
                    Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.5
                    Layout.preferredWidth:  Layout.preferredHeight
                    sourceSize.height:      Layout.preferredHeight
                    color:                  qgcPal.text
                    fillMode:               Image.PreserveAspectFit

                    QGCMouseArea {
                        fillItem:   parent
                        onClicked:  settingsDialogComponent.createObject(mainWindow).open()
                    }
                }

                QGCLabel {
                    Layout.alignment:   Qt.AlignHCenter
                    text:               qsTr("Zoom")
                    font.pointSize:     ScreenTools.smallFontPointSize
                    visible:            _camera.hasZoom
                }

                QGCSlider {
                    id: zoomSlider
                    Layout.alignment:   Qt.AlignHCenter
                    Layout.fillHeight:  true
                    orientation:        Qt.Vertical
                    to:                 _camera.maxZoomLevel.value
                    from:               _camera.minZoomLevel.value
                    onMoved:            _camera.zoomLevel = value
                    visible:            _camera.hasZoom
                    Connections{
                        target: _camera
                        onZoomLevelChanged: {
                            zoomSlider.value = _camera.zoomLevel
                        }
                    }
                }

                // Zoom button
                Rectangle {
                    Layout.topMargin: ScreenTools.defaultFontPixelWidth / 2
                    id: zoomResetButton
                    Layout.alignment:   Qt.AlignHCenter
                    color:              _camera && _camera.zoomEnabled ? qgcPal.colorRed : qgcPal.windowShadeLight
                    width:              ScreenTools.defaultFontPixelWidth * 5
                    height:             width
                    radius:             width * 0.5
                    border.color:       qgcPal.buttonText
                    border.width:       2
                    visible:            _camera.hasZoom

                    QGCColoredImage {
                        height:             parent.height * 0.8
                        width:              height
                        anchors.centerIn:   parent
                        source:             "/qmlimages/ZoomMinus.svg"
                        fillMode:           Image.PreserveAspectCrop
                        color:              qgcPal.text
                        MouseArea {
                            anchors.fill:   parent
                            onClicked: {
                                _camera.zoomLevel = 1
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                spacing: _margins

                // Camera name
                QGCLabel {
                    Layout.alignment:   Qt.AlignHCenter
                    text:               _camera.modelName
                    visible:            _cameraManager.cameras.length > 1
                }

                // Front/Bottom camera switch
                Rectangle {
                    id:cameraSwitch
                    Layout.alignment:   Qt.AlignHCenter
                    width:              ScreenTools.defaultFontPixelWidth * 10
                    height:             width / 1.6
                    color:              'transparent'
                    radius:             height * 0.2
                    visible:            _cameraInVideoMode
                    state: _camera.streamIndex > 1 ? "Bottom" : "Front"

                    states:[
                        State{
                            name: "Front"
                            PropertyChanges{
                                target: drone
                                x: fov.x - drone.width / 2 - 4
                                y: cameraSwitch.y + (cameraSwitch.height - drone.height) / 2
                            }
                            PropertyChanges {
                                target: fov
                                rotation: -90
                            }
                            PropertyChanges {
                                target: arr_cclockwise
                                opacity: 0
                            }
                            PropertyChanges {
                                target: arr_clockwise
                                opacity: 1
                            }
                        },
                        State{
                            name: "Bottom"
                            PropertyChanges{
                                target: drone
                                x: fov.x + (fov.width - drone.width) / 2 - 3
                                y: cameraSwitch.y - 4
                            }
                            PropertyChanges {
                                target: fov
                                rotation: 0
                            }
                            PropertyChanges {
                                target: arr_cclockwise
                                opacity: 1
                            }
                            PropertyChanges {
                                target: arr_clockwise
                                opacity: 0
                            }
                        }
                    ]

                    transitions: Transition {
                        NumberAnimation { properties: "x,y,rotation,opacity"; easing.type: Easing.InOutQuad; duration: 200 }
                    }

                    MouseArea {
                        id: cameraSwitchTrigger
                        anchors.fill:   parent
                        onClicked: {
                            _camera.setStreamIndex(_camera.streamIndex > 1 ? 1 : 2);
                            enabled = false
                            cameraSwitchTimeout.start()
                            timeoutLabelRect.visible = true
                        }
                    }



                    Timer{
                        property int elapsed: 0
                        property int timeout: 2000
                        id: cameraSwitchTimeout
                        interval: 1000
                        running: false
                        repeat: true
                        onTriggered: {
                            elapsed+=interval
                            if(elapsed >= timeout){
                                running = false
                                elapsed = 0
                                cameraSwitchTrigger.enabled = true
                                timeoutLabelRect.visible = false
                                timeoutLabel.text = Math.round(timeout/1000) + " s"
                            } else {
                                timeoutLabel.text = Math.round((timeout - elapsed)/1000) + " s"
                            }
                        }
                        Component.onCompleted: timeoutLabel.text = Math.round(timeout/1000) + " s"
                    }

                    QGCColoredImage {
                        id: drone
                        height:             parent.height - ScreenTools.defaultFontPixelHeight
                        width:              height
                        // anchors.centerIn:   parent
                        source:             "/custom/img/drone.svg"
                        fillMode:           Image.PreserveAspectFit
                        sourceSize.height:  height
                        color:              qgcPal.text
                    }

                    QGCColoredImage{
                        id: fov
                        height:             parent.height - ScreenTools.defaultFontPixelHeight
                        width:              height
                        anchors.centerIn:   parent
                        source:             "/custom/img/drone_fov.svg"
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit
                        color:              qgcPal.text
                    }

                    QGCColoredImage{
                        id: arr_cclockwise
                        height:             parent.height
                        width:              height / 3
                        anchors.right:      parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        source:             "/custom/img/arrowcc.svg"
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit
                        color:              qgcPal.text
                    }

                    QGCColoredImage{
                        id: arr_clockwise
                        height:             parent.height / 3
                        width:              parent.height
                        anchors.bottom:     parent.bottom
                        source:             "/custom/img/arrowc.svg"
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit
                        color:              qgcPal.text
                    }

                    QGCColoredImage{
                        id: toBottom

                    }

                    Rectangle{
                        id: timeoutLabelRect
                        anchors.centerIn: parent
                        width: timeoutLabel.implicitWidth + ScreenTools.defaultFontPixelWidth
                        height: timeoutLabel.implicitHeight + ScreenTools.defaultFontPixelHeight
                        radius: ScreenTools.buttonBorderRadius
                        color: qgcPal.button
                        visible: false
                        QGCLabel{
                            id: timeoutLabel
                            anchors.centerIn: parent
                            font.pointSize: ScreenTools.largeFontPointSize
                            color: qgcPal.buttonText
                        }
                    }
                }

                ColumnLayout {
                    Layout.alignment:   Qt.AlignHCenter
                    spacing:            _smallMargins
                    visible:            true //_camera.capturesVideo || _camera.capturesPhotos

                    // Take Photo, Start/Stop Video button
                    Rectangle {
                        Layout.alignment:   Qt.AlignHCenter
                        color:              Qt.rgba(0,0,0,0)
                        width:              ScreenTools.defaultFontPixelWidth * 6
                        height:             width
                        radius:             width * 0.5
                        border.color:       qgcPal.buttonText
                        border.width:       3

                        Rectangle {
                            // anchors.centerIn snaps to integer coordinates, which
                            // depending on DPI can throw the centering off.
                            // Setting alignWhenCentered to false avoids this issue.
                            anchors {
                                centerIn:           parent
                                alignWhenCentered:  false
                            }
                            width:              parent.width * (!_videoCaptureIdle ? 0.5 : 0.75)
                            height:             width
                            radius:             !_videoCaptureIdle ? 0 : width * 0.5
                            color:              _isShootingInCurrentMode || _canShootInCurrentMode ? qgcPal.colorRed : qgcPal.colorGrey

                            property bool _isShootingInPhotoMode:   _cameraInPhotoMode && _camera.photoCaptureStatus === MavlinkCameraControlInterface.CapturePhotosStateCapturingSinglePhoto
                            property bool _isShootingInVideoMode:   (!_cameraInPhotoMode && _camera.videoCaptureStatus === MavlinkCameraControlInterface.CaptureVideoStateCapturing)
                            property bool _isShootingInCurrentMode: _cameraInPhotoMode ? _isShootingInPhotoMode : _isShootingInVideoMode
                            property bool _isShootingInOtherMode:   _cameraInPhotoMode ? _isShootingInVideoMode : _isShootingInPhotoMode
                            property bool _canShootInCurrentMode:   _isShootingInOtherMode ?
                                                                        (_cameraInPhotoMode ? _camera.photosInVideoMode : _camera.videoInPhotoMode) :
                                                                        true
                        }

                        MouseArea {
                            anchors.fill:   parent
                            onClicked:      toggleShooting()

                            function toggleShooting() {
                                if (_cameraInPhotoMode) {
                                    if (_camera.photoCaptureStatus === MavlinkCameraControlInterface.CapturePhotosStateCapturingMultiplePhotos) {
                                        _camera.stopTakePhoto()
                                    } else if (_camera.photoCaptureStatus === MavlinkCameraControlInterface.CapturePhotosStateIdle) {
                                        _camera.takePhoto()
                                    }
                                } else {
                                    _camera.toggleVideoRecording()
                                }
                            }
                        }
                    }

                    // Record time / Capture count
                    Rectangle {
                        Layout.alignment:       Qt.AlignHCenter
                        color:                  _videoCaptureIdle && _photoCaptureIdle ? "transparent" : qgcPal.colorRed
                        Layout.preferredWidth:  (_cameraInVideoMode ? videoRecordTime.width : photoCaptureCount.width) + (_smallMargins * 2)
                        Layout.preferredHeight: (_cameraInVideoMode ? videoRecordTime.height : photoCaptureCount.height)
                        radius:                 _smallMargins

                        // Video record time
                        QGCLabel {
                            id:                 videoRecordTime
                            anchors.leftMargin: _smallMargins
                            anchors.left:       parent.left
                            anchors.top:        parent.top
                            text:               _videoCaptureIdle ? "00:00:00" : _camera.recordTimeStr
                            visible:            _cameraInVideoMode
                        }

                        // Photo capture count
                        QGCLabel {
                            id:                 photoCaptureCount
                            anchors.leftMargin: _smallMargins
                            anchors.left:       parent.left
                            anchors.top:        parent.top
                            text:               _activeVehicle ? ('00000' + _activeVehicle.cameraTriggerPoints.count).slice(-5) : "00000"
                            visible:            _cameraInPhotoMode
                        }
                    }
                }

                //-- Status Information
                // ColumnLayout {
                //     Layout.alignment:   Qt.AlignHCenter
                //     spacing:            0
                //     visible:            storageStatus.visible || batteryStatus.visible

                //     QGCLabel {
                //         id:                 storageStatus
                //         Layout.alignment:   Qt.AlignHCenter
                //         text:               qsTr("Free: ") + _camera.storageFreeStr
                //         font.pointSize:     ScreenTools.defaultFontPointSize
                //         visible:            _camera.storageStatus === MavlinkCameraControl.STORAGE_READY
                //     }

                //     QGCLabel {
                //         id:                 batteryStatus
                //         Layout.alignment:   Qt.AlignHCenter
                //         text:               qsTr("Battery: ") + _camera.batteryRemainingStr
                //         font.pointSize:     ScreenTools.defaultFontPointSize
                //         visible:            _camera.batteryRemaining >= 0
                //     }
                // }



                ColumnLayout {
                    width: ScreenTools.defaultFontPixelWidth * 10
                    id:                 trackingControls
                    Layout.alignment:   Qt.AlignHCenter
                    spacing:            0
                    visible:            _camera.hasTracking

                    Rectangle {
                        Layout.alignment:       Qt.AlignHCenter
                        color:                  _camera.trackingEnabled ? qgcPal.colorRed : qgcPal.windowShadeLight
                        Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 6
                        Layout.preferredHeight: Layout.preferredWidth
                        border.color:           qgcPal.buttonText
                        border.width:           3

                        QGCColoredImage {
                            height:             parent.height * 0.5
                            width:              height
                            anchors.centerIn:   parent
                            source:             "/qmlimages/TrackingIcon.svg"
                            fillMode:           Image.PreserveAspectFit
                            sourceSize.height:  height
                            color:              qgcPal.text
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                _camera.trackingEnabled = !_camera.trackingEnabled;
                            }
                        }
                    }

                    QGCLabel {
                        Layout.alignment:   Qt.AlignHCenter
                        text:               qsTr("Camera Tracking")
                        font.pointSize:     ScreenTools.smallFontPointSize
                    }
                }
            }

            Component {
                id: settingsDialogComponent

                QGCPopupDialog {
                    title:      qsTr("Settings")
                    buttons:    Dialog.Close

                    property bool _multipleMavlinkCameras:          _cameraManager.cameras.count > 1
                    property bool _multipleMavlinkCameraStreams:    _camera.streamLabels.length > 1
                    property bool _cameraStorageSupported:          _camera.storageStatus !== MavlinkCameraControlInterface.STORAGE_NOT_SUPPORTED
                    property var  _videoSettings:                   QGroundControl.settingsManager.videoSettings
                    property var  _foxFourSettings:                 QGroundControl.settingsManager.foxFourSettings

                    ColumnLayout {
                        spacing: _margins

                        GridLayout {
                            id:     gridLayout
                            flow:   GridLayout.TopToBottom
                            rows:   dynamicRows + _camera.activeSettings.length

                            property int dynamicRows: 12

                            // First column
                            QGCLabel {
                                text:               qsTr("Camera")
                                visible:            _multipleMavlinkCameras
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Video Stream")
                                visible:            _multipleMavlinkCameraStreams
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Thermal View Mode")
                                visible:            _camera.thermalStreamInstance
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Blend Opacity")
                                visible:            _camera.thermalStreamInstance && _camera.thermalMode === MavlinkCameraControlInterface.THERMAL_BLEND
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            // Mavlink Camera Protocol active settings
                            Repeater {
                                model: _camera.activeSettings

                                QGCLabel {
                                    text: _camera.getFact(modelData).shortDescription
                                }
                            }

                            QGCLabel {
                                text:               qsTr("Photo Mode")
                                visible:            _camera.capturesPhotos
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Photo Interval (seconds)")
                                visible:            _camera.capturesPhotos && _camera.photoCaptureMode === MavlinkCameraControlInterface.PHOTO_CAPTURE_TIMELAPSE
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Video Grid Lines")
                                visible:            _camera.hasVideoStream
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Video Screen Fit")
                                visible:            _camera.hasVideoStream
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Video Toolbar Overlap")
                            }

                            QGCLabel {
                                text:               qsTr("Exposure multiplier")
                            }

                            QGCLabel {
                                text:               qsTr("Reset Camera Defaults")
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            QGCLabel {
                                text:               qsTr("Storage")
                                visible:            _cameraStorageSupported
                                onVisibleChanged:   gridLayout.dynamicRows += visible ? 1 : -1
                            }

                            // Second column
                            QGCComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                model:              _cameraManager.cameraLabels
                                currentIndex:       _cameraManager.currentCamera
                                visible:            _multipleMavlinkCameras
                                onActivated:        (index) => { _cameraManager.currentCamera = index }
                            }

                            QGCComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                model:              _camera.streamLabels
                                currentIndex:       _camera.currentStream
                                visible:            _multipleMavlinkCameraStreams
                                onActivated:        (index) => { _camera.currentStream = index }
                            }

                            QGCComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                model:              [ qsTr("Off"), qsTr("Blend"), qsTr("Full"), qsTr("Picture In Picture") ]
                                currentIndex:       _camera.thermalMode
                                visible:            _camera.thermalStreamInstance
                                onActivated:        (index) => { _camera.thermalMode = index }
                            }

                            QGCSlider {
                                Layout.fillWidth:   true
                                to:                 100
                                from:               0
                                value:              _camera.thermalOpacity
                                live:               true
                                visible:            _camera.thermalStreamInstance && _camera.thermalMode === MavlinkCameraControlInterface.THERMAL_BLEND
                                onValueChanged:     _camera.thermalOpacity = value
                            }

                            // Mavlink Camera Protocol active settings
                            Repeater {
                                model: _camera.activeSettings

                                RowLayout {
                                    Layout.fillWidth:   true
                                    spacing:            ScreenTools.defaultFontPixelWidth

                                    property var    _fact:      _camera.getFact(modelData)
                                    property bool   _isBool:    _fact.typeIsBool
                                    property bool   _isCombo:   !_isBool && _fact.enumStrings.length > 0
                                    property bool   _isSlider:  _fact && !isNaN(_fact.increment)
                                    property bool   _isEdit:    !_isBool && !_isSlider && _fact.enumStrings.length < 1

                                    FactComboBox {
                                        Layout.fillWidth:   true
                                        sizeToContents:     true
                                        fact:               parent._fact
                                        indexModel:         false
                                        visible:            parent._isCombo
                                    }
                                    FactTextField {
                                        Layout.fillWidth:   true
                                        fact:               parent._fact
                                        visible:            parent._isEdit
                                    }
                                    QGCSlider {
                                        Layout.fillWidth:           true
                                        to:               parent._fact.max
                                        from:               parent._fact.min
                                        stepSize:                   parent._fact.increment
                                        visible:                    parent._isSlider
                                        live:   false
                                        property bool initialized:  false

                                        onValueChanged: {
                                            if (!initialized) {
                                                return
                                            }
                                            parent._fact.value = value
                                        }

                                        Component.onCompleted: {
                                            value = parent._fact.value
                                            initialized = true
                                        }
                                    }
                                    QGCCheckBox {
                                        checked:    parent._fact ? parent._fact.value : false
                                        visible:    parent._isBool
                                        onClicked:  parent._fact.value = checked ? 1 : 0
                                    }
                                }
                            }

                            QGCComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                model:              [ qsTr("Single"), qsTr("Time Lapse") ]
                                currentIndex:       _camera.photoCaptureMode
                                visible:            _camera.capturesPhotos
                                onActivated:        (index) => { _camera.photoCaptureMode = index }
                            }

                            QGCSlider {
                                Layout.fillWidth:   true
                                to:                 60
                                from:               1
                                stepSize:           1
                                value:              _camera.photoLapse
                                displayValue:       true
                                live:               true
                                visible:            _camera.capturesPhotos && _camera.photoCaptureMode === MavlinkCameraControlInterface.PHOTO_CAPTURE_TIMELAPSE
                                onValueChanged:     _camera.photoLapse = value
                            }

                            QGCCheckBox {
                                checked:    _videoSettings.gridLines.rawValue
                                visible:    _camera.hasVideoStream
                                onClicked:  _videoSettings.gridLines.rawValue = checked ? 1 : 0
                            }

                            FactComboBox {
                                Layout.fillWidth:   true
                                sizeToContents:     true
                                fact:               _videoSettings.videoFit
                                indexModel:         false
                                visible:            _camera.hasVideoStream
                            }

                            QGCCheckBox{
                                checked:    _foxFourSettings.videoToolBarOverlap.rawValue
                                // visible:    _camera.hasVideoStream
                                onClicked:  _foxFourSettings.videoToolBarOverlap.rawValue = checked ? 1 : 0
                            }

                            FactSlider {
                                Layout.fillWidth:   true
                                fact:               _foxFourSettings.exposureMultiplier
                                majorTickStepSize: 1
                            }

                            QGCButton {
                                Layout.fillWidth:   true
                                text:               qsTr("Reset")
                                onClicked:          resetPrompt.open()
                                MessageDialog {
                                    id:                 resetPrompt
                                    title:              qsTr("Reset Camera to Factory Settings")
                                    text:               qsTr("Confirm resetting all settings?")
                                    buttons:            MessageDialog.Yes | MessageDialog.No

                                    onButtonClicked: function (button, role) {
                                        switch (button) {
                                        case MessageDialog.Yes:
                                            _camera.resetSettings()
                                            resetPrompt.close()
                                            break;
                                        case MessageDialog.No:
                                            resetPrompt.close()
                                            break;
                                        }
                                    }
                                }
                            }

                            QGCButton {
                                Layout.fillWidth:   true
                                text:               qsTr("Format")
                                visible:            _cameraStorageSupported
                                onClicked:          formatPrompt.open()
                                MessageDialog {
                                    id:                 formatPrompt
                                    title:              qsTr("Format Camera Storage")
                                    text:               qsTr("Confirm erasing all files?")
                                    buttons:            MessageDialog.Yes | MessageDialog.No

                                    onButtonClicked: function (button, role) {
                                        switch (button) {
                                        case MessageDialog.Yes:
                                            _camera.formatCard()
                                            formatPrompt.close()
                                            break;
                                        case MessageDialog.No:
                                            formatPrompt.close()
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout{
                Layout.fillHeight: true
                spacing:0
                visible: _activeVehicle.autopilotPlugin.exposureAvailable

                QGCLabel {
                    Layout.alignment:   Qt.AlignHCenter
                    text:               qsTr("Exp.")
                    font.pointSize:     ScreenTools.smallFontPointSize
                }



                Timer{
                    property int elapsed: 0
                    property int timeout: 3000
                    id: exposureSliderTimeout
                    interval: 1000
                    running: false
                    repeat: true
                    onTriggered: {
                        elapsed+=interval
                        if(elapsed >= timeout){
                            running = false
                            elapsed = 0
                            expSlider.enabled = true
                            exposureTimeoutRect.visible = false
                            exposureTimeoutLabel.text = Math.round(timeout/1000) + "s"
                        } else {
                            exposureTimeoutLabel.text = Math.round((timeout - elapsed)/1000) + "s"
                        }
                    }
                    Component.onCompleted: exposureTimeoutLabel.text = Math.round(timeout/1000) + " s"
                }

                QGCSlider {
                    live: false
                    id: expSlider
                    orientation: Qt.Vertical
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true
                    from: 1
                    to: 20
                    snapMode: Slider.SnapAlways
                    stepSize: 1
                    property var _foxFourSettings: QGroundControl.settingsManager.foxFourSettings
                    onPressedChanged: {
                        if(pressed){
                            return;
                        }
                        let compId = globalShortcuts.currentComputerId
                        let paramSetter = globalShortcuts.parameterSetter

                        let newExposure = Math.floor(Math.pow(_foxFourSettings.exposureMultiplier.value , value))
                        paramSetter.setParameter(compId, "CAM_EXPOSURE", newExposure)
                        enabled = false
                        exposureSliderTimeout.start()
                        exposureTimeoutRect.visible = true
                    }

                    Connections {
                        target: globals.activeVehicle.parameterManager
                        onParametersReadyChanged: (ready) => {
                                                      if (!ready) return
                                                      let compId = globalShortcuts.currentComputerId
                                                      if (compId === 0) return
                                                      let paramSetter = globalShortcuts.parameterSetter
                                                      let exposure = Math.floor(paramSetter.getParameter(compId, "CAM_EXPOSURE"))
                                                      expSlider.value = Math.round(Math.log(exposure / 2) / Math.log(_foxFourSettings.exposureMultiplier.value))
                                                  }
                    }
                    Rectangle{
                        z: 100
                        id: exposureTimeoutRect
                        anchors.centerIn: parent
                        width: exposureTimeoutLabel.implicitWidth + ScreenTools.defaultFontPixelWidth
                        height: exposureTimeoutLabel.implicitHeight + ScreenTools.defaultFontPixelHeight
                        radius: ScreenTools.buttonBorderRadius
                        color: qgcPal.button
                        visible: false
                        QGCLabel{
                            id: exposureTimeoutLabel
                            anchors.centerIn: parent
                            // visible: false
                            font.pointSize: ScreenTools.largeFontPointSize
                            color: qgcPal.buttonText
                        }
                    }
                }
            }
        }

        ColumnLayout{
            Layout.fillWidth: true
            Layout.margins:   _smallMargins
            spacing: 0
            QGCLabel {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Video Source")
            }
            QGCComboBox {
                Layout.fillWidth: true
                model:            _sources.map(source => source.name)
                currentIndex:     _sources.findIndex(source => source.type === _currentType && source.url === _currentUrl)
                visible:          _sources.length > 0
                enabled:          !QGroundControl.settingsManager.foxFourSettings.autoConfigureStream.rawValue

                property var    _sourceManager: QGroundControl.corePlugin.videoSourceManager
                property var    _sources:       _sourceManager.videoSources
                property var    _videoSettings: QGroundControl.settingsManager.videoSettings
                property string _currentType:   _videoSettings.videoSource.rawValue
                property string _currentUrl: {
                    switch (_currentType) {
                    case _videoSettings.rtspVideoSource: return _videoSettings.rtspUrl.rawValue
                    case _videoSettings.tcpVideoSource:  return _videoSettings.tcpUrl.rawValue
                    default:                             return _videoSettings.udpUrl.rawValue
                    }
                }
                onActivated: (index) => {
                                 _sourceManager.setSource(index)
                             }
            }

            QGCLabel {
                Layout.alignment: Qt.AlignHCenter
                visible: !!_activeVehicle && _activeVehicle.vehicleLinkManager.linkNames.length > 1
                text: qsTr("Primary link")
            }
            QGCComboBox {
                id: primaryLinkCombo
                Layout.fillWidth: true
                visible: !!_activeVehicle && _activeVehicle.vehicleLinkManager.linkNames.length > 1
                alternateText: _primaryLinkName

                property var    _rgLinkNames:     _activeVehicle ? _activeVehicle.vehicleLinkManager.linkNames : []
                property var    _rgLinkStatus:    _activeVehicle ? _activeVehicle.vehicleLinkManager.linkStatuses : []
                property string _primaryLinkName: _activeVehicle ? _activeVehicle.vehicleLinkManager.primaryLinkName : ""
                function updateComboModel() {
                    let linkModel = []
                    let widest = 0
                    for (let i = 0; i < _rgLinkNames.length; i++) {
                        const status = _rgLinkStatus[i] || ""
                        const label = _rgLinkNames[i] + (status === "" ? "" : " " + status)
                        linkModel.push(label)
                    }
                    model = linkModel
                    currentIndex = -1
                }

                Component.onCompleted:  updateComboModel()
                on_RgLinkNamesChanged:  updateComboModel()
                on_RgLinkStatusChanged: updateComboModel()

                onActivated: (index) => {
                                 _activeVehicle.vehicleLinkManager.primaryLinkName = _rgLinkNames[index]
                                 currentIndex = -1
                                 mainWindow.closeIndicatorDrawer()
                             }
            }
        }
    }


}
