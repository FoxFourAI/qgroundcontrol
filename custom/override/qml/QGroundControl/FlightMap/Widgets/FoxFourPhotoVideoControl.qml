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
    width:      mainLayout.width + (_smallMargins * 2)
    height:     mainLayout.height + dropList.height + (_smallMargins * 4)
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

    RowLayout {
        id:                 mainLayout
        anchors.margins:    _smallMargins
        anchors.top:        parent.top
        anchors.left:       parent.left
        spacing:            ScreenTools.defaultFontPixelHeight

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
                state: _camera.cameraIndex > 1 ? "Bottom" : "Front"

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
                        _camera.setCameraIndex(_camera.cameraIndex > 1 ? 1 : 2);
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
        id:dropList
        property var vehicle: globals.activeVehicle
        property var ap : vehicle.autopilotPlugin
        anchors.top: mainLayout.bottom
        anchors.topMargin: parent._smallMargins
        anchors.left: parent.left
        anchors.leftMargin: parent._smallMargins
        anchors.right: parent.right
        anchors.rightMargin: parent._smallMargins
        anchors.bottomMargin: parent._smallMargins
        visible: vehicle != undefined
        spacing: ScreenTools.defaultFontPixelWidth / 2

        Repeater{
            model:_buttonList.buttons
            delegate: Item {
                Layout.fillWidth: true
                Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 2
                property var btn: modelData

                function processButtonPress() {
                    //changing flight
                    if (btn.type === 1) {
                        dropList.vehicle.flightMode = btn.flightModes[dropList.vehicle.flightMode === btn.flightModes[0] ? 1 : 0]
                        delayedButton.checked = false
                        delayedButton.progress = 0
                        return;
                    }

                    if (btn.type === 0) {
                        dropList.ap.setServo(btn.servoIndex,btn.activeValue)
                        statusButton.enabled = false
                        delayedButton.enabled = false
                        timeout.start()
                    }
                }

                function buttonName() {
                    if (btn.type === 1) {
                      return btn.name[dropList.vehicle.flightMode === btn.flightModes[0] ? 1 : 0]
                    }
                    return btn.name[0]
                }

                function buttonStatus() {
                    if (btn.type === 1) {
                        return dropList.vehicle.flightMode === btn.flightModes[0] ? 2 : 3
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
                        dropList.ap.setServo(btn.servoIndex,btn.defaultValue)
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
                        model: _buttonList.buttons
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
                                                    const modes = dropList.vehicle ? Array.from(dropList.vehicle.flightModes) : []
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
                                                    const modes = dropList.vehicle ? Array.from(dropList.vehicle.flightModes) : []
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
