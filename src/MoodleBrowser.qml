import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine

Item {
    id: root
    objectName: "moodleBrowser"
    anchors.fill: parent

    property string localStatus: ""
    property bool attendanceImportPending: false
    property bool clearingSession: false
    property bool confirmClearSession: false
    property bool showAttendancePreview: backend.attendancePreview.length > 0
    readonly property bool hasPage: webView.url.toString().length > 0 && webView.url.toString() !== "about:blank"

    function originOf(value) {
        var candidate = String(value || "").trim();
        if (candidate.length > 0 && candidate.indexOf("://") < 0)
            candidate = "https://" + candidate;
        var match = candidate.match(/^(https?):\/\/([^/?#]+)/i);
        if (!match)
            return "";
        var scheme = match[1].toLowerCase();
        var authority = match[2].split("@").pop().toLowerCase();
        if (scheme === "https" && authority.endsWith(":443"))
            authority = authority.slice(0, -4);
        if (scheme === "http" && authority.endsWith(":80"))
            authority = authority.slice(0, -3);
        return scheme + "://" + authority;
    }

    function configuredMoodleOrigin() {
        var configured = backend.moodleUrl || backend.moodleSiteUrl;
        return originOf(configured);
    }

    function isConfiguredMoodlePage() {
        var allowed = configuredMoodleOrigin();
        var current = originOf(webView.url.toString());
        return allowed.length > 0 && current.length > 0 && current === allowed;
    }

    function openMoodle(url) {
        var target = String(url || "").trim();
        localStatus = "";
        attendanceImportPending = false;
        showAttendancePreview = false;
        if (target.length === 0) {
            localStatus = qsTr("Set your Moodle URL in Settings → Portals, then open Moodle here.");
            return;
        }
        if (originOf(target).length === 0) {
            target = "https://" + target;
        }
        webView.url = target;
    }

    function openAttendancePage() {
        const saved = backend.moodleAttendanceUrl;
        attendanceImportPending = true;
        showAttendancePreview = false;
        if (webView.url.toString() === saved && !webView.loading) {
            importAttendanceFromCurrentPage();
        } else {
            webView.url = saved;
        }
    }

    function previewCurrentAttendancePage() {
        attendanceImportPending = false;
        if (!hasPage || webView.loading) {
            localStatus = qsTr("Wait for Moodle to finish loading before previewing attendance.");
            return;
        }
        importAttendanceFromCurrentPage();
    }

    function importAttendanceFromCurrentPage() {
        attendanceImportPending = false;
        if (!backend.isAttendanceReportUrl(webView.url.toString())) {
            localStatus = qsTr("Finish signing in, then open the SICSR attendance report to preview rows.");
            return;
        }
        var script = String(backend.attendanceExtractionScript || "");
        if (script.length === 0) {
            localStatus = qsTr("The attendance extractor is unavailable in this build.");
            return;
        }
        var sourceUrl = webView.url.toString();
        localStatus = qsTr("Reading the attendance table for review…");
        webView.runJavaScript(script, function(result) {
            if (sourceUrl !== webView.url.toString()) {
                root.localStatus = qsTr("The Moodle page changed before the preview finished. Try again.");
                return;
            }
            if (!result) {
                root.localStatus = qsTr("No attendance table was found. Open the attendance report and preview again.");
                return;
            }
            var accepted = backend.previewMoodleAttendanceJson(String(result), sourceUrl);
            if (!accepted) {
                root.localStatus = backend.attendanceImportStatus || qsTr("No attendance rows could be read from this page.");
                return;
            }
            root.localStatus = "";
            root.showAttendancePreview = backend.attendancePreview.length > 0;
        });
    }

    function attendanceTargets() {
        var targets = [
            { value: "", label: qsTr("Choose course") },
            { value: "__new__", label: qsTr("Create new course") }
        ];
        var courses = backend.courses || [];
        for (var i = 0; i < courses.length; i++) {
            targets.push({ value: courses[i].id, label: courses[i].code + " · " + courses[i].name });
        }
        return targets;
    }

    function targetIndex(targetId) {
        if (!targetId)
            return 0;
        if (targetId === "__new__")
            return 1;
        var courses = backend.courses || [];
        for (var i = 0; i < courses.length; i++) {
            if (courses[i].id === targetId)
                return i + 2;
        }
        return 0;
    }

    function previousText(previous) {
        if (!previous)
            return qsTr("No matching local attendance");
        if (typeof previous === "string")
            return previous;
        var parts = [];
        if (previous.code)
            parts.push(previous.code);
        if (previous.attended !== undefined && previous.total !== undefined)
            parts.push(previous.attended + "/" + previous.total);
        if (previous.percent !== undefined)
            parts.push(Number(previous.percent).toFixed(1) + "%");
        return parts.length ? parts.join(" · ") : qsTr("No matching local attendance");
    }

    function clearSession() {
        root.confirmClearSession = false;
        root.clearingSession = true;
        webView.stop();
        popupView.stop();
        webView.url = "about:blank";
        popupView.url = "about:blank";
        clearSessionTimer.start();
    }

    WebEngineProfile {
        id: persistentProfile
        storageName: "sapphire"
        persistentStoragePath: backend.webEngineProfilePath
        cachePath: backend.webEngineProfilePath + "/cache"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
    }

    Timer {
        id: clearSessionTimer
        interval: 350
        repeat: false
        onTriggered: {
            backend.clearMoodleSession(persistentProfile);
            root.clearingSession = false;
            root.confirmClearSession = false;
            root.localStatus = qsTr("Session cookie deletion requested. Reopen Moodle to check sign-in; your saved coursework is unchanged.");
            root.showAttendancePreview = false;
            backend.discardAttendancePreview();
            webView.url = "about:blank";
            popupView.url = "about:blank";
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            BrutalButton { text: "←"; flat: true; enabled: webView.canGoBack; onClicked: webView.goBack() }
            BrutalButton { text: "→"; flat: true; enabled: webView.canGoForward; onClicked: webView.goForward() }
            BrutalButton { text: qsTr("Reload"); flat: true; enabled: root.hasPage; onClicked: webView.reload() }
            BrutalField {
                id: addressField
                Layout.fillWidth: true
                text: root.hasPage ? webView.url.toString() : ""
                placeholderText: qsTr("Moodle site URL")
                onAccepted: root.openMoodle(text)
            }
            BrutalButton { text: qsTr("Go"); flat: true; onClicked: root.openMoodle(addressField.text) }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            BrutalButton {
                text: qsTr("Open SICSR attendance report")
                enabled: backend.moodleAttendanceUrl.length > 0
                flat: true
                onClicked: root.openAttendancePage()
            }
            AccentButton {
                text: qsTr("Preview attendance")
                enabled: backend.isAttendanceReportUrl(webView.url.toString()) && !webView.loading
                onClicked: root.previewCurrentAttendancePage()
            }
            BrutalButton {
                text: qsTr("Official sync")
                visible: backend.moodleTokenConfigured
                flat: true
                enabled: !backend.busy
                onClicked: backend.syncMoodleOfficial()
            }
            BrutalButton {
                text: root.clearingSession ? qsTr("Clearing…") : qsTr("Sign out (clear cookies)")
                flat: true
                enabled: !root.clearingSession && !root.confirmClearSession
                onClicked: {
                    root.confirmClearSession = true;
                    root.localStatus = qsTr("Confirm sign-out to clear Moodle cookies and cached web data for Sapphire.");
                }
            }
            BrutalButton {
                visible: root.confirmClearSession
                text: qsTr("Confirm sign out")
                active: true
                activeBorderColor: win.inkWarn
                onClicked: root.clearSession()
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.localStatus.length > 0 || backend.attendanceImportStatus.length > 0
            text: root.localStatus.length > 0 ? root.localStatus : backend.attendanceImportStatus
            color: win.inkMuted
            font.family: win.uiFont
            font.pixelSize: 11
            wrapMode: Text.WordWrap
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.showAttendancePreview ? 1 : 0

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                WebEngineView {
                    id: webView
                    objectName: "moodleWebView"
                    anchors.fill: parent
                    profile: persistentProfile
                    visible: root.hasPage
                    settings.javascriptEnabled: true
                    settings.localStorageEnabled: true
                    settings.javascriptCanOpenWindows: true

                    onUrlChanged: addressField.text = url.toString()
                    onLoadingChanged: function(loadRequest) {
                        if (loadRequest.status === WebEngineView.LoadSucceededStatus && root.attendanceImportPending)
                            root.importAttendanceFromCurrentPage();
                        else if (loadRequest.status === WebEngineView.LoadFailedStatus && root.attendanceImportPending) {
                            root.attendanceImportPending = false;
                            root.localStatus = qsTr("Moodle attendance page failed to load: %1").arg(loadRequest.errorString);
                        }
                    }
                    onNewWindowRequested: function(request) {
                        request.openIn(popupView);
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    visible: !root.hasPage
                    radius: win.uiRadius
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, 520)
                        spacing: 10
                        Text { text: qsTr("Moodle in Sapphire"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 18; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: root.localStatus.length > 0 ? root.localStatus : qsTr("Set a Moodle URL in Settings → Portals, or enter your college Moodle address above. Sign in normally; Sapphire keeps this session in its Moodle profile.")
                            color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap
                        }
                        BrutalButton { text: qsTr("Open Settings"); flat: true; onClicked: { win.settingsSection = "portals"; win.portalsVisible = true; } }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 20
                    visible: popupView.url.toString() !== "about:blank"
                    z: 10
                    color: win.bgBase
                    border.width: 1
                    border.color: win.activeAccent
                    radius: win.uiRadius
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            anchors.margins: 10
                            Text { text: qsTr("Moodle sign-in window"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                            BrutalButton { text: qsTr("Close"); flat: true; onClicked: { popupView.stop(); popupView.url = "about:blank"; } }
                        }
                        WebEngineView {
                            id: popupView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            profile: persistentProfile
                            settings.javascriptEnabled: true
                            settings.localStorageEnabled: true
                            settings.javascriptCanOpenWindows: true
                            onWindowCloseRequested: { stop(); url = "about:blank"; }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: win.uiRadius
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: qsTr("Attendance preview"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
                        BrutalButton { text: qsTr("Back to Moodle"); flat: true; onClicked: root.showAttendancePreview = false }
                        BrutalButton { text: qsTr("Cancel"); flat: true; onClicked: { backend.discardAttendancePreview(); root.showAttendancePreview = false; } }
                        AccentButton { text: qsTr("Apply selected"); enabled: !backend.busy && backend.attendancePreview.length > 0; onClicked: { if (backend.applyAttendancePreview()) root.showAttendancePreview = false; } }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: backend.attendancePreviewSource
                        color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 10; elide: Text.ElideMiddle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Review each row. Choose a matching course, create a new one, or uncheck it. No attendance changes until you apply.")
                        color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11; wrapMode: Text.WordWrap
                    }
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        model: backend.attendancePreview
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            height: 112
                            radius: 8
                            color: win.bgElevated
                            border.width: 1
                            border.color: win.ruleColor
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 10
                                CheckBox {
                                    checked: modelData.selected
                                    onToggled: backend.setAttendancePreviewSelected(index, checked)
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Text { text: modelData.courseName; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.measure === "points"
                                              ? qsTr("Points: %1 / %2 · %3%").arg(modelData.pointsEarned).arg(modelData.pointsPossible).arg(Number(modelData.percent).toFixed(1))
                                              : (modelData.attended !== undefined && modelData.total > 0
                                                 ? qsTr("Attendance: %1 / %2 · %3%").arg(modelData.attended).arg(modelData.total).arg(Number(modelData.percent).toFixed(1))
                                                 : qsTr("Attendance: %1%").arg(Number(modelData.percent).toFixed(1)))
                                        color: win.inkSecondary; font.family: win.uiFont; font.pixelSize: 11
                                    }
                                    Text { text: qsTr("Current: %1").arg(root.previousText(modelData.previous)); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 10; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                                ComboBox {
                    property int previewRowIndex: index
                                    Layout.preferredWidth: 230
                                    enabled: modelData.selected
                                    model: root.attendanceTargets()
                                    textRole: "label"
                                    valueRole: "value"
                                    currentIndex: root.targetIndex(modelData.targetCourseId)
                    onActivated: backend.setAttendancePreviewTarget(previewRowIndex, currentValue)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: backend
        function onAttendancePreviewChanged() {
            root.showAttendancePreview = backend.attendancePreview.length > 0;
        }
    }
}
