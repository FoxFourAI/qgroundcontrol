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
    readonly property var _assistantCtrl: QGroundControl.corePlugin.assistantLinkController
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
    //-- Consolidated with live FoxFour tracking UX: drag = local zoom-to-region,
    //-- wheel = resize tracking box, left-click = lock target, right-click = reset zoom.
    Item {
        id: snapshotOverlay
        anchors.fill: parent
        anchors.topMargin: videoStreaming.anchors.topMargin
        visible: pipState.state === pipState.fullState && _snapshotCtrl && _snapshotCtrl.frozen
        z: 20

        // Local normalized zoom viewport [0..1] (0,0,1,1 = full frame)
        property real _cropX: 0.0
        property real _cropY: 0.0
        property real _cropW: 1.0
        property real _cropH: 1.0
        readonly property real _zoomFactor: 1.0 / Math.max(0.125, _cropW)
        readonly property bool _isZoomed: _cropW < 0.999

        readonly property real _imgAspect: (snapshotImage.implicitWidth > 0 && snapshotImage.implicitHeight > 0)
                                               ? (snapshotImage.implicitWidth / snapshotImage.implicitHeight)
                                               : (4.0 / 3.0)
        readonly property real _vpW: Math.min(width, height * _imgAspect)
        readonly property real _vpH: _vpW / _imgAspect
        readonly property real _vpX: (width - _vpW) / 2
        readonly property real _vpY: (height - _vpH) / 2

        function resetZoom() {
            _cropX = 0.0
            _cropY = 0.0
            _cropW = 1.0
            _cropH = 1.0
            if (typeof snapshotMouseArea !== "undefined" && snapshotMouseArea) {
                snapshotMouseArea._trackSize = 72
            }
        }

        function screenToNormX(sx) {
            if (_vpW <= 0) return 0.5
            var vx = Math.max(0.0, Math.min(1.0, (sx - _vpX) / _vpW))
            return Math.max(0.0, Math.min(1.0, _cropX + vx * _cropW))
        }

        function screenToNormY(sy) {
            if (_vpH <= 0) return 0.5
            var vy = Math.max(0.0, Math.min(1.0, (sy - _vpY) / _vpH))
            return Math.max(0.0, Math.min(1.0, _cropY + vy * _cropH))
        }

        onVisibleChanged: {
            if (visible) {
                resetZoom()
            }
        }

        Connections {
            target: _snapshotCtrl
            function onSnapshotSeqChanged() {
                snapshotOverlay.resetZoom()
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        Item {
            id: snapshotViewport
            x: snapshotOverlay._vpX
            y: snapshotOverlay._vpY
            width: snapshotOverlay._vpW
            height: snapshotOverlay._vpH
            clip: true

            Image {
                id: snapshotImage
                x: -snapshotOverlay._cropX * width
                y: -snapshotOverlay._cropY * height
                width: snapshotViewport.width / snapshotOverlay._cropW
                height: snapshotViewport.height / snapshotOverlay._cropH
                source: (_snapshotCtrl && _snapshotCtrl.snapshotSeq > 0)
                            ? ("image://f4snapshot/snapshot?seq=" + _snapshotCtrl.snapshotSeq)
                            : ""
                fillMode: Image.Stretch
                cache: false
                smooth: snapshotOverlay._cropW > 0.65
            }
        }

        MouseArea {
            id: snapshotMouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor

            property bool _pressedLeft: false
            property bool _zooming: false
            property real _startX: 0
            property real _startY: 0
            property real _curX: width / 2
            property real _curY: height / 2
            property real _trackSize: 72
            readonly property real _dragThreshold: 10

            function _applyZoomRegion(px0, py0, px1, py1) {
                var nx0 = snapshotOverlay.screenToNormX(Math.min(px0, px1))
                var nx1 = snapshotOverlay.screenToNormX(Math.max(px0, px1))
                var ny0 = snapshotOverlay.screenToNormY(Math.min(py0, py1))
                var ny1 = snapshotOverlay.screenToNormY(Math.max(py0, py1))
                var dw = nx1 - nx0
                var dh = ny1 - ny0
                if (dw < 0.01 && dh < 0.01) {
                    return
                }
                // Preserve exact source aspect ratio by using equal normalized width & height crop
                var oldCropW = snapshotOverlay._cropW
                var side = Math.max(0.125, Math.min(1.0, Math.max(dw, dh)))
                var cx = (nx0 + nx1) * 0.5
                var cy = (ny0 + ny1) * 0.5
                snapshotOverlay._cropX = Math.max(0.0, Math.min(1.0 - side, cx - side * 0.5))
                snapshotOverlay._cropY = Math.max(0.0, Math.min(1.0 - side, cy - side * 0.5))
                snapshotOverlay._cropW = side
                snapshotOverlay._cropH = side
                // Scale on-screen tracking box with zoom so native target footprint stays consistent
                _trackSize = Math.max(24, Math.min(480, _trackSize * (oldCropW / side)))
            }

            function _submitTrackAt(cx, cy) {
                var half = _trackSize * 0.5
                var nx0 = snapshotOverlay.screenToNormX(cx - half)
                var nx1 = snapshotOverlay.screenToNormX(cx + half)
                var ny0 = snapshotOverlay.screenToNormY(cy - half)
                var ny1 = snapshotOverlay.screenToNormY(cy + half)
                var nw = nx1 - nx0
                var nh = ny1 - ny0
                if (nw >= 0.008 && nh >= 0.008) {
                    _snapshotCtrl.selectNormalizedRect(nx0, ny0, nw, nh)
                }
            }

            onPressed: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    snapshotOverlay.resetZoom()
                    return
                }
                _startX = mouse.x
                _startY = mouse.y
                _curX = mouse.x
                _curY = mouse.y
                _pressedLeft = true
                _zooming = false
            }

            onPositionChanged: (mouse) => {
                _curX = mouse.x
                _curY = mouse.y
                if (_pressedLeft && !_zooming &&
                        (Math.abs(_curX - _startX) >= _dragThreshold || Math.abs(_curY - _startY) >= _dragThreshold)) {
                    _zooming = true
                }
            }

            onWheel: (wheel) => {
                _trackSize = Math.max(12, Math.min(600, _trackSize + wheel.angleDelta.y * 0.1))
            }

            onReleased: (mouse) => {
                if (mouse.button !== Qt.LeftButton) {
                    return
                }
                if (_zooming) {
                    _applyZoomRegion(_startX, _startY, mouse.x, mouse.y)
                } else if (_pressedLeft) {
                    _submitTrackAt(mouse.x, mouse.y)
                }
                _pressedLeft = false
                _zooming = false
            }
        }

        // Zoom-to-region drag rectangle (matches FoxFourOnScreenCameraTrackingController)
        Rectangle {
            visible: snapshotMouseArea._zooming
            color: Qt.rgba(0.1, 0.85, 0.1, 0.15)
            border.color: "green"
            border.width: 2
            x: Math.min(snapshotMouseArea._startX, snapshotMouseArea._curX)
            y: Math.min(snapshotMouseArea._startY, snapshotMouseArea._curY)
            width: Math.abs(snapshotMouseArea._curX - snapshotMouseArea._startX)
            height: Math.abs(snapshotMouseArea._curY - snapshotMouseArea._startY)
        }

        // Cursor-centered tracking box (wheel resizes, left-click locks — matches live tracking)
        Rectangle {
            visible: !snapshotMouseArea._zooming
            color: "transparent"
            border.color: "#0bfc03"
            border.width: 3
            width: snapshotMouseArea._trackSize
            height: snapshotMouseArea._trackSize
            x: snapshotMouseArea._curX - width * 0.5
            y: snapshotMouseArea._curY - height * 0.5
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
                        var zoomTag = snapshotOverlay._isZoomed
                                          ? qsTr(" (%1×)").arg(snapshotOverlay._zoomFactor.toFixed(1))
                                          : ""
                        var hint = snapshotOverlay._isZoomed
                                       ? qsTr("Click: lock · Wheel: box · Right-click: 1× · Esc")
                                       : qsTr("Drag: zoom · Wheel: box · Click: lock · Esc")
                        return qsTr("FROZEN SNAPSHOT%1 · %2s ago · %3 KB (Q%4) · %5")
                            .arg(zoomTag)
                            .arg(_snapshotCtrl.snapshotAgeSec.toFixed(1))
                            .arg(_snapshotCtrl.snapshotSizeKb)
                            .arg(_snapshotCtrl.snapshotQuality)
                            .arg(hint)
                    }
                    return _snapshotCtrl.statusText
                }
                color: "white"
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }

    //-- Compact Foxfour Assistant Telemetry Link Button (confirmed green only on server HTTP 200 ACK)
    Rectangle {
        id: assistantActionButton
        visible: pipState.state === pipState.fullState && _assistantCtrl
        z: 26
        anchors.verticalCenter: snapshotActionButton.verticalCenter
        anchors.right: snapshotActionButton.left
        anchors.rightMargin: 8
        radius: 6
        color: (_assistantCtrl && _assistantCtrl.confirmed)
                   ? Qt.rgba(0.06, 0.24, 0.14, 0.88)
                   : (_assistantCtrl && (_assistantCtrl.state === "rejected" || _assistantCtrl.state === "error"))
                         ? Qt.rgba(0.38, 0.10, 0.10, 0.88)
                         : Qt.rgba(0.08, 0.10, 0.12, 0.80)
        border.color: (_assistantCtrl && _assistantCtrl.confirmed)
                          ? "#22c55e"
                          : (_assistantCtrl && _assistantCtrl.state === "connecting")
                                ? "#f59e0b"
                                : (_assistantCtrl && (_assistantCtrl.state === "rejected" || _assistantCtrl.state === "error"))
                                      ? "#ef4444"
                                      : "#64748b"
        border.width: 1
        width: assistantRow.implicitWidth + 18
        height: snapshotActionButton.height

        Row {
            id: assistantRow
            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                width: 8
                height: 8
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: {
                    if (!_assistantCtrl || !_assistantCtrl.enabled) return "#64748b"
                    if (_assistantCtrl.confirmed) return "#22c55e"
                    if (_assistantCtrl.state === "connecting") return "#f59e0b"
                    return "#ef4444"
                }
            }

            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
                text: {
                    if (!_assistantCtrl || !_assistantCtrl.enabled) return qsTr("Assistant")
                    if (_assistantCtrl.confirmed) return qsTr("Assistant LIVE")
                    if (_assistantCtrl.state === "connecting") return qsTr("Assistant...")
                    if (_assistantCtrl.state === "rejected") return qsTr("Assistant FULL")
                    return qsTr("Assistant ERR")
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!_assistantCtrl) return
                if (_assistantCtrl.enabled) {
                    assistantStopDialog.visible = true
                } else {
                    _assistantCtrl.setEnabled(true)
                }
            }
        }
    }

    //-- Confirmation dialog before disabling active Assistant forwarding (prevents accidental taps)
    Rectangle {
        id: assistantStopDialog
        visible: false
        z: 40
        anchors.fill: parent
        color: Qt.rgba(0.0, 0.0, 0.0, 0.55)

        MouseArea {
            anchors.fill: parent
            onClicked: assistantStopDialog.visible = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: 340
            height: stopDialogCol.implicitHeight + 32
            radius: 10
            color: Qt.rgba(0.07, 0.09, 0.12, 0.96)
            border.color: "#475569"
            border.width: 1

            MouseArea { anchors.fill: parent }

            Column {
                id: stopDialogCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 18
                spacing: 12

                QGCLabel {
                    width: parent.width
                    color: "white"
                    font.bold: true
                    text: qsTr("Stop Foxfour Assistant?")
                }

                QGCLabel {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#cbd5e1"
                    font.pointSize: ScreenTools.smallFontPointSize
                    text: _assistantCtrl
                              ? qsTr("Disabling will stop forwarding live telemetry for session %1.").arg(_assistantCtrl.sessionId)
                              : qsTr("Disabling will stop forwarding live telemetry.")
                }

                Row {
                    anchors.right: parent.right
                    spacing: 10

                    Rectangle {
                        width: keepLbl.implicitWidth + 24
                        height: keepLbl.implicitHeight + 14
                        radius: 6
                        color: Qt.rgba(0.16, 0.20, 0.26, 0.95)
                        border.color: "#64748b"
                        border.width: 1
                        QGCLabel {
                            id: keepLbl
                            anchors.centerIn: parent
                            color: "white"
                            font.bold: true
                            font.pointSize: ScreenTools.smallFontPointSize
                            text: qsTr("Keep Running")
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: assistantStopDialog.visible = false
                        }
                    }

                    Rectangle {
                        width: stopLbl.implicitWidth + 24
                        height: stopLbl.implicitHeight + 14
                        radius: 6
                        color: Qt.rgba(0.75, 0.14, 0.16, 0.95)
                        border.color: "#f87171"
                        border.width: 1
                        QGCLabel {
                            id: stopLbl
                            anchors.centerIn: parent
                            color: "white"
                            font.bold: true
                            font.pointSize: ScreenTools.smallFontPointSize
                            text: qsTr("Stop Forwarding")
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                assistantStopDialog.visible = false
                                if (_assistantCtrl) _assistantCtrl.setEnabled(false)
                            }
                        }
                    }
                }
            }
        }
    }

    //-- Direct clickable Live Session URL pill (1-click opens & copies /live/<sess-id> when confirmed green)
    Rectangle {
        id: assistantUrlPill
        visible: pipState.state === pipState.fullState && _assistantCtrl && _assistantCtrl.confirmed && _assistantCtrl.liveUrl.length > 0
        z: 26
        anchors.top: assistantActionButton.bottom
        anchors.topMargin: 5
        anchors.right: snapshotActionButton.right
        radius: 6
        color: Qt.rgba(0.05, 0.14, 0.10, 0.90)
        border.color: "#22c55e"
        border.width: 1
        width: assistantUrlLbl.implicitWidth + 18
        height: assistantUrlLbl.implicitHeight + 10

        QGCLabel {
            id: assistantUrlLbl
            anchors.centerIn: parent
            color: "#86efac"
            font.pointSize: ScreenTools.smallFontPointSize * 0.92
            text: _assistantCtrl ? ("↗ " + _assistantCtrl.liveUrl) : ""
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (_assistantCtrl) _assistantCtrl.openLiveUrl()
            }
        }
    }

    //-- Explicit Assistant rejection / error reason banner (only shown when server rejects or fails)
    Rectangle {
        visible: pipState.state === pipState.fullState && _assistantCtrl && _assistantCtrl.enabled
                 && (_assistantCtrl.state === "rejected" || _assistantCtrl.state === "error")
        z: 26
        anchors.top: assistantActionButton.bottom
        anchors.topMargin: 6
        anchors.right: snapshotActionButton.right
        radius: 6
        color: Qt.rgba(0.18, 0.05, 0.06, 0.92)
        border.color: "#ef4444"
        border.width: 1
        width: Math.min(420, assistantErrLbl.implicitWidth + 20)
        height: assistantErrLbl.implicitHeight + 12

        QGCLabel {
            id: assistantErrLbl
            anchors.centerIn: parent
            width: parent.width - 16
            wrapMode: Text.WordWrap
            color: "#fecaca"
            font.pointSize: ScreenTools.smallFontPointSize
            text: _assistantCtrl ? _assistantCtrl.statusText : ""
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
