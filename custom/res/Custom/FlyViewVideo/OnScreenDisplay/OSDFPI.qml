import QtQuick

import FoxFour.Widgets 1.0
import QGroundControl

OSDCanvas {
    id: root

    property real aoa
    property real ssa
    property var cam
    property real radius
    readonly property real _D2R: Math.PI / 180
    property string color: "red"

    Behavior on aoa {NumberAnimation{duration: 100; easing.type: Easing.Linear}}
    Behavior on ssa {NumberAnimation{duration: 100; easing.type: Easing.Linear}}

    onColorChanged: requestPaint()
    onAoaChanged: requestPaint()
    onSsaChanged: requestPaint()

    Component.onCompleted: requestPaint()

    onPaint: {
        if (!visible || isNaN(aoa) || isNaN(ssa)) {
            return
        }
        var ctx = begin()

        //calculating air velocity direction
        const a = aoa * _D2R, b = ssa * _D2R
        const airVelocityDir = [Math.sin(b), Math.cos(b) * Math.sin(a), Math.cos(b)]

        //adjusting vector to the video by rotating it by camera mount tilt.
        const velVect = cam._rotX(airVelocityDir, cam.mountTilt)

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
