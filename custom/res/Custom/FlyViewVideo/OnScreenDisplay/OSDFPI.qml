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
        const cr = Math.cos(roll*_D2R),  sr = Math.sin(roll*_D2R)
        const cp = Math.cos(pitch*_D2R), sp = Math.sin(pitch*_D2R)
        const cy = Math.cos(heading*_D2R),   sy = Math.sin(heading*_D2R)
        const fwd   = cp*cy*vn + cp*sy*ve - sp*vd
        const right = (sr*sp*cy - cr*sy)*vn + (sr*sp*sy + cr*cy)*ve + sr*cp*vd
        const down  = (cr*sp*cy + sr*sy)*vn + (cr*sp*sy - sr*cy)*ve + cr*cp*vd
        if (fwd <= 0) return
        const len = Math.hypot(fwd, right, down)
        const velocityDir = [right/len, down/len, fwd/len]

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
