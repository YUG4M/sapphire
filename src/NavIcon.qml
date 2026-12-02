import QtQuick

Canvas {
    id: icon
    property string name: "gist" // "gist" | "timetable" | "courses" | "study" | "links" | "portal" | "profile" | "search" | "blu"
    property color iconColor: "#A2A2AC"
    property real strokeWidth: 1.5

    width: 15
    height: 15
    implicitWidth: 15
    implicitHeight: 15
    antialiasing: true

    onNameChanged: requestPaint()
    onIconColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        var w = width;
        var h = height;
        ctx.clearRect(0, 0, w, h);
        ctx.strokeStyle = iconColor.toString();
        ctx.fillStyle = iconColor.toString();
        ctx.lineWidth = strokeWidth;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        if (name === "gist") {
            ctx.beginPath();
            ctx.roundedRect(2, 2, 4.5, 5.5, 1.2, 1.2);
            ctx.roundedRect(8.5, 2, 4.5, 3.5, 1.2, 1.2);
            ctx.roundedRect(2, 9.5, 4.5, 3.5, 1.2, 1.2);
            ctx.roundedRect(8.5, 7.5, 4.5, 5.5, 1.2, 1.2);
            ctx.stroke();
        } else if (name === "timetable") {
            ctx.beginPath();
            ctx.roundedRect(2, 3, 11, 10, 1.8, 1.8);
            ctx.moveTo(2, 6.2);
            ctx.lineTo(13, 6.2);
            ctx.moveTo(5, 1.6);
            ctx.lineTo(5, 4.0);
            ctx.moveTo(10, 1.6);
            ctx.lineTo(10, 4.0);
            ctx.moveTo(5.2, 9.2);
            ctx.lineTo(5.2, 9.25);
            ctx.moveTo(7.5, 9.2);
            ctx.lineTo(7.5, 9.25);
            ctx.moveTo(9.8, 9.2);
            ctx.lineTo(9.8, 9.25);
            ctx.stroke();
        } else if (name === "courses") {
            ctx.beginPath();
            ctx.moveTo(7.5, 2.0);
            ctx.lineTo(13.0, 4.8);
            ctx.lineTo(7.5, 7.6);
            ctx.lineTo(2.0, 4.8);
            ctx.closePath();
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(2.0, 7.8);
            ctx.lineTo(7.5, 10.6);
            ctx.lineTo(13.0, 7.8);
            ctx.moveTo(2.0, 10.6);
            ctx.lineTo(7.5, 13.4);
            ctx.lineTo(13.0, 10.6);
            ctx.stroke();
        } else if (name === "study") {
            ctx.beginPath();
            ctx.moveTo(9.8, 2.2);
            ctx.lineTo(12.8, 5.2);
            ctx.lineTo(5.6, 12.4);
            ctx.lineTo(2.2, 12.8);
            ctx.lineTo(2.6, 9.4);
            ctx.closePath();
            ctx.moveTo(8.3, 3.7);
            ctx.lineTo(11.3, 6.7);
            ctx.stroke();
        } else if (name === "portal" || name === "links") {
            ctx.beginPath();
            ctx.ellipse(2, 2, 11, 11);
            ctx.moveTo(2, 7.5);
            ctx.lineTo(13, 7.5);
            ctx.stroke();
            ctx.beginPath();
            ctx.ellipse(5.1, 2, 4.8, 11);
            ctx.stroke();
        } else if (name === "profile") {
            ctx.beginPath();
            ctx.ellipse(5.2, 2.2, 4.6, 4.6);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(2.6, 13.0);
            ctx.bezierCurveTo(2.6, 9.4, 12.4, 9.4, 12.4, 13.0);
            ctx.stroke();
        } else if (name === "search") {
            ctx.beginPath();
            ctx.ellipse(2.2, 2.2, 8.2, 8.2);
            ctx.moveTo(9.3, 9.3);
            ctx.lineTo(13.0, 13.0);
            ctx.stroke();
        } else if (name === "blu") {
            ctx.beginPath();
            ctx.moveTo(7.5, 1.5);
            ctx.lineTo(12.8, 5.0);
            ctx.lineTo(10.8, 12.8);
            ctx.lineTo(4.2, 12.8);
            ctx.lineTo(2.2, 5.0);
            ctx.closePath();
            ctx.moveTo(2.2, 5.0);
            ctx.lineTo(12.8, 5.0);
            ctx.moveTo(7.5, 1.5);
            ctx.lineTo(5.6, 5.0);
            ctx.lineTo(7.5, 12.8);
            ctx.lineTo(9.4, 5.0);
            ctx.closePath();
            ctx.stroke();
        }
    }
}
