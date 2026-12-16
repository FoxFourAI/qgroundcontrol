import QtQuick

import QGroundControl
import FoxFour.Widgets

OSDCanvas {
    id: root

    property real pitch: 0              // degrees, nose up = positive
    property real roll: 0               // degrees, right wing down = positive

    property real pitchRange: 45        // pitch at which the line reaches its max offset
    property real lineLength: Math.min(width, height) * 0.6
    property real gap: width * 0.08     // gap in the middle of the line

    onPitchChanged: requestPaint()
    onRollChanged:  requestPaint()

    onPaint: {
        var ctx = begin()

        var halfGap = gap / 2
        var half    = lineLength / 2 + halfGap
        var clamped = Math.max(-pitchRange, Math.min(pitchRange, pitch))
        var offset  = clamped / pitchRange * height * 0.4
        ctx.lineWidth = _style.majorLineWidth * 2
        ctx.setLineDash([4, 4])
        ctx.translate(width / 2, height / 2)

        // Fixed centre mark
        // ctx.beginPath()
        // ctx.arc(0, 0, style.majorLineWidth * 1.5, 0, 2 * Math.PI)
        // ctx.fill()

        // Roll/pitch line: rotate first, so pitch moves along the tilted axis
        ctx.rotate(-roll * Math.PI / 180)
        ctx.translate(0, offset)

        ctx.beginPath()
        ctx.moveTo(-half, 0)
        ctx.lineTo(-halfGap, 0)
        ctx.moveTo(half, 0)
        ctx.lineTo(halfGap, 0)
        ctx.stroke()
    }
}
