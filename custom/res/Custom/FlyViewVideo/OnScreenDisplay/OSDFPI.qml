import QtQuick

import FoxFour.Widgets 1.0
import QGroundControl

OSDCanvas {
    id: root

    property real roll
    property real pitch
    property real heading
    property real vn
    property real ve
    property real vd
    property var cam
    property real radius
    readonly property real _D2R: Math.PI / 180
    property string color: "red"

    Behavior on vn { NumberAnimation { duration: 100; easing.type: Easing.Linear } }
    Behavior on ve { NumberAnimation { duration: 100; easing.type: Easing.Linear } }
    Behavior on vd { NumberAnimation { duration: 100; easing.type: Easing.Linear } }

    onColorChanged: requestPaint()
    onRollChanged: requestPaint()
    onPitchChanged: requestPaint()
    onHeadingChanged: requestPaint()
    onVnChanged: requestPaint()
    onVeChanged: requestPaint()
    onVdChanged: requestPaint()

    Component.onCompleted: requestPaint()

    onPaint: {
        var ctx = begin()
        if (!visible || [roll, pitch, heading, vn, ve, vd].some(isNaN) || Math.hypot(vn, ve, vd) < 2) {
            return
        }

        // NED velocity -> body (fwd, right, down)
        const m = Qt.matrix4x4()                    // identity
        m.rotate(heading,   Qt.vector3d(0, 0, 1))       // R = Rz(yaw)
        m.rotate(pitch,     Qt.vector3d(0, 1, 0))       //   · Ry(pitch)
        m.rotate(roll,      Qt.vector3d(1, 0, 0))       //   · Rx(roll)   -> body-to-NED
        const vb = m.transposed().times(Qt.vector3d(vn, ve, vd))   // NED -> body
        if (vb.x <= 0) return
        const len = vb.length()
        const velocityDir = [vb.y/len, vb.z/len, vb.x/len]

        //adjusting vector to the video by rotating it by camera mount tilt.
        const velVect = cam._rotX(velocityDir, cam.mountTilt)

        //projecting position to the screen
        const proj = cam.projectCam(velVect)

        if (!proj) {
            return
        }

        function drawSegment(a, b) {
            ctx.moveTo(a.x, a.y);
            ctx.lineTo(b.x, b.y)
        }

        ctx.save()
        ctx.strokeStyle = color
        ctx.beginPath()
        ctx.moveTo(proj.x + radius, proj.y)
        ctx.arc(proj.x, proj.y, radius, 0, 2 * Math.PI)                       // body
        drawSegment(proj.minus(Qt.vector2d(0,2 * radius)), proj.minus(Qt.vector2d(0, radius)))
        drawSegment(proj.plus(Qt.vector2d(2 * radius , 0)), proj.plus(Qt.vector2d(radius, 0)))
        drawSegment(proj.minus(Qt.vector2d(2 * radius, 0)), proj.minus(Qt.vector2d(radius, 0)))
        ctx.stroke()
        ctx.restore()
    }
}
