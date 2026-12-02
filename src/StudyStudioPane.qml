import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Pdf

Item {
    id: root
    property string selectedCourseId: ""
    property string activeNoteId: ""
    property bool dirty: false
    property bool previewMode: false
    property bool bluAlongside: false
    property bool noteLibraryOpen: width >= 900
    readonly property bool showNoteLibrary: !bluAlongside && noteLibraryOpen
    signal requestFocusLibrary()
    property string studioMode: "flashcards" // "flashcards", "notes", "split", "analytics"

    property string activePdfPath: ""
    property string activePdfTitle: ""
    property real pdfScale: 1.0

    property string cardCourseFilter: ""
    property bool dueOnly: false
    property int cardIndex: 0
    property bool cardFlipped: false
    property bool showNewCardForm: false
    property string highlightedNoteId: ""
    property string bluBannerText: ""
    property string bluBannerCourseId: ""
    property string bluBannerExternalPath: ""

    Timer {
        id: highlightClearTimer
        interval: 2800
        repeat: false
        onTriggered: root.highlightedNoteId = ""
    }

    function openSavedNote(noteId, courseId, externalPath) {
        if (!root.preserveNoteBeforeSwitch()) return;
        root.studioMode = "notes";
        searchField.text = "";
        for (var i = 0; i < backend.notes.length; i++) {
            var n = backend.notes[i];
            if (n.id === noteId) {
                root.loadNote(n);
                root.previewMode = true;
                root.highlightedNoteId = noteId;
                highlightClearTimer.restart();
                notesListView.positionViewAtIndex(i, ListView.Contain);
                root.bluBannerCourseId = courseId || n.courseId || "";
                root.bluBannerExternalPath = externalPath || "";
                var cCount = backend.countDraftFlashcards(n.body);
                root.bluBannerText = qsTr("Blu created \"%1\" · %2 flashcards synced").arg(n.title).arg(cCount);
                return;
            }
        }
    }

    function focusSearch() {
        root.noteLibraryOpen = true;
        if (root.bluAlongside) root.requestFocusLibrary();
        studioMode = "notes";
        searchField.forceInputFocus();
    }

    function openPdf(filePath, title, courseId) {
        activePdfPath = filePath;
        activePdfTitle = title || filePath.split("/").pop();
        if (courseId)
            selectedCourseId = courseId;
        studioMode = "split";
    }

    function preserveNoteBeforeSwitch() {
        return !dirty || saveCurrentNote(false);
    }

    function startNewNote() {
        if (!preserveNoteBeforeSwitch()) return;
        if (width < 900) root.noteLibraryOpen = false;
        if (studioMode !== "split")
            studioMode = "notes";
        activeNoteId = "";
        titleField.text = "";
        bodyArea.text = "";
        noteCourseBox.currentIndex = courseIndexForId(selectedCourseId);
        dirty = false;
        previewMode = false;
        titleField.forceInputFocus();
    }

    function loadNote(note) {
        if (dirty && note.id === activeNoteId) return preserveNoteBeforeSwitch();
        if (!preserveNoteBeforeSwitch()) return false;
        activeNoteId = note.id;
        titleField.text = note.title;
        bodyArea.text = note.body;
        noteCourseBox.currentIndex = courseIndexForId(note.courseId);
        dirty = false;
        return true;
    }

    function courseFilterChoices() {
        var arr = [{ id: "", label: qsTr("All courses") }];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            arr.push({ id: c.id, label: c.code + " — " + c.name });
        }
        return arr;
    }

    function saveCurrentNote(silentAuto) {
        var choices = courseChoices();
        var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length
                  ? choices[noteCourseBox.currentIndex].id : "";
        if (silentAuto && titleField.text.trim().length === 0 && bodyArea.text.trim().length === 0)
            return false;
        var savedId = backend.saveNote(activeNoteId, cid, titleField.text, bodyArea.text);
        if (savedId.length > 0) {
            activeNoteId = savedId;
            dirty = false;
            return true;
        }
        return false;
    }

    Timer {
        id: autosaveTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (root.dirty && (titleField.text.trim().length > 0 || bodyArea.text.trim().length > 0))
                root.saveCurrentNote(true);
        }
    }

    function stepNote(delta) {
        if (studioMode === "flashcards") {
            stepCard(delta);
            return;
        }
        var list = filteredNotes();
        if (list.length === 0)
            return;
        var idx = 0;
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === activeNoteId) {
                idx = i;
                break;
            }
        }
        var next = (idx + delta + list.length) % list.length;
        loadNote(list[next]);
    }

    function courseIndexForId(cid) {
        for (var i = 0; i < backend.courses.length; i++) {
            if (backend.courses[i].id === cid)
                return i + 1;
        }
        return 0;
    }

    function courseChoices() {
        var arr = [{ id: "", label: qsTr("General") }];
        for (var i = 0; i < backend.courses.length; i++) {
            var c = backend.courses[i];
            arr.push({ id: c.id, label: c.code + " — " + c.name });
        }
        return arr;
    }

    function filteredNotes() {
        var q = searchField.text.trim().toLowerCase();
        var out = [];
        for (var i = 0; i < backend.notes.length; i++) {
            var n = backend.notes[i];
            if (q.length === 0
                || n.title.toLowerCase().indexOf(q) !== -1
                || n.body.toLowerCase().indexOf(q) !== -1
                || n.courseCode.toLowerCase().indexOf(q) !== -1) {
                out.push(n);
            }
        }
        return out;
    }

    function localPdfs() {
        var out = [];
        for (var i = 0; i < backend.documents.length; i++) {
            var d = backend.documents[i];
            if (d.isPdf && d.exists)
                out.push(d);
        }
        return out;
    }

    function filteredCards() {
        var out = [];
        for (var i = 0; i < backend.flashcards.length; i++) {
            var f = backend.flashcards[i];
            if (cardCourseFilter.length > 0 && f.courseId !== cardCourseFilter)
                continue;
            if (dueOnly && !f.isDue)
                continue;
            out.push(f);
        }
        return out;
    }

    function currentCard() {
        var list = filteredCards();
        if (list.length === 0)
            return null;
        var idx = Math.max(0, Math.min(cardIndex, list.length - 1));
        return list[idx];
    }

    function stepCard(delta) {
        var list = filteredCards();
        if (list.length === 0) {
            cardIndex = 0;
            cardFlipped = false;
            return;
        }
        cardIndex = (cardIndex + delta + list.length) % list.length;
        cardFlipped = false;
    }

    function rateCurrentCard(rating) {
        var c = currentCard();
        if (!c)
            return;
        backend.reviewFlashcard(c.id, rating);
        cardFlipped = false;
        var list = filteredCards();
        if (list.length > 0)
            cardIndex = (cardIndex + 1) % list.length;
        else
            cardIndex = 0;
    }

    function maxWeeklyMinutes() {
        var m = Math.max(60, backend.dailyStudyGoalMinutes);
        for (var i = 0; i < backend.weeklyStudyStats.length; i++) {
            if (backend.weeklyStudyStats[i].minutes > m)
                m = backend.weeklyStudyStats[i].minutes;
        }
        return m;
    }

    function dailyAverageMinutes() {
        if (backend.weeklyStudyStats.length === 0) return 0;
        var sum = 0;
        for (var i = 0; i < backend.weeklyStudyStats.length; i++)
            sum += backend.weeklyStudyStats[i].minutes;
        return Math.round(sum / backend.weeklyStudyStats.length);
    }

    function weeklyTotalMinutes() {
        var sum = 0;
        for (var i = 0; i < backend.weeklyStudyStats.length; i++)
            sum += backend.weeklyStudyStats[i].minutes;
        return sum;
    }

    Component.onCompleted: {
        if (backend.notes.length > 0)
            loadNote(backend.notes[0]);
    }

    PdfDocument {
        id: pdfDoc
        source: root.activePdfPath.length > 0 ? ("file://" + root.activePdfPath) : ""
    }

    // =========================================================================
    // MODE 1: FLASHCARDS (Clean Centered Active Recall)
    // =========================================================================
    ScrollView {
        id: cardStageScroll
        anchors.fill: parent
        visible: root.studioMode === "flashcards"
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
            width: cardStageScroll.availableWidth

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 24

                // Header
                GridLayout {
                    Layout.fillWidth: true
                    columns: width >= 670 ? 2 : 1
                    columnSpacing: 16
                    rowSpacing: 12
                    ColumnLayout {
                        spacing: 3
                        Text { text: qsTr("Flashcards"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Text {
                            text: qsTr("%1 cards from your notes · %2 due").arg(backend.flashcards.length).arg(backend.dueFlashcardCount)
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 16
                        BrutalDropdown {
                            width: Math.min(165, parent.width)
                            implicitHeight: 32
                            font.pixelSize: 11
                            model: root.courseFilterChoices()
                            textRole: "label"
                            onActivated: function(idx) {
                                var list = root.courseFilterChoices();
                                root.cardCourseFilter = (idx >= 0 && idx < list.length) ? list[idx].id : "";
                                root.cardIndex = 0;
                                root.cardFlipped = false;
                            }
                        }
                        BrutalButton {
                            text: qsTr("Due only")
                            flat: true
                            active: root.dueOnly
                            onClicked: {
                                root.dueOnly = !root.dueOnly;
                                root.cardIndex = 0;
                                root.cardFlipped = false;
                            }
                        }
                        BrutalButton {
                            text: root.showNewCardForm ? qsTr("Close") : qsTr("+ Card")
                            flat: true
                            onClicked: root.showNewCardForm = !root.showNewCardForm
                        }
                        BrutalButton {
                            text: backend.focusRunning ? qsTr("⏸ Focus") : qsTr("▶ Focus")
                            flat: true
                            onClicked: backend.startPauseFocus()
                        }
                    }
                }

                // Inline Quick Card Form
                RowLayout {
                    visible: root.showNewCardForm
                    Layout.fillWidth: true
                    spacing: 10
                    BrutalField { id: newCardFront; Layout.fillWidth: true; placeholderText: qsTr("Front (Question)") }
                    BrutalField { id: newCardBack; Layout.fillWidth: true; placeholderText: qsTr("Back (Answer)") }
                    AccentButton {
                        text: qsTr("Add")
                        onClicked: {
                            if (backend.addFlashcard(root.cardCourseFilter || root.selectedCourseId, newCardFront.text, newCardBack.text).length > 0) {
                                newCardFront.text = "";
                                newCardBack.text = "";
                            }
                        }
                    }
                }

                readonly property var cards: root.filteredCards()
                readonly property var card: root.currentCard()

                // Empty State
                ColumnLayout {
                    visible: root.currentCard() === null
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 48
                    spacing: 10
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.dueOnly ? qsTr("All due cards reviewed") : qsTr("No flashcards yet")
                        color: win.inkPrimary
                        font.family: win.uiFont
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("Write Q:/A: or Term :: Definition in Notes, or click + Card.")
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 13
                    }
                }

                // Centered Card Stage
                ColumnLayout {
                    visible: root.currentCard() !== null
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(600, parent.width)
                    Layout.topMargin: 12
                    spacing: 16

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Math.max(220, fcCol.implicitHeight + 48)
                        radius: 12
                        color: win.bgCard
                        border.width: 1
                        border.color: root.cardFlipped ? win.ruleStrong : win.ruleColor

                        ColumnLayout {
                            id: fcCol
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 24
                            readonly property var c: root.currentCard()
                            readonly property var list: root.filteredCards()

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: fcCol.c ? (fcCol.c.courseCode + " · " + (Math.min(root.cardIndex + 1, fcCol.list.length)) + " of " + fcCol.list.length) : ""
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 12
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: root.cardFlipped
                                    text: qsTr("Answer")
                                    color: win.inkSafe
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                text: fcCol.c ? (root.cardFlipped ? fcCol.c.back : fcCol.c.front) : ""
                                color: win.inkPrimary
                                font.family: win.uiFont
                                font.pixelSize: 18
                                font.weight: Font.Medium
                                lineHeight: 1.45
                                wrapMode: Text.WordWrap
                                verticalAlignment: Text.AlignVCenter
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: root.cardFlipped ? qsTr("Rate recall below") : qsTr("Space to reveal")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: qsTr("Delete")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 11
                                    TapHandler { onTapped: if (fcCol.c) backend.deleteFlashcard(fcCol.c.id) }
                                }
                            }
                        }

                        TapHandler { onTapped: root.cardFlipped = !root.cardFlipped }
                    }

                    ColumnLayout {
                        id: recallFooter
                        objectName: "flashcardFooter"
                        Layout.fillWidth: true
                        spacing: 8
                        readonly property var card: root.currentCard()
                        readonly property var intervals: card && card.nextIntervals ? card.nextIntervals : ["Today", "1d", "4d", "6d"]

                        component RecallButton: BrutalButton {
                            objectName: "flashcardFooterAction"
                            active: true
                            activeTextColor: "#E0E0E0"
                            flat: true
                            implicitHeight: 36
                            topPadding: 8
                            bottomPadding: 8
                            leftPadding: 16
                            rightPadding: 16
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: width >= 490 ? 4 : 2
                            columnSpacing: 8
                            rowSpacing: 8
                            Repeater {
                                model: [
                                    qsTr("1 · Again (%1)").arg(recallFooter.intervals[0]),
                                    qsTr("2 · Hard (%1)").arg(recallFooter.intervals[1]),
                                    qsTr("3 · Good (%1)").arg(recallFooter.intervals[2]),
                                    qsTr("4 · Easy (%1)").arg(recallFooter.intervals[3])
                                ]
                                delegate: RecallButton {
                                    required property int index
                                    required property string modelData
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: implicitWidth
                                    Layout.preferredWidth: implicitWidth
                                    text: modelData
                                    onClicked: root.rateCurrentCard(index)
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            RecallButton { text: "←"; Accessible.name: qsTr("Previous flashcard"); onClicked: root.stepCard(-1) }
                            Item { Layout.fillWidth: true; Layout.preferredWidth: 1 }
                            RecallButton {
                                text: root.cardFlipped ? qsTr("Hide") : qsTr("Reveal")
                                onClicked: root.cardFlipped = !root.cardFlipped
                            }
                            Item { Layout.fillWidth: true; Layout.preferredWidth: 1 }
                            RecallButton { text: "→"; Accessible.name: qsTr("Next flashcard"); onClicked: root.stepCard(1) }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // MODE 2 & 3: NOTES & PDF SPLIT
    // =========================================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: win.uiPad
        visible: root.studioMode === "notes" || root.studioMode === "split"
        spacing: 20

        // Header
        GridLayout {
            Layout.fillWidth: true
            columns: width >= 710 ? 2 : 1
            rowSpacing: 12
            columnSpacing: 16
            ColumnLayout {
                spacing: 3
                Text {
                    text: root.studioMode === "split" ? qsTr("PDF Split") : qsTr("Notes")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Text {
                    text: qsTr("Lines with Q:/A: or :: become flashcards")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 12
                }
            }
            Flow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 16
                BrutalField {
                    id: searchField
                    visible: root.studioMode === "notes"
                    width: Math.min(180, parent.width)
                    implicitHeight: 32
                    placeholderText: qsTr("Filter notes (/)")
                    onTextEdited: {
                        root.noteLibraryOpen = true;
                        if (root.bluAlongside) root.requestFocusLibrary();
                    }
                }
                BrutalButton {
                    visible: root.studioMode === "split"
                    text: qsTr("Open PDF")
                    onClicked: backend.pickAndOpenPdf(root.selectedCourseId)
                }
                BrutalButton {
                    visible: root.studioMode === "split" && root.activePdfPath.length > 0
                    text: backend.bluBusy ? qsTr("Thinking...") : qsTr("Ask Blu (Page)")
                    enabled: !backend.bluBusy
                    onClicked: {
                        var choices = root.courseChoices();
                        var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length ? choices[noteCourseBox.currentIndex].id : root.selectedCourseId;
                        backend.askBluWithContext(qsTr("Summarize this PDF section and list key exam takeaways."), cid, root.activePdfPath, pdfView.currentPage, "");
                    }
                }
                BrutalButton {
                    visible: root.studioMode === "notes"
                    text: root.showNoteLibrary ? (root.width < 900 ? qsTr("Back to note") : qsTr("Hide library"))
                                               : qsTr("Notes library")
                    onClicked: {
                        const opening = !root.showNoteLibrary;
                        if (opening && root.bluAlongside) root.requestFocusLibrary();
                        root.noteLibraryOpen = opening;
                    }
                }
                BrutalButton {
                    text: qsTr("+ New note")
                    flat: true
                    onClicked: root.startNewNote()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 24

            // Left Rail: Note List ("notes") OR PDF Viewer ("split")
            Item {
                objectName: "studySourceRail"
                visible: root.studioMode === "split" || root.showNoteLibrary
                Layout.fillWidth: root.studioMode === "notes" && root.width < 900
                Layout.preferredWidth: root.studioMode === "split" ? Math.round(parent.width * 0.48) : 240
                Layout.fillHeight: true

                // Notes List
                ListView {
                    id: notesListView
                    anchors.fill: parent
                    visible: root.studioMode === "notes"
                    spacing: 4
                    clip: true
                    model: root.filteredNotes()
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                    Text {
                        anchors.top: parent.top
                        anchors.topMargin: 12
                        visible: parent.count === 0
                        text: qsTr("No notes yet.")
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 12
                    }

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: modelData.id === root.activeNoteId
                        readonly property bool justGuided: modelData.id === root.highlightedNoteId
                        width: ListView.view.width
                        implicitHeight: nCol.implicitHeight + 22
                        radius: 10
                        color: justGuided ? "#162336" : (active ? win.bgCard : (nHover.hovered ? "#121216" : "transparent"))
                        border.width: (active || justGuided) ? 1 : 0
                        border.color: justGuided ? "#60A5FA" : win.ruleStrong
                        HoverHandler { id: nHover }

                        ColumnLayout {
                            id: nCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 3
                            Text {
                                Layout.fillWidth: true
                                text: modelData.title || qsTr("Untitled note")
                                color: active ? win.inkPrimary : win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                font.weight: active ? Font.Medium : Font.Normal
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modelData.courseCode || qsTr("General")
                                color: win.inkMuted
                                font.family: win.monoFont
                                font.pixelSize: 10
                            }
                        }

                        TapHandler { onTapped: { if (root.loadNote(modelData) && root.width < 900) root.noteLibraryOpen = false; } }
                    }
                }

                // PDF Viewer ("split")
                Rectangle {
                    anchors.fill: parent
                    visible: root.studioMode === "split"
                    radius: 10
                    color: win.bgCard
                    border.width: 1
                    border.color: win.ruleColor
                    clip: true

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.margins: 10
                            spacing: 8
                            BrutalDropdown {
                                Layout.fillWidth: true
                                implicitHeight: 28
                                visible: root.localPdfs().length > 0
                                model: {
                                    var arr = [qsTr("Course PDFs (%1)").arg(root.localPdfs().length)];
                                    var list = root.localPdfs();
                                    for (var i = 0; i < list.length; i++)
                                        arr.push(list[i].courseCode + " · " + list[i].title);
                                    return arr;
                                }
                                font.pixelSize: 11
                                onActivated: function(idx) {
                                    if (idx > 0) {
                                        var d = root.localPdfs()[idx - 1];
                                        root.openPdf(d.pathOrUrl, d.title, d.courseId);
                                    }
                                }
                            }
                            Text {
                                visible: root.localPdfs().length === 0
                                Layout.fillWidth: true
                                text: root.activePdfTitle.length > 0 ? root.activePdfTitle : qsTr("No PDF loaded")
                                color: win.inkMuted
                                font.family: win.monoFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: pdfDoc.pageCount > 0
                                text: (pdfView.currentPage + 1) + "/" + pdfDoc.pageCount
                                color: win.inkSecondary
                                font.family: win.monoFont
                                font.pixelSize: 11
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: win.ruleColor }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: Math.min(320, parent.width - 32)
                                visible: root.activePdfPath.length === 0
                                spacing: 10
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: qsTr("PDF Side-by-Side Workspace")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: qsTr("Open slides or past papers on the left while taking notes on the right.")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    lineHeight: 1.45
                                }
                                AccentButton {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: qsTr("Browse PDF")
                                    onClicked: backend.pickAndOpenPdf(root.selectedCourseId)
                                }
                            }

                            PdfMultiPageView {
                                id: pdfView
                                anchors.fill: parent
                                visible: root.activePdfPath.length > 0
                                document: pdfDoc
                                renderScale: root.pdfScale
                                clip: true
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                objectName: "studyNoteEditor"
                visible: root.studioMode !== "notes" || root.width >= 900 || !root.showNoteLibrary
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.fillHeight: true
                spacing: 16

                GridLayout {
                    Layout.fillWidth: true
                    columns: width >= 580 ? 2 : 1
                    columnSpacing: 16
                    rowSpacing: 8

                    BrutalField {
                        id: titleField
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        implicitHeight: 40
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        placeholderText: qsTr("Note title")
                        readOnly: root.previewMode
                        onTextEdited: {
                            root.dirty = true;
                            autosaveTimer.restart();
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        BrutalDropdown {
                            id: noteCourseBox
                            Layout.preferredWidth: 150
                            Layout.minimumWidth: 0
                            Layout.fillWidth: true
                            implicitHeight: 38
                            model: root.courseChoices()
                            textRole: "label"
                            font.pixelSize: 12
                            onActivated: root.dirty = true
                        }
                        BrutalButton {
                            text: root.previewMode ? qsTr("Edit") : qsTr("Preview")
                            implicitHeight: 36
                            onClicked: root.previewMode = !root.previewMode
                        }
                        BrutalButton {
                            text: "⋯"
                            implicitHeight: 36
                            Accessible.name: qsTr("More note actions")
                            onClicked: noteActions.open()

                            Menu {
                                id: noteActions
                                y: parent.height
                                MenuItem {
                                    text: qsTr("Generate flashcards")
                                    enabled: !backend.bluBusy && (bodyArea.text.trim().length > 0 || root.activePdfPath.length > 0)
                                    onTriggered: {
                                        var choices = root.courseChoices();
                                        var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length ? choices[noteCourseBox.currentIndex].id : root.selectedCourseId;
                                        backend.generateFlashcardsWithBlu(cid, bodyArea.text, root.studioMode === "split" ? root.activePdfPath : "", root.studioMode === "split" ? pdfView.currentPage : -1);
                                    }
                                }
                                MenuItem {
                                    text: qsTr("Export .md")
                                    enabled: root.activeNoteId.length > 0
                                    onTriggered: backend.exportNoteMarkdown(root.activeNoteId)
                                }
                                MenuItem {
                                    text: qsTr("Save to Disk")
                                    enabled: bodyArea.text.trim().length > 0
                                    onTriggered: {
                                        var choices = root.courseChoices();
                                        var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length ? choices[noteCourseBox.currentIndex].id : root.selectedCourseId;
                                        var path = backend.exportStudyGuideFile(cid, titleField.text, bodyArea.text, true);
                                        if (path.length > 0) root.bluBannerExternalPath = path;
                                    }
                                }
                                MenuItem {
                                    text: qsTr("Delete note")
                                    enabled: root.activeNoteId.length > 0
                                    onTriggered: {
                                        if (backend.deleteNote(root.activeNoteId)) {
                                            root.dirty = false;
                                            root.startNewNote();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Dismissible Blu Study Guide Banner
                Rectangle {
                    visible: root.bluBannerText.length > 0
                    Layout.fillWidth: true
                    implicitHeight: bluBannerRow.implicitHeight + 16
                    radius: 8
                    color: "#111C2B"
                    border.width: 1
                    border.color: "#2E4D73"

                    RowLayout {
                        id: bluBannerRow
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: root.bluBannerText
                            color: "#BAE6FD"
                            font.family: win.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        BrutalButton {
                            text: qsTr("Practice Cards")
                            flat: true
                            implicitHeight: 26
                            onClicked: {
                                root.cardCourseFilter = root.bluBannerCourseId;
                                root.cardIndex = 0;
                                root.cardFlipped = false;
                                root.studioMode = "flashcards";
                            }
                        }
                        BrutalButton {
                            visible: root.previewMode
                            text: qsTr("Edit Note")
                            flat: true
                            implicitHeight: 26
                            onClicked: root.previewMode = false
                        }
                        BrutalButton {
                            visible: root.bluBannerExternalPath.length > 0
                            text: qsTr("Open .md")
                            flat: true
                            implicitHeight: 26
                            onClicked: backend.openLocalPath(root.bluBannerExternalPath)
                        }
                        Text {
                            text: "×"
                            color: win.inkMuted
                            font.pixelSize: 13
                            TapHandler { onTapped: root.bluBannerText = "" }
                        }
                    }
                }

                // Monospace Editor / Markdown Preview Surface
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: "#111114"
                    border.width: 1
                    border.color: win.ruleColor

                    ScrollView {
                        anchors.fill: parent
                        visible: !root.previewMode
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        TextArea {
                            id: bodyArea
                            padding: 24
                            bottomPadding: 32
                            placeholderText: qsTr("Write lecture notes, formulas, or Q:/A: and Term :: Definition flashcards...")
                            placeholderTextColor: win.inkMuted
                            color: "#D1D1D1"
                            wrapMode: TextEdit.Wrap
                            font.family: win.monoFont
                            font.pixelSize: 14
                            selectByMouse: true
                            background: Item {}
                            onTextChanged: if (activeFocus) { root.dirty = true; autosaveTimer.restart(); }
                        }
                    }

                    ScrollView {
                        id: notePreviewScroll
                        anchors.fill: parent
                        visible: root.previewMode
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        Text {
                            width: notePreviewScroll.availableWidth
                            padding: 24
                            bottomPadding: 36
                            text: root.previewMode && bodyArea.text.length > 0
                                  ? backend.notePreviewHtml(bodyArea.text, win.uiFont) : qsTr("Nothing to preview yet.")
                            textFormat: bodyArea.text.length > 0 ? Text.RichText : Text.PlainText
                            color: bodyArea.text.length > 0 ? "#D1D1D1" : win.inkMuted
                            wrapMode: Text.Wrap
                            font.pixelSize: 15
                        }
                    }
                }

                // Editor Footer (Draft card preview + Autosave status + Solid White Save)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: qsTr("%1 cards in note draft · %2 total").arg(backend.countDraftFlashcards(bodyArea.text)).arg(backend.flashcards.length)
                        color: win.inkMuted
                        font.family: win.uiFont
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    BrutalButton {
                        text: qsTr("Ask Blu about note")
                        flat: true
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Send the current editor text to %1.").arg(backend.aiProvider)
                        enabled: !backend.bluBusy && bodyArea.text.trim().length > 0
                        onClicked: {
                            var choices = root.courseChoices();
                            var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length ? choices[noteCourseBox.currentIndex].id : root.selectedCourseId;
                            backend.askBluWithContext("", cid, "", -1, "", bodyArea.text);
                        }
                    }
                    AccentButton {
                        text: root.dirty ? qsTr("Save *") : qsTr("Save")
                        onClicked: root.saveCurrentNote(false)
                    }
                }
            }
        }
    }

    // =========================================================================
    // MODE 4: FOCUS ANALYTICS
    // =========================================================================
    ScrollView {
        anchors.fill: parent
        visible: root.studioMode === "analytics"
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        ColumnLayout {
            width: parent.width

            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: win.uiPad
                spacing: 24

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 3
                        Text { text: qsTr("Focus analytics"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Text {
                            text: qsTr("%1 minutes over the last 7 days").arg(root.weeklyTotalMinutes())
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 12
                        }
                    }
                    Item { Layout.fillWidth: true }
                    BrutalButton { text: "+25m"; flat: true; onClicked: backend.logStudySession(root.selectedCourseId, 25) }
                    BrutalButton { text: "+50m"; flat: true; onClicked: backend.logStudySession(root.selectedCourseId, 50) }
                    BrutalButton { text: backend.focusRunning ? qsTr("⏸ Focus") : qsTr("▶ Focus"); flat: true; onClicked: backend.startPauseFocus() }
                }

                // 4 Clean KPI Cards
                GridLayout {
                    Layout.fillWidth: true
                    columns: win.compactWindow ? 2 : 4
                    columnSpacing: 14
                    rowSpacing: 14

                    Repeater {
                        model: [
                            { title: qsTr("Today"), value: backend.focusMinutesToday + " min" },
                            { title: qsTr("Daily goal"), value: backend.dailyStudyGoalMinutes + " min" },
                            { title: qsTr("Daily average"), value: root.dailyAverageMinutes() + " min" },
                            { title: qsTr("Streak"), value: qsTr("%n days", "", backend.studyStreakDays) }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 90
                            radius: 10
                            color: win.bgCard
                            border.width: 1
                            border.color: win.ruleColor

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 6
                                Text { text: modelData.title; color: win.inkMuted; font.family: win.uiFont; font.pixelSize: 12 }
                                Text { text: modelData.value; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 22; font.weight: Font.DemiBold }
                            }
                        }
                    }
                }

                // Bottom Split: Last 7 Days (Left) | By Course (Right)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 36

                    // Last 7 days
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 16

                        Text { text: qsTr("Last 7 days"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium }

                        RowLayout {
                            Layout.fillWidth: true
                            height: 150
                            spacing: 12

                            Repeater {
                                model: backend.weeklyStudyStats
                                delegate: ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 6

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: String(modelData.minutes)
                                        color: win.inkMuted
                                        font.family: win.monoFont
                                        font.pixelSize: 10
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            height: Math.max(4, Math.round(92 * modelData.minutes / root.maxWeeklyMinutes()))
                                            radius: 4
                                            color: modelData.isToday ? "#D4D4D8" : "#1F1F26"
                                        }
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.dayLabel
                                        color: modelData.isToday ? win.inkPrimary : win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }

                    // By course
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 16

                        Text { text: qsTr("By course"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.Medium }

                        Text {
                            visible: backend.courseStudyStats.length === 0
                            text: qsTr("Complete a Focus block or click +25m to start tracking course study hours.")
                            color: win.inkMuted
                            font.family: win.uiFont
                            font.pixelSize: 13
                            lineHeight: 1.5
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Repeater {
                            model: backend.courseStudyStats
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Rectangle { width: 6; height: 6; radius: 3; color: modelData.courseColor || "#60A5FA" }
                                    Text { text: modelData.courseCode; color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                                    Text { text: modelData.minutesTotal + " min"; color: win.inkMuted; font.family: win.monoFont; font.pixelSize: 11 }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 2
                                    radius: 1
                                    color: win.ruleColor
                                    Rectangle {
                                        width: parent.width * Math.min(1.0, Math.max(0.03, modelData.share))
                                        height: parent.height
                                        radius: 1
                                        color: "#A1A1AA"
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
