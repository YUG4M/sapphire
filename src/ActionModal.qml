import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Popup {
    id: modal
    parent: Overlay.overlay
    modal: true
    focus: true
    width: Math.min(480, parent ? parent.width - 28 : 480)
    height: Math.min(470, parent ? parent.height - 28 : 470)
    padding: 20
    enter: Transition {}
    exit: Transition {}
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: "#A8000000" }

    property string mode: "task" // "task", "course", "slot", "doc"
    property string editCourseId: ""
    property string preselectedCourseId: ""

    background: Rectangle {
        color: win.bgCard
        border.color: win.ruleStrong
        border.width: 1
        radius: 12
    }

    function courseChoices() {
        var list = [{ id: "", label: qsTr("General") }];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            list.push({ id: c.id, label: c.code + " — " + c.name });
        }
        return list;
    }

    function selectCourseCombo(combo, cid) {
        var choices = courseChoices();
        for (var i = 0; i < choices.length; i++) {
            if (choices[i].id === cid) {
                combo.currentIndex = i;
                return;
            }
        }
        combo.currentIndex = choices.length > 1 ? 1 : 0;
    }

    function openFor(newMode, courseId) {
        mode = newMode;
        editCourseId = "";
        preselectedCourseId = courseId || "";
        if (mode === "course") {
            cCode.text = "";
            cName.text = "";
            cInstructor.text = "";
            cEmail.text = "";
            cRoom.text = "";
            cColor.text = "#60A5FA";
            cCredits.text = "3";
            cMinAtt.text = "75";
            cGrade.text = "";
            cSemester.text = "";
            cMoodle.text = "";
        } else if (mode === "task") {
            tTitle.text = "";
            tKind.currentIndex = 0;
            tDue.text = Qt.formatDate(new Date(), "yyyy-MM-dd") + "T23:59";
            tUrl.text = "";
            selectCourseCombo(tCourse, preselectedCourseId);
        } else if (mode === "slot") {
            sDay.currentIndex = Math.min(6, Math.max(0, ((new Date()).getDay() === 0 ? 6 : (new Date()).getDay() - 1)));
            sStart.text = "09:00";
            sEnd.text = "10:15";
            sRoom.text = "";
            sKind.currentIndex = 0;
            selectCourseCombo(sCourse, preselectedCourseId);
        } else if (mode === "doc") {
            dTitle.text = "";
            dUrl.text = "";
            dTerm.text = "";
            dKind.currentIndex = 0;
            dFolder.currentIndex = 0;
            selectCourseCombo(dCourse, preselectedCourseId);
        }
        open();
    }

    function openEditCourse(courseId) {
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            if (c.id === courseId) {
                mode = "course";
                editCourseId = c.id;
                cCode.text = c.code;
                cName.text = c.name;
                cInstructor.text = c.instructor;
                cEmail.text = c.instructorEmail;
                cRoom.text = c.room;
                cColor.text = c.color;
                cCredits.text = String(c.credits);
                cMinAtt.text = String(c.minAttendance);
                cGrade.text = c.gradePercent >= 0 ? String(c.gradePercent) : "";
                cSemester.text = c.semester || "";
                cMoodle.text = c.moodleCourseUrl;
                open();
                return;
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            visible: modal.editCourseId.length === 0
            spacing: 4
            Repeater {
                model: [
                    { id: "task", label: qsTr("Task") },
                    { id: "slot", label: qsTr("Class Slot") },
                    { id: "course", label: qsTr("Course") },
                    { id: "doc", label: qsTr("Doc Link") }
                ]
                delegate: BrutalButton {
                    required property var modelData
                    text: modelData.label
                    active: modal.mode === modelData.id
                    implicitHeight: 28
                    onClicked: modal.openFor(modelData.id, modal.preselectedCourseId)
                }
            }
        }

        Text {
            visible: modal.editCourseId.length > 0
            text: qsTr("Edit Course")
            color: win.inkPrimary
            font.family: win.uiFont
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: parent.width
                spacing: 8

        // TASK FORM
        ColumnLayout {
            visible: modal.mode === "task"
            Layout.fillWidth: true
            spacing: 8
            BrutalDropdown {
                id: tCourse
                Layout.fillWidth: true
                model: modal.courseChoices()
                textRole: "label"
            }
            BrutalField {
                id: tTitle
                Layout.fillWidth: true
                placeholderText: qsTr("Assignment, exam, or quiz title")
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalDropdown {
                    id: tKind
                    Layout.preferredWidth: 140
                    model: ["Assignment", "Exam", "Quiz", "Project"]
                }
                BrutalField {
                    id: tDue
                    Layout.fillWidth: true
                    placeholderText: qsTr("Due (YYYY-MM-DDTHH:MM)")
                }
            }
            BrutalField {
                id: tUrl
                Layout.fillWidth: true
                placeholderText: qsTr("Moodle link (optional)")
            }
        }

        // SLOT FORM
        ColumnLayout {
            visible: modal.mode === "slot"
            Layout.fillWidth: true
            spacing: 8
            BrutalDropdown {
                id: sCourse
                Layout.fillWidth: true
                model: modal.courseChoices()
                textRole: "label"
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalDropdown {
                    id: sDay
                    Layout.fillWidth: true
                    model: [qsTr("Mon"), qsTr("Tue"), qsTr("Wed"), qsTr("Thu"), qsTr("Fri"), qsTr("Sat"), qsTr("Sun")]
                }
                BrutalDropdown {
                    id: sKind
                    Layout.preferredWidth: 130
                    model: ["Lecture", "Lab", "Tutorial"]
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: sStart
                    Layout.fillWidth: true
                    placeholderText: qsTr("Start (HH:MM)")
                }
                BrutalField {
                    id: sEnd
                    Layout.fillWidth: true
                    placeholderText: qsTr("End (HH:MM)")
                }
            }
            BrutalField {
                id: sRoom
                Layout.fillWidth: true
                placeholderText: qsTr("Room override (optional)")
            }
        }

        // COURSE FORM
        ColumnLayout {
            visible: modal.mode === "course"
            Layout.fillWidth: true
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: cCode
                    Layout.preferredWidth: 120
                    placeholderText: qsTr("Code (CS 301)")
                }
                BrutalField {
                    id: cName
                    Layout.fillWidth: true
                    placeholderText: qsTr("Course name")
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: cInstructor
                    Layout.fillWidth: true
                    placeholderText: qsTr("Professor")
                }
                BrutalField {
                    id: cEmail
                    Layout.fillWidth: true
                    placeholderText: qsTr("Prof email")
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: cRoom
                    Layout.fillWidth: true
                    placeholderText: qsTr("Room")
                }
                BrutalField {
                    id: cColor
                    Layout.preferredWidth: 110
                    placeholderText: qsTr("Hex color")
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: cCredits
                    Layout.fillWidth: true
                    placeholderText: qsTr("Credits")
                }
                BrutalField {
                    id: cMinAtt
                    Layout.fillWidth: true
                    placeholderText: qsTr("Min % (75)")
                }
                BrutalField {
                    id: cGrade
                    Layout.fillWidth: true
                    placeholderText: qsTr("Grade % (opt)")
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: cSemester
                    Layout.preferredWidth: 140
                    placeholderText: qsTr("Semester (e.g. Sem V)")
                }
                BrutalField {
                    id: cMoodle
                    Layout.fillWidth: true
                    placeholderText: qsTr("Moodle course URL (optional)")
                }
            }
        }

        // DOC LINK FORM
        ColumnLayout {
            visible: modal.mode === "doc"
            Layout.fillWidth: true
            spacing: 8
            BrutalDropdown {
                id: dCourse
                Layout.fillWidth: true
                model: modal.courseChoices()
                textRole: "label"
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalField {
                    id: dTitle
                    Layout.fillWidth: true
                    placeholderText: qsTr("Document title")
                }
                BrutalDropdown {
                    id: dFolder
                    Layout.preferredWidth: 130
                    model: ["Past Papers", "Syllabus", "Slides", "Links"]
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BrutalDropdown {
                    id: dKind
                    Layout.preferredWidth: 120
                    model: ["Paper", "Syllabus", "Slides", "Link"]
                }
                BrutalField {
                    id: dTerm
                    Layout.fillWidth: true
                    placeholderText: qsTr("Exam term / year (optional, e.g. 2025 Endsem)")
                }
            }
            BrutalField {
                id: dUrl
                Layout.fillWidth: true
                placeholderText: qsTr("https://... or local path")
            }
        }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Item { Layout.fillWidth: true }
            BrutalButton {
                text: qsTr("Cancel")
                flat: true
                onClicked: modal.close()
            }
            AccentButton {
                text: qsTr("Save")
                onClicked: {
                    var choices = modal.courseChoices();
                    var ok = false;
                    if (modal.mode === "task") {
                        var tc = tCourse.currentIndex >= 0 ? choices[tCourse.currentIndex].id : "";
                        ok = backend.addTask(tc, tTitle.text, tKind.currentText, tDue.text, tUrl.text).length > 0;
                    } else if (modal.mode === "slot") {
                        var sc = sCourse.currentIndex >= 0 ? choices[sCourse.currentIndex].id : "";
                        ok = backend.addSlot(sc, sDay.currentIndex + 1, sStart.text, sEnd.text, sRoom.text, sKind.currentText).length > 0;
                    } else if (modal.mode === "course") {
                        var credits = parseFloat(cCredits.text) || 3.0;
                        var minA = parseInt(cMinAtt.text) || 75;
                        var grade = cGrade.text.trim().length > 0 ? parseFloat(cGrade.text) : -1.0;
                        if (modal.editCourseId.length > 0)
                            ok = backend.updateCourse(modal.editCourseId, cCode.text, cName.text, cInstructor.text, cEmail.text, cRoom.text, cColor.text, credits, minA, cMoodle.text, grade, cSemester.text);
                        else
                            ok = backend.addCourse(cCode.text, cName.text, cInstructor.text, cEmail.text, cRoom.text, cColor.text, credits, minA, cMoodle.text, grade, cSemester.text).length > 0;
                    } else if (modal.mode === "doc") {
                        var dc = dCourse.currentIndex >= 0 ? choices[dCourse.currentIndex].id : "";
                        ok = backend.addDocument(dc, dTitle.text, dUrl.text, dKind.currentText, dFolder.currentText, dTerm.text).length > 0;
                    }
                    if (ok)
                        modal.close();
                }
            }
        }
    }
}
