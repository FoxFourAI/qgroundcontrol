import QtQuick

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView

Item {
    id: _root

    property Item pipView
    property Item pipState: videoPipState
    property bool toolbarOverlap : QGroundControl.settingsManager.foxFourSettings.videoToolBarOverlap.rawValue
    property bool toolbarVisible: !QGroundControl.videoManager.fullScreen
    property var statusGrid: null
    readonly property var _snapshotCtrl: QGroundControl.corePlugin.snapshotController
    property int _snapshotBoxSize: 64
    PipState {
        id:         videoPipState
        pipView:    _root.pipView
        isDark:     true

        onWindowAboutToOpen: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onWindowAboutToClose: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onStateChanged: {
            videoStreaming.osdVisible = videoPipState.state !== videoPipState.pipState
            if (videoPipState.state !== videoPipState.fullState) {
                QGroundControl.videoManager.fullScreen = false
            }
        }
    }

    Timer {
        id:           videoStartDelay
        interval:     2000;
        running:      false
        repeat:       false
        onTriggered:  QGroundControl.videoManager.startVideo()
    }

    //-- Video Streaming
    FlightDisplayViewVideo {
        statusGrid: _root.statusGrid
        id:             videoStreaming
        anchors.fill:   parent
        anchors.topMargin:{
            if (toolbarVisible && videoPipState.state === videoPipState.fullState && !_root.toolbarOverlap) {
                return ScreenTools.toolbarHeight
            }
            return 0
        }
        useSmallFont:   _root.pipState.state !== _root.pipState.fullState
        visible:        QGroundControl.videoManager.isStreamSource || QGroundControl.videoManager.isUvc

        OnScreenCameraTrackingController {
            id:                      cameraTrackingController
            anchors.fill:            parent
            camera:                  videoStreaming._camera
            videoWidth:              videoStreaming.getWidth()
            videoHeight:             videoStreaming.getHeight()
        }

        MouseArea {
            id:                         flyViewVideoMouseArea
            anchors.fill:               parent
            enabled:                    pipState.state === pipState.fullState
            hoverEnabled:               true

            property real _pressX:      0
            property real _pressY:      0
            property bool _dragging:    false
            readonly property real _dragThreshold: 10

            onDoubleClicked: QGroundControl.videoManager.fullScreen = !QGroundControl.videoManager.fullScreen

            onPressed: (mouse) => {
                _pressX = mouse.x
                _pressY = mouse.y
                _dragging = false
                cameraTrackingController.mousePressed(mouse.x, mouse.y)
            }

            onPositionChanged: (mouse) => {
                cameraTrackingController.mouseMoving(mouse.x, mouse.y)
                if (!_dragging && (Math.abs(mouse.x - _pressX) >= _dragThreshold || Math.abs(mouse.y - _pressY) >= _dragThreshold)) {
                    _dragging = true
                    onScreenGimbalController.mouseDragStart(_pressX, _pressY)
                }
                if (_dragging) {
                    onScreenGimbalController.mouseDragPositionChanged(mouse.x, mouse.y)
                }

            }

            onWheel: (wheel) => {
                         cameraTrackingController.wheelUsed(wheel)
                     }

            onReleased: (mouse) => {
                            cameraTrackingController.mouseReleased(mouse.x, mouse.y)
                if (_dragging) {
                    onScreenGimbalController.mouseDragEnd()
                } else {
                    onScreenGimbalController.mouseClicked(mouse.x, mouse.y)

                }
                _dragging = false
            }
        }
    }



    QGCLabel {
        text: qsTr("Double-click to exit full screen")
        font.pointSize: ScreenTools.largeFontPointSize
        visible: QGroundControl.videoManager.fullScreen
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -parent.height * 0.2

        onVisibleChanged: {
            if (visible) {
                labelAnimation.start()
            }
        }

        PropertyAnimation on opacity {
            id: labelAnimation
            duration: 10000
            from: 1.0
            to: 0.0
            easing.type: Easing.InExpo
        }
    }

    OnScreenGimbalController {
        id:                      onScreenGimbalController
        anchors.fill:            parent
        visible: pipState.state === pipState.fullState
        cameraTrackingEnabled:   !!(videoStreaming._camera && videoStreaming._camera.trackingEnabled)
    }


    ProximityRadarVideoView{
        anchors.fill:   parent
        vehicle:        QGroundControl.multiVehicleManager.activeVehicle
    }

    ObstacleDistanceOverlayVideo {
        id: obstacleDistance
        showText: pipState.state === pipState.fullState
    }

    //-- Frozen High-Quality Snapshot Overlay (degraded-link target selection)
    Item {
        id: snapshotOverlay
        anchors.fill: parent
        anchors.topMargin: videoStreaming.anchors.topMargin
        visible: pipState.state === pipState.fullState && _snapshotCtrl && _snapshotCtrl.frozen
        z: 20

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        Image {
            id: snapshotImage
            anchors.fill: parent
            source: (_snapshotCtrl && _snapshotCtrl.snapshotSeq > 0)
                        ? ("image://f4snapshot/snapshot?seq=" + _snapshotCtrl.snapshotSeq)
                        : ""
            fillMode: Image.PreserveAspectFit
            cache: false
            smooth: true
        }

        MouseArea {
            id: snapshotMouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.CrossCursor

            property bool _dragging: false
            property real _startX: 0
            property real _startY: 0
            property real _curX: width / 2
            property real _curY: height / 2
            readonly property real _dragThreshold: 12

            function _submitRect(px0, py0, px1, py1) {
                var pw = snapshotImage.paintedWidth
                var ph = snapshotImage.paintedHeight
                if (pw <= 0 || ph <= 0) {
                    return
                }
                var marginH = (snapshotImage.width - pw) / 2
                var marginV = (snapshotImage.height - ph) / 2
                var nx0 = Math.max(0.0, Math.min(1.0, (Math.min(px0, px1) - marginH) / pw))
                var nx1 = Math.max(0.0, Math.min(1.0, (Math.max(px0, px1) - marginH) / pw))
                var ny0 = Math.max(0.0, Math.min(1.0, (Math.min(py0, py1) - marginV) / ph))
                var ny1 = Math.max(0.0, Math.min(1.0, (Math.max(py0, py1) - marginV) / ph))
                var nw = nx1 - nx0
                var nh = ny1 - ny0
                if (nw >= 0.01 && nh >= 0.01) {
                    _snapshotCtrl.selectNormalizedRect(nx0, ny0, nw, nh)
                }
            }

            onPressed: (mouse) => {
                _startX = mouse.x
                _startY = mouse.y
                _curX = mouse.x
                _curY = mouse.y
                _dragging = false
            }

            onPositionChanged: (mouse) => {
                _curX = mouse.x
                _curY = mouse.y
                if (pressed && !_dragging &&
                        (Math.abs(_curX - _startX) >= _dragThreshold || Math.abs(_curY - _startY) >= _dragThreshold)) {
                    _dragging = true
                }
            }

            onWheel: (wheel) => {
                _root._snapshotBoxSize = Math.max(16, Math.min(320, _root._snapshotBoxSize + Math.round(wheel.angleDelta.y * 0.1)))
            }

            onReleased: (mouse) => {
                if (_dragging) {
                    _submitRect(_startX, _startY, mouse.x, mouse.y)
                } else {
                    var half = _root._snapshotBoxSize / 2
                    _submitRect(mouse.x - half, mouse.y - half, mouse.x + half, mouse.y + half)
                }
                _dragging = false
            }
        }

        // Drag-box preview
        Rectangle {
            visible: snapshotMouseArea._dragging
            color: Qt.rgba(0.05, 0.98, 0.01, 0.15)
            border.color: "#0bfc03"
            border.width: 3
            x: Math.min(snapshotMouseArea._startX, snapshotMouseArea._curX)
            y: Math.min(snapshotMouseArea._startY, snapshotMouseArea._curY)
            width: Math.abs(snapshotMouseArea._curX - snapshotMouseArea._startX)
            height: Math.abs(snapshotMouseArea._curY - snapshotMouseArea._startY)
        }

        // Hover cursor target box (scroll wheel resizes)
        Rectangle {
            visible: snapshotMouseArea.containsMouse && !snapshotMouseArea._dragging
            color: "transparent"
            border.color: "#0bfc03"
            border.width: 3
            width: _root._snapshotBoxSize
            height: _root._snapshotBoxSize
            x: snapshotMouseArea._curX - width / 2
            y: snapshotMouseArea._curY - height / 2
        }
    }

    //-- Compact Snapshot Status Banner (top-center)
    Rectangle {
        id: snapshotStatusBanner
        visible: pipState.state === pipState.fullState && _snapshotCtrl &&
                 (_snapshotCtrl.frozen || _snapshotCtrl.receiving || _snapshotCtrl.selecting || _snapshotCtrl.statusText.length > 0)
        z: 25
        anchors.top: parent.top
        anchors.topMargin: videoStreaming.anchors.topMargin + 12
        anchors.horizontalCenter: parent.horizontalCenter
        radius: 6
        color: (_snapshotCtrl && _snapshotCtrl.frozen && _snapshotCtrl.snapshotAgeSec > 5.5)
                   ? Qt.rgba(0.75, 0.32, 0.0, 0.90)
                   : Qt.rgba(0.06, 0.08, 0.10, 0.85)
        border.color: (_snapshotCtrl && _snapshotCtrl.frozen) ? "#0bfc03" : "#7FDBFF"
        border.width: 1
        width: snapshotBannerRow.implicitWidth + 24
        height: snapshotBannerRow.implicitHeight + 12

        Row {
            id: snapshotBannerRow
            anchors.centerIn: parent
            spacing: 10

            QGCLabel {
                text: {
                    if (!_snapshotCtrl) return ""
                    if (_snapshotCtrl.frozen) {
                        return qsTr("FROZEN SNAPSHOT · %1s ago · %2 KB (Q%3) · Click/drag target · Esc")
                            .arg(_snapshotCtrl.snapshotAgeSec.toFixed(1))
                            .arg(_snapshotCtrl.snapshotSizeKb)
                            .arg(_snapshotCtrl.snapshotQuality)
                    }
                    return _snapshotCtrl.statusText
                }
                color: "white"
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }

    //-- Compact Snapshot Trigger Button (top-right inside video view)
    Rectangle {
        id: snapshotActionButton
        visible: pipState.state === pipState.fullState && _snapshotCtrl
        z: 26
        anchors.top: parent.top
        anchors.topMargin: videoStreaming.anchors.topMargin + 12
        anchors.right: parent.right
        anchors.rightMargin: 185
        radius: 6
        color: (_snapshotCtrl && _snapshotCtrl.frozen)
                   ? Qt.rgba(0.85, 0.22, 0.05, 0.90)
                   : (_snapshotCtrl && _snapshotCtrl.receiving)
                         ? Qt.rgba(0.12, 0.40, 0.85, 0.90)
                         : Qt.rgba(0.08, 0.10, 0.12, 0.80)
        border.color: (_snapshotCtrl && _snapshotCtrl.frozen) ? "#ff8844" : "#7FDBFF"
        border.width: 1
        width: snapshotBtnLabel.implicitWidth + 22
        height: snapshotBtnLabel.implicitHeight + 14

        // Progress fill bar while receiving chunks
        Rectangle {
            visible: _snapshotCtrl && _snapshotCtrl.receiving
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: 3
            width: parent.width * (_snapshotCtrl ? _snapshotCtrl.progress : 0)
            color: "#0bfc03"
            radius: 2
        }

        QGCLabel {
            id: snapshotBtnLabel
            anchors.centerIn: parent
            color: "white"
            font.bold: true
            font.pointSize: ScreenTools.smallFontPointSize
            text: {
                if (!_snapshotCtrl) return qsTr("Snapshot")
                if (_snapshotCtrl.frozen) return qsTr("Unfreeze (Esc)")
                if (_snapshotCtrl.receiving) return qsTr("Snap %1%").arg(Math.round(_snapshotCtrl.progress * 100))
                return qsTr("Snapshot (Ctrl+F)")
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!_snapshotCtrl) return
                if (_snapshotCtrl.frozen || _snapshotCtrl.receiving) {
                    _snapshotCtrl.cancelSnapshot()
                } else {
                    _snapshotCtrl.requestSnapshot()
                }
            }
        }
    }

    //-- Post-Lock Live Confirmation Crop Card (bottom-right, 192x192 JPEG from VGM)
    Rectangle {
        id: snapshotConfirmCard
        visible: pipState.state === pipState.fullState && _snapshotCtrl && _snapshotCtrl.confirmVisible
        z: 26
        anchors.right: parent.right
        anchors.rightMargin: 185
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        width: 204
        height: 226
        radius: 8
        color: Qt.rgba(0.05, 0.06, 0.08, 0.92)
        border.color: (_snapshotCtrl && _snapshotCtrl.confirmLocked) ? "#0bfc03" : "#FAA307"
        border.width: 2

        Column {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 4

            Image {
                width: 192
                height: 192
                source: (_snapshotCtrl && _snapshotCtrl.confirmSeq > 0)
                            ? ("image://f4snapshot/confirm?seq=" + _snapshotCtrl.confirmSeq)
                            : ""
                fillMode: Image.PreserveAspectFit
                cache: false
                smooth: true
            }

            QGCLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: (_snapshotCtrl && _snapshotCtrl.confirmLocked) ? "#0bfc03" : "#FAA307"
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
                text: _snapshotCtrl ? _snapshotCtrl.confirmText : ""
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (_snapshotCtrl) _snapshotCtrl.dismissConfirm()
            }
        }
    }
}
