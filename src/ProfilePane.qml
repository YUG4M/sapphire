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

    function initials() {
        var name = pVal("name", "").trim();
        if (name.length === 0) return "S";
        var parts = name.split(/\s+/);
        if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
        return (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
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

    ScrollView {
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: parent.width

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 28

                // Top Identity Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        width: 56
                        height: 56
                        radius: 28
                        color: "#1B1B21"
                        border.width: 1
                        border.color: win.ruleStrong

                        Text {
                            anchors.centerIn: parent
                            text: root.initials()
                            color: win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            Layout.fillWidth: true
                            text: root.pVal("name", qsTr("Student Name Not Set"))
                            color: root.pVal("name", "").length > 0 ? win.inkPrimary : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: {
                                var parts = [];
                                var prog = root.pVal("program", "");
                                var batch = root.pVal("batch", backend.sicsrBatches.length > 0 ? backend.sicsrBatches.join(", ") : "");
                                var college = root.pVal("collegeName", "");
                                if (prog.length > 0) parts.push(prog);
                                if (backend.semesterName.length > 0) parts.push(backend.semesterName);
                                if (batch.length > 0) parts.push(batch);
                                if (college.length > 0) parts.push(college);
                                return parts.length > 0 ? parts.join(" · ") : qsTr("Click Edit to add your program, PRN, and institution");
                            }
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }

                    BrutalButton { text: qsTr("Edit"); flat: true; onClicked: root.openEditModal() }
                    BrutalButton { text: qsTr("Export .md"); flat: true; onClicked: backend.exportProfileSummary() }
                }

                // 4 KPI Cards
                GridLayout {
                    Layout.fillWidth: true
                    columns: win.compactWindow ? 2 : 4
                    columnSpacing: 14
                    rowSpacing: 14

                    Repeater {
                        model: [
                            {
                                label: qsTr("Attendance"),
                                val: Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1) + "%"
                            },
                            {
                                label: qsTr("Weighted average"),
                                val: backend.weightedAverage >= 0 ? (Number(backend.weightedAverage).toLocaleString(Qt.locale(), 'f', 1) + "%") : "—"
                            },
                            {
                                label: qsTr("Credits"),
                                val: Number(backend.totalCredits).toLocaleString(Qt.locale(), 'f', 0)
                            },
                            {
                                label: qsTr("Study streak"),
                                val: qsTr("%n days", "", backend.studyStreakDays)
                            }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 88
                            radius: 10
                            color: win.bgCard
                            border.width: 1
                            border.color: win.ruleColor

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 6
                                Text { text: modelData.label; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                                Text { text: modelData.val; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                            }
                        }
                    }
                }

                // Enrolled Courses Hairline List
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: qsTr("Enrolled courses")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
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
                        delegate: Item {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 60
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 14

                                Rectangle { width: 6; height: 6; radius: 3; color: modelData.color || "#60A5FA" }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: modelData.code + " · " + Number(modelData.credits).toLocaleString(Qt.locale(), 'f', 0) + qsTr(" credits")
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                    }
                                }

                                Text {
                                    text: Number(modelData.attendancePercent).toLocaleString(Qt.locale(), 'f', 1) + "%"
                                    color: modelData.status === "danger" ? win.inkDanger : win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 12
                                }
                                Text {
                                    Layout.preferredWidth: 46
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.gradePercent >= 0 ? (Number(modelData.gradePercent).toLocaleString(Qt.locale(), 'f', 1) + "%") : "—"
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 12
                                }
                            }
                            TapHandler { onTapped: root.openCourseDetails(modelData.id) }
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
        Overlay.modal: Rectangle { color: "#A8000000" }

        background: Rectangle {
            color: win.bgCard
            border.color: win.ruleStrong
            border.width: 1
            radius: 12
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text { text: qsTr("Edit Profile"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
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
                        BrutalField { id: fEmail; Layout.fillWidth: true; placeholderText: qsTr("College email") }
                        BrutalField { id: fPhone; Layout.preferredWidth: 160; placeholderText: qsTr("Phone (optional)") }
                    }
                    BrutalField { id: fBio; Layout.fillWidth: true; placeholderText: qsTr("Academic Goal / Target GPA") }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                    BrutalField { id: fCollege; Layout.fillWidth: true; placeholderText: qsTr("College or university") }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fProgram; Layout.fillWidth: true; placeholderText: qsTr("Program (e.g. BCA)") }
                        BrutalField { id: fBatch; Layout.preferredWidth: 180; placeholderText: qsTr("Batch / Div (e.g. Batch G)") }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        BrutalField { id: fCampus; Layout.fillWidth: true; placeholderText: qsTr("Campus / City") }
                        BrutalField { id: fYear; Layout.preferredWidth: 160; placeholderText: qsTr("Academic Year (2026-27)") }
                    }
                    BrutalField { id: fMentor; Layout.fillWidth: true; placeholderText: qsTr("Faculty Mentor") }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: editProfilePopup.close() }
                AccentButton {
                    text: qsTr("Save")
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
