import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property string selectedCourseId: ""
    property string courseTab: "syllabus" // "syllabus" | "docs" | "tasks" | "attendance"
    property string docFolderFilter: "All"

    signal selectCourse(string courseId)
    signal openAddCourse()
    signal openEditCourse(string courseId)
    signal openAddDocUrl(string courseId)
    signal openAddTaskForCourse(string courseId)
    signal openCourseInPortal(string url)
    signal openPdfInStudio(string filePath, string title, string courseId)

    function activeCourse() {
        for (var i = 0; i < backend.courses.length; i++) {
            if (backend.courses[i].id === selectedCourseId)
                return backend.courses[i];
        }
        return backend.courses.length > 0 ? backend.courses[0] : null;
    }

    function docsForCourse(courseId) {
        var out = [];
        for (var i = 0; i < backend.documents.length; i++) {
            var d = backend.documents[i];
            if (d.courseId !== courseId) continue;
            if (docFolderFilter !== "All" && d.folder !== docFolderFilter) continue;
            out.push(d);
        }
        return out;
    }

    function tasksForCourse(courseId) {
        var out = [];
        for (var i = 0; i < backend.tasks.length; i++) {
            if (backend.tasks[i].courseId === courseId && !backend.tasks[i].completed)
                out.push(backend.tasks[i]);
        }
        return out;
    }

    function syllabusForCourse(courseId) {
        var out = [];
        for (var i = 0; i < backend.syllabusUnits.length; i++) {
            if (backend.syllabusUnits[i].courseId === courseId)
                out.push(backend.syllabusUnits[i]);
        }
        return out;
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        spacing: 14

        // Left Course List Card
        Rectangle {
            Layout.preferredWidth: win.compactWindow ? 200 : 236
            Layout.fillHeight: true
            radius: 10
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    height: 50
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 12
                        Text {
                            text: qsTr("Courses (%1)").arg(backend.courses.length)
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        AccentButton {
                            text: qsTr("+ Course")
                            implicitHeight: 28
                            onClicked: root.openAddCourse()
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 0
                    model: backend.courses
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                    delegate: Item {
                        required property var modelData
                        readonly property bool selected: modelData.id === root.selectedCourseId
                        width: ListView.view.width
                        height: 76

                        Rectangle {
                            anchors.fill: parent
                            color: selected ? win.bgCardHover : (courseHover.hovered ? "#101013" : "transparent")
                        }
                        Rectangle {
                            visible: selected
                            width: 3
                            height: 36
                            radius: 2
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: win.activeAccent
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                        HoverHandler { id: courseHover }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: modelData.code + " · " + (modelData.mustAttend > 0
                                                                    ? qsTr("Need %n", "", modelData.mustAttend)
                                                                    : (modelData.safeToSkip > 0
                                                                       ? qsTr("Skip %n", "", modelData.safeToSkip)
                                                                       : qsTr("On edge")))
                                    color: modelData.status === "danger" ? win.inkDanger : win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                }
                            }

                            Text {
                                text: Number(modelData.attendancePercent).toLocaleString(Qt.locale(), 'f', 0) + "%"
                                color: modelData.status === "danger" ? win.inkDanger : win.inkSafe
                                font.family: win.monoFont
                                font.pixelSize: 15
                                font.bold: true
                            }
                        }

                        TapHandler { onTapped: root.selectCourse(modelData.id) }
                    }
                }
            }
        }

        // Right Course Detail Card
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            readonly property var c: root.activeCourse()

            Text {
                anchors.centerIn: parent
                visible: parent.c === null
                text: qsTr("No courses added yet.")
                color: win.inkSecondary
                font.family: win.uiFont
                font.pixelSize: 14
            }

            ColumnLayout {
                id: detailRoot
                anchors.fill: parent
                visible: parent.c !== null
                spacing: 0
                readonly property var c: parent.c

                // Header
                Item {
                    Layout.fillWidth: true
                    implicitHeight: headerRow.implicitHeight + 28
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                    RowLayout {
                        id: headerRow
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                Layout.fillWidth: true
                                text: detailRoot.c ? detailRoot.c.name : ""
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (!detailRoot.c) return "";
                                    var parts = [detailRoot.c.code];
                                    if (detailRoot.c.instructor) parts.push(detailRoot.c.instructor);
                                    if (detailRoot.c.room) parts.push(detailRoot.c.room);
                                    parts.push(qsTr("%1 credits").arg(Number(detailRoot.c.credits).toLocaleString(Qt.locale(), 'f', 1)));
                                    return parts.join(" · ");
                                }
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        BrutalButton { visible: detailRoot.c !== null && detailRoot.c.moodleCourseUrl.length > 0; text: qsTr("Moodle"); onClicked: root.openCourseInPortal(detailRoot.c.moodleCourseUrl) }
                        BrutalButton { visible: detailRoot.c !== null && detailRoot.c.instructorEmail.length > 0; text: qsTr("Email"); onClicked: backend.mailInstructor(detailRoot.c.id) }
                        BrutalButton { text: qsTr("Edit"); onClicked: if (detailRoot.c) root.openEditCourse(detailRoot.c.id) }
                        BrutalButton { text: "×"; flat: true; implicitWidth: 30; leftPadding: 0; rightPadding: 0; onClicked: if (detailRoot.c) backend.deleteCourse(detailRoot.c.id) }
                    }
                }

                // Attendance Guard Bar
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: guardRow.implicitHeight + 24
                    color: win.bgBase
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                    RowLayout {
                        id: guardRow
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 16

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                readonly property var c: detailRoot.c
                                text: {
                                    if (!c) return "";
                                    var pct = Number(c.attendancePercent).toLocaleString(Qt.locale(), 'f', 1);
                                    if (c.totalClasses === 0) return qsTr("No classes recorded yet");
                                    if (c.mustAttend > 0) return qsTr("%1% (%2/%3) · Attend next %n to recover", "", c.mustAttend).arg(pct).arg(c.attended).arg(c.totalClasses);
                                    if (c.safeToSkip > 0) return qsTr("%1% (%2/%3) · Safe to skip %n", "", c.safeToSkip).arg(pct).arg(c.attended).arg(c.totalClasses);
                                    return qsTr("%1% (%2/%3) · At threshold").arg(pct).arg(c.attended).arg(c.totalClasses);
                                }
                                color: detailRoot.c && detailRoot.c.status === "danger" ? win.inkDanger : win.inkSafe
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 5
                                radius: 3
                                color: win.ruleColor
                                Rectangle {
                                    width: parent.width * Math.min(1.0, Math.max(0.0, (detailRoot.c ? detailRoot.c.attendancePercent : 0) / 100.0))
                                    height: parent.height
                                    radius: 3
                                    color: detailRoot.c && detailRoot.c.status === "danger" ? win.inkDanger : win.inkSafe
                                    Behavior on width { NumberAnimation { duration: 180 } }
                                }
                            }
                        }

                        AccentButton { text: qsTr("+ Present"); onClicked: if (detailRoot.c) backend.markAttendance(detailRoot.c.id, true) }
                        BrutalButton { text: qsTr("+ Absent"); onClicked: if (detailRoot.c) backend.markAttendance(detailRoot.c.id, false) }
                        BrutalButton { text: qsTr("LMS Sync"); flat: true; onClicked: backend.requestMoodleAttendanceSync() }
                    }
                }

                // 4-Tab Bar
                Item {
                    Layout.fillWidth: true
                    height: 46
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 6

                        Repeater {
                            model: [
                                { id: "syllabus", label: qsTr("Syllabus") },
                                { id: "docs", label: qsTr("Papers & Docs") },
                                { id: "tasks", label: qsTr("Deadlines") },
                                { id: "attendance", label: qsTr("Adjust Attendance") }
                            ]
                            delegate: BrutalButton {
                                required property var modelData
                                text: modelData.label
                                active: root.courseTab === modelData.id
                                flat: root.courseTab !== modelData.id
                                implicitHeight: 30
                                onClicked: root.courseTab = modelData.id
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                }

                // Tab Body
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // SYLLABUS
                    ColumnLayout {
                        id: syllabusTabCol
                        anchors.fill: parent
                        visible: root.courseTab === "syllabus"
                        spacing: 0
                        readonly property var units: detailRoot.c ? root.syllabusForCourse(detailRoot.c.id) : []

                        Item {
                            Layout.fillWidth: true
                            height: 52
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 8
                                BrutalField { id: quickUnitTitle; Layout.preferredWidth: 220; implicitHeight: 32; placeholderText: qsTr("Unit title"); onAccepted: addQuickUnitBtn.clicked() }
                                BrutalField { id: quickUnitTopics; Layout.fillWidth: true; implicitHeight: 32; placeholderText: qsTr("Topics (optional)"); onAccepted: addQuickUnitBtn.clicked() }
                                BrutalButton {
                                    id: addQuickUnitBtn
                                    text: qsTr("+ Add")
                                    implicitHeight: 32
                                    onClicked: {
                                        if (detailRoot.c && backend.addSyllabusUnit(detailRoot.c.id, quickUnitTitle.text, quickUnitTopics.text).length > 0) {
                                            quickUnitTitle.text = "";
                                            quickUnitTopics.text = "";
                                        }
                                    }
                                }
                                BrutalButton { text: qsTr("Bulk Paste"); flat: true; implicitHeight: 32; onClicked: bulkSylPopup.open() }
                            }
                        }

                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: availableWidth
                            clip: true
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
                            ColumnLayout {
                                width: parent.width
                                spacing: 0
                                Text {
                                    visible: syllabusTabCol.units.length === 0
                                    Layout.margins: 24
                                    text: qsTr("No syllabus units yet.")
                                    color: win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                }
                                Repeater {
                                    model: syllabusTabCol.units
                                    delegate: Item {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 48
                                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12
                                            BrutalButton {
                                                implicitHeight: 24
                                                implicitWidth: 64
                                                active: modelData.status !== "todo"
                                                activeBorderColor: modelData.status === "done" ? win.inkSafe : win.inkWarn
                                                activeTextColor: modelData.status === "done" ? win.inkSafe : win.inkWarn
                                                text: modelData.status === "done" ? qsTr("Done") : (modelData.status === "doing" ? qsTr("Doing") : qsTr("Todo"))
                                                onClicked: backend.cycleSyllabusStatus(modelData.id)
                                            }
                                            Text { text: modelData.title; color: modelData.status === "done" ? win.inkSecondary : win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium; font.strikeout: modelData.status === "done" }
                                            Text { Layout.fillWidth: true; text: modelData.topics; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; elide: Text.ElideRight }
                                            BrutalButton { text: "×"; flat: true; implicitHeight: 26; implicitWidth: 26; leftPadding: 0; rightPadding: 0; onClicked: backend.deleteSyllabusUnit(modelData.id) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // PAPERS & DOCS
                    ColumnLayout {
                        anchors.fill: parent
                        visible: root.courseTab === "docs"
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            height: 52
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 8
                                BrutalDropdown { Layout.preferredWidth: 140; implicitHeight: 32; model: ["All", "Past Papers", "Syllabus", "Slides", "Links"]; onActivated: root.docFolderFilter = currentText }
                                Item { Layout.fillWidth: true }
                                BrutalButton { text: qsTr("+ Folder"); implicitHeight: 32; onClicked: if (detailRoot.c) backend.pickAndAddFolder(detailRoot.c.id, "Past Papers") }
                                BrutalButton { text: qsTr("+ File"); implicitHeight: 32; onClicked: if (detailRoot.c) backend.pickAndAddDocument(detailRoot.c.id, root.docFolderFilter === "Past Papers" ? "Paper" : "Slides", root.docFolderFilter === "All" ? "Slides" : root.docFolderFilter) }
                                BrutalButton { text: qsTr("+ Link"); flat: true; implicitHeight: 32; onClicked: if (detailRoot.c) root.openAddDocUrl(detailRoot.c.id) }
                            }
                        }

                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: availableWidth
                            clip: true
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
                            ColumnLayout {
                                width: parent.width
                                spacing: 0
                                readonly property var courseDocs: detailRoot.c ? root.docsForCourse(detailRoot.c.id) : []
                                Text { visible: parent.courseDocs.length === 0; Layout.margins: 24; text: qsTr("No files or past papers linked yet."); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 13 }
                                Repeater {
                                    model: parent.courseDocs
                                    delegate: Item {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 48
                                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 10
                                            Text { Layout.preferredWidth: 92; text: modelData.folder; color: win.activeAccent; font.family: win.uiFont; font.pixelSize: 11; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                            Text { Layout.fillWidth: true; text: modelData.title + (modelData.examTerm ? " · " + modelData.examTerm : ""); color: modelData.exists ? win.inkPrimary : win.inkDanger; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                            BrutalButton { visible: modelData.isPdf && modelData.exists; text: qsTr("PDF + Notes"); implicitHeight: 28; onClicked: root.openPdfInStudio(modelData.pathOrUrl, modelData.title, modelData.courseId) }
                                            BrutalButton { visible: modelData.isDir && modelData.exists; text: qsTr("Rescan"); flat: true; implicitHeight: 28; onClicked: backend.scanFolderIntoDocuments(modelData.courseId, modelData.pathOrUrl, modelData.folder) }
                                            BrutalButton { text: qsTr("Open"); flat: true; implicitHeight: 28; onClicked: backend.openDocument(modelData.id) }
                                            BrutalButton { text: "×"; flat: true; implicitHeight: 26; implicitWidth: 26; leftPadding: 0; rightPadding: 0; onClicked: backend.deleteDocument(modelData.id) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // DEADLINES
                    ColumnLayout {
                        anchors.fill: parent
                        visible: root.courseTab === "tasks"
                        spacing: 0
                        Item {
                            Layout.fillWidth: true
                            height: 48
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                Text { text: qsTr("Open Tasks"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                                Item { Layout.fillWidth: true }
                                AccentButton { text: qsTr("+ Task"); implicitHeight: 28; onClicked: if (detailRoot.c) root.openAddTaskForCourse(detailRoot.c.id) }
                            }
                        }
                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: availableWidth
                            clip: true
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
                            ColumnLayout {
                                width: parent.width
                                spacing: 0
                                readonly property var cTasks: detailRoot.c ? root.tasksForCourse(detailRoot.c.id) : []
                                Text { visible: parent.cTasks.length === 0; Layout.margins: 24; text: qsTr("No pending deadlines."); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 13 }
                                Repeater {
                                    model: parent.cTasks
                                    delegate: Item {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 48
                                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12
                                            Rectangle {
                                                width: 16; height: 16; radius: 4
                                                color: modelData.completed ? win.inkSafe : "transparent"
                                                border.color: modelData.completed ? win.inkSafe : win.ruleStrong; border.width: 1.5
                                                TapHandler { onTapped: backend.toggleTask(modelData.id) }
                                            }
                                            Text { Layout.fillWidth: true; text: modelData.title; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                            Text { text: modelData.dueLabel; color: modelData.overdue ? win.inkDanger : win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ATTENDANCE SLIDERS
                    Item {
                        anchors.fill: parent
                        visible: root.courseTab === "attendance"
                        ColumnLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 24
                            spacing: 18
                            BrutalSlider {
                                Layout.fillWidth: true
                                label: qsTr("Classes Attended")
                                from: 0
                                to: Math.max(80, detailRoot.c ? detailRoot.c.totalClasses + 20 : 80)
                                stepSize: 1
                                value: detailRoot.c ? detailRoot.c.attended : 0
                                onMoved: function(v) {
                                    if (!detailRoot.c) return;
                                    var att = Math.round(v);
                                    backend.setAttendance(detailRoot.c.id, att, Math.max(att, detailRoot.c.totalClasses));
                                }
                            }
                            BrutalSlider {
                                Layout.fillWidth: true
                                label: qsTr("Total Classes Held")
                                from: detailRoot.c ? detailRoot.c.attended : 0
                                to: Math.max(80, detailRoot.c ? detailRoot.c.totalClasses + 20 : 80)
                                stepSize: 1
                                value: detailRoot.c ? detailRoot.c.totalClasses : 0
                                onMoved: function(v) {
                                    if (!detailRoot.c) return;
                                    backend.setAttendance(detailRoot.c.id, detailRoot.c.attended, Math.round(v));
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: bulkSylPopup
        parent: Overlay.overlay
        modal: true
        focus: true
        anchors.centerIn: parent
        width: 480
        padding: 24
        enter: Transition {}
        exit: Transition {}
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 10 }
        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: qsTr("Bulk Import Syllabus"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 16; font.weight: Font.Bold }
            TextArea {
                id: bulkSylArea
                Layout.fillWidth: true
                Layout.preferredHeight: 140
                placeholderText: qsTr("One unit per line")
                font.family: win.uiFont
                font.pixelSize: 12
                color: win.inkPrimary
                wrapMode: TextEdit.Wrap
                background: Rectangle { color: win.bgBase; border.width: 1; border.color: win.ruleColor; radius: 8 }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: bulkSylPopup.close() }
                AccentButton {
                    text: qsTr("Import")
                    onClicked: {
                        var c = root.activeCourse();
                        if (c && backend.bulkAddSyllabusUnits(c.id, bulkSylArea.text) > 0) {
                            bulkSylArea.text = "";
                            bulkSylPopup.close();
                        }
                    }
                }
            }
        }
    }
}
