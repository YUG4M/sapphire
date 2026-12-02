import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property bool moodleBrowserActive: false
    property bool moodleBrowserVisible: false
    property bool openAttendanceWhenLoaded: false
    property string pendingMoodleUrl: ""
    property string moodleUrlDraft: backend.moodleUrl || ""
    property string feedUrlDraft: backend.moodleFeedUrl || ""
    property string portalSetupMessage: ""

    function connectionState(key) {
        var states = backend.connectionStates || {};
        return states[key] || {};
    }

    function connectionSummary(key) {
        var info = connectionState(key);
        var parts = [];
        if (info.state)
            parts.push(String(info.state));
        if (info.lastSuccess)
            parts.push(qsTr("Last success: %1").arg(String(info.lastSuccess)));
        else
            parts.push(qsTr("No successful sync yet"));
        if (info.itemCount !== undefined && info.itemCount >= 0)
            parts.push(qsTr("%1 items").arg(info.itemCount));
        if (info.message)
            parts.push(String(info.message));
        return parts.join(" · ");
    }

    function syncLabel(key) {
        if (key === "classroom") return qsTr("Sync Classroom");
        if (key === "calendar") return qsTr("Sync Calendar");
        if (key === "drive") return qsTr("Sync Drive");
        if (key === "gmail") return qsTr("Sync Gmail");
        return qsTr("Official sync");
    }

    function syncConfigured(key) {
        if (key === "moodle") return backend.moodleTokenConfigured;
        if (key === "classroom" || key === "calendar" || key === "drive" || key === "gmail")
            return backend.googleConnected;
        return true;
    }

    function connectHint(key) {
        if (syncConfigured(key)) return "";
        return qsTr("Connect in Settings to enable API sync.");
    }

    function saveAndOpenMoodle() {
        var candidate = String(moodleUrlDraft || "").trim();
        if (candidate.indexOf("://") < 0)
            candidate = "https://" + candidate;
        if (!/^https:\/\/[^\s/?#]+(?:[/?#]|$)/i.test(candidate) || candidate.indexOf("@") !== -1) {
            portalSetupMessage = qsTr("Enter a valid HTTPS Moodle site URL.");
            return;
        }
        backend.moodleUrl = candidate;
        moodleUrlDraft = candidate;
        portalSetupMessage = "";
        root.openService("moodle", candidate);
    }

    function syncFeed() {
        var candidate = String(feedUrlDraft || "").trim();
        if (!/^https?:\/\/[^\s]+$/i.test(candidate)) {
            portalSetupMessage = qsTr("Paste the full Moodle calendar feed URL.");
            return;
        }
        backend.moodleFeedUrl = candidate;
        backend.syncMoodleFeed();
    }

    function openService(key, overrideUrl) {
        var target = overrideUrl && overrideUrl.length > 0 ? overrideUrl : (key === "moodle" ? (backend.moodleUrl || backend.moodleSiteUrl) : "");
        if (key === "moodle") {
            moodleBrowserVisible = true;
            moodleBrowserActive = true;
            openAttendanceWhenLoaded = false;
            pendingMoodleUrl = target;
            if (moodleLoader.item) {
                moodleLoader.item.openMoodle(target);
                pendingMoodleUrl = "";
            }
            return;
        }

        var serviceUrls = {
            gmail: backend.mailUrl,
            classroom: backend.classroomUrl,
            drive: backend.driveUrl,
            docs: backend.docsUrl,
            calendar: "https://calendar.google.com"
        };
        backend.openExternalUrl(target.length > 0 ? target : (serviceUrls[key] || ""));
    }

    // Kept for existing Main.qml callers. This opens the saved attendance page
    // in Moodle and previews its rows after that page finishes loading.
    function syncAttendanceFromMoodle() {
        moodleBrowserVisible = true;
        moodleBrowserActive = true;
        pendingMoodleUrl = "";
        openAttendanceWhenLoaded = true;
        if (moodleLoader.item) {
            moodleLoader.item.openAttendancePage();
            openAttendanceWhenLoaded = false;
        }
    }

    // Token/API sync remains an optional richer path.
    function syncMoodleOfficial() {
        backend.syncMoodleOfficial();
    }

    function returnToLinks() {
        moodleBrowserVisible = false;
        openAttendanceWhenLoaded = false;
        pendingMoodleUrl = "";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            BluOrb { orbSize: 30; mood: backend.googleConnected ? "happy" : "idle" }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text { text: qsTr("Portal"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                Text {
                    text: qsTr("Moodle opens here. Google services open in your browser.")
                    color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12
                    wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
            }
            BrutalButton {
                visible: !root.moodleBrowserVisible
                text: qsTr("Connect accounts")
                flat: true
                onClicked: { win.settingsSection = "auth"; win.portalsVisible = true; }
            }
            BrutalButton {
                visible: root.moodleBrowserVisible
                text: qsTr("← Links")
                flat: true
                onClicked: root.returnToLinks()
            }
        }

        ScrollView {
            id: serviceScroll
            visible: !root.moodleBrowserVisible
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            contentHeight: servicesGrid.implicitHeight
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

            GridLayout {
                id: servicesGrid
                objectName: "portalServicesGrid"
                width: serviceScroll.availableWidth
                columns: width >= 900 ? 2 : 1
                columnSpacing: 24
                rowSpacing: 24

                Rectangle {
                    visible: !root.moodleBrowserVisible && !backend.moodleUrl
                    Layout.fillWidth: true
                    Layout.columnSpan: servicesGrid.columns
                    implicitHeight: setupCard.implicitHeight + 32
                    radius: win.uiRadius
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        id: setupCard
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 6
                        Text { text: qsTr("Set up Moodle"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalField {
                                id: moodleUrlField
                                Layout.fillWidth: true
                                text: root.moodleUrlDraft
                                placeholderText: qsTr("https://moodle.yourcollege.edu")
                                onTextEdited: root.moodleUrlDraft = text
                                onAccepted: root.saveAndOpenMoodle()
                            }
                            AccentButton { text: qsTr("Save & Open"); onClicked: root.saveAndOpenMoodle() }
                        }
                        Text { visible: root.portalSetupMessage.length > 0; text: root.portalSetupMessage; color: win.inkDanger; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.columnSpan: servicesGrid.columns
                    implicitHeight: attendanceCard.implicitHeight + 24
                    radius: win.uiRadius
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        id: attendanceCard
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: qsTr("SICSR Moodle attendance"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                            BrutalButton { text: qsTr("Review SICSR attendance"); flat: true; onClicked: root.syncAttendanceFromMoodle() }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Browser-assisted import works without a token. Review and apply rows before attendance changes.")
                            color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap
                        }
                        Text { text: root.connectionSummary("attendance"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                }


                Repeater {
                    model: [
                        { title: qsTr("Moodle"), detail: qsTr("Open your college LMS inside Sapphire"), key: "moodle", url: backend.moodleUrl, sync: "moodle" },
                        { title: qsTr("Google Classroom"), detail: qsTr("Classes and coursework"), key: "classroom", url: backend.classroomUrl, sync: "classroom" },
                        { title: qsTr("Google Calendar"), detail: qsTr("Your college schedule"), key: "calendar", url: "https://calendar.google.com", sync: "calendar" },
                        { title: qsTr("Google Drive"), detail: qsTr("Course files and papers"), key: "drive", url: backend.driveUrl, sync: "drive" },
                        { title: qsTr("Gmail"), detail: qsTr("Course and college mail"), key: "gmail", url: backend.mailUrl, sync: "gmail" },
                        { title: qsTr("Google Docs"), detail: qsTr("Notes and shared documents"), key: "docs", url: backend.docsUrl, sync: "" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        objectName: "portalServiceCard"
                        Layout.alignment: Qt.AlignTop
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: (servicesGrid.width - (servicesGrid.columns - 1) * servicesGrid.columnSpacing) / servicesGrid.columns
                        implicitHeight: serviceCard.implicitHeight + 48
                        radius: win.uiRadius
                        color: cardHover.hovered ? win.bgCardHover : win.bgCard
                        border.width: 1
                        border.color: win.ruleColor
                        ColumnLayout {
                            id: serviceCard
                            objectName: "portalServiceContent"
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 16
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text { text: modelData.title; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 14; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                Text { text: modelData.detail; color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            ColumnLayout {
                                visible: modelData.sync !== ""
                                Layout.fillWidth: true
                                spacing: 6
                                Text { visible: modelData.sync !== ""; text: root.connectionSummary(modelData.key); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                Text { visible: text.length > 0; text: root.connectHint(modelData.key); color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 8
                                BrutalButton {
                                    text: modelData.key === "moodle" ? qsTr("Open") : qsTr("Open in browser")
                                    flat: false
                                    enabled: modelData.key === "moodle" || modelData.url.length > 0
                                    onClicked: root.openService(modelData.key)
                                }
                                BrutalButton {
                                    visible: modelData.sync !== ""
                                    text: root.syncLabel(modelData.key)
                                    flat: false
                                    enabled: !backend.busy && root.syncConfigured(modelData.key)
                                    onClicked: {
                                        if (modelData.sync === "moodle") root.syncMoodleOfficial();
                                        else if (modelData.sync === "classroom") backend.syncGoogleClassroom();
                                        else if (modelData.sync === "calendar") backend.syncGoogleCalendar();
                                        else if (modelData.sync === "drive") backend.syncGoogleDrive();
                                        else if (modelData.sync === "gmail") backend.syncGmail();
                                    }
                                }
                            }
                        }
                        HoverHandler { id: cardHover }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: feedCard.implicitHeight + 24
                    radius: win.uiRadius
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        id: feedCard
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6
                        Text { text: qsTr("Moodle calendar feed · calendar events only"); Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                        BrutalField { Layout.fillWidth: true; text: root.feedUrlDraft; placeholderText: qsTr("Paste Moodle .ics feed URL"); onTextEdited: root.feedUrlDraft = text }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            BrutalButton { text: qsTr("Sync feed"); flat: true; enabled: !backend.busy && root.feedUrlDraft.length > 0; onClicked: root.syncFeed() }
                            BrutalButton { text: qsTr("Import .ics"); flat: true; onClicked: backend.pickAndImportIcs() }
                        }
                        Text { text: root.connectionSummary("feed"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        Text { visible: root.portalSetupMessage.length > 0; text: root.portalSetupMessage; color: win.inkDanger; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                }


                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: helpCard.implicitHeight + 24
                    radius: win.uiRadius
                    color: win.bgElevated
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        id: helpCard
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 4
                        Text { text: qsTr("Use the route your college allows"); Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("No Moodle token? Sign in in the embedded browser and import attendance manually. iCal and .ics imports only add calendar events.")
                            color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap
                        }
                    }
                }

                Rectangle {
                    visible: !root.moodleBrowserVisible
                    Layout.fillWidth: true
                    Layout.columnSpan: servicesGrid.columns
                    implicitHeight: feedbackCard.implicitHeight + 32
                    radius: win.uiRadius
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        id: feedbackCard
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 10
                        Text { text: qsTr("Sync status"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
                        Text {
                            Layout.fillWidth: true
                            text: backend.errorMessage.length > 0 ? backend.errorMessage
                                  : (backend.statusMessage.length > 0 ? backend.statusMessage : qsTr("Connect accounts in Settings to enable optional API sync."))
                            color: backend.errorMessage.length > 0 ? win.inkDanger : win.inkMuted
                            font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }

        Loader {
            id: moodleLoader
            visible: root.moodleBrowserVisible
            active: root.moodleBrowserActive
            Layout.fillWidth: true
            Layout.fillHeight: true
            source: "MoodleBrowser.qml"
            onLoaded: {
                if (root.openAttendanceWhenLoaded) {
                    item.openAttendancePage();
                    root.openAttendanceWhenLoaded = false;
                } else if (root.pendingMoodleUrl.length > 0 || backend.moodleUrl.length > 0) {
                    item.openMoodle(root.pendingMoodleUrl || backend.moodleUrl);
                    root.pendingMoodleUrl = "";
                }
            }
        }

    }
}
