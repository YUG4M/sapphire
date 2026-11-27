import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal openSettings()
    signal openCourseDetails(string courseId)

    function pVal(key, fallback) {
        var v = backend.studentProfile ? backend.studentProfile[key] : "";
        return (v && String(v).length > 0) ? String(v) : fallback;
    }

    function openEditModal() {
        fName.text = root.pVal("name", "");
        fRoll.text = root.pVal("rollNo", "");
        fEmail.text = root.pVal("email", "");
        fPhone.text = root.pVal("phone", "");
        fBio.text = root.pVal("bio", "");
        fCollege.text = root.pVal("collegeName", "");
        fProgram.text = root.pVal("program", "");
        fBatch.text = root.pVal("batch", "");
        fCampus.text = root.pVal("campus", "");
        fYear.text = root.pVal("academicYear", "");
        fMentor.text = root.pVal("mentor", "");
        editProfilePopup.open();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 16

        // Top Sub-Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: qsTr("Student & College Profile")
                color: win.inkPrimary
                font.family: win.uiFont
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            BrutalButton {
                text: qsTr("Export .md")
                flat: true
                implicitHeight: 32
                onClicked: backend.exportProfileSummary()
            }
            BrutalButton {
                text: qsTr("Settings")
                flat: true
                implicitHeight: 32
                onClicked: root.openSettings()
            }
            AccentButton {
                text: qsTr("Edit Profile")
                implicitHeight: 32
                onClicked: root.openEditModal()
            }
        }

        // Main Split: Left Identity + College | Right Academic Telemetry Cards
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 18

            // LEFT COLUMN (44%): Identity & Institution
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 44
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                ColumnLayout {
                    width: parent.width
                    spacing: 14

                    // Identity Hero Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: idCol.implicitHeight + 36
                        color: win.bgCard
                        radius: 10
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: idCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                Rectangle {
                                    width: 50
                                    height: 50
                                    radius: 10
                                    color: win.bgBase
                                    border.width: 1
                                    border.color: win.ruleStrong
                                    Image {
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
                                        sourceSize: Qt.size(52, 52)
                                        source: "qrc:/sapphire.png"
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.pVal("name", qsTr("Student Name Not Set"))
                                        color: root.pVal("name", "").length > 0 ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 18
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            var r = root.pVal("rollNo", "");
                                            var p = root.pVal("program", "");
                                            var b = root.pVal("batch", "");
                                            var parts = [];
                                            if (r.length > 0) parts.push("PRN " + r);
                                            if (p.length > 0) parts.push(p);
                                            if (b.length > 0) parts.push(b);
                                            return parts.length > 0 ? parts.join(" · ") : qsTr("Click Edit Profile to add your PRN and program");
                                        }
                                        color: win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Text {
                                visible: root.pVal("bio", "").length > 0
                                Layout.fillWidth: true
                                text: root.pVal("bio", "")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                wrapMode: Text.WordWrap
                                lineHeight: 1.4
                            }
                        }
                    }

                    // Personal Details Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: personalCol.implicitHeight + 28
                        color: win.bgCard
                        radius: 10
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: personalCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            Text {
                                text: qsTr("Personal Details")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            Repeater {
                                model: [
                                    { k: qsTr("Email"), v: root.pVal("email", "—") },
                                    { k: qsTr("Phone"), v: root.pVal("phone", "—") },
                                    { k: qsTr("Semester"), v: backend.semesterName }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text { Layout.preferredWidth: 110; text: modelData.k; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                                    Text { Layout.fillWidth: true; text: modelData.v; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                }
                            }
                        }
                    }

                    // College & Program Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: collegeCol.implicitHeight + 28
                        color: win.bgCard
                        radius: 10
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: collegeCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            Text {
                                text: qsTr("Institution & Program")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            Repeater {
                                model: [
                                    { k: qsTr("Institution"), v: root.pVal("collegeName", "—") },
                                    { k: qsTr("Program"), v: root.pVal("program", "—") },
                                    { k: qsTr("Batch / Div"), v: root.pVal("batch", backend.sicsrBatches.length > 0 ? backend.sicsrBatches.join(", ") : "—") },
                                    { k: qsTr("Campus"), v: root.pVal("campus", "—") },
                                    { k: qsTr("Year"), v: root.pVal("academicYear", "—") },
                                    { k: qsTr("Mentor"), v: root.pVal("mentor", "—") }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text { Layout.preferredWidth: 110; text: modelData.k; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                                    Text { Layout.fillWidth: true; text: modelData.v; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT COLUMN (56%): Academic Metrics Grid & Course Standing
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 56
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                ColumnLayout {
                    width: parent.width
                    spacing: 14

                    // 2x3 Metric Cards
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: 12
                        rowSpacing: 12

                        Repeater {
                            model: [
                                {
                                    label: qsTr("Attendance"),
                                    val: Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1) + "%",
                                    sub: qsTr("Target %1%").arg(backend.defaultMinAttendance),
                                    accent: backend.overallAttendance >= backend.defaultMinAttendance ? win.inkSafe : win.inkDanger
                                },
                                {
                                    label: qsTr("Weighted Avg"),
                                    val: backend.weightedAverage >= 0 ? (Number(backend.weightedAverage).toLocaleString(Qt.locale(), 'f', 1) + "%") : "—",
                                    sub: qsTr("%1 credits").arg(Number(backend.totalCredits).toLocaleString(Qt.locale(), 'f', 1)),
                                    accent: win.inkPrimary
                                },
                                {
                                    label: qsTr("Syllabus"),
                                    val: Math.round(backend.overallSyllabusPercent) + "%",
                                    sub: qsTr("%n units tracked", "", backend.syllabusUnits.length),
                                    accent: backend.overallSyllabusPercent >= 75 ? win.inkSafe : win.inkPrimary
                                },
                                {
                                    label: qsTr("Study Logged"),
                                    val: Math.floor(backend.totalStudyMinutes / 60) + "h " + (backend.totalStudyMinutes % 60) + "m",
                                    sub: qsTr("%n day streak", "", backend.studyStreakDays),
                                    accent: win.inkPrimary
                                },
                                {
                                    label: qsTr("Flashcards"),
                                    val: backend.masteredFlashcardCount + " / " + backend.flashcards.length,
                                    sub: qsTr("%n due today", "", backend.dueFlashcardCount),
                                    accent: win.inkPrimary
                                },
                                {
                                    label: qsTr("Courses"),
                                    val: String(backend.courses.length),
                                    sub: qsTr("%1 pending tasks").arg(backend.pendingTaskCount),
                                    accent: win.inkPrimary
                                }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 96
                                color: win.bgCard
                                radius: 10
                                border.width: 1
                                border.color: win.ruleColor

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 4
                                    Text { text: modelData.label; color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                                    Text { text: modelData.val; color: modelData.accent; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                                    Text { text: modelData.sub; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11 }
                                }
                            }
                        }
                    }

                    // Course Standing Card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: standingCol.implicitHeight + 32
                        color: win.bgCard
                        radius: 10
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: standingCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            Text {
                                text: qsTr("Enrolled Courses")
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            Text {
                                visible: backend.courses.length === 0
                                text: qsTr("No courses enrolled yet.")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 13
                            }

                            Repeater {
                                model: backend.courses
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: 8
                                    color: cLedgerHover.hovered ? win.bgCardHover : win.bgBase
                                    HoverHandler { id: cLedgerHover }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        Text {
                                            Layout.preferredWidth: 86
                                            text: modelData.code
                                            color: win.inkPrimary
                                            font.family: win.monoFont
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: win.inkSecondary
                                            font.family: win.uiFont
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: Number(modelData.credits).toLocaleString(Qt.locale(), 'f', 1) + " cr"
                                            color: win.inkMuted
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            Layout.preferredWidth: 58
                                            horizontalAlignment: Text.AlignRight
                                            text: modelData.syllabusTotal > 0 ? (Math.round(modelData.syllabusPercent) + "% syl") : "—"
                                            color: win.inkSecondary
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            Layout.preferredWidth: 48
                                            horizontalAlignment: Text.AlignRight
                                            text: Number(modelData.attendancePercent).toLocaleString(Qt.locale(), 'f', 0) + "%"
                                            color: modelData.status === "danger" ? win.inkDanger : (modelData.status === "warning" ? win.inkWarn : win.inkSafe)
                                            font.family: win.monoFont
                                            font.pixelSize: 13
                                            font.bold: true
                                        }
                                    }

                                    TapHandler { onTapped: root.openCourseDetails(modelData.id) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Edit Student & College Profile Modal
    Popup {
        id: editProfilePopup
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: Math.min(540, parent ? parent.width - 28 : 540)
        height: Math.min(540, parent ? parent.height - 28 : 540)
        padding: 20
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            color: win.bgBase
            border.color: win.ruleStrong
            border.width: 1
            radius: 10
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text { text: qsTr("Edit Student & College Profile"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
                Item { Layout.fillWidth: true }
                BrutalButton { text: "×"; flat: true; implicitWidth: 28; implicitHeight: 28; leftPadding: 0; rightPadding: 0; onClicked: editProfilePopup.close() }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fName; Layout.fillWidth: true; placeholderText: qsTr("Full Name") }
                        BrutalField { id: fRoll; Layout.preferredWidth: 160; placeholderText: qsTr("PRN / Roll No.") }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fEmail; Layout.fillWidth: true; placeholderText: qsTr("College Email (@sicsr.ac.in)") }
                        BrutalField { id: fPhone; Layout.preferredWidth: 160; placeholderText: qsTr("Phone (optional)") }
                    }
                    BrutalField { id: fBio; Layout.fillWidth: true; placeholderText: qsTr("Academic Goal / Target GPA / Focus Note") }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                    BrutalField { id: fCollege; Layout.fillWidth: true; placeholderText: qsTr("College / University Name (e.g. SICSR Pune)") }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fProgram; Layout.fillWidth: true; placeholderText: qsTr("Program (e.g. BCA Hons.)") }
                        BrutalField { id: fBatch; Layout.preferredWidth: 180; placeholderText: qsTr("Batch / Div (e.g. Sem V · A)") }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fCampus; Layout.fillWidth: true; placeholderText: qsTr("Campus / City") }
                        BrutalField { id: fYear; Layout.preferredWidth: 160; placeholderText: qsTr("Academic Year (2026-27)") }
                    }
                    BrutalField { id: fMentor; Layout.fillWidth: true; placeholderText: qsTr("Class Coordinator / Faculty Mentor") }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: editProfilePopup.close() }
                AccentButton {
                    text: qsTr("Save Profile")
                    onClicked: {
                        backend.updateStudentProfile({
                            name: fName.text,
                            rollNo: fRoll.text,
                            email: fEmail.text,
                            phone: fPhone.text,
                            bio: fBio.text,
                            collegeName: fCollege.text,
                            program: fProgram.text,
                            batch: fBatch.text,
                            campus: fCampus.text,
                            academicYear: fYear.text,
                            mentor: fMentor.text
                        });
                        editProfilePopup.close();
                    }
                }
            }
        }
    }
}
