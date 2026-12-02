import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: modal
    parent: Overlay.overlay
    modal: true
    focus: true
    width: Math.min(840, parent ? parent.width - 28 : 820)
    height: Math.min(580, parent ? parent.height - 28 : 560)
    padding: 0
    enter: Transition {}
    exit: Transition {}
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle { color: "#A8000000" }

    signal requestClose()
    signal requestShowWelcome()
    onClosed: requestClose()

    property string activeSection: "general" // "general" | "profile" | "goals" | "sicsr" | "portals" | "auth" | "ai" | "alarms"
    property bool showApiKey: false
    property bool confirmClear: false
    property string draftWindowPreset: "balanced"
    property string draftUiDensity: "balanced"
    property string draftSicsrSyncRange: "latest"
    property string draftAiProvider: "gemini"
    property string draftBluPersonality: "humble_sassy"
    property string draftAiSummaryStyle: "action"
    property int draftDefaultSnooze: 5

    function loadFromBackend() {
        confirmClear = false;
        draftWindowPreset = backend.windowPreset;
        draftUiDensity = backend.uiDensity;
        draftSicsrSyncRange = backend.sicsrSyncRange;
        draftAiProvider = backend.aiProvider;
        draftBluPersonality = backend.bluPersonality;
        draftAiSummaryStyle = backend.aiSummaryStyle;
        draftDefaultSnooze = backend.defaultSnoozeMinutes;

        semField.text = backend.semesterName;
        moodleField.text = backend.moodleUrl;
        feedField.text = backend.moodleFeedUrl;
        mailField.text = backend.mailUrl;
        classroomField.text = backend.classroomUrl;
        driveField.text = backend.driveUrl;
        docsField.text = backend.docsUrl;

        monoSwitch.checked = backend.monochromeMode;
        compactSideSwitch.checked = backend.compactSidebar;
        shortcutHintsSwitch.checked = backend.showShortcutHints;
        clock24Switch.checked = backend.use24HourClock;
        cavemanSwitch.checked = backend.bluCavemanMode;
        context7Switch.checked = backend.bluContext7Enabled;
        autoGuideSwitch.checked = backend.bluAutoGuideToStudy;
        notifySwitch.checked = backend.notificationsEnabled;
        alarmSoundSwitch.checked = backend.alarmSoundEnabled;
        alarmTakeoverSwitch.checked = backend.alarmTakeoverEnabled;
        quietSwitch.checked = backend.quietHoursEnabled;

        minAttSlider.value = backend.defaultMinAttendance;
        warnMarginSlider.value = backend.attendanceWarnMargin;
        goalSlider.value = backend.dailyStudyGoalMinutes;
        focusSlider.value = backend.defaultFocusMinutes;
        breakSlider.value = backend.focusBreakMinutes;
        tempSlider.value = backend.aiTemperature;
        pdfPagesSlider.value = backend.bluMaxPdfPages;
        leadSlider.value = backend.notifyLeadMinutes;
        chimeLoopSlider.value = backend.alarmLoopMs / 1000.0;
        alarmVolSlider.value = backend.alarmVolumePercent;

        goalReminderField.text = backend.goalReminderTime;
        quietStartField.text = backend.quietHoursStart;
        quietEndField.text = backend.quietHoursEnd;

        aiKeyField.text = backend.aiApiKey;
        aiModelField.text = backend.aiModel;
        aiEndpointField.text = backend.aiEndpoint;

        if (backend.sicsrAvailableBatches.length === 0)
            backend.fetchSicsrBatches();

        var sp = backend.studentProfile || {};
        profName.text = sp.name || "";
        profRoll.text = sp.rollNo || "";
        profEmail.text = sp.email || "";
        profPhone.text = sp.phone || "";
        profBio.text = sp.bio || "";
        profCollege.text = sp.collegeName || "";
        profProgram.text = sp.program || "";
        profBatch.text = sp.batch || "";
        profCampus.text = sp.campus || "";
        profYear.text = sp.academicYear || "";
        profMentor.text = sp.mentor || "";

        moodleSiteField.text = backend.moodleSiteUrl || "";
        moodleTokenField.text = backend.moodleToken || "";
        googleClientIdField.text = backend.googleClientId || "";
        googleClientSecretField.text = backend.googleClientSecret || "";
    }

    onOpened: loadFromBackend()
    onVisibleChanged: if (visible) loadFromBackend()

    function filteredBatches() {
        var q = batchSearch.text.trim().toLowerCase();
        var out = [];
        for (var i = 0; i < backend.sicsrAvailableBatches.length; i++) {
            var b = backend.sicsrAvailableBatches[i];
            if (q.length === 0 || b.label.toLowerCase().indexOf(q) !== -1 || b.code.toLowerCase().indexOf(q) !== -1)
                out.push(b);
        }
        return out;
    }

    function isBatchSelected(code) {
        for (var i = 0; i < backend.sicsrBatches.length; i++) {
            if (backend.sicsrBatches[i] === code)
                return true;
        }
        return false;
    }

    function saveAllSettings() {
        backend.semesterName = semField.text;
        backend.moodleUrl = moodleField.text;
        backend.moodleFeedUrl = feedField.text;
        backend.mailUrl = mailField.text;
        backend.classroomUrl = classroomField.text;
        backend.driveUrl = driveField.text;
        backend.docsUrl = docsField.text;

        backend.monochromeMode = monoSwitch.checked;
        backend.compactSidebar = compactSideSwitch.checked;
        backend.showShortcutHints = shortcutHintsSwitch.checked;
        backend.use24HourClock = clock24Switch.checked;
        backend.bluCavemanMode = cavemanSwitch.checked;
        backend.bluContext7Enabled = context7Switch.checked;
        backend.bluAutoGuideToStudy = autoGuideSwitch.checked;
        backend.notificationsEnabled = notifySwitch.checked;
        backend.alarmSoundEnabled = alarmSoundSwitch.checked;
        backend.alarmTakeoverEnabled = alarmTakeoverSwitch.checked;
        backend.quietHoursEnabled = quietSwitch.checked;

        backend.defaultMinAttendance = Math.round(minAttSlider.value);
        backend.attendanceWarnMargin = Math.round(warnMarginSlider.value);
        backend.dailyStudyGoalMinutes = Math.round(goalSlider.value);
        backend.defaultFocusMinutes = Math.round(focusSlider.value);
        backend.focusBreakMinutes = Math.round(breakSlider.value);
        backend.aiTemperature = Math.round(tempSlider.value * 10) / 10;
        backend.bluMaxPdfPages = Math.round(pdfPagesSlider.value);
        backend.notifyLeadMinutes = Math.round(leadSlider.value);
        backend.alarmLoopMs = Math.round(chimeLoopSlider.value * 1000);
        backend.alarmVolumePercent = Math.round(alarmVolSlider.value);

        backend.goalReminderTime = goalReminderField.text;
        backend.quietHoursStart = quietStartField.text;
        backend.quietHoursEnd = quietEndField.text;

        backend.aiApiKey = aiKeyField.text;
        backend.aiModel = aiModelField.text;
        backend.aiEndpoint = aiEndpointField.text;

        backend.windowPreset = draftWindowPreset;
        backend.uiDensity = draftUiDensity;
        backend.sicsrSyncRange = draftSicsrSyncRange;
        backend.aiProvider = draftAiProvider;
        backend.bluPersonality = draftBluPersonality;
        backend.aiSummaryStyle = draftAiSummaryStyle;
        backend.defaultSnoozeMinutes = draftDefaultSnooze;

        backend.updateStudentProfile({
            name: profName.text,
            rollNo: profRoll.text,
            email: profEmail.text,
            phone: profPhone.text,
            bio: profBio.text,
            collegeName: profCollege.text,
            program: profProgram.text,
            batch: profBatch.text,
            campus: profCampus.text,
            academicYear: profYear.text,
            mentor: profMentor.text
        });

        backend.moodleSiteUrl = moodleSiteField.text;
        backend.moodleToken = moodleTokenField.text;
        backend.googleClientId = googleClientIdField.text;
        backend.googleClientSecret = googleClientSecretField.text;
    }

    function secretsSaved() {
        return aiKeyField.text.trim() === backend.aiApiKey
            && moodleTokenField.text.trim() === backend.moodleToken
            && googleClientSecretField.text.trim() === backend.googleClientSecret;
    }

    background: Rectangle {
        color: win.bgCard
        border.color: win.ruleStrong
        border.width: 1
        radius: 12
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Title Strip (48px)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            implicitHeight: 48
            color: win.bgVoid
            radius: 10
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 10; color: win.bgVoid }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                Text {
                    text: qsTr("Settings")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                BrutalButton {
                    text: "×"
                    flat: true
                    implicitWidth: 28
                    implicitHeight: 28
                    leftPadding: 0
                    rightPadding: 0
                    onClicked: modal.requestClose()
                }
            }
        }

        // Main Split: Left Scrollable Categories | Right Scrollable Form
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Rectangle {
                Layout.preferredWidth: win.compactWindow ? 166 : 196
                Layout.fillHeight: true
                color: win.bgVoid
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: win.ruleColor }

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentWidth: availableWidth
                    clip: true

                    ColumnLayout {
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: [
                                { id: "general", label: qsTr("Appearance & Window") },
                                { id: "profile", label: qsTr("Student Profile") },
                                { id: "goals", label: qsTr("Attendance & Goals") },
                                { id: "sicsr", label: qsTr("Campus Sync (optional)") },
                                { id: "portals", label: qsTr("Links & Feeds") },
                                { id: "auth", label: qsTr("Advanced connections") },
                                { id: "ai", label: qsTr("Blu AI & Mail Gist") },
                                { id: "alarms", label: qsTr("Alarms & Takeover") }
                            ]
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: modal.activeSection === modelData.id
                                Layout.fillWidth: true
                                height: 36

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 8
                                    color: active ? win.bgCardHover : (catHover.hovered ? win.bgCard : "transparent")
                                }
                                Rectangle {
                                    visible: active
                                    width: 3
                                    height: 16
                                    radius: 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 4
                                    color: win.activeAccent
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    color: active ? win.inkPrimary : win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    font.weight: active ? Font.DemiBold : Font.Normal
                                }
                                HoverHandler { id: catHover }
                                TapHandler { onTapped: modal.activeSection = modelData.id }
                            }
                        }
                    }
                }
            }

            // Right Form Area (scrollable cleanly so bottom Save bar never disappears)
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                ColumnLayout {
                    width: parent.width
                    spacing: 0

                    // 1. APPEARANCE & WINDOW
                    ColumnLayout {
                        visible: modal.activeSection === "general"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 14

                        Text { text: qsTr("Appearance & Window"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }

                        BrutalSwitch {
                            id: monoSwitch
                            Layout.fillWidth: true
                            label: qsTr("Monochrome Mode (Default)")
                            hint: qsTr("Pure black & bone white palette; turn off to match your Omarchy desktop theme accent.")
                        }

                        BrutalSwitch {
                            id: compactSideSwitch
                            Layout.fillWidth: true
                            label: qsTr("Compact Sidebar")
                            hint: qsTr("Narrower navigation rail for split windows or smaller screens.")
                        }

                        BrutalSwitch {
                            id: shortcutHintsSwitch
                            Layout.fillWidth: true
                            label: qsTr("Show Shortcut Key Hints")
                            hint: qsTr("Display B / Ctrl+K badges inside top header pills.")
                        }

                        BrutalSwitch {
                            id: clock24Switch
                            Layout.fillWidth: true
                            label: qsTr("24-Hour Time Format")
                            hint: qsTr("Display slots and alarms as 14:30 instead of 2:30 PM.")
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Window Size Preset"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                spacing: 8
                                Repeater {
                                    model: [
                                        { id: "compact", label: qsTr("Compact (1024×620)") },
                                        { id: "balanced", label: qsTr("Laptop (1140×670)") },
                                        { id: "wide", label: qsTr("Wide (1300×740)") }
                                    ]
                                    delegate: BrutalButton {
                                        required property var modelData
                                        text: modelData.label
                                        active: modal.draftWindowPreset === modelData.id
                                        onClicked: modal.draftWindowPreset = modelData.id
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Layout Density"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                spacing: 8
                                Repeater {
                                    model: [
                                        { id: "compact", label: qsTr("Compact") },
                                        { id: "balanced", label: qsTr("Balanced") },
                                        { id: "spacious", label: qsTr("Spacious") }
                                    ]
                                    delegate: BrutalButton {
                                        required property var modelData
                                        text: modelData.label
                                        active: modal.draftUiDensity === modelData.id
                                        onClicked: modal.draftUiDensity = modelData.id
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Semester Label"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            BrutalField { id: semField; Layout.fillWidth: true; placeholderText: qsTr("Semester · Your College") }
                        }
                    }

                    // PROFILE
                    ColumnLayout {
                        visible: modal.activeSection === "profile"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: qsTr("Student Profile"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            BrutalButton { text: qsTr("Export .md"); flat: true; onClicked: backend.exportProfileSummary() }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalField { id: profName; Layout.fillWidth: true; placeholderText: qsTr("Full Name") }
                            BrutalField { id: profRoll; Layout.preferredWidth: 160; placeholderText: qsTr("PRN / Roll No.") }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalField { id: profEmail; Layout.fillWidth: true; placeholderText: qsTr("College Email") }
                            BrutalField { id: profPhone; Layout.preferredWidth: 160; placeholderText: qsTr("Phone (optional)") }
                        }
                        BrutalField { id: profBio; Layout.fillWidth: true; placeholderText: qsTr("Academic Goal / Target GPA") }
                        BrutalField { id: profCollege; Layout.fillWidth: true; placeholderText: qsTr("Institution") }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalField { id: profProgram; Layout.fillWidth: true; placeholderText: qsTr("Program") }
                            BrutalField { id: profBatch; Layout.preferredWidth: 180; placeholderText: qsTr("Batch / Division") }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalField { id: profCampus; Layout.fillWidth: true; placeholderText: qsTr("Campus / City") }
                            BrutalField { id: profYear; Layout.preferredWidth: 160; placeholderText: qsTr("Academic Year") }
                        }
                        BrutalField { id: profMentor; Layout.fillWidth: true; placeholderText: qsTr("Faculty Mentor") }
                    }

                    // AUTH
                    ColumnLayout {
                        visible: modal.activeSection === "auth"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 14

                        Text { text: qsTr("Advanced connections"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Optional advanced connections. Moodle attendance works through Portal without a token. Google services open in your browser; API sync needs a configured OAuth client. Credentials require an available OS keyring.")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }

                        Text { text: backend.buildVersion; color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 10 }
                        Text { text: qsTr("Moodle"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold }
                        BrutalField { id: moodleSiteField; Layout.fillWidth: true; placeholderText: qsTr("Moodle site URL (https://lms.example.edu)") }
                        BrutalField { id: moodleTokenField; Layout.fillWidth: true; placeholderText: qsTr("Webservice token"); echoMode: TextInput.Password }
                        Text {
                            text: backend.moodleAuthStatus
                            color: backend.moodleTokenConfigured ? win.inkSafe : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 11
                        }
                        BrutalButton {
                            text: qsTr("Test Moodle Token")
                            flat: true
                            onClicked: {
                                modal.saveAllSettings();
                                if (moodleTokenField.text.trim() === backend.moodleToken)
                                    backend.testMoodleToken();
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                        Text { text: qsTr("Google OAuth (Desktop)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold }
                        BrutalField { id: googleClientIdField; Layout.fillWidth: true; placeholderText: qsTr("OAuth client ID") }
                        BrutalField { id: googleClientSecretField; Layout.fillWidth: true; placeholderText: qsTr("OAuth client secret"); echoMode: TextInput.Password }
                        Text {
                            text: backend.googleAuthStatus
                            color: backend.googleConnected ? win.inkSafe : win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 11
                        }
                        RowLayout {
                            spacing: 8
                            AccentButton {
                                text: qsTr("Connect Google")
                                onClicked: {
                                    modal.saveAllSettings();
                                    if (googleClientSecretField.text.trim() === backend.googleClientSecret)
                                        backend.startGoogleOAuth();
                                }
                            }
                            BrutalButton {
                                text: qsTr("Disconnect")
                                flat: true
                                enabled: backend.googleConnected
                                onClicked: backend.disconnectGoogle()
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Scopes: Classroom, Calendar, Drive, Gmail. Drop client ID/secret here, then Connect opens your browser.")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 11
                        }
                    }

                    // 2. ATTENDANCE & STUDY GOALS
                    ColumnLayout {
                        visible: modal.activeSection === "goals"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 16

                        Text { text: qsTr("Attendance & Study Goals"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }

                        BrutalSlider {
                            id: minAttSlider
                            Layout.fillWidth: true
                            label: qsTr("Default Minimum Attendance Rule")
                            from: 50
                            to: 95
                            stepSize: 5
                            suffix: "%"
                        }

                        BrutalSlider {
                            id: warnMarginSlider
                            Layout.fillWidth: true
                            label: qsTr("Caution Warning Buffer Above Minimum")
                            from: 0
                            to: 15
                            stepSize: 1
                            suffix: "%"
                        }

                        BrutalSlider {
                            id: goalSlider
                            Layout.fillWidth: true
                            label: qsTr("Daily Study Goal")
                            from: 15
                            to: 360
                            stepSize: 15
                            suffix: " min"
                        }

                        BrutalSlider {
                            id: focusSlider
                            Layout.fillWidth: true
                            label: qsTr("Default Focus Block Length")
                            from: 10
                            to: 90
                            stepSize: 5
                            suffix: " min"
                        }

                        BrutalSlider {
                            id: breakSlider
                            Layout.fillWidth: true
                            label: qsTr("Short Break Duration")
                            from: 5
                            to: 30
                            stepSize: 5
                            suffix: " min"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Daily Goal Check-In Alarm (HH:MM)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            BrutalField { id: goalReminderField; Layout.preferredWidth: 140; placeholderText: "20:00" }
                        }
                    }

                    // 3. OPTIONAL SICSR CAMPUS ADAPTER
                    ColumnLayout {
                        visible: modal.activeSection === "sicsr"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: qsTr("SICSR Timetable (Optional)"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            BrutalButton { text: backend.busy ? qsTr("Loading...") : qsTr("Refresh Batches"); enabled: !backend.busy; implicitHeight: 30; onClicked: backend.fetchSicsrBatches() }
                            AccentButton { text: qsTr("Sync Now"); enabled: !backend.busy && backend.sicsrBatches.length > 0; implicitHeight: 30; onClicked: backend.syncSicsrTimetable() }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Sync Window (Includes Exams Automatically)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            BrutalDropdown {
                                Layout.fillWidth: true
                                model: [
                                    { id: "latest", label: qsTr("Latest Active Week + Upcoming Exams") },
                                    { id: "semester", label: qsTr("Full Semester Window + All Exams") },
                                    { id: "week", label: qsTr("Current Calendar Week Only") }
                                ]
                                textRole: "label"
                                currentIndex: modal.draftSicsrSyncRange === "semester" ? 1 : (modal.draftSicsrSyncRange === "week" ? 2 : 0)
                                onActivated: function(idx) {
                                    modal.draftSicsrSyncRange = model[idx].id;
                                }
                            }
                        }

                        BrutalField {
                            id: batchSearch
                            Layout.fillWidth: true
                            placeholderText: qsTr("Filter batches (e.g. BCA (V), Div. A, EXAM)...")
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 150
                            color: win.bgCard
                            radius: 8
                            border.width: 1
                            border.color: win.ruleColor
                            ListView {
                                anchors.fill: parent
                                anchors.margins: 6
                                clip: true
                                model: modal.filteredBatches()
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool picked: modal.isBatchSelected(modelData.code)
                                    width: ListView.view.width
                                    height: 28
                                    radius: 6
                                    color: picked ? win.bgCardHover : "transparent"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Text { text: picked ? "✓" : "○"; color: picked ? win.inkSafe : win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; font.bold: true }
                                        Text { Layout.fillWidth: true; text: modelData.label; color: picked ? win.inkPrimary : win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; elide: Text.ElideRight }
                                    }
                                    TapHandler { onTapped: backend.toggleSicsrBatch(modelData.code) }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: qsTr("Moodle attendance is included in Sync Moodle when your site enables the Attendance web-service. Some colleges restrict access to this data.")
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Moodle calendar only · private iCal feed (.ics)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                BrutalField { id: feedField; Layout.fillWidth: true; placeholderText: qsTr("https://moodle.yourcollege.edu/calendar/export_execute.php?...") }
                                BrutalButton { text: qsTr("Sync Feed"); enabled: !backend.busy; onClicked: { backend.moodleFeedUrl = feedField.text; backend.syncMoodleFeed(); } }
                                BrutalButton { text: qsTr("Import .ics"); onClicked: backend.pickAndImportIcs() }
                            }
                        }
                    }

                    // 4. PORTALS & DATA
                    ColumnLayout {
                        visible: modal.activeSection === "portals"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 14

                        Text { text: qsTr("Portals & Data Management"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }

                        ColumnLayout { Layout.fillWidth: true; spacing: 5; Text { text: qsTr("Moodle URL"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 } BrutalField { id: moodleField; Layout.fillWidth: true } }
                        ColumnLayout { Layout.fillWidth: true; spacing: 5; Text { text: qsTr("Gmail URL"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 } BrutalField { id: mailField; Layout.fillWidth: true } }
                        ColumnLayout { Layout.fillWidth: true; spacing: 5; Text { text: qsTr("Classroom URL"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 } BrutalField { id: classroomField; Layout.fillWidth: true } }
                        ColumnLayout { Layout.fillWidth: true; spacing: 5; Text { text: qsTr("Drive URL"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 } BrutalField { id: driveField; Layout.fillWidth: true } }
                        ColumnLayout { Layout.fillWidth: true; spacing: 5; Text { text: qsTr("Docs URL"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 } BrutalField { id: docsField; Layout.fillWidth: true } }

                        Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                        Text { text: qsTr("Backup & Maintenance"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalButton { text: qsTr("Backup JSON"); onClicked: backend.pickAndExportData() }
                            BrutalButton { text: qsTr("Restore JSON"); onClicked: backend.pickAndImportData() }
                            BrutalButton { text: qsTr("Clear Mail Gist"); onClicked: backend.clearMailGist() }
                            BrutalButton {
                                text: modal.confirmClear ? qsTr("Click Again to Confirm") : qsTr("Reset All Data")
                                active: modal.confirmClear
                                activeBorderColor: win.inkDanger
                                activeTextColor: win.inkDanger
                                onClicked: {
                                    if (modal.confirmClear) {
                                        backend.clearAllData();
                                        modal.confirmClear = false;
                                    } else {
                                        modal.confirmClear = true;
                                    }
                                }
                            }
                        }
                    }

                    // 5. BLU AI & MAIL GIST
                    ColumnLayout {
                        visible: modal.activeSection === "ai"
                        Layout.fillWidth: true
                        Layout.margins: 22
                        Layout.bottomMargin: 28
                        spacing: 16

                        Text { text: qsTr("Blu AI & Mail Gist Configuration"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Provider"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                            BrutalDropdown {
                                Layout.fillWidth: true
                                model: [
                                    { id: "gemini", label: qsTr("Google Gemini API") },
                                    { id: "openai", label: qsTr("OpenAI-Compatible (OpenAI / Groq / OpenRouter / Ollama)") }
                                ]
                                textRole: "label"
                                currentIndex: modal.draftAiProvider === "openai" ? 1 : 0
                                onActivated: function(idx) { modal.draftAiProvider = model[idx].id; }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("API Key (or GEMINI_API_KEY / OPENAI_API_KEY env)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                BrutalField {
                                    id: aiKeyField
                                    Layout.fillWidth: true
                                    echoMode: modal.showApiKey ? TextInput.Normal : TextInput.Password
                                    placeholderText: qsTr("Paste API key...")
                                }
                                BrutalButton {
                                    text: modal.showApiKey ? qsTr("Hide") : qsTr("Show")
                                    onClicked: modal.showApiKey = !modal.showApiKey
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Model ID"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            BrutalField {
                                id: aiModelField
                                Layout.fillWidth: true
                                placeholderText: backend.aiProvider === "openai" ? "gpt-4o-mini" : "gemini-2.5-flash"
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: ["gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.0-flash", "gpt-4o-mini", "llama-3.3-70b-versatile"]
                                    delegate: BrutalButton {
                                        required property string modelData
                                        text: modelData
                                        implicitHeight: 24
                                        active: aiModelField.text.trim() === modelData
                                        onClicked: aiModelField.text = modelData
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { text: qsTr("Blu Teaching Style"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                                BrutalDropdown {
                                    Layout.fillWidth: true
                                    model: [
                                        { id: "humble_sassy", label: qsTr("Humble Sassy Coach") },
                                        { id: "coach", label: qsTr("Concise Coach") },
                                        { id: "socratic", label: qsTr("Socratic Teacher") },
                                        { id: "strict", label: qsTr("Strict Exam Tutor") }
                                    ]
                                    textRole: "label"
                                    currentIndex: {
                                        if (modal.draftBluPersonality === "coach") return 1;
                                        if (modal.draftBluPersonality === "socratic") return 2;
                                        if (modal.draftBluPersonality === "strict") return 3;
                                        return 0;
                                    }
                                    onActivated: function(idx) { modal.draftBluPersonality = model[idx].id; }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { text: qsTr("Mail Summary Style"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                                BrutalDropdown {
                                    Layout.fillWidth: true
                                    model: [
                                        { id: "terse", label: qsTr("Terse Bullets") },
                                        { id: "action", label: qsTr("Action + Dates") },
                                        { id: "detailed", label: qsTr("Detailed Brief") }
                                    ]
                                    textRole: "label"
                                    currentIndex: modal.draftAiSummaryStyle === "terse" ? 0 : (modal.draftAiSummaryStyle === "detailed" ? 2 : 1)
                                    onActivated: function(idx) { modal.draftAiSummaryStyle = model[idx].id; }
                                }
                            }
                        }

                        BrutalSlider {
                            id: tempSlider
                            Layout.fillWidth: true
                            label: qsTr("Blu Creativity (Temperature)")
                            from: 0.0
                            to: 0.9
                            stepSize: 0.1
                            suffix: ""
                        }

                        BrutalSwitch {
                            id: cavemanSwitch
                            Layout.fillWidth: true
                            label: qsTr("Caveman · concise replies")
                            hint: qsTr("Drops filler while keeping all attendance numbers, code, DevTools errors & steps exact.")
                        }

                        BrutalSwitch {
                            id: context7Switch
                            Layout.fillWidth: true
                            label: qsTr("Context7 Auto Docs")
                            ToolTip.text: qsTr("Sends a short technical question to Context7 when enabled.")
                            hint: qsTr("Fetches current docs when a supported library is named. DevTools guidance stays available either way.")
                        }

                        BrutalSwitch {
                            id: autoGuideSwitch
                            Layout.fillWidth: true
                            label: qsTr("Auto-Guide to Study Studio on Subject Help")
                            hint: qsTr("When you ask Blu for help in a subject, open a study draft for review before saving.")
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("External Study Guides Folder (.md)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text {
                                    Layout.fillWidth: true
                                    text: backend.bluStudyExportDir
                                    color: win.inkPrimary
                                    font.family: win.monoFont
                                    font.pixelSize: 11
                                    elide: Text.ElideMiddle
                                }
                                BrutalButton { text: qsTr("Choose"); implicitHeight: 28; onClicked: backend.pickBluStudyExportDir() }
                                BrutalButton { text: qsTr("Open"); flat: true; implicitHeight: 28; onClicked: backend.openLocalPath(backend.bluStudyExportDir) }
                            }
                        }

                        BrutalSlider {
                            id: pdfPagesSlider
                            Layout.fillWidth: true
                            label: qsTr("Max PDF Pages Read Per Document")
                            from: 2
                            to: 12
                            stepSize: 1
                            suffix: " pp"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Custom Endpoint (Optional)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            BrutalField {
                                id: aiEndpointField
                                Layout.fillWidth: true
                                placeholderText: qsTr("e.g. http://localhost:11434/v1/chat/completions")
                            }
                        }

                        RowLayout {
                            spacing: 8
                            Layout.bottomMargin: 16
                            BrutalButton {
                                text: backend.aiBusy ? qsTr("Testing...") : qsTr("Test Connection")
                                enabled: !backend.aiBusy
                                onClicked: {
                                    modal.saveAllSettings();
                                    backend.testAiConnection();
                                }
                            }
                            AccentButton {
                                text: qsTr("Run AI Gist Now")
                                enabled: !backend.aiBusy && backend.mailItems.length > 0
                                onClicked: {
                                    modal.saveAllSettings();
                                    backend.summarizeMailWithAi();
                                }
                            }
                            BrutalButton {
                                text: qsTr("Clear Blu Chat")
                                flat: true
                                onClicked: backend.clearBluChat()
                            }
                        }
                    }

                    // 6. ALARMS & TAKEOVER
                    ColumnLayout {
                        visible: modal.activeSection === "alarms"
                        Layout.fillWidth: true
                        Layout.margins: 20
                        spacing: 14

                        Text { text: qsTr("Alarms, Takeover & Quiet Hours"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold }

                        BrutalSwitch {
                            id: alarmTakeoverSwitch
                            Layout.fillWidth: true
                            label: qsTr("Hyprland Fullscreen Alarm Takeover")
                            hint: qsTr("Focus Sapphire across workspaces and expand fullscreen when an alarm fires.")
                        }

                        BrutalSwitch {
                            id: alarmSoundSwitch
                            Layout.fillWidth: true
                            label: qsTr("Looping Alarm Sound")
                            hint: qsTr("Repeats synthesized alarm tone until dismissed or snoozed.")
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Alarm Sound Profile"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                BrutalDropdown {
                                    id: soundProfileDrop
                                    Layout.fillWidth: true
                                    model: [
                                        { id: "chime", label: qsTr("Harmonic Chime (C5–C6 Bell)") },
                                        { id: "pulse", label: qsTr("Digital Pulse (Sharp Radar)") },
                                        { id: "beacon", label: qsTr("Deep Beacon (Sub-Bell)") },
                                        { id: "klaxon", label: qsTr("Exam Klaxon (High Alert)") },
                                        { id: "zen", label: qsTr("Zen Pentatonic (Soft Recall)") }
                                    ]
                                    textRole: "label"
                                    currentIndex: {
                                        var p = backend.alarmSoundProfile;
                                        if (p === "pulse") return 1;
                                        if (p === "beacon") return 2;
                                        if (p === "klaxon") return 3;
                                        if (p === "zen") return 4;
                                        return 0;
                                    }
                                    onActivated: function(idx) {
                                        backend.alarmSoundProfile = model[idx].id;
                                    }
                                }
                                BrutalButton {
                                    text: qsTr("Preview")
                                    onClicked: {
                                        backend.alarmVolumePercent = Math.round(alarmVolSlider.value);
                                        backend.previewAlarmSound(soundProfileDrop.model[soundProfileDrop.currentIndex].id);
                                    }
                                }
                            }
                        }

                        BrutalSlider {
                            id: alarmVolSlider
                            Layout.fillWidth: true
                            label: qsTr("Alarm Volume")
                            from: 20
                            to: 100
                            stepSize: 5
                            suffix: "%"
                        }

                        BrutalSlider {
                            id: chimeLoopSlider
                            Layout.fillWidth: true
                            label: qsTr("Repeat Interval")
                            from: 1.5
                            to: 6.0
                            stepSize: 0.5
                            suffix: "s"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Default Snooze Length (Spacebar)"); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12 }
                            RowLayout {
                                spacing: 8
                                Repeater {
                                    model: [5, 10, 15]
                                    delegate: BrutalButton {
                                        required property int modelData
                                        text: modelData + " min"
                                        active: modal.draftDefaultSnooze === modelData
                                        onClicked: modal.draftDefaultSnooze = modelData
                                    }
                                }
                            }
                        }

                        BrutalSwitch {
                            id: notifySwitch
                            Layout.fillWidth: true
                            label: qsTr("Desktop Class & Deadline Notifications")
                            hint: qsTr("Send alerts via notify-send before lectures and due times.")
                        }

                        BrutalSlider {
                            id: leadSlider
                            Layout.fillWidth: true
                            label: qsTr("Class Reminder Lead Time")
                            from: 1
                            to: 60
                            stepSize: 1
                            suffix: " min"
                        }

                        BrutalSwitch {
                            id: quietSwitch
                            Layout.fillWidth: true
                            label: qsTr("Quiet Hours (Mute Non-Alarm Pings)")
                            hint: qsTr("Suppresses class/deadline desktop pings during sleep; alarms still ring.")
                        }

                        RowLayout {
                            visible: quietSwitch.checked
                            spacing: 10
                            BrutalField { id: quietStartField; Layout.preferredWidth: 100; placeholderText: "23:00" }
                            Text { text: "→"; color: win.inkMuted; font.family: win.uiFont }
                            BrutalField { id: quietEndField; Layout.preferredWidth: 100; placeholderText: "07:00" }
                        }

                        RowLayout {
                            spacing: 8
                            Layout.bottomMargin: 16
                            BrutalButton { text: qsTr("Test Fullscreen Alarm"); onClicked: backend.triggerTestAlarm() }
                            BrutalButton { text: qsTr("Test Notification"); onClicked: backend.sendTestNotification() }
                        }
                    }
                    Item { Layout.fillWidth: true; implicitHeight: 16 }
                }
            }
        }

                        // Bottom Save Bar (Always Pinned Visible)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            implicitHeight: 56
            color: win.bgVoid
            radius: 10
            Rectangle { anchors.top: parent.top; width: parent.width; height: 10; color: win.bgVoid }
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: win.ruleStrong }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 18
                spacing: 10

                Text {
                    text: backend.errorMessage.length > 0 ? backend.errorMessage : backend.statusMessage
                    color: backend.errorMessage.length > 0 ? win.inkDanger : win.inkSecondary
                    font.family: win.uiFont
                    font.pixelSize: 12
                    opacity: 0.85
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                BrutalButton { text: qsTr("Show welcome"); flat: true; onClicked: modal.requestShowWelcome() }
                BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: modal.requestClose() }
                AccentButton {
                    text: qsTr("Done")
                    onClicked: {
                        modal.saveAllSettings();
                        if (modal.secretsSaved()) modal.requestClose();
                    }
                }
            }
        }
    }
}
