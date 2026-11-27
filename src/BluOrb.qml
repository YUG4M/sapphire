import QtQuick

// Blu — Sapphire's crystalline baby-blue mascot orb with mood-reactive glow and orbital animation.
Item {
    id: orb
    property int orbSize: 28
    property string mood: "idle" // "idle" | "thinking" | "speaking" | "alert"
    property real orbitAngle: 0
    property real breathScale: 1.0

    width: orbSize
    height: orbSize
    implicitWidth: orbSize
    implicitHeight: orbSize

    RotationAnimation on orbitAngle {
        from: 0
        to: 360
        duration: orb.mood === "thinking" ? 1300 : (orb.mood === "alert" ? 2100 : 7500)
        loops: Animation.Infinite
        running: visible
    }

    SequentialAnimation {
        running: visible
        loops: Animation.Infinite
        NumberAnimation {
            target: orb
            property: "breathScale"
            from: 0.96
            to: orb.mood === "thinking" || orb.mood === "alert" ? 1.08 : 1.03
            duration: orb.mood === "thinking" ? 550 : 1800
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: orb
            property: "breathScale"
            from: orb.mood === "thinking" || orb.mood === "alert" ? 1.08 : 1.03
            to: 0.96
            duration: orb.mood === "thinking" ? 550 : 1800
            easing.type: Easing.InOutSine
        }
    }

    // Soft ambient halo
    Rectangle {
        anchors.centerIn: parent
        width: orb.orbSize * 1.18
        height: orb.orbSize * 1.18
        radius: width / 2
        scale: orb.breathScale
        color: "transparent"
        border.width: orb.mood === "thinking" ? 1.6 : 1.0
        border.color: orb.mood === "alert" ? "#F87171" : "#38BDF8"
        opacity: orb.mood === "idle" ? 0.32 : 0.72
    }

    // Orbiting sparkle satellite
    Item {
        anchors.centerIn: parent
        width: orb.orbSize * 1.14
        height: orb.orbSize * 1.14
        rotation: orb.orbitAngle
        Rectangle {
            width: Math.max(3, Math.round(orb.orbSize * 0.13))
            height: width
            radius: width / 2
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            color: orb.mood === "alert" ? "#FBBF24" : "#BAE6FD"
        }
    }

    // Faceted Baby-Blue Sapphire Crystal Mascot
    Canvas {
        id: gemCanvas
        anchors.centerIn: parent
        width: Math.round(orb.orbSize * 0.78)
        height: width
        scale: orb.breathScale
        antialiasing: true

        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            var w = width;
            var h = height;
            ctx.clearRect(0, 0, w, h);

            var top = [w * 0.50, h * 0.06];
            var upL = [w * 0.15, h * 0.34];
            var upR = [w * 0.85, h * 0.34];
            var midL = [w * 0.08, h * 0.60];
            var midR = [w * 0.92, h * 0.60];
            var bot = [w * 0.50, h * 0.94];
            var coreTop = [w * 0.50, h * 0.30];
            var coreL = [w * 0.32, h * 0.55];
            var coreR = [w * 0.68, h * 0.55];

            function poly(pts, fill) {
                ctx.beginPath();
                ctx.moveTo(pts[0][0], pts[0][1]);
                for (var i = 1; i < pts.length; i++)
                    ctx.lineTo(pts[i][0], pts[i][1]);
                ctx.closePath();
                ctx.fillStyle = fill;
                ctx.fill();
            }

            // Facets of Blu
            poly([top, upL, coreTop], "#BAE6FD");
            poly([top, coreTop, upR], "#7DD3FC");
            poly([upL, midL, coreL], "#38BDF8");
            poly([upL, coreL, coreTop], "#7DD3FC");
            poly([coreTop, coreL, coreR], "#E0F2FE");
            poly([coreTop, coreR, upR], "#38BDF8");
            poly([upR, coreR, midR], "#0EA5E9");
            poly([midL, bot, coreL], "#0284C7");
            poly([coreL, bot, coreR], "#38BDF8");
            poly([coreR, bot, midR], "#0369A1");

            // Minimal cute expressive eyes inside core facet (only visible cleanly at larger sizes >= 34)
            if (w >= 26) {
                var eyeR = Math.max(1.2, w * 0.048);
                ctx.fillStyle = "#082F49";
                ctx.beginPath();
                ctx.arc(w * 0.43, h * 0.48, eyeR, 0, Math.PI * 2);
                ctx.arc(w * 0.57, h * 0.48, eyeR, 0, Math.PI * 2);
                ctx.fill();
            }

            // Outer sharp highlight edge
            ctx.strokeStyle = "#E0F2FE";
            ctx.lineWidth = Math.max(0.8, w * 0.035);
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(top[0], top[1]);
            ctx.lineTo(upR[0], upR[1]);
            ctx.lineTo(midR[0], midR[1]);
            ctx.lineTo(bot[0], bot[1]);
            ctx.lineTo(midL[0], midL[1]);
            ctx.lineTo(upL[0], upL[1]);
            ctx.closePath();
            ctx.stroke();
        }
    }
}
