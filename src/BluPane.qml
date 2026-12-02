import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal syncMoodleAttendance()
    signal openCourseDetails(string courseId)
    signal openSettings()
    signal openStudyNote(string noteId, string courseId, string externalPath)
    signal closeRequested()

    property string selectedCourseId: ""
    property bool isCompanion: false
    property bool reviewingDrafts: false
    property string selectedDraftId: ""
    property bool draftFieldsLoading: false
    property bool draftEditsDirty: false

    function findDraft(id) {
        var drafts = backend.bluDrafts || [];
        for (var i = 0; i < drafts.length; i++)
            if (String(drafts[i].id) === String(id)) return drafts[i];
        return null;
    }

    function ensureDraftSelection() {
        var drafts = backend.bluDrafts || [];
        if (findDraft(root.selectedDraftId)) return;
        root.saveDraftEdits();
        root.selectedDraftId = drafts.length > 0 ? String(drafts[0].id) : "";
    }

    function saveDraftEdits() {
        if (!root.draftEditsDirty || !root.selectedDraftId) return;
        var id = root.selectedDraftId;
        var title = draftTitleField.text;
        var body = draftBodyField.text;
        root.draftEditsDirty = false;
        backend.updateBluDraft(id, title, body);
    }

    function selectDraft(id) {
        if (String(id) === root.selectedDraftId) return;
        root.saveDraftEdits();
        root.selectedDraftId = String(id);
    }

    onSelectedDraftIdChanged: {
        var draft = root.findDraft(root.selectedDraftId);
        root.draftFieldsLoading = true;
        draftTitleField.text = draft ? draft.title : "";
        draftBodyField.text = draft ? draft.body : "";
        root.draftEditsDirty = false;
        root.draftFieldsLoading = false;
    }

    onSelectedCourseIdChanged: {
        root.saveDraftEdits();
        Qt.callLater(root.ensureDraftSelection);
    }

    function courseLabel() {
        if (root.selectedCourseId.length === 0) return qsTr("all courses");
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            if (c.id === root.selectedCourseId) return c.code + " · " + c.name;
        }
        return qsTr("course scoped");
    }

    function courseChoices() {
        var out = [{ id: "", label: qsTr("All Courses") }];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            out.push({ id: c.id, label: c.code + " · " + c.name });
        }
        return out;
    }

    Connections {
        target: backend
        function onBluChanged() {
            root.ensureDraftSelection();
            studioChatList.positionViewAtEnd();
        }
    }

    Component.onCompleted: root.ensureDraftSelection()

    // Study workspace: course context stays beside the conversation on wide views.
    Item {
        anchors.fill: parent
        anchors.margins: win.uiPad

        ColumnLayout {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            width: parent.width
            spacing: 20

            // Top Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // Header orb — larger where eyes show; offline/online mood
                BluOrb {
                    orbSize: 32
                    mood: backend.bluBusy ? "thinking" : (backend.bluStatusMood.length > 0 ? backend.bluStatusMood : "idle")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 6
                    Text { text: qsTr("Blu AI"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: root.width < 780 ? 18 : 22; font.weight: Font.DemiBold }
                    Text { visible: root.width >= 780; text: qsTr("Your course teacher and schedule optimizer"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                    BluStatusBadge {
                        text: backend.bluConnectionStatus
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: Math.max(80, root.width - 2 * win.uiPad - 178)
                    }
                }

                Item { Layout.fillWidth: true }

                BrutalButton {
                    visible: backend.bluDrafts.length > 0
                    text: root.reviewingDrafts ? qsTr("Study context") : qsTr("Review drafts (%1)").arg(backend.bluDrafts.length)
                    active: root.reviewingDrafts
                    onClicked: {
                        if (root.reviewingDrafts) root.saveDraftEdits();
                        root.reviewingDrafts = !root.reviewingDrafts;
                        contextScroll.contentItem.contentY = 0;
                    }
                }

                BrutalButton {
                    text: root.isCompanion ? "›" : "×"
                    Accessible.name: root.isCompanion ? qsTr("Hide Blu panel") : qsTr("Back to Study Studio")
                    flat: true
                    implicitHeight: 28
                    onClicked: root.closeRequested()
                }
            }

            GridLayout {
                id: workspaceGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: width >= 780 ? 2 : 1
                columnSpacing: 18
                rowSpacing: 14

                ScrollView {
                    id: contextScroll
                    Layout.row: 0
                    Layout.column: 0
                    Layout.columnSpan: 1
                    Layout.preferredWidth: workspaceGrid.columns === 2 ? 330 : workspaceGrid.width
                    Layout.fillWidth: true
                    Layout.fillHeight: workspaceGrid.columns === 2
                    Layout.preferredHeight: workspaceGrid.columns === 1 ? (root.reviewingDrafts ? Math.max(180, Math.min(380, workspaceGrid.height * 0.65)) : Math.min(252, contextColumn.implicitHeight + 28)) : -1
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        width: contextScroll.availableWidth
                        spacing: 14

                    Rectangle {
                        Layout.fillWidth: true
                        visible: !root.reviewingDrafts || backend.bluDrafts.length === 0
                        implicitHeight: contextColumn.implicitHeight + 28
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: "#34495E"
                        ColumnLayout {
                            id: contextColumn
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8
                            Text { text: qsTr("STUDY CONTEXT"); color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 10; font.letterSpacing: 1 }
                            Text { text: root.courseLabel(); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 16; font.weight: Font.Medium; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            BrutalDropdown {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                font.pixelSize: 11
                                model: root.courseChoices()
                                textRole: "label"
                                currentIndex: Math.max(0, model.findIndex(function(course) { return course.id === root.selectedCourseId; }))
                                onActivated: function(idx) { win.selectedCourseId = model[idx].id; }
                            }
                            Text { text: qsTr("Your course materials, brief, and study plan stay here while you work with Blu."); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            GridLayout {
                                Layout.fillWidth: true
                                columns: width >= 380 ? 4 : 2
                                columnSpacing: 8
                                rowSpacing: 8
                                BrutalButton { Layout.fillWidth: true; Layout.minimumWidth: implicitWidth; Layout.preferredWidth: implicitWidth; implicitHeight: 36; topPadding: 8; bottomPadding: 8; leftPadding: 16; rightPadding: 16; text: qsTr("Caveman"); flat: true; active: backend.bluCavemanMode; activeTextColor: win.inkWarn; onClicked: backend.bluCavemanMode = !backend.bluCavemanMode }
                                BrutalButton { Layout.fillWidth: true; Layout.minimumWidth: implicitWidth; Layout.preferredWidth: implicitWidth; implicitHeight: 36; topPadding: 8; bottomPadding: 8; leftPadding: 16; rightPadding: 16; text: backend.bluBusy ? qsTr("Working...") : qsTr("Brief"); flat: true; enabled: !backend.bluBusy; onClicked: backend.summarizeCourseworkWithBlu(root.selectedCourseId) }
                                BrutalButton { Layout.fillWidth: true; Layout.minimumWidth: implicitWidth; Layout.preferredWidth: implicitWidth; implicitHeight: 36; topPadding: 8; bottomPadding: 8; leftPadding: 16; rightPadding: 16; text: backend.bluBusy ? qsTr("Optimizing...") : qsTr("Optimize"); flat: true; enabled: !backend.bluBusy; onClicked: backend.optimizeScheduleWithBlu() }
                                BrutalButton { visible: backend.bluMessages.length > 0; text: qsTr("Clear"); flat: true; onClicked: backend.clearBluChat() }
                            }
                        }
                    }

                    Rectangle {
                        visible: root.reviewingDrafts && backend.bluDrafts.length > 0
                        Layout.fillWidth: true
                        implicitHeight: draftsColumn.implicitHeight + 24
                        radius: 10
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor
                        clip: true

                        ColumnLayout {
                            id: draftsColumn
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: qsTr("STUDY DRAFTS"); color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 10; font.letterSpacing: 1 }
                                Item { Layout.fillWidth: true }
                                Text { text: qsTr("Review before saving"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 10 }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: backend.bluDrafts || []
                                    delegate: BrutalButton {
                                        required property var modelData
                                        text: String(modelData.title || qsTr("Untitled draft")).slice(0, 24)
                                        flat: true
                                        active: String(modelData.id) === root.selectedDraftId
                                        implicitHeight: 28
                                        implicitWidth: Math.min(170, Math.max(96, contentItem.implicitWidth + leftPadding + rightPadding))
                                        onClicked: root.selectDraft(modelData.id)
                                    }
                                }
                            }

                            Text {
                                visible: !!root.findDraft(root.selectedDraftId)
                                Layout.fillWidth: true
                                text: {
                                    var draft = root.findDraft(root.selectedDraftId);
                                    if (!draft) return "";
                                    var course = qsTr("General");
                                    for (var i = 0; i < backend.courses.length; i++)
                                        if (backend.courses[i].id === draft.courseId)
                                            course = backend.courses[i].code + " · " + backend.courses[i].name;
                                    return course + " · " + (draft.kind || qsTr("Study guide"))
                                         + (draft.wantsExternalFile ? qsTr(" · includes Markdown export") : "");
                                }
                                color: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                            }

                            TextField {
                                id: draftTitleField
                                Layout.fillWidth: true
                                visible: !!root.findDraft(root.selectedDraftId)
                                text: root.findDraft(root.selectedDraftId) ? root.findDraft(root.selectedDraftId).title : ""
                                color: win.inkPrimary
                                placeholderText: qsTr("Draft title")
                                placeholderTextColor: win.inkMuted
                                font.family: win.uiFont
                                font.pixelSize: 12
                                background: Rectangle { color: win.bgBase; radius: 6; border.color: win.ruleStrong }
                                onTextChanged: if (!root.draftFieldsLoading) root.draftEditsDirty = true
                            }

                            ScrollView {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 150
                                visible: !!root.findDraft(root.selectedDraftId)
                                contentWidth: availableWidth
                                clip: true
                                TextArea {
                                id: draftBodyField
                                topPadding: 12
                                bottomPadding: 12
                                text: root.findDraft(root.selectedDraftId) ? root.findDraft(root.selectedDraftId).body : ""
                                color: win.inkPrimary
                                placeholderText: qsTr("Review and edit the study draft…")
                                placeholderTextColor: win.inkMuted
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                font.family: win.uiFont
                                font.pixelSize: 12
                                background: Rectangle { color: win.bgBase; radius: 6; border.color: win.ruleStrong }
                                onTextChanged: if (!root.draftFieldsLoading) root.draftEditsDirty = true
                                }
                            }

                            Flow {
                                visible: !!root.findDraft(root.selectedDraftId)
                                Layout.fillWidth: true
                                spacing: 6
                                BrutalButton {
                                    text: root.draftEditsDirty ? qsTr("Save draft edits") : qsTr("Draft saved")
                                    flat: true
                                    enabled: root.draftEditsDirty
                                    onClicked: root.saveDraftEdits()
                                }
                                BrutalButton {
                                    text: qsTr("Apply to Study Studio")
                                    flat: true
                                    onClicked: {
                                        var draftId = root.selectedDraftId;
                                        root.saveDraftEdits();
                                        if (backend.applyBluDraft(draftId)) Qt.callLater(root.ensureDraftSelection);
                                    }
                                }
                                BrutalButton {
                                    text: qsTr("Discard")
                                    flat: true
                                    onClicked: {
                                        var draftId = root.selectedDraftId;
                                        root.draftEditsDirty = false;
                                        backend.discardBluDraft(draftId);
                                        root.ensureDraftSelection();
                                    }
                                }
                            }
                        }
                    }

                    // Brief and schedule expand within their own scrollable context pane.
                    Rectangle {
                visible: (!root.reviewingDrafts || backend.bluDrafts.length === 0) && (backend.bluSummary.length > 0 || backend.bluSchedulePlan.length > 0)
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 180
                radius: 10
                color: win.bgCard
                border.width: 1
                border.color: win.ruleColor
                clip: true

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 14
                    contentWidth: availableWidth
                    clip: true

                    ColumnLayout {
                        id: planBriefCol
                        width: parent.width
                        spacing: 12

                        ColumnLayout {
                            visible: backend.bluSummary.length > 0
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: qsTr("Coursework Brief"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11; font.weight: Font.Medium }
                            Text {
                                Layout.fillWidth: true
                                text: backend.bluSummary
                                textFormat: Text.MarkdownText
                                wrapMode: Text.WordWrap
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                lineHeight: 1.45
                            }
                        }

                        ColumnLayout {
                            visible: backend.bluSchedulePlan.length > 0
                            Layout.fillWidth: true
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: qsTr("Proposed Schedule"); color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 11; font.weight: Font.Medium }
                                Item { Layout.fillWidth: true }
                                BrutalButton { text: qsTr("Apply All"); flat: true; implicitHeight: 24; onClicked: backend.applyAllBluScheduleBlocks() }
                            }
                            Repeater {
                                model: backend.bluSchedulePlan
                                delegate: ColumnLayout {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Text { Layout.preferredWidth: 78; text: (modelData.dayLabel || qsTr("Today")) + " " + (modelData.startTime || ""); color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 10; elide: Text.ElideRight }
                                        Text { Layout.fillWidth: true; text: (modelData.courseCode || "STUDY") + " · " + (modelData.title || ""); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 11; elide: Text.ElideRight }
                                    }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        BrutalButton {
                                            visible: !modelData.applied
                                            text: qsTr("Start Focus")
                                            flat: true
                                            implicitHeight: 24
                                            onClicked: backend.startFocusForCourse(modelData.courseId || "", modelData.durationMin || 45, "")
                                        }
                                        BrutalButton {
                                            text: modelData.applied ? qsTr("Added ✓") : qsTr("Apply")
                                            enabled: !modelData.applied
                                            implicitHeight: 24
                                            onClicked: backend.applyBluScheduleBlock(index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                    }
                }
                    }

                ColumnLayout {
                    Layout.row: workspaceGrid.columns === 2 ? 0 : 1
                    Layout.column: workspaceGrid.columns === 2 ? 1 : 0
                    Layout.columnSpan: 1
                    Layout.preferredWidth: workspaceGrid.columns === 2 ? Math.max(420, workspaceGrid.width - 348) : workspaceGrid.width
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

            // Conversational Message Feed
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Greeting / Empty State
                RowLayout {
                    visible: backend.bluMessages.length === 0
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    width: parent.width
                    spacing: 14

                    BluOrb {
                        Layout.alignment: Qt.AlignTop
                        orbSize: 24
                        mood: backend.bluStatusMood
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            color: win.inkPrimary
                            font.family: win.uiFont
                            font.pixelSize: 14
                            lineHeight: 1.55
                            text: {
                                var name = (backend.studentProfile && backend.studentProfile.name)
                                           ? String(backend.studentProfile.name).split(" ")[0] : "";
                                var greet = name.length > 0 ? qsTr("Hey %1. ").arg(name) : qsTr("Hey. ");
                                return greet + backend.nextClassSummary + ". "
                                     + (backend.overallAttendance < 0 ? "" : qsTr("Recorded session attendance is %1%. ")
                                        .arg(Number(backend.overallAttendance).toLocaleString(Qt.locale(), 'f', 1)))
                                     + qsTr("%n pending deadlines.", "", backend.pendingTaskCount);
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 13
                            text: qsTr("Ask me to plan your week, analyze attendance margins, or quiz you from notes and PDFs.")
                        }
                    }
                }

                ListView {
                    id: studioChatList
                    anchors.fill: parent
                    visible: backend.bluMessages.length > 0
                    spacing: 16
                    clip: true
                    model: backend.bluMessages
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                    delegate: Item {
                        required property var modelData
                        readonly property bool isUser: modelData.role === "user"
                        width: ListView.view.width
                        implicitHeight: msgRow.implicitHeight + 12

                        RowLayout {
                            id: msgRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            spacing: 12

                            BluOrb {
                                visible: !isUser
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: 2
                                orbSize: 22
                                mood: backend.bluStatusMood
                            }

                            Rectangle {
                                visible: isUser
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: 2
                                width: 22
                                height: 22
                                radius: 11
                                color: win.bgCard
                                border.width: 1
                                border.color: win.ruleStrong
                                Text { anchors.centerIn: parent; text: "Y"; color: win.inkSecondary; font.pixelSize: 10; font.weight: Font.DemiBold }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.text || ""
                                    textFormat: isUser ? Text.PlainText : Text.MarkdownText
                                    wrapMode: Text.WordWrap
                                    color: modelData.isError ? win.inkDanger : (isUser ? win.inkPrimary : win.inkPrimary)
                                    font.family: win.uiFont
                                    font.pixelSize: modelData.isError ? 12 : 14
                                    lineHeight: 1.55
                                }
                                RowLayout {
                                    visible: !isUser && !modelData.isError && !modelData.isDraftNotice && (modelData.text || "").length > 0
                                    spacing: 14
                                    Text {
                                        visible: !!(modelData.noteId && modelData.noteId.length > 0)
                                        text: qsTr("Open in Study Studio ↗")
                                        color: win.activeAccent
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        TapHandler { onTapped: root.openStudyNote(modelData.noteId, modelData.courseId, modelData.externalPath || "") }
                                    }
                                    Text {
                                        visible: !!(modelData.externalPath && modelData.externalPath.length > 0)
                                        text: qsTr("Open .md File")
                                        color: win.inkSafe
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        TapHandler { onTapped: backend.openLocalPath(modelData.externalPath) }
                                    }
                                    Text {
                                        visible: !(modelData.noteId && modelData.noteId.length > 0)
                                        text: qsTr("Save as Note")
                                        color: saveNoteHover.hovered ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        HoverHandler { id: saveNoteHover }
                                        TapHandler {
                                            onTapped: {
                                                var messageCourseId = modelData.courseId;
                                                var nid = backend.saveBluResponseAsNote(messageCourseId, "", modelData.text);
                                                if (nid.length > 0) root.openStudyNote(nid, messageCourseId, "");
                                            }
                                        }
                                    }
                                    Text {
                                        visible: !(modelData.externalPath && modelData.externalPath.length > 0)
                                        text: qsTr("Save .md File")
                                        color: extFileHover.hovered ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        HoverHandler { id: extFileHover }
                                        TapHandler { onTapped: backend.exportStudyGuideFile(modelData.courseId, modelData.noteTitle || "", modelData.text, true) }
                                    }
                                    Text {
                                        text: qsTr("Extract Cards")
                                        color: extCardHover.hovered ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        HoverHandler { id: extCardHover }
                                        TapHandler { onTapped: backend.generateFlashcardsWithBlu(modelData.courseId, modelData.text) }
                                    }
                                }
                            }
                        }
                    }
                }

                DropArea {
                    id: studioDropArea
                    anchors.fill: parent
                    onDropped: function(drop) {
                        if (drop.hasUrls) {
                            for (var i = 0; i < drop.urls.length; i++)
                                backend.addBluAttachment(drop.urls[i].toString());
                        }
                    }
                }
            }

            // Staged Attachments Strip
            Flow {
                visible: backend.bluAttachments.length > 0
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: backend.bluAttachments
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        height: 26
                        width: attRow.implicitWidth + 14
                        radius: 6
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleStrong
                        RowLayout {
                            id: attRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text { text: modelData.name || ""; color: win.inkSecondary; font.family: win.monoFont; font.pixelSize: 11 }
                            Text { text: "×"; color: win.inkMuted; font.pixelSize: 12; TapHandler { onTapped: backend.removeBluAttachment(index) } }
                        }
                    }
                }
            }

            // Quick Suggestion Links (Above Input) — wrapped
            Flow {
                Layout.fillWidth: true
                spacing: 16

                Repeater {
                    model: [
                        qsTr("Make study notes for my weakest course"),
                        qsTr("Plan my week"),
                        qsTr("What can I skip?"),
                        qsTr("Quiz me from my notes")
                    ]
                    delegate: Text {
                        required property string modelData
                        text: modelData
                        color: sugHover.hovered ? win.inkPrimary : win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 12
                        HoverHandler { id: sugHover }
                        TapHandler { onTapped: if (!backend.bluBusy) backend.askBlu(modelData, root.selectedCourseId) }
                    }
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: qsTr("+ Attach file")
                    color: attHover.hovered ? win.inkPrimary : win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 12
                    HoverHandler { id: attHover }
                    TapHandler { onTapped: if (!backend.bluBusy) backend.pickBluAttachment() }
                }
            }

            Text {
                Layout.fillWidth: true
                text: qsTr("Cloud provider: %1 · question and attached files").arg(backend.aiProvider)
                color: win.inkMuted
                font.family: win.uiFont
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            // Bottom Input Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                BrutalField {
                    id: studioInput
                    Layout.fillWidth: true
                    implicitHeight: 40
                    fillColor: win.bgCard
                    placeholderText: qsTr("Ask Blu")
                    Accessible.description: qsTr("Sends your question and attached files to %1 when AI is configured.").arg(backend.aiProvider)
                    onAccepted: {
                        if ((text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy) {
                            backend.askBlu(text.trim(), root.selectedCourseId);
                            text = "";
                        }
                    }
                }
                BrutalButton {
                    text: backend.bluBusy ? qsTr("Thinking...") : qsTr("Send")
                    flat: true
                    enabled: (studioInput.text.trim().length > 0 || backend.bluAttachments.length > 0) && !backend.bluBusy
                    onClicked: {
                        backend.askBlu(studioInput.text.trim(), root.selectedCourseId);
                        studioInput.text = "";
                    }
                }
            }
                }
            }
        }
    }
}
