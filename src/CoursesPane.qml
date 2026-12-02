import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property string selectedCourseId: ""
    property string activeSubTab: "all" // "all" | "selected" | "atrisk" | "syllabus"
    property bool detailOpen: false
    property string courseTab: "syllabus" // "syllabus" | "docs" | "tasks" | "grades" | "attendance"
    property string docFolderFilter: "All"
    property string semesterFilter: "All"
    property string sortMode: "semester_asc"
    property int simAttend: 0
    property int simMiss: 0
    property int draftAttended: 0
    property int draftTotal: 0
    property real targetGradePct: 85.0

    function syncDraftFromCourse() {
        var c = activeCourse();
        draftAttended = c ? c.localAttended : 0;
        draftTotal = c ? c.localTotalClasses : 0;
        simAttend = 0;
        simMiss = 0;
    }

    function assessmentsForCourse(courseId) {
        var out = [];
        for (var i = 0; i < backend.assessments.length; i++) {
            if (backend.assessments[i].courseId === courseId)
                out.push(backend.assessments[i]);
        }
        return out;
    }

    onSelectedCourseIdChanged: syncDraftFromCourse()
    onDetailOpenChanged: if (detailOpen) syncDraftFromCourse()
    Connections {
        target: backend
        function onDataChanged() { root.syncDraftFromCourse(); }
    }

    signal subTabSelected(string tab)
    signal selectCourse(string courseId)
    signal openAddCourse()
    signal openEditCourse(string courseId)
    signal openAddDocUrl(string courseId)
    signal openAddTaskForCourse(string courseId)
    signal openCourseInPortal(string url)
    signal openPdfInStudio(string filePath, string title, string courseId)

    function openDetailFor(cid) {
        selectCourse(cid);
        detailOpen = true;
    }

    onActiveSubTabChanged: {
        detailOpen = false;
    }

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

    function semesterFilterOptions() {
        var seen = {};
        var list = [];
        for (var i = 0; i < backend.courses.length; i++) {
            var s = (backend.courses[i].semester || "").trim();
            if (s.length > 0 && !seen[s]) {
                seen[s] = true;
                list.push({ label: s, rank: backend.courses[i].semesterRank || 50 });
            }
        }
        list.sort(function(a, b) {
            if (a.rank !== b.rank) return a.rank - b.rank;
            return a.label.localeCompare(b.label);
        });
        var out = [qsTr("All Semesters")];
        for (var j = 0; j < list.length; j++)
            out.push(list[j].label);
        out.push(qsTr("Unassigned"));
        return out;
    }

    function semesterEditChoices() {
        return [qsTr("Unassigned"), "Sem I", "Sem II", "Sem III", "Sem IV", "Sem V", "Sem VI", "Sem VII", "Sem VIII"];
    }

    function filteredSortedCourses() {
        var out = [];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            if (activeSubTab === "selected" && !c.selected)
                continue;
            if (activeSubTab === "atrisk" && c.status !== "danger" && c.status !== "warning")
                continue;
            var sem = (c.semester || "").trim();
            if (semesterFilter === "Unassigned" && sem.length > 0)
                continue;
            if (semesterFilter !== "All" && semesterFilter !== "Unassigned" && sem !== semesterFilter)
                continue;
            out.push(c);
        }
        out.sort(function(a, b) {
            if (sortMode === "semester_asc" || sortMode === "semester_desc") {
                var ra = a.semesterRank || 99;
                var rb = b.semesterRank || 99;
                if (ra !== rb)
                    return sortMode === "semester_asc" ? (ra - rb) : (rb - ra);
                var sa = (a.semester || "").toLowerCase();
                var sb = (b.semester || "").toLowerCase();
                if (sa !== sb)
                    return sortMode === "semester_asc" ? sa.localeCompare(sb) : sb.localeCompare(sa);
            } else if (sortMode === "attendance_asc") {
                if (a.attendancePercent !== b.attendancePercent)
                    return a.attendancePercent - b.attendancePercent;
            }
            return (a.name || "").localeCompare(b.name || "");
        });
        return out;
    }

    // =========================================================================
    // VIEW A: 4-COLUMN COURSE CARDS GRID (All / Selected / At risk)
    // =========================================================================
    ScrollView {
        anchors.fill: parent
        visible: !root.detailOpen && root.activeSubTab !== "syllabus"
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: parent.width

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 24

                // Header Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        spacing: 4
                        Text {
                            text: root.activeSubTab === "atrisk" ? qsTr("At-risk courses")
                                : (root.activeSubTab === "selected" ? qsTr("Selected courses") : qsTr("Courses"))
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: qsTr("%1 enrolled · %2% average attendance")
                                  .arg(backend.courses.length)
                                  .arg(Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1))
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                    }

                    Item { Layout.fillWidth: true }

                    BrutalDropdown {
                        Layout.preferredWidth: 140
                        implicitHeight: 30
                        font.pixelSize: 11
                        model: root.semesterFilterOptions()
                        onActivated: function(idx) {
                            if (idx === 0) root.semesterFilter = "All";
                            else if (idx === model.length - 1) root.semesterFilter = "Unassigned";
                            else root.semesterFilter = model[idx];
                        }
                    }

                    BrutalDropdown {
                        Layout.preferredWidth: 108
                        implicitHeight: 30
                        font.pixelSize: 11
                        model: [
                            { id: "semester_asc", label: qsTr("Sem ↑") },
                            { id: "semester_desc", label: qsTr("Sem ↓") },
                            { id: "name_asc", label: qsTr("Name A–Z") },
                            { id: "attendance_asc", label: qsTr("Att % ↑") }
                        ]
                        textRole: "label"
                        onActivated: function(idx) {
                            if (idx >= 0 && idx < model.length)
                                root.sortMode = model[idx].id;
                        }
                    }

                    BrutalButton {
                        text: qsTr("+ Add course")
                        flat: true
                        onClicked: root.openAddCourse()
                    }
                }

                // Empty State
                Text {
                    visible: root.filteredSortedCourses().length === 0
                    Layout.topMargin: 16
                    text: root.activeSubTab === "selected"
                          ? qsTr("No selected subjects yet. Switch to All and check the subjects you take.")
                          : (root.activeSubTab === "atrisk"
                             ? qsTr("All enrolled courses meet your attendance threshold.")
                             : qsTr("No courses match this semester filter."))
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 13
                }

                // 4-Column Responsive Cards Grid
                GridLayout {
                    Layout.fillWidth: true
                    columns: win.width < 760 ? 2 : (win.width < 1040 ? 3 : 4)
                    columnSpacing: 14
                    rowSpacing: 14

                    Repeater {
                        model: root.filteredSortedCourses()
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 138
                            radius: 10
                            color: cardHover.hovered ? win.bgCardHover : win.bgCard
                            border.width: 1
                            border.color: modelData.selected ? win.ruleStrong : (cardHover.hovered ? win.ruleStrong : win.ruleColor)
                            HoverHandler { id: cardHover }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: modelData.color || "#60A5FA"
                                    }
                                    Text {
                                        text: modelData.code
                                        color: win.inkMuted
                                        font.family: win.monoFont
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        visible: modelData.semester && modelData.semester.length > 0
                                        text: "· " + modelData.semester
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                    }
                                    Item { Layout.fillWidth: true }

                                    // Subject Selection Checkbox
                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 4
                                        color: modelData.selected ? win.inkPrimary : "transparent"
                                        border.width: 1
                                        border.color: modelData.selected ? win.inkPrimary : win.ruleStrong
                                        Text {
                                            visible: modelData.selected
                                            anchors.centerIn: parent
                                            text: "✓"
                                            color: "#09090B"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                        TapHandler { onTapped: backend.toggleCourseSelected(modelData.id) }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: modelData.name
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: modelData.attendancePercent < 0 ? "—" : Number(modelData.attendancePercent).toLocaleString(Qt.locale(), 'f', 1) + "%"
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 21
                                        font.weight: Font.DemiBold
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: !modelData.attendanceCountsKnown ? qsTr("Counts unknown") : modelData.mustAttend > 0
                                              ? qsTr("Attend %1").arg(modelData.mustAttend)
                                              : (modelData.safeToSkip > 0
                                                 ? qsTr("Skip %1").arg(modelData.safeToSkip)
                                                 : qsTr("On edge"))
                                        color: modelData.status === "danger" ? win.inkDanger : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            TapHandler { onTapped: root.openDetailFor(modelData.id) }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // VIEW B: CROSS-COURSE SYLLABUS TRACKER
    // =========================================================================
    ScrollView {
        anchors.fill: parent
        visible: !root.detailOpen && root.activeSubTab === "syllabus"
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: parent.width

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 20

                ColumnLayout {
                    spacing: 4
                    Text { text: qsTr("Syllabus Tracker"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                    Text {
                        text: qsTr("%1% complete across %2 units").arg(Math.round(backend.overallSyllabusPercent)).arg(backend.syllabusUnits.length)
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 12
                    }
                }

                Text {
                    visible: backend.syllabusUnits.length === 0
                    text: qsTr("No syllabus units added yet. Click any course card to add or bulk-paste units.")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 13
                }

                Repeater {
                    model: root.filteredSortedCourses()
                    delegate: Rectangle {
                        required property var modelData
                        readonly property var units: root.syllabusForCourse(modelData.id)
                        visible: units.length > 0
                        Layout.fillWidth: true
                        implicitHeight: sylCourseCol.implicitHeight + 32
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: sylCourseCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Rectangle { width: 6; height: 6; radius: 3; color: modelData.color || "#60A5FA" }
                                Text { text: modelData.code + " · " + modelData.name; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true; elide: Text.ElideRight }
                                Text { text: Math.round(modelData.syllabusPercent) + "%"; color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 12 }
                                BrutalButton { text: qsTr("Open"); flat: true; implicitHeight: 26; onClicked: root.openDetailFor(modelData.id) }
                            }

                            Repeater {
                                model: units
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 10
                                    BrutalButton {
                                        implicitHeight: 24
                                        implicitWidth: 62
                                        active: modelData.status !== "todo"
                                        activeBorderColor: modelData.status === "done" ? win.inkSafe : win.inkWarn
                                        activeTextColor: modelData.status === "done" ? win.inkSafe : win.inkWarn
                                        text: modelData.status === "done" ? qsTr("Done") : (modelData.status === "doing" ? qsTr("Doing") : qsTr("Todo"))
                                        onClicked: backend.cycleSyllabusStatus(modelData.id)
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title + (modelData.topics ? " — " + modelData.topics : "")
                                        color: modelData.status === "done" ? win.inkMuted : win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 13
                                        font.strikeout: modelData.status === "done"
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // VIEW C: COURSE DETAIL VIEW (Opened on Card Click)
    // =========================================================================
    ColumnLayout {
        id: detailRoot
        anchors.fill: parent
        anchors.margins: win.uiPad
        visible: root.detailOpen && c !== null
        spacing: 20
        readonly property var c: root.activeCourse()

        // Top Breadcrumb & Actions
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            BrutalButton {
                text: qsTr("← Courses")
                flat: true
                implicitHeight: 30
                onClicked: root.detailOpen = false
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: detailRoot.c ? detailRoot.c.name : ""
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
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
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            BrutalButton {
                visible: detailRoot.c !== null
                text: detailRoot.c && detailRoot.c.selected ? qsTr("✓ Selected") : qsTr("Select")
                active: detailRoot.c !== null && detailRoot.c.selected
                activeBorderColor: win.inkSafe
                activeTextColor: win.inkSafe
                onClicked: if (detailRoot.c) backend.toggleCourseSelected(detailRoot.c.id)
            }
            BrutalDropdown {
                visible: detailRoot.c !== null
                Layout.preferredWidth: 112
                implicitHeight: 32
                font.pixelSize: 11
                model: root.semesterEditChoices()
                currentIndex: {
                    if (!detailRoot.c) return 0;
                    var sem = (detailRoot.c.semester || "").trim();
                    var idx = model.indexOf(sem);
                    return idx >= 0 ? idx : 0;
                }
                onActivated: function(idx) {
                    if (!detailRoot.c) return;
                    backend.setCourseSemester(detailRoot.c.id, idx === 0 ? "" : model[idx]);
                }
            }
            BrutalButton { visible: detailRoot.c !== null && detailRoot.c.moodleCourseUrl.length > 0; text: qsTr("Moodle"); flat: true; onClicked: root.openCourseInPortal(detailRoot.c.moodleCourseUrl) }
            BrutalButton { visible: detailRoot.c !== null && detailRoot.c.instructorEmail.length > 0; text: qsTr("Email"); flat: true; onClicked: backend.mailInstructor(detailRoot.c.id) }
            BrutalButton { text: qsTr("Edit"); flat: true; onClicked: if (detailRoot.c) root.openEditCourse(detailRoot.c.id) }
            BrutalButton { text: "×"; flat: true; implicitWidth: 30; leftPadding: 0; rightPadding: 0; onClicked: if (detailRoot.c) { backend.deleteCourse(detailRoot.c.id); root.detailOpen = false; } }
        }

        // Attendance Guard Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: guardRow.implicitHeight + 28
            radius: 10
            color: win.bgCard
            border.width: 1
            border.color: win.ruleColor

            RowLayout {
                id: guardRow
                anchors.fill: parent
                anchors.margins: 16
                spacing: 16

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: detailRoot.c ? detailRoot.c.attendanceSource + (detailRoot.c.lmsSyncIso ? " · " + detailRoot.c.lmsSyncIso : "") + (detailRoot.c.attendanceMeasure === "legacy" ? qsTr(" · Unverified previous counts: %1/%2") : qsTr(" · Local check-ins: %1/%2")).arg(detailRoot.c.localAttended).arg(detailRoot.c.localTotalClasses) : ""
                        wrapMode: Text.WordWrap; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11
                    }
                    Text {
                        readonly property var c: detailRoot.c
                        text: {
                            if (!c) return "";
                            var pct = Number(c.attendancePercent).toLocaleString(Qt.locale(), 'f', 1);
                            if (c.attendancePercent < 0) return qsTr("No attendance data yet");
                            if (!c.attendanceCountsKnown) return qsTr("%1% reported · %2 · session counts unknown; skip advice unavailable").arg(pct).arg(c.attendanceMeasure);
                            if (c.mustAttend > 0) return qsTr("%1% (%2/%3) · Attend next %n to recover", "", c.mustAttend).arg(pct).arg(c.attended).arg(c.totalClasses);
                            if (c.safeToSkip > 0) return qsTr("%1% (%2/%3) · Safe to skip %n", "", c.safeToSkip).arg(pct).arg(c.attended).arg(c.totalClasses);
                            return qsTr("%1% (%2/%3) · At threshold").arg(pct).arg(c.attended).arg(c.totalClasses);
                        }
                        color: detailRoot.c && detailRoot.c.status === "danger" ? win.inkDanger : win.inkSafe
                        font.family: win.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 4
                        radius: 2
                        color: win.ruleColor
                        Rectangle {
                            width: parent.width * Math.min(1.0, Math.max(0.0, (detailRoot.c ? detailRoot.c.attendancePercent : 0) / 100.0))
                            height: parent.height
                            radius: 2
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

        // Detail Sub-Tabs
        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Repeater {
                model: [
                    { id: "syllabus", label: qsTr("Syllabus") },
                    { id: "docs", label: qsTr("Papers & Docs") },
                    { id: "tasks", label: qsTr("Deadlines") },
                    { id: "grades", label: qsTr("Grades") },
                    { id: "attendance", label: qsTr("Adjust Attendance") }
                ]
                delegate: Item {
                    required property var modelData
                    readonly property bool active: root.courseTab === modelData.id
                    height: 30
                    implicitWidth: cTabTxt.implicitWidth
                    Text {
                        id: cTabTxt
                        anchors.centerIn: parent
                        text: modelData.label
                        color: active ? win.inkPrimary : win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 13
                        font.weight: active ? Font.Medium : Font.Normal
                    }
                    Rectangle {
                        visible: active
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 2
                        color: win.inkPrimary
                    }
                    TapHandler { onTapped: root.courseTab = modelData.id }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor; Layout.topMargin: -20 }

        // Detail Tab Content
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // SYLLABUS
            ColumnLayout {
                id: syllabusTabCol
                anchors.fill: parent
                visible: root.courseTab === "syllabus"
                spacing: 12
                readonly property var units: detailRoot.c ? root.syllabusForCourse(detailRoot.c.id) : []

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    BrutalField { id: quickUnitTitle; Layout.preferredWidth: 220; implicitHeight: 34; placeholderText: qsTr("Unit title"); onAccepted: addQuickUnitBtn.clicked() }
                    BrutalField { id: quickUnitTopics; Layout.fillWidth: true; implicitHeight: 34; placeholderText: qsTr("Topics (optional)"); onAccepted: addQuickUnitBtn.clicked() }
                    BrutalButton {
                        id: addQuickUnitBtn
                        text: qsTr("+ Add")
                        implicitHeight: 34
                        onClicked: {
                            if (detailRoot.c && backend.addSyllabusUnit(detailRoot.c.id, quickUnitTitle.text, quickUnitTopics.text).length > 0) {
                                quickUnitTitle.text = "";
                                quickUnitTopics.text = "";
                            }
                        }
                    }
                    BrutalButton { text: qsTr("Bulk Paste"); flat: true; implicitHeight: 34; onClicked: bulkSylPopup.open() }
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
                        Text { visible: syllabusTabCol.units.length === 0; Layout.topMargin: 16; text: qsTr("No syllabus units yet."); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 13 }
                        Repeater {
                            model: syllabusTabCol.units
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 50
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                RowLayout {
                                    anchors.fill: parent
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
                                    Text { text: modelData.title; color: modelData.status === "done" ? win.inkMuted : win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium; font.strikeout: modelData.status === "done" }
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
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    BrutalDropdown { Layout.preferredWidth: 140; implicitHeight: 32; model: ["All", "Past Papers", "Syllabus", "Slides", "Links"]; onActivated: root.docFolderFilter = currentText }
                    Item { Layout.fillWidth: true }
                    BrutalButton { text: qsTr("+ Folder"); implicitHeight: 32; onClicked: if (detailRoot.c) backend.pickAndAddFolder(detailRoot.c.id, "Past Papers") }
                    BrutalButton { text: qsTr("+ File"); implicitHeight: 32; onClicked: if (detailRoot.c) backend.pickAndAddDocument(detailRoot.c.id, root.docFolderFilter === "Past Papers" ? "Paper" : "Slides", root.docFolderFilter === "All" ? "Slides" : root.docFolderFilter) }
                    BrutalButton { text: qsTr("+ Link"); flat: true; implicitHeight: 32; onClicked: if (detailRoot.c) root.openAddDocUrl(detailRoot.c.id) }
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
                        Text { visible: parent.courseDocs.length === 0; Layout.topMargin: 16; text: qsTr("No files or past papers linked yet."); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 13 }
                        Repeater {
                            model: parent.courseDocs
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 50
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 10
                                    Text { Layout.preferredWidth: 92; text: modelData.folder; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11; elide: Text.ElideRight }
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
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Open Tasks"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                    Item { Layout.fillWidth: true }
                    AccentButton { text: qsTr("+ Task"); implicitHeight: 30; onClicked: if (detailRoot.c) root.openAddTaskForCourse(detailRoot.c.id) }
                }
                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true
                    ColumnLayout {
                        width: parent.width
                        spacing: 0
                        readonly property var cTasks: detailRoot.c ? root.tasksForCourse(detailRoot.c.id) : []
                        Text { visible: parent.cTasks.length === 0; Layout.topMargin: 16; text: qsTr("No pending deadlines."); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 13 }
                        Repeater {
                            model: parent.cTasks
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 50
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 12
                                    Rectangle {
                                        width: 16; height: 16; radius: 4
                                        color: modelData.completed ? win.inkSafe : "transparent"
                                        border.color: modelData.completed ? win.inkSafe : win.ruleStrong; border.width: 1
                                        TapHandler { onTapped: backend.toggleTask(modelData.id) }
                                    }
                                    Text { Layout.fillWidth: true; text: modelData.title; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                    Text { text: modelData.dueLabel; color: modelData.overdue ? win.inkDanger : win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                }
            }

            // GRADES & TARGET CALCULATOR
            ColumnLayout {
                id: gradesTabCol
                anchors.fill: parent
                visible: root.courseTab === "grades"
                spacing: 12
                readonly property var assessList: detailRoot.c ? root.assessmentsForCourse(detailRoot.c.id) : []
                readonly property var calc: detailRoot.c ? backend.requiredScoreForTarget(detailRoot.c.id, root.targetGradePct) : ({})

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    BrutalField { id: assTitleField; Layout.fillWidth: true; implicitHeight: 34; placeholderText: qsTr("Assessment title (e.g. Midterm 1)") }
                    BrutalField { id: assEarnedField; Layout.preferredWidth: 74; implicitHeight: 34; placeholderText: qsTr("Score") }
                    BrutalField { id: assMaxField; Layout.preferredWidth: 74; implicitHeight: 34; placeholderText: qsTr("Max"); text: "100" }
                    BrutalField { id: assWeightField; Layout.preferredWidth: 74; implicitHeight: 34; placeholderText: qsTr("Wt %") }
                    AccentButton {
                        text: qsTr("+ Add")
                        implicitHeight: 34
                        onClicked: {
                            if (!detailRoot.c) return;
                            var e = parseFloat(assEarnedField.text) || 0;
                            var m = parseFloat(assMaxField.text) || 100;
                            var w = parseFloat(assWeightField.text) || 0;
                            if (backend.addAssessment(detailRoot.c.id, assTitleField.text, e, m, w).length > 0) {
                                assTitleField.text = "";
                                assEarnedField.text = "";
                                assWeightField.text = "";
                            }
                        }
                    }
                }

                // Target Grade Projection Strip
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: calcRow.implicitHeight + 20
                    radius: 8
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    RowLayout {
                        id: calcRow
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12
                        Text {
                            text: qsTr("Target %")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                        RowLayout {
                            spacing: 4
                            BrutalButton { text: "−"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.targetGradePct = Math.max(40, root.targetGradePct - 5) }
                            Text { text: Math.round(root.targetGradePct) + "%"; color: win.inkPrimary; font.family: win.monoFont; font.pixelSize: 12; Layout.preferredWidth: 36; horizontalAlignment: Text.AlignHCenter }
                            BrutalButton { text: "+"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.targetGradePct = Math.min(100, root.targetGradePct + 5) }
                        }
                        Rectangle { width: 1; height: 18; color: win.ruleColor }
                        Text {
                            Layout.fillWidth: true
                            text: {
                                var c = gradesTabCol.calc;
                                if (!c || (c.coveredWeightPercent || 0) <= 0)
                                    return qsTr("Log weighted assessments to project final score needed.");
                                var cur = Number(c.currentWeightedPercent).toFixed(1) + "% avg on " + Math.round(c.coveredWeightPercent) + "% weight";
                                if ((c.remainingWeightPercent || 0) <= 0)
                                    return cur + " · " + (c.achievable ? qsTr("Target achieved") : qsTr("Below target"));
                                var need = Number(c.neededPercent).toFixed(1) + "% needed on remaining " + Math.round(c.remainingWeightPercent) + "%";
                                return cur + " · " + need;
                            }
                            color: (gradesTabCol.calc && gradesTabCol.calc.coveredWeightPercent > 0 && !gradesTabCol.calc.achievable) ? win.inkDanger : win.inkSecondary
                            font.family: win.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true
                    ColumnLayout {
                        width: parent.width
                        spacing: 0
                        Text { visible: gradesTabCol.assessList.length === 0; Layout.topMargin: 16; text: qsTr("No assessments logged yet."); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 13 }
                        Repeater {
                            model: gradesTabCol.assessList
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 48
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 12
                                    Text { Layout.fillWidth: true; text: modelData.title; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; elide: Text.ElideRight }
                                    Text { text: modelData.earned + " / " + modelData.maxScore + " (" + Number(modelData.percent).toFixed(1) + "%)"; color: win.inkSecondary; font.family: win.monoFont; font.pixelSize: 12 }
                                    Text { text: qsTr("wt %1%").arg(modelData.weight); color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 11 }
                                    BrutalButton { text: "×"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: backend.deleteAssessment(modelData.id) }
                                }
                            }
                        }
                    }
                }
            }

            // ATTENDANCE SLIDERS + WHAT-IF SIMULATOR
            ScrollView {
                anchors.fill: parent
                visible: root.courseTab === "attendance"
                contentWidth: availableWidth
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 18

                    BrutalSlider {
                        Layout.fillWidth: true
                        label: qsTr("Classes Attended (Draft)")
                        from: 0
                        to: Math.max(80, root.draftTotal + 20)
                        stepSize: 1
                        value: root.draftAttended
                        onMoved: function(v) {
                            root.draftAttended = Math.round(v);
                            if (root.draftTotal < root.draftAttended)
                                root.draftTotal = root.draftAttended;
                        }
                    }
                    BrutalSlider {
                        Layout.fillWidth: true
                        label: qsTr("Total Classes Held (Draft)")
                        from: root.draftAttended
                        to: Math.max(80, root.draftTotal + 20)
                        stepSize: 1
                        value: root.draftTotal
                        onMoved: function(v) { root.draftTotal = Math.round(v); }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            readonly property real draftPct: root.draftTotal > 0 ? (100.0 * root.draftAttended / root.draftTotal) : 100.0
                            text: qsTr("Draft: %1/%2 (%3%)").arg(root.draftAttended).arg(root.draftTotal).arg(draftPct.toFixed(1))
                            color: win.inkSecondary
                            font.family: win.monoFont
                            font.pixelSize: 12
                        }
                        Item { Layout.fillWidth: true }
                        BrutalButton { text: qsTr("Reset"); flat: true; onClicked: root.syncDraftFromCourse() }
                        AccentButton {
                            text: qsTr("Apply Change")
                            onClicked: if (detailRoot.c) backend.setAttendance(detailRoot.c.id, root.draftAttended, root.draftTotal)
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                    // Non-Destructive What-If Simulator
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: simCol.implicitHeight + 24
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor
                        readonly property var sim: detailRoot.c ? backend.simulateAttendance(detailRoot.c.id, root.simAttend, root.simMiss) : ({})

                        ColumnLayout {
                            id: simCol
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: qsTr("What-If Attendance Simulator (Non-Destructive)"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium }
                                Item { Layout.fillWidth: true }
                                BrutalButton { visible: root.simAttend > 0 || root.simMiss > 0; text: qsTr("Reset Sim"); flat: true; implicitHeight: 24; onClicked: { root.simAttend = 0; root.simMiss = 0; } }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14
                                Text { text: qsTr("+Attend: %1").arg(root.simAttend); color: win.inkSecondary; font.family: win.monoFont; font.pixelSize: 12 }
                                BrutalButton { text: "−"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.simAttend = Math.max(0, root.simAttend - 1) }
                                BrutalButton { text: "+"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.simAttend += 1 }
                                Text { text: qsTr("+Miss: %1").arg(root.simMiss); color: win.inkSecondary; font.family: win.monoFont; font.pixelSize: 12 }
                                BrutalButton { text: "−"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.simMiss = Math.max(0, root.simMiss - 1) }
                                BrutalButton { text: "+"; flat: true; implicitWidth: 26; implicitHeight: 26; leftPadding: 0; rightPadding: 0; onClicked: root.simMiss += 1 }
                                Item { Layout.fillWidth: true }
                                Text {
                                    readonly property var s: parent.parent.parent.sim
                                    text: {
                                        if (!s) return "";
                                        if (s.unavailable) return s.unavailable;
                                        if (s.totalClasses === undefined) return "";
                                        var pct = Number(s.attendancePercent).toFixed(1) + "%";
                                        if ((s.mustAttend || 0) > 0) return qsTr("Projected %1 (%2/%3) · Need %4").arg(pct).arg(s.attended).arg(s.totalClasses).arg(s.mustAttend);
                                        return qsTr("Projected %1 (%2/%3) · Skip %4").arg(pct).arg(s.attended).arg(s.totalClasses).arg(s.safeToSkip || 0);
                                    }
                                    color: (parent.parent.parent.sim && !parent.parent.parent.sim.meetsTarget) ? win.inkDanger : win.inkSafe
                                    font.family: win.monoFont
                                    font.pixelSize: 12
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
        Overlay.modal: Rectangle { color: "#A8000000" }
        background: Rectangle { color: win.bgCard; border.color: win.ruleStrong; border.width: 1; radius: 12 }
        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: qsTr("Bulk Import Syllabus"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 16; font.weight: Font.DemiBold }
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
