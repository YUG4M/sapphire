import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Window

ApplicationWindow {
    id: win
    width: backend.windowPreset === "compact" ? Math.min(1024, Math.round(Screen.desktopAvailableWidth * 0.84))
         : (backend.windowPreset === "wide" ? Math.min(1300, Math.round(Screen.desktopAvailableWidth * 0.90))
         : Math.min(1140, Math.round(Screen.desktopAvailableWidth * 0.86)))
    height: backend.windowPreset === "compact" ? Math.min(620, Math.round(Screen.desktopAvailableHeight * 0.84))
          : (backend.windowPreset === "wide" ? Math.min(740, Math.round(Screen.desktopAvailableHeight * 0.88))
          : Math.min(670, Math.round(Screen.desktopAvailableHeight * 0.84)))
    minimumWidth: 480
    minimumHeight: 340
    visible: true
    title: "Sapphire"
    color: bgBase

    Material.theme: Material.Dark
    Material.accent: activeAccent
    Material.roundedScale: Material.NotRounded

    // Pure Black Monochrome + Optional Omarchy Desktop Accent
    readonly property string uiFont: Qt.fontFamilies().indexOf("Noto Sans") !== -1
                                     ? "Noto Sans"
                                     : (Qt.fontFamilies().indexOf("Liberation Sans") !== -1 ? "Liberation Sans" : "sans-serif")
    readonly property string monoFont: Qt.fontFamilies().indexOf("JetBrainsMono Nerd Font") !== -1
                                       ? "JetBrainsMono Nerd Font"
                                       : (Qt.fontFamilies().indexOf("JetBrains Mono") !== -1 ? "JetBrains Mono" : "monospace")

    readonly property color bgVoid: "#000000"
    readonly property color bgBase: "#050506"
    readonly property color bgElevated: "#0C0C0E"
    readonly property color bgCard: "#0C0C0E"
    readonly property color bgHover: "#151519"
    readonly property color bgCardHover: "#151519"
    readonly property color ruleColor: "#262630"
    readonly property color ruleStrong: "#3A3A46"
    readonly property color inkPrimary: "#F5F5F7"
    readonly property color inkSecondary: "#BCBCC8"
    readonly property color inkMuted: "#92929F"
    readonly property color inkSafe: "#4ADE80"
    readonly property color inkWarn: "#FBBF24"
    readonly property color inkDanger: "#F87171"
    readonly property color activeAccent: backend.monochromeMode ? "#F5F5F7" : theme.accent
    readonly property color activeAccentFg: backend.monochromeMode ? "#000000" : (theme.accentForeground === "black" ? "#000000" : "#FFFFFF")

    readonly property bool compactWindow: width < 920 || height < 560
    readonly property int uiRadius: 8
    readonly property int uiPad: compactWindow ? 12 : (backend.uiDensity === "compact" ? 14 : (backend.uiDensity === "spacious" ? 22 : 18))
    readonly property int uiRowH: backend.uiDensity === "compact" ? 50 : (backend.uiDensity === "spacious" ? 64 : 56)

    property int currentTab: 0
    property bool helpVisible: false
    property bool portalsVisible: false
    property bool quitConfirmVisible: false
    property string selectedCourseId: backend.courses.length > 0 ? backend.courses[0].id : ""
    property bool noteDirty: false

    readonly property var navItems: [
        { idx: 0, key: "gist", label: qsTr("Gist") },
        { idx: 1, key: "timetable", label: qsTr("Timetable") },
        { idx: 2, key: "courses", label: qsTr("Courses") },
        { idx: 3, key: "study", label: qsTr("Study") },
        { idx: 4, key: "portal", label: qsTr("Portal") },
        { idx: 6, key: "blu", label: qsTr("Blu AI") }
    ]

    function currentTabTitle() {
        if (currentTab === 5) return qsTr("Profile");
        for (var i = 0; i < navItems.length; i++) {
            if (navItems[i].idx === currentTab) return navItems[i].label;
        }
        return "Sapphire";
    }

    readonly property bool textInputFocused: activeFocusItem !== null && (
        activeFocusItem.toString().indexOf("TextField") !== -1 ||
        activeFocusItem.toString().indexOf("TextArea") !== -1 ||
        activeFocusItem.toString().indexOf("TextInput") !== -1 ||
        activeFocusItem.toString().indexOf("TextEdit") !== -1
    )
    readonly property bool modalOpen: helpVisible || portalsVisible || quitConfirmVisible || actionModal.visible || commandPalette.visible || bluDrawer.visible || backend.hasActiveAlarm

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
        function onDataChanged() {
            win.ensureSelectedCourse();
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
    }

    // Application-wide keyboard shortcuts
    Shortcut { sequence: "1"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 0 }
    Shortcut { sequence: "2"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 1 }
    Shortcut { sequence: "3"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 2 }
    Shortcut { sequence: "4"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 3 }
    Shortcut { sequence: "5"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 4 }
    Shortcut { sequence: "6"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 5 }
    Shortcut { sequence: "7"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.currentTab = 6 }
    Shortcut { sequence: "B"; enabled: !win.textInputFocused && !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: bluDrawer.visible ? bluDrawer.close() : bluDrawer.open() }
    Shortcut { sequence: "Ctrl+K"; enabled: !backend.hasActiveAlarm; context: Qt.ApplicationShortcut; onActivated: commandPalette.visible ? commandPalette.close() : commandPalette.open() }
    Shortcut { sequence: "Space"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: { if (win.currentTab === 3 && studyPane.studioMode === "flashcards") studyPane.cardFlipped = !studyPane.cardFlipped; else backend.primaryAction(); } }
    Shortcut { sequence: "N"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openQuickAdd() }
    Shortcut { sequence: "M"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openPortalService("moodle") }
    Shortcut { sequence: "E"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.openPortalService("gmail") }
    Shortcut { sequence: "F"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: backend.startPauseFocus() }
    Shortcut { sequence: "P"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.portalsVisible = true }
    Shortcut { sequence: "W"; enabled: !win.textInputFocused && !win.modalOpen && win.currentTab === 1; context: Qt.ApplicationShortcut; onActivated: timetablePane.showWeekend = !timetablePane.showWeekend }
    Shortcut { sequence: "J"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.stepSelection(1) }
    Shortcut { sequence: "K"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: win.stepSelection(-1) }
    Shortcut { sequence: "/"; enabled: !win.textInputFocused && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: { win.currentTab = 3; studyPane.focusSearch(); } }
    Shortcut { sequence: "?"; enabled: !win.textInputFocused; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Q"; enabled: !win.textInputFocused; context: Qt.ApplicationShortcut; onActivated: win.requestQuit() }
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: win.requestQuit() }
    Shortcut { sequence: "Ctrl+S"; enabled: win.currentTab === 3 && !win.modalOpen; context: Qt.ApplicationShortcut; onActivated: studyPane.saveCurrentNote() }
    Shortcut { sequences: [StandardKey.Undo]; context: Qt.ApplicationShortcut; onActivated: backend.undo() }
    Shortcut { sequences: [StandardKey.Redo]; context: Qt.ApplicationShortcut; onActivated: backend.redo() }
    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        onActivated: {
            if (win.quitConfirmVisible) win.quitConfirmVisible = false;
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

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // =================================================================
            // SLIM MONOCHROME LEFT SIDEBAR
            // =================================================================
            Rectangle {
                Layout.preferredWidth: (backend.compactSidebar || win.compactWindow) ? 166 : 190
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
                    anchors.margins: 12
                    spacing: 3

                    // Brand Header (compact 16px sapphire gem + wordmark)
                    Item {
                        Layout.fillWidth: true
                        height: 40
                        RowLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            spacing: 9
                            Image {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                Layout.maximumWidth: 16
                                Layout.maximumHeight: 16
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: "qrc:/sapphire.png"
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                            }
                            Text {
                                text: "Sapphire"
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 15
                                font.weight: Font.Bold
                            }
                        }
                    }

                    Item { height: 4 }

                    // Primary Navigation (6 crisp destinations)
                    Repeater {
                        model: win.navItems
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: win.currentTab === modelData.idx
                            Layout.fillWidth: true
                            height: 36
                            radius: 8
                            color: active ? win.bgCard : (navHover.hovered ? "#111114" : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? win.ruleColor : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Rectangle {
                                visible: active
                                width: 3
                                height: 16
                                radius: 2
                                anchors.left: parent.left
                                anchors.leftMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: win.activeAccent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 10

                                NavIcon {
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    name: modelData.key
                                    iconColor: active ? win.activeAccent : (navHover.hovered ? win.inkPrimary : win.inkSecondary)
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: active ? win.inkPrimary : (navHover.hovered ? win.inkPrimary : win.inkSecondary)
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }
                            }

                            HoverHandler { id: navHover }
                            TapHandler { onTapped: win.currentTab = modelData.idx }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Live Focus Pill (only when running or paused mid-block)
                    Rectangle {
                        visible: backend.focusRunning || backend.focusSecondsLeft !== backend.focusDurationMinutes * 60
                        Layout.fillWidth: true
                        height: 34
                        radius: 8
                        color: win.bgCard
                        border.width: 1
                        border.color: backend.focusRunning ? win.inkSafe : win.ruleColor

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: backend.focusRunning ? win.inkSafe : win.inkMuted
                            }
                            Text {
                                text: {
                                    var m = Math.floor(backend.focusSecondsLeft / 60);
                                    var s = backend.focusSecondsLeft % 60;
                                    return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
                                }
                                color: backend.focusRunning ? win.inkSafe : win.inkPrimary
                                font.family: win.monoFont
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: backend.focusRunning ? qsTr("Focus") : qsTr("Paused")
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 12
                            }
                        }
                        TapHandler { onTapped: backend.startPauseFocus() }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: win.ruleColor
                    }

                    // Student Profile Trigger Card (streamlined footer)
                    Rectangle {
                        readonly property bool profActive: win.currentTab === 5
                        Layout.fillWidth: true
                        height: 36
                        radius: 8
                        color: profActive ? win.bgCard : (profHover.hovered ? "#111114" : "transparent")
                        border.width: profActive ? 1 : 0
                        border.color: profActive ? win.ruleColor : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10
                            NavIcon {
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                name: "profile"
                                iconColor: parent.parent.profActive ? win.activeAccent : win.inkMuted
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: (backend.studentProfile && backend.studentProfile.name && String(backend.studentProfile.name).length > 0)
                                      ? String(backend.studentProfile.name)
                                      : qsTr("Profile")
                                color: parent.parent.profActive ? win.inkPrimary : win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: parent.parent.profActive ? Font.DemiBold : Font.Medium
                            }
                        }
                        HoverHandler { id: profHover }
                        TapHandler { onTapped: win.currentTab = 5 }
                    }

                    BrutalButton {
                        Layout.fillWidth: true
                        flat: true
                        implicitHeight: 34
                        text: qsTr("Settings")
                        onClicked: win.portalsVisible = true
                    }
                }
            }

            // =================================================================
            // RIGHT MAIN CANVAS
            // =================================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Slim Top Header (48px)
                Rectangle {
                    Layout.fillWidth: true
                    height: 48
                    color: win.bgBase
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: win.uiPad + 2
                        anchors.rightMargin: win.uiPad + 2
                        spacing: 10

                        Text {
                            text: win.currentTabTitle()
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 17
                            font.weight: Font.Bold
                        }

                        Item { Layout.fillWidth: true }

                        // Interactive Blu Mascot Pill
                        Rectangle {
                            Layout.preferredWidth: bluPillRow.implicitWidth + 28
                            Layout.minimumWidth: bluPillRow.implicitWidth + 28
                            height: 30
                            radius: 15
                            color: bluPillHover.hovered ? win.bgCardHover : win.bgCard
                            border.width: 1
                            border.color: backend.bluBusy ? "#38BDF8" : win.ruleStrong
                            Behavior on color { ColorAnimation { duration: 110 } }

                            RowLayout {
                                id: bluPillRow
                                anchors.centerIn: parent
                                spacing: 7
                                BluOrb { orbSize: 18; mood: backend.bluStatusMood }
                                Text {
                                    text: backend.bluBusy ? qsTr("Thinking...") : qsTr("Blu")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                                Text {
                                    visible: backend.showShortcutHints
                                    text: "B"
                                    color: win.inkSecondary
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                            HoverHandler { id: bluPillHover }
                            TapHandler { onTapped: bluDrawer.open() }
                        }

                        // Compact Search / Jump Pill
                        Rectangle {
                            width: win.compactWindow ? 136 : 186
                            height: 30
                            radius: 15
                            color: searchHover.hovered ? win.bgCardHover : win.bgCard
                            border.width: 1
                            border.color: win.ruleColor
                            Behavior on color { ColorAnimation { duration: 110 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 11
                                spacing: 7
                                NavIcon {
                                    Layout.preferredWidth: 12
                                    Layout.preferredHeight: 12
                                    name: "search"
                                    iconColor: win.inkMuted
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("Search")
                                    color: win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                }
                                Text {
                                    visible: backend.showShortcutHints && !win.compactWindow
                                    text: "Ctrl+K"
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                            }
                            HoverHandler { id: searchHover }
                            TapHandler { onTapped: commandPalette.open() }
                        }

                        AccentButton {
                            implicitHeight: 30
                            text: qsTr("+ New")
                            onClicked: win.openQuickAdd()
                        }
                    }
                }

                // Main Content Stack
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    StackLayout {
                        anchors.fill: parent
                        currentIndex: win.currentTab

                        TodayPane {
                            onOpenAddTask: actionModal.openFor("task", win.selectedCourseId)
                            onOpenAddCourse: actionModal.openFor("course", "")
                            onOpenCourseDetails: function(courseId) {
                                win.selectedCourseId = courseId;
                                win.currentTab = 2;
                            }
                            onOpenPortalUrl: function(url, serviceKey) {
                                win.openPortalService(serviceKey || "moodle", url);
                            }
                            onOpenSettings: win.portalsVisible = true
                            onOpenAnalytics: {
                                win.currentTab = 3;
                                studyPane.studioMode = "analytics";
                            }
                            onOpenBlu: bluDrawer.open()
                            onSyncMoodleAttendance: {
                                win.currentTab = 4;
                                portalPane.syncAttendanceFromMoodle();
                            }
                        }

                        TimetablePane {
                            id: timetablePane
                            onOpenAddSlot: actionModal.openFor("slot", win.selectedCourseId)
                            onOpenPortals: win.portalsVisible = true
                            onOpenCourseDetails: function(courseId) {
                                win.selectedCourseId = courseId;
                                win.currentTab = 2;
                            }
                        }

                        CoursesPane {
                            selectedCourseId: win.selectedCourseId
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

                        StudyStudioPane {
                            id: studyPane
                            selectedCourseId: win.selectedCourseId
                            onDirtyChanged: function(dirty) { win.noteDirty = dirty; }
                        }

                        PortalPane {
                            id: portalPane
                        }

                        ProfilePane {
                            onOpenSettings: win.portalsVisible = true
                            onOpenCourseDetails: function(courseId) {
                                win.selectedCourseId = courseId;
                                win.currentTab = 2;
                            }
                        }

                        BluPane {
                            onSyncMoodleAttendance: {
                                win.currentTab = 4;
                                portalPane.syncAttendanceFromMoodle();
                            }
                            onOpenCourseDetails: function(courseId) {
                                win.selectedCourseId = courseId;
                                win.currentTab = 2;
                            }
                            onOpenSettings: win.portalsVisible = true
                        }
                    }

                    // Floating Feedback Toast (only visible when there is a status/error/AI activity!)
                    Rectangle {
                        visible: backend.errorMessage.length > 0 || backend.statusMessage.length > 0 || backend.aiBusy || backend.bluBusy
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 18
                        width: Math.min(460, parent.width - 36)
                        height: 40
                        radius: 8
                        color: win.bgCard
                        border.width: 1
                        border.color: backend.errorMessage.length > 0 ? win.inkDanger : win.ruleStrong
                        z: 30

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10
                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: backend.errorMessage.length > 0 ? win.inkDanger
                                     : (backend.bluBusy ? "#38BDF8" : (backend.aiBusy ? win.inkSafe : win.activeAccent))
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font.family: win.uiFont
                                font.pixelSize: 12
                                color: backend.errorMessage.length > 0 ? win.inkDanger : win.inkPrimary
                                text: backend.errorMessage.length > 0 ? backend.errorMessage
                                    : (backend.bluBusy ? qsTr("Blu is analyzing your courses...")
                                    : (backend.aiBusy ? qsTr("Summarizing emails with AI...") : backend.statusMessage))
                            }
                            Text {
                                visible: !backend.aiBusy && !backend.bluBusy
                                text: "×"
                                color: win.inkSecondary
                                font.pixelSize: 15
                                TapHandler { onTapped: backend.clearFeedback() }
                            }
                        }
                    }
                }
            }
        }

        BluDrawer {
            id: bluDrawer
            onOpenFullBluTab: win.currentTab = 6
            onSyncMoodleAttendance: {
                win.currentTab = 4;
                portalPane.syncAttendanceFromMoodle();
            }
        }

        ActionModal {
            id: actionModal
            anchors.centerIn: parent
        }

        PortalSettingsModal {
            id: portalsModal
            visible: win.portalsVisible
            anchors.centerIn: parent
            onRequestClose: win.portalsVisible = false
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
            }
            onNavigatePortal: function(key) { win.openPortalService(key); }
            onOpenPdf: function(path, title, cid) {
                win.currentTab = 3;
                studyPane.openPdf(path, title, cid);
            }
            onOpenSettings: win.portalsVisible = true
            onOpenQuickAdd: function(mode) { actionModal.openFor(mode, win.selectedCourseId); }
            onOpenBluDrawer: bluDrawer.open()
            onSyncAttendance: {
                win.currentTab = 4;
                portalPane.syncAttendanceFromMoodle();
            }
        }

        AlarmModal {
            anchors.fill: parent
        }

        // Clean Quit Confirmation Modal
        Popup {
            visible: win.quitConfirmVisible
            parent: Overlay.overlay
            modal: true
            focus: true
            anchors.centerIn: parent
            width: 390
            padding: 24
            enter: Transition {}
            exit: Transition {}
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: win.quitConfirmVisible = false

            background: Rectangle {
                color: win.bgCard
                border.color: win.ruleStrong
                border.width: 1
                radius: 10
            }

            ColumnLayout {
                width: parent.width
                spacing: 14
                Text {
                    text: qsTr("Quit Sapphire?")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 16
                    font.weight: Font.Bold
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
