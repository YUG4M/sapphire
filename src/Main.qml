import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Window

ApplicationWindow {
    id: win
    width: 1200
    height: 720
    readonly property string windowPreset: backend.windowPreset
    property bool windowPresetReady: false

    function applyWindowPreset() {
        const compact = windowPreset === "compact";
        const wide = windowPreset === "wide";
        width = Math.min(compact ? 1080 : wide ? 1360 : 1200,
                         Math.round(Screen.desktopAvailableWidth * (compact ? 0.86 : wide ? 0.92 : 0.88)));
        height = Math.min(compact ? 660 : wide ? 780 : 720,
                          Math.round(Screen.desktopAvailableHeight * (wide ? 0.90 : 0.86)));
    }

    onWindowPresetChanged: if (windowPresetReady) applyWindowPreset()
    Component.onCompleted: {
        applyWindowPreset();
        windowPresetReady = true;
    }

    minimumWidth: 520
    minimumHeight: 380
    visible: true
    title: "Sapphire"
    color: bgBase

    Material.theme: Material.Dark
    Material.accent: activeAccent
    Material.roundedScale: Material.NotRounded

    // Editorial Obsidian Palette (Benchmark-aligned)
    readonly property string uiFont: Qt.fontFamilies().indexOf("Inter") !== -1
                                     ? "Inter"
                                     : (Qt.fontFamilies().indexOf("Noto Sans") !== -1
                                        ? "Noto Sans"
                                        : (Qt.fontFamilies().indexOf("Liberation Sans") !== -1 ? "Liberation Sans" : "sans-serif"))
    readonly property string monoFont: Qt.fontFamilies().indexOf("JetBrainsMono Nerd Font") !== -1
                                       ? "JetBrainsMono Nerd Font"
                                       : (Qt.fontFamilies().indexOf("JetBrains Mono") !== -1 ? "JetBrains Mono" : "monospace")

    readonly property color bgVoid: "#09090B"
    readonly property color bgBase: "#0D0D0F"
    readonly property color bgElevated: "#141417"
    readonly property color bgCard: "#141417"
    readonly property color bgHover: "#1C1C21"
    readonly property color bgCardHover: "#1A1A1F"
    readonly property color ruleColor: "#1F1F25"
    readonly property color ruleStrong: "#2C2C35"
    readonly property color inkPrimary: "#F4F4F6"
    readonly property color inkSecondary: "#B3B3B3"
    readonly property color inkMuted: "#A0A0A0"
    readonly property color inkSafe: "#4ADE80"
    readonly property color inkWarn: "#FBBF24"
    readonly property color inkDanger: "#FF6B6B"
    readonly property color activeAccent: backend.monochromeMode ? "#F4F4F6" : theme.accent
    readonly property color activeAccentFg: backend.monochromeMode ? "#09090B" : (theme.accentForeground === "black" ? "#09090B" : "#FFFFFF")

    readonly property bool compactWindow: width < 940 || height < 580
    readonly property int uiRadius: theme.radius
    readonly property int uiPad: compactWindow ? 18 : (backend.uiDensity === "compact" ? 20 : (backend.uiDensity === "spacious" ? 32 : 28))

    property int currentTab: 0
    property string gistTab: "overview"        // "overview" | "deadlines" | "mail"
    property string timetableTab: "week"       // "week" | "exams"
    property string coursesTab: "all"          // "all" | "selected" | "atrisk" | "syllabus"

    property bool helpVisible: false
    property bool portalsVisible: false
    property string settingsSection: "general"
    property bool welcomeVisible: false
    property bool quitConfirmVisible: false
    property string selectedCourseId: backend.courses.length > 0 ? backend.courses[0].id : ""
    onSelectedCourseIdChanged: backend.bluActiveCourseId = selectedCourseId
    property bool noteDirty: false

    readonly property var navItems: [
        { idx: 0, key: "gist", label: qsTr("Gist") },
        { idx: 1, key: "timetable", label: qsTr("Timetable") },
        { idx: 2, key: "courses", label: qsTr("Courses") },
        { idx: 3, key: "study", label: qsTr("Study Studio") },
        { idx: 4, key: "links", label: qsTr("Portal") },
        { idx: 5, key: "blu", label: qsTr("Blu AI") }
    ]
    property bool bluCompanionOpen: false

    function profileInitials() {
        var name = (backend.studentProfile && backend.studentProfile.name) ? String(backend.studentProfile.name).trim() : "";
        if (name.length === 0) return "S";
        var parts = name.split(/\s+/);
        if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
        return (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
    }

    function headerSubTabs() {
        if (currentTab === 0) {
            return [
                { id: "overview", label: qsTr("Overview"), badge: 0 },
                { id: "deadlines", label: qsTr("Deadlines"), badge: 0 },
                { id: "mail", label: qsTr("Mail"), badge: backend.unreadMailCount }
            ];
        }
        if (currentTab === 1) {
            return [
                { id: "week", label: qsTr("Week"), badge: 0 },
                { id: "exams", label: qsTr("Exams"), badge: 0 }
            ];
        }
        if (currentTab === 2) {
            return [
                { id: "all", label: qsTr("All"), badge: 0 },
                { id: "selected", label: qsTr("Selected"), badge: 0 },
                { id: "atrisk", label: qsTr("At risk"), badge: 0 },
                { id: "syllabus", label: qsTr("Syllabus"), badge: 0 }
            ];
        }
        if (currentTab === 3) {
            return [
                { id: "flashcards", label: qsTr("Flashcards"), badge: 0 },
                { id: "notes", label: qsTr("Notes"), badge: 0 },
                { id: "split", label: qsTr("PDF Split"), badge: 0 },
                { id: "analytics", label: qsTr("Analytics"), badge: 0 }
            ];
        }
        return [];
    }

    function isSubTabActive(subId) {
        if (currentTab === 0) return gistTab === subId;
        if (currentTab === 1) return timetableTab === subId;
        if (currentTab === 2) return coursesTab === subId;
        if (currentTab === 3) return studyPane.studioMode === subId;
        return false;
    }

    function selectSubTab(subId) {
        if (currentTab === 0) gistTab = subId;
        else if (currentTab === 1) timetableTab = subId;
        else if (currentTab === 2) coursesTab = subId;
        else if (currentTab === 3) studyPane.studioMode = subId;
    }

    function contextSync() {
        if (currentTab === 1) {
            if (backend.sicsrBatches.length > 0) backend.syncSicsrTimetable();
            else portalsVisible = true;
        } else if (currentTab === 0 && gistTab === "mail") {
            if (backend.mailItems.length > 0) backend.summarizeMailWithAi();
            else openPortalService("gmail");
        } else if (currentTab === 4) {
            portalPane.syncAttendanceFromMoodle();
        } else {
            if (backend.sicsrBatches.length > 0) backend.syncSicsrTimetable();
            else backend.clearFeedback();
        }
    }

    readonly property bool textInputFocused: (activeFocusItem !== null && (
        activeFocusItem.toString().indexOf("TextField") !== -1 ||
        activeFocusItem.toString().indexOf("TextArea") !== -1 ||
        activeFocusItem.toString().indexOf("TextInput") !== -1 ||
        activeFocusItem.toString().indexOf("TextEdit") !== -1
    ))
    readonly property bool modalOpen: helpVisible || portalsVisible || welcomeVisible || quitConfirmVisible || actionModal.visible || commandPalette.visible || bluDrawer.visible || backend.hasActiveAlarm

    function ensureSelectedCourse() {
        if (backend.courses.length === 0) {
            selectedCourseId = "";
            return;
        }
        for (var i = 0; i < backend.courses.length; i++) {
            if (backend.courses[i].id === selectedCourseId)
                return;
        }
        selectedCourseId = backend.courses[0].id;
    }

    function openPortalService(key, overrideUrl) {
        currentTab = 4;
        portalPane.openService(key, overrideUrl);
    }

    function openQuickAdd() {
        if (currentTab === 1)
            actionModal.openFor("slot", selectedCourseId);
        else if (currentTab === 2)
            actionModal.openFor("course", "");
        else if (currentTab === 3)
            studyPane.startNewNote();
        else
            actionModal.openFor("task", selectedCourseId);
    }

    function stepSelection(delta) {
        if (currentTab === 2 && backend.courses.length > 0) {
            var idx = 0;
            for (var i = 0; i < backend.courses.length; i++) {
                if (backend.courses[i].id === selectedCourseId) {
                    idx = i;
                    break;
                }
            }
            var next = (idx + delta + backend.courses.length) % backend.courses.length;
            selectedCourseId = backend.courses[next].id;
        } else if (currentTab === 3) {
            studyPane.stepNote(delta);
        }
    }

    function requestQuit() {
        if (backend.focusRunning || noteDirty || actionModal.visible) {
            quitConfirmVisible = true;
        } else {
            Qt.quit();
        }
    }

    Connections {
        target: backend
        function onDataChanged() { win.ensureSelectedCourse(); }
        function onBluStudyRequested(courseId) {
            win.selectedCourseId = courseId;
            win.currentTab = 3; win.bluCompanionOpen = true; bluDrawer.close();
        }
        function onOpenPdfRequested(filePath, title, courseId) {
            win.currentTab = 3;
            studyPane.openPdf(filePath, title, courseId);
        }
        function onOpenPortalRequested(url, portalKey) {
            win.openPortalService(portalKey || "moodle", url);
        }
        function onMoodleAttendanceSyncRequested() {
            win.currentTab = 4;
            portalPane.syncAttendanceFromMoodle();
        }
        function onOpenStudyNoteRequested(noteId, courseId, title, externalFilePath, switchView) {
            if (courseId.length > 0)
                win.selectedCourseId = courseId;
            if (switchView) {
                if (bluDrawer.visible)
                    bluDrawer.close();
                win.currentTab = 3;
                win.bluCompanionOpen = true;
                studyPane.openSavedNote(noteId, courseId, externalFilePath);
            }
            studyToast.show(title, noteId, courseId, externalFilePath);
        }
    }

    // Application-wide keyboard shortcuts
    readonly property bool ratingFlashcardsActive: !win.textInputFocused && !win.modalOpen && win.currentTab === 3 && studyPane.studioMode === "flashcards" && studyPane.cardFlipped
    Shortcut { sequence: "1"; enabled: !win.textInputFocused && !win.modalOpen && !win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 0 }
    Shortcut { sequence: "2"; enabled: !win.textInputFocused && !win.modalOpen && !win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 1 }
    Shortcut { sequence: "3"; enabled: !win.textInputFocused && !win.modalOpen && !win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 2 }
    Shortcut { sequence: "4"; enabled: !win.textInputFocused && !win.modalOpen && !win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 3 }
    Shortcut { sequence: "1"; enabled: win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: studyPane.rateCurrentCard(0) }
    Shortcut { sequence: "2"; enabled: win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: studyPane.rateCurrentCard(1) }
    Shortcut { sequence: "3"; enabled: win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: studyPane.rateCurrentCard(2) }
    Shortcut { sequence: "4"; enabled: win.ratingFlashcardsActive; context: Qt.ApplicationShortcut; onActivated: studyPane.rateCurrentCard(3) }
    Shortcut { sequence: "5"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 4 }
    Shortcut { sequence: "6"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 5 }
    Shortcut { sequence: "B"; enabled: !win.textInputFocused && !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: bluDrawer.visible ? bluDrawer.close() : bluDrawer.open() }
    Shortcut { sequence: "Ctrl+K"; enabled: !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: commandPalette.visible ? commandPalette.close() : commandPalette.open() }
    Shortcut { sequence: "Space"; enabled: !win.textInputFocused && !win.modalOpen && (!win.activeFocusItem || win.activeFocusItem.objectName !== "sapphireNavigation"); context: Qt.ApplicationShortcut; onActivated: { if (win.currentTab === 3 && studyPane.studioMode === "flashcards") studyPane.cardFlipped = !studyPane.cardFlipped; else backend.primaryAction(); } }
    Shortcut { sequence: "N"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openQuickAdd() }
    Shortcut { sequence: "M"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openPortalService("moodle") }
    Shortcut { sequence: "E"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openPortalService("gmail") }
    Shortcut { sequence: "F"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: backend.startPauseFocus() }
    Shortcut { sequence: "P"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.portalsVisible = true }
    Shortcut { sequence: "W"; enabled: !win.textInputFocused && !win.modalOpen && win.currentTab === 1; context: Qt.ApplicationShortcut; onActivated: timetablePane.showWeekend = !timetablePane.showWeekend }
    Shortcut { sequence: "J"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.stepSelection(1) }
    Shortcut { sequence: "K"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.stepSelection(-1) }
    Shortcut { sequence: "/"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: { win.currentTab = 3; studyPane.studioMode = "notes"; studyPane.focusSearch(); } }
    Shortcut { sequence: "?"; enabled: !win.textInputFocused && !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Q"; enabled: !win.textInputFocused && !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: win.requestQuit() }
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: win.requestQuit() }
    Shortcut { sequence: "Ctrl+S"; enabled: win.currentTab === 3 && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: studyPane.saveCurrentNote() }
    Shortcut { sequences: [StandardKey.Undo]; context: Qt.ApplicationShortcut; onActivated: backend.undo() }
    Shortcut { sequences: [StandardKey.Redo]; context: Qt.ApplicationShortcut; onActivated: backend.redo() }
    Shortcut {
        sequence: "Escape"
        enabled: !backend.hasActiveAlarm
        context: Qt.ApplicationShortcut
        onActivated: {
            if (win.quitConfirmVisible) win.quitConfirmVisible = false;
            else if (win.welcomeVisible) win.welcomeVisible = false;
            else if (bluDrawer.visible) bluDrawer.close();
            else if (commandPalette.visible) commandPalette.close();
            else if (win.helpVisible) win.helpVisible = false;
            else if (win.portalsVisible) win.portalsVisible = false;
            else if (actionModal.visible) actionModal.close();
        }
    }

    Item {
        id: rtlRoot
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // MAIN SHELL ROW (Sidebar + Workspace)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // =================================================================
                // LEFT SIDEBAR (#09090B)
                // =================================================================
                Rectangle {
                    Layout.preferredWidth: (backend.compactSidebar || win.compactWindow) ? 184 : 210
                    Layout.fillHeight: true
                    color: win.bgVoid

                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: win.ruleColor
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.topMargin: 14
                        anchors.bottomMargin: 12
                        spacing: 4

                        // Brand Lockup (Clean circle gem + Sapphire)
                        Item {
                            Layout.fillWidth: true
                            height: 40
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "#60A5FA" }
                                        GradientStop { position: 1.0; color: "#2563EB" }
                                    }
                                    Image {
                                        anchors.centerIn: parent
                                        width: 14
                                        height: 14
                                        sourceSize: Qt.size(28, 28)
                                        source: "qrc:/sapphire.png"
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Sapphire"
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Item { height: 6 }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: win.height >= 560 ? 12 : 4

                            Repeater {
                                model: win.navItems
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: win.currentTab === modelData.idx
                                    objectName: "sapphireNavigation"
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.PageTab
                                    Accessible.name: modelData.label
                                    Accessible.selected: active
                                    Accessible.onPressAction: win.currentTab = modelData.idx
                                    Keys.onReturnPressed: win.currentTab = modelData.idx
                                    Keys.onSpacePressed: win.currentTab = modelData.idx
                                    Layout.fillWidth: true
                                    implicitHeight: Math.max(win.height >= 560 ? 40 : 34, navContent.implicitHeight + 16)
                                    radius: 8
                                    color: active ? win.bgHover : (navHover.hovered ? win.bgElevated : "transparent")
                                    border.width: activeFocus || navHover.hovered ? 1 : 0
                                    border.color: activeFocus ? win.activeAccent : win.ruleStrong
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    Rectangle {
                                        visible: active
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 2
                                        height: parent.height - 12
                                        color: win.activeAccent
                                    }

                                    RowLayout {
                                        id: navContent
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 12

                                        NavIcon {
                                            Layout.preferredWidth: 15
                                            Layout.preferredHeight: 15
                                            Layout.alignment: Qt.AlignVCenter
                                            name: modelData.key
                                            iconColor: active ? win.inkPrimary : (navHover.hovered ? win.inkPrimary : win.inkMuted)
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            text: modelData.label
                                            color: active ? win.inkPrimary : (navHover.hovered ? win.inkPrimary : win.inkSecondary)
                                            font.family: win.uiFont
                                            font.pixelSize: 14
                                            font.weight: active ? Font.DemiBold : Font.Normal
                                        }
                                        Text {
                                            visible: backend.showShortcutHints && navHover.hovered && !active
                                            text: String(modelData.idx + 1)
                                            color: win.inkMuted
                                            font.family: win.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    HoverHandler { id: navHover }
                                    TapHandler { onTapped: win.currentTab = modelData.idx }
                                }
                            }

                        }

                        Item { Layout.fillHeight: true }

                        // Focus Timer Block (Always crisp in sidebar footer)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: focusSideCol.implicitHeight + 12

                            ColumnLayout {
                                id: focusSideCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: backend.focusPhase === "break" ? qsTr("Break") : (backend.focusRunning ? qsTr("Focusing") : qsTr("Focus"))
                                        color: backend.focusPhase === "break" ? win.inkWarn : (backend.focusRunning ? win.inkSafe : win.inkMuted)
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                    Rectangle {
                                        visible: backend.focusPhase !== "break"
                                        implicitWidth: coursePillTxt.implicitWidth + 10
                                        implicitHeight: 16
                                        radius: 4
                                        color: coursePillHover.hovered ? "#22222A" : "#15151B"
                                        Text {
                                            id: coursePillTxt
                                            anchors.centerIn: parent
                                            text: backend.focusCourseCode
                                            color: win.inkSecondary
                                            font.family: win.monoFont
                                            font.pixelSize: 9
                                        }
                                        HoverHandler { id: coursePillHover }
                                        TapHandler { onTapped: backend.cycleFocusCourse() }
                                    }
                                    Text {
                                        visible: backend.focusPhase === "break"
                                        text: qsTr("Skip")
                                        color: skipBrHover.hovered ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 10
                                        HoverHandler { id: skipBrHover }
                                        TapHandler { onTapped: backend.skipBreakPhase() }
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: backend.focusRunning ? "⏸" : "▶"
                                        color: focusPlayHover.hovered ? win.inkPrimary : win.inkSecondary
                                        font.pixelSize: 10
                                        HoverHandler { id: focusPlayHover }
                                        TapHandler { onTapped: backend.startPauseFocus() }
                                    }
                                }

                                Text {
                                    text: {
                                        var m = Math.floor(backend.focusSecondsLeft / 60);
                                        var s = backend.focusSecondsLeft % 60;
                                        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
                                    }
                                    color: backend.focusRunning ? win.inkSafe : win.inkPrimary
                                    font.family: win.monoFont
                                    font.pixelSize: 20
                                    font.weight: Font.DemiBold
                                    TapHandler {
                                        onTapped: {
                                            win.currentTab = 3;
                                            studyPane.studioMode = "analytics";
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 2
                                    radius: 1
                                    color: win.ruleColor
                                    Rectangle {
                                        width: parent.width * Math.min(1.0, Math.max(0.0, backend.dailyGoalProgress))
                                        height: parent.height
                                        radius: 1
                                        color: backend.dailyGoalProgress >= 1.0 ? win.inkSafe : win.inkPrimary
                                        Behavior on width { NumberAnimation { duration: 200 } }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("%1 / %2 min today").arg(backend.focusMinutesToday).arg(backend.dailyStudyGoalMinutes)
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        visible: backend.focusCyclesToday > 0
                                        text: "×" + backend.focusCyclesToday
                                        color: win.inkSecondary
                                        font.family: win.monoFont
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: win.ruleColor
                            Layout.topMargin: 4
                            Layout.bottomMargin: 4
                        }

                        // Student footer — opens Settings (profile section)
                        Rectangle {
                            Layout.fillWidth: true
                            height: 44
                            radius: 8
                            color: profHover.hovered ? "#16161B" : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 14
                                    color: "#1B1B21"
                                    border.width: 1
                                    border.color: win.ruleStrong

                                    Text {
                                        anchors.centerIn: parent
                                        text: win.profileInitials()
                                        color: win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: (backend.studentProfile && backend.studentProfile.name && String(backend.studentProfile.name).length > 0)
                                              ? String(backend.studentProfile.name)
                                              : qsTr("Student")
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: backend.semesterName || qsTr("Current Semester")
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 10
                                    }
                                }
                            }
                            HoverHandler { id: profHover }
                            TapHandler {
                                onTapped: {
                                    win.settingsSection = "profile";
                                    win.portalsVisible = true;
                                }
                            }
                        }
                    }
                }

                // =================================================================
                // RIGHT WORKSPACE (Top Bar + Content Stack)
                // =================================================================
                ColumnLayout {
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 800
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Top Contextual Bar (52px)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 52
                        color: win.bgBase
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: win.uiPad
                            anchors.rightMargin: win.uiPad
                            spacing: 16

                            // Search Pill (Ctrl+K)
                            Rectangle {
                                Layout.preferredWidth: win.width < 800 ? 94 : win.compactWindow ? 155 : 220
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                radius: 8
                                color: searchHover.hovered ? win.bgHover : win.bgElevated
                                border.width: 1
                                border.color: searchHover.hovered ? win.ruleStrong : win.ruleColor
                                Behavior on color { ColorAnimation { duration: 100 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8
                                    NavIcon {
                                        Layout.preferredWidth: 13
                                        Layout.preferredHeight: 13
                                        name: "search"
                                        iconColor: win.inkMuted
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Search")
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        visible: backend.showShortcutHints && win.width >= 800
                                        text: "Ctrl K"
                                        color: win.inkMuted
                                        font.family: win.monoFont
                                        font.pixelSize: 10
                                    }
                                }
                                HoverHandler { id: searchHover }
                                TapHandler { onTapped: commandPalette.open() }
                            }

                            Item { Layout.fillWidth: true }

                            // Right Utility Icons (Blu Quick, + New, Sync, Settings)
                            RowLayout {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: win.compactWindow ? 12 : 16

                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 7
                                    color: bluIconHover.hovered ? win.bgHover : "transparent"
                                    BluOrb {
                                        anchors.centerIn: parent
                                        orbSize: 16
                                        mood: backend.bluStatusMood
                                    }
                                    HoverHandler { id: bluIconHover }
                                    TapHandler { onTapped: bluDrawer.open() }
                                    ToolTip.visible: bluIconHover.hovered
                                    ToolTip.delay: 400
                                    ToolTip.text: qsTr("Blu AI Drawer (B)")
                                }

                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 7
                                    color: addIconHover.hovered ? win.bgHover : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "+"
                                        color: addIconHover.hovered ? win.inkPrimary : win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 16
                                    }
                                    HoverHandler { id: addIconHover }
                                    TapHandler { onTapped: win.openQuickAdd() }
                                    ToolTip.visible: addIconHover.hovered
                                    ToolTip.delay: 400
                                    ToolTip.text: qsTr("New item (N)")
                                }

                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 7
                                    color: syncIconHover.hovered ? win.bgHover : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "↻"
                                        color: (backend.busy || backend.aiBusy) ? win.activeAccent : (syncIconHover.hovered ? win.inkPrimary : win.inkSecondary)
                                        font.family: win.uiFont
                                        font.pixelSize: 15
                                    }
                                    HoverHandler { id: syncIconHover }
                                    TapHandler { onTapped: win.contextSync() }
                                    ToolTip.visible: syncIconHover.hovered
                                    ToolTip.delay: 400
                                    ToolTip.text: qsTr("Sync current view")
                                }

                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 7
                                    color: gearIconHover.hovered ? win.bgHover : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "⚙"
                                        color: gearIconHover.hovered ? win.inkPrimary : win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 14
                                    }
                                    HoverHandler { id: gearIconHover }
                                    TapHandler { onTapped: win.portalsVisible = true }
                                    ToolTip.visible: gearIconHover.hovered
                                    ToolTip.delay: 400
                                    ToolTip.text: qsTr("Settings (P)")
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        visible: win.headerSubTabs().length > 0
                        color: win.bgBase

                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: win.uiPad
                            anchors.rightMargin: win.uiPad
                            spacing: 12
                            ScrollView {
                                id: sectionTabs
                                objectName: "workspaceSectionTabs"
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.fillHeight: true
                                contentWidth: sectionTabRow.implicitWidth
                                contentHeight: availableHeight
                                clip: true
                                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                ScrollBar.vertical.policy: ScrollBar.AlwaysOff
                                RowLayout {
                                    id: sectionTabRow
                                    height: sectionTabs.availableHeight
                                    spacing: win.compactWindow ? 12 : 16

                                    Repeater {
                                        model: win.headerSubTabs()
                                        delegate: Item {
                                            required property var modelData
                                            readonly property bool active: win.isSubTabActive(modelData.id)
                                            objectName: "sapphireNavigation"
                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.PageTab
                                            Accessible.name: modelData.label
                                            Accessible.selected: active
                                            Accessible.onPressAction: win.selectSubTab(modelData.id)
                                            Keys.onReturnPressed: win.selectSubTab(modelData.id)
                                            Keys.onSpacePressed: win.selectSubTab(modelData.id)
                                            Layout.fillHeight: true
                                            implicitWidth: subTabRow.implicitWidth + 16

                                            RowLayout {
                                                id: subTabRow
                                                anchors.centerIn: parent
                                                spacing: 5
                                                Text {
                                                    text: modelData.label
                                                    color: active ? win.inkPrimary : (subHover.hovered ? win.inkPrimary : win.inkMuted)
                                                    font.family: win.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: active ? Font.DemiBold : Font.Normal
                                                }
                                                Text {
                                                    visible: modelData.badge > 0
                                                    text: String(modelData.badge)
                                                    color: win.inkMuted
                                                    font.family: win.monoFont
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Rectangle {
                                                visible: active
                                                anchors.bottom: parent.bottom
                                                width: parent.width
                                                height: 2
                                                color: win.activeAccent
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                visible: parent.activeFocus
                                                color: "transparent"
                                                border.color: win.activeAccent
                                                radius: 4
                                            }
                                            HoverHandler { id: subHover }
                                            TapHandler { onTapped: win.selectSubTab(modelData.id) }
                                        }
                                    }
                                }
                            }
                            BrutalButton {
                                visible: win.currentTab === 3
                                text: win.bluCompanionOpen ? qsTr("Hide Blu") : qsTr("Show Blu")
                                active: win.bluCompanionOpen
                                flat: !active
                                implicitHeight: 32
                                onClicked: win.bluCompanionOpen = !win.bluCompanionOpen
                            }
                        }
                    }

                    // Main Content Stack
                    Item {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.fillHeight: true

                        StackLayout {
                            anchors.fill: parent
                            currentIndex: win.currentTab

                            TodayPane {
                                activeSubTab: win.gistTab
                                onSubTabSelected: function(tab) { win.gistTab = tab; }
                                onOpenAddTask: actionModal.openFor("task", win.selectedCourseId)
                                onOpenAddCourse: actionModal.openFor("course", "")
                                onOpenCourseDetails: function(courseId) {
                                    win.selectedCourseId = courseId;
                                    win.currentTab = 2;
                                    coursesPane.openDetailFor(courseId);
                                }
                                onOpenPortalUrl: function(url, serviceKey) {
                                    win.openPortalService(serviceKey || "moodle", url);
                                }
                                onOpenSettings: win.portalsVisible = true
                                onOpenAnalytics: {
                                    win.currentTab = 3;
                                    studyPane.studioMode = "analytics";
                                }
                                onOpenBlu: { win.currentTab = 3; win.bluCompanionOpen = studyWorkspace.width >= 1000; if (bluDrawer.visible) bluDrawer.close(); }
                                onSyncMoodleAttendance: {
                                    win.currentTab = 4;
                                    portalPane.syncAttendanceFromMoodle();
                                }
                            }

                            TimetablePane {
                                id: timetablePane
                                activeSubTab: win.timetableTab
                                onOpenAddSlot: actionModal.openFor("slot", win.selectedCourseId)
                                onOpenPortals: win.portalsVisible = true
                                onOpenCourseDetails: function(courseId) {
                                    win.selectedCourseId = courseId;
                                    win.currentTab = 2;
                                    coursesPane.openDetailFor(courseId);
                                }
                            }

                            CoursesPane {
                                id: coursesPane
                                selectedCourseId: win.selectedCourseId
                                activeSubTab: win.coursesTab
                                onSubTabSelected: function(tab) { win.coursesTab = tab; }
                                onSelectCourse: function(courseId) { win.selectedCourseId = courseId; }
                                onOpenAddCourse: actionModal.openFor("course", "")
                                onOpenEditCourse: function(courseId) { actionModal.openEditCourse(courseId); }
                                onOpenAddDocUrl: function(courseId) { actionModal.openFor("doc", courseId); }
                                onOpenAddTaskForCourse: function(courseId) { actionModal.openFor("task", courseId); }
                                onOpenCourseInPortal: function(url) { win.openPortalService("moodle", url); }
                                onOpenPdfInStudio: function(filePath, title, courseId) {
                                    win.currentTab = 3;
                                    studyPane.openPdf(filePath, title, courseId);
                                }
                            }

                            SplitView {
                                id: studyWorkspace
                                orientation: Qt.Horizontal
                                onResizingChanged: if (!resizing && width >= 1000 && win.bluCompanionOpen) backend.bluPaneRatio = bluCompanionPane.width / width
                                handle: Rectangle { implicitWidth: 7; color: SplitHandle.hovered ? win.activeAccent : win.ruleColor }

                                StudyStudioPane {
                                    id: studyPane
                                    objectName: "studyPane"
                                    bluAlongside: win.bluCompanionOpen && studyWorkspace.width >= 1000
                                    onRequestFocusLibrary: win.bluCompanionOpen = false
                                    visible: studyWorkspace.width >= 1000 || !win.bluCompanionOpen
                                    SplitView.fillWidth: true
                                    SplitView.minimumWidth: studyWorkspace.width >= 1000 ? 540 : 0
                                    selectedCourseId: win.selectedCourseId
                                    onDirtyChanged: function(dirty) { win.noteDirty = dirty; }
                                }

                                BluPane {
                                    id: bluCompanionPane
                                    objectName: "bluCompanionPane"
                                    isCompanion: true
                                    visible: win.bluCompanionOpen
                                    SplitView.preferredWidth: studyWorkspace.width >= 1000 ? studyWorkspace.width * backend.bluPaneRatio : studyWorkspace.width
                                    SplitView.minimumWidth: studyWorkspace.width >= 1000 ? 360 : 0
                                    selectedCourseId: win.selectedCourseId
                                    onSyncMoodleAttendance: {
                                        win.currentTab = 4;
                                        portalPane.syncAttendanceFromMoodle();
                                    }
                                    onOpenCourseDetails: function(courseId) {
                                        win.selectedCourseId = courseId;
                                        win.currentTab = 2;
                                        coursesPane.openDetailFor(courseId);
                                    }
                                    onOpenStudyNote: function(noteId, courseId, externalPath) {
                                        win.selectedCourseId = courseId;
                                        studyPane.openSavedNote(noteId, courseId, externalPath);
                                    }
                                    onOpenSettings: win.portalsVisible = true
                                    onCloseRequested: win.bluCompanionOpen = false
                                }
                            }

                            PortalPane {
                                id: portalPane
                                objectName: "portalPane"
                            }

                            BluPane {
                                id: bluPane
                                onCloseRequested: win.currentTab = 3
                                selectedCourseId: win.selectedCourseId
                                onSyncMoodleAttendance: {
                                    win.currentTab = 4;
                                    portalPane.syncAttendanceFromMoodle();
                                }
                                onOpenCourseDetails: function(courseId) {
                                    win.selectedCourseId = courseId;
                                    win.currentTab = 2;
                                    coursesPane.openDetailFor(courseId);
                                }
                                onOpenStudyNote: function(noteId, courseId, externalPath) {
                                    win.currentTab = 3;
                                    win.bluCompanionOpen = true;
                                    studyPane.openSavedNote(noteId, courseId, externalPath);
                                }
                                onOpenSettings: win.portalsVisible = true
                            }
                        }
                    }
                }
            }

            // =================================================================
            // BOTTOM STATUS BAR (28px, #09090B)
            // =================================================================
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                color: win.bgVoid
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleColor }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: win.uiPad
                    anchors.rightMargin: win.uiPad
                    spacing: 12

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: backend.errorMessage.length > 0 ? win.inkDanger
                             : (backend.bluBusy ? "#38BDF8"
                             : (backend.syllabusBusy || backend.aiBusy || backend.busy ? win.inkWarn : win.inkSafe))
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: win.uiFont
                        font.pixelSize: 12
                        color: backend.errorMessage.length > 0 ? win.inkDanger : win.inkMuted
                        text: backend.errorMessage.length > 0 ? backend.errorMessage
                            : (backend.bluBusy ? qsTr("Blu is crafting your response...")
                            : (backend.syllabusBusy ? qsTr("Extracting syllabus units...")
                            : (backend.aiBusy ? qsTr("Summarizing emails with AI...")
                            : (backend.statusMessage.length > 0 ? backend.statusMessage
                            : (backend.semesterName + " · " + backend.courses.length + qsTr(" courses"))))))
                    }
                    Text {
                        visible: backend.errorMessage.length > 0 || backend.statusMessage.length > 0
                        text: qsTr("Clear")
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        TapHandler { onTapped: backend.clearFeedback() }
                    }
                    Text {
                        text: backend.mailLastSynced.length > 0 ? backend.mailLastSynced
                            : (backend.lmsAttendanceLastSynced.length > 0 ? qsTr("LMS synced") : qsTr("? Shortcuts"))
                        color: win.inkSecondary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        TapHandler { onTapped: win.helpVisible = true }
                    }
                }
            }
        }

        BluDrawer {
            id: bluDrawer
            selectedCourseId: win.selectedCourseId
            onOpenFullBluTab: win.currentTab = 5
            onSyncMoodleAttendance: {
                win.currentTab = 4;
                portalPane.syncAttendanceFromMoodle();
            }
            onOpenStudyNote: function(noteId, courseId, externalPath) {
                win.currentTab = 3;
                studyPane.openSavedNote(noteId, courseId, externalPath);
            }
        }

        ActionModal {
            id: actionModal
            anchors.centerIn: parent
        }

        PortalSettingsModal {
            id: portalsModal
            visible: win.portalsVisible
            activeSection: win.settingsSection
            anchors.centerIn: parent
            onRequestClose: {
                win.portalsVisible = false;
                win.settingsSection = "general";
            }
            onRequestShowWelcome: {
                win.portalsVisible = false;
                win.welcomeVisible = true;
            }
        }

        ShortcutHelp {
            visible: win.helpVisible
            anchors.centerIn: parent
            onRequestClose: win.helpVisible = false
        }

        CommandPalette {
            id: commandPalette
            anchors.centerIn: parent
            onNavigateTab: function(idx) { win.currentTab = idx; }
            onNavigateStudioMode: function(mode) {
                win.currentTab = 3;
                studyPane.studioMode = mode;
            }
            onNavigateCourse: function(cid) {
                win.selectedCourseId = cid;
                win.currentTab = 2;
                coursesPane.openDetailFor(cid);
            }
            onNavigatePortal: function(key) { win.openPortalService(key); }
            onOpenPdf: function(path, title, cid) {
                win.currentTab = 3;
                studyPane.openPdf(path, title, cid);
            }
            onOpenSettings: win.portalsVisible = true
            onOpenSettingsProfile: {
                win.settingsSection = "profile";
                win.portalsVisible = true;
            }
            onOpenQuickAdd: function(mode) { actionModal.openFor(mode, win.selectedCourseId); }
            onOpenBluDrawer: bluDrawer.open()
            onSyncAttendance: {
                win.currentTab = 4;
                portalPane.syncAttendanceFromMoodle();
            }
            onExtractSyllabus: {
                win.currentTab = 4;
                portalPane.syncMoodleOfficial();
            }
        }

        // Non-blocking Study Note / External Guide Toast
        Rectangle {
            id: studyToast
            property string toastTitle: ""
            property string toastNoteId: ""
            property string toastCourseId: ""
            property string toastExternalPath: ""
            visible: false
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 20
            anchors.bottomMargin: 42
            width: Math.min(440, parent.width - 40)
            implicitHeight: toastCol.implicitHeight + 20
            radius: 10
            color: win.bgCard
            border.width: 1
            border.color: "#2E4D73"
            z: 45

            function show(title, nid, cid, extPath) {
                toastTitle = title;
                toastNoteId = nid;
                toastCourseId = cid;
                toastExternalPath = extPath;
                visible = true;
                toastTimer.restart();
            }

            Timer {
                id: toastTimer
                interval: 6000
                repeat: false
                onTriggered: if (!toastHover.hovered) studyToast.visible = false
            }
            HoverHandler { id: toastHover }

            ColumnLayout {
                id: toastCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle { width: 7; height: 7; radius: 4; color: "#7DD3FC" }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Saved \"%1\" to Study Studio").arg(studyToast.toastTitle)
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        text: "×"
                        color: win.inkMuted
                        font.pixelSize: 13
                        TapHandler { onTapped: studyToast.visible = false }
                    }
                }
                Text {
                    visible: studyToast.toastExternalPath.length > 0
                    Layout.fillWidth: true
                    text: studyToast.toastExternalPath
                    color: win.inkMuted
                    font.family: win.monoFont
                    font.pixelSize: 10
                    elide: Text.ElideMiddle
                }
                RowLayout {
                    spacing: 12
                    Text {
                        visible: studyToast.toastNoteId.length > 0
                        text: qsTr("Open Note ↗")
                        color: "#7DD3FC"
                        font.family: win.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        TapHandler {
                            onTapped: {
                                studyToast.visible = false;
                                win.currentTab = 3;
                                studyPane.openSavedNote(studyToast.toastNoteId, studyToast.toastCourseId, studyToast.toastExternalPath);
                            }
                        }
                    }
                    Text {
                        visible: studyToast.toastExternalPath.length > 0
                        text: qsTr("Open .md File")
                        color: win.inkSafe
                        font.family: win.uiFont
                        font.pixelSize: 11
                        TapHandler { onTapped: backend.openLocalPath(studyToast.toastExternalPath) }
                    }
                }
            }
        }

        AlarmModal {
            anchors.fill: parent
        }

        // Welcome Back Quick Launch Modal
        Popup {
            id: welcomeModal
            visible: win.welcomeVisible
            parent: Overlay.overlay
            modal: true
            focus: true
            anchors.centerIn: parent
            width: 380
            padding: 24
            enter: Transition {}
            exit: Transition {}
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: win.welcomeVisible = false
            Overlay.modal: Rectangle { color: "#A8000000" }

            background: Rectangle {
                color: win.bgCard
                border.color: win.ruleStrong
                border.width: 1
                radius: 12
            }

            ColumnLayout {
                width: parent.width
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#60A5FA" }
                            GradientStop { position: 1.0; color: "#2563EB" }
                        }
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: "qrc:/sapphire.png"
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "×"
                        color: win.inkMuted
                        font.pixelSize: 16
                        TapHandler { onTapped: win.welcomeVisible = false }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: qsTr("Welcome back")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        text: backend.nextClassSummary + (backend.nextClassCountdown ? " · " + backend.nextClassCountdown : "")
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { label: qsTr("Open ") + (backend.semesterName || qsTr("Workspace")), key: "Enter", act: "open" },
                            { label: qsTr("Sync SICSR timetable"), key: "S", act: "sync" },
                            { label: qsTr("Import .ics calendar"), key: "I", act: "ics" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 38
                            radius: 8
                            color: wRowHover.hovered ? win.bgHover : "transparent"
                            HoverHandler { id: wRowHover }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                }
                                Text {
                                    text: modelData.key
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 11
                                }
                            }
                            TapHandler {
                                onTapped: {
                                    win.welcomeVisible = false;
                                    if (modelData.act === "sync") backend.syncSicsrTimetable();
                                    else if (modelData.act === "ics") backend.pickAndImportIcs();
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Item { Layout.fillWidth: true }
                    AccentButton {
                        text: qsTr("Open")
                        implicitHeight: 34
                        onClicked: win.welcomeVisible = false
                    }
                }
            }
        }

        // Clean Quit Confirmation Modal
        Popup {
            visible: win.quitConfirmVisible
            parent: Overlay.overlay
            modal: true
            focus: true
            anchors.centerIn: parent
            width: 380
            padding: 24
            enter: Transition {}
            exit: Transition {}
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: win.quitConfirmVisible = false
            Overlay.modal: Rectangle { color: "#A8000000" }

            background: Rectangle {
                color: win.bgCard
                border.color: win.ruleStrong
                border.width: 1
                radius: 12
            }

            ColumnLayout {
                width: parent.width
                spacing: 14
                Text {
                    text: qsTr("Quit Sapphire?")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 13
                    text: backend.focusRunning
                          ? qsTr("A focus session is still running. Quit anyway?")
                          : qsTr("You have unsaved draft changes. Quit anyway?")
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    BrutalButton { text: qsTr("Keep Open"); onClicked: win.quitConfirmVisible = false }
                    AccentButton { text: qsTr("Quit"); onClicked: Qt.quit() }
                }
            }
        }
    }
}
