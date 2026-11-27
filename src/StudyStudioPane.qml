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
    property string studioMode: "notes" // "notes", "split", "flashcards", "analytics"

    // PDF Side-by-Side state
    property string activePdfPath: ""
    property string activePdfTitle: ""
    property real pdfScale: 1.0

    // Flashcards review state
    property string cardCourseFilter: ""
    property bool dueOnly: false
    property int cardIndex: 0
    property bool cardFlipped: false
    property bool showNewCardForm: false

    function focusSearch() {
        studioMode = "notes";
        searchField.forceActiveFocus();
    }

    function openPdf(filePath, title, courseId) {
        activePdfPath = filePath;
        activePdfTitle = title || filePath.split("/").pop();
        if (courseId)
            selectedCourseId = courseId;
        studioMode = "split";
    }

    function startNewNote() {
        if (studioMode !== "split")
            studioMode = "notes";
        activeNoteId = "";
        titleField.text = "";
        bodyArea.text = "";
        noteCourseBox.currentIndex = courseIndexForId(selectedCourseId);
        dirty = false;
        previewMode = false;
        titleField.forceActiveFocus();
    }

    function loadNote(note) {
        activeNoteId = note.id;
        titleField.text = note.title;
        bodyArea.text = note.body;
        noteCourseBox.currentIndex = courseIndexForId(note.courseId);
        dirty = false;
    }

    function saveCurrentNote() {
        var choices = courseChoices();
        var cid = noteCourseBox.currentIndex >= 0 && noteCourseBox.currentIndex < choices.length
                  ? choices[noteCourseBox.currentIndex].id : "";
        var savedId = backend.saveNote(activeNoteId, cid, titleField.text, bodyArea.text);
        if (savedId.length > 0) {
            activeNoteId = savedId;
            dirty = false;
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

    function wordCount(str) {
        var trimmed = str.trim();
        if (trimmed.length === 0)
            return 0;
        return trimmed.split(/\s+/).length;
    }

    function maxWeeklyMinutes() {
        var m = Math.max(60, backend.dailyStudyGoalMinutes);
        for (var i = 0; i < backend.weeklyStudyStats.length; i++) {
            if (backend.weeklyStudyStats[i].minutes > m)
                m = backend.weeklyStudyStats[i].minutes;
        }
        return m;
    }

    Component.onCompleted: {
        if (backend.notes.length > 0)
            loadNote(backend.notes[0]);
    }

    PdfDocument {
        id: pdfDoc
        source: root.activePdfPath.length > 0 ? ("file://" + root.activePdfPath) : ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Top Study Studio Mode Bar
        Rectangle {
            Layout.fillWidth: true
            height: 44
            color: win.bgBase

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: win.ruleColor
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 10

                Text {
                    text: qsTr("Study Studio")
                    color: win.inkPrimary
                    font.family: win.uiFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                Rectangle { width: 1; height: 20; color: win.ruleColor }

                Repeater {
                    model: [
                        { id: "notes", label: qsTr("Markdown Notes") },
                        { id: "split", label: qsTr("PDF Split") },
                        { id: "flashcards", label: qsTr("Flashcards (%1)").arg(backend.dueFlashcardCount) },
                        { id: "analytics", label: qsTr("Analytics") }
                    ]
                    delegate: BrutalButton {
                        required property var modelData
                        text: modelData.label
                        active: root.studioMode === modelData.id
                        implicitHeight: 30
                        onClicked: root.studioMode = modelData.id
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: root.studioMode === "notes" || root.studioMode === "split"
                    text: qsTr("Tip: Q:/A: or :: creates flashcards")
                    color: win.inkMuted
                    font.family: win.uiFont
                    font.pixelSize: 11
                }
            }
        }

        // BODY
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ==========================================================
            // MODE 1 & 2: NOTES or PDF SIDE-BY-SIDE
            // ==========================================================
            RowLayout {
                anchors.fill: parent
                visible: root.studioMode === "notes" || root.studioMode === "split"
                spacing: 0

                // Left Rail (Notes list when "notes", PDF Viewer when "split")
                Item {
                    Layout.preferredWidth: root.studioMode === "split" ? Math.round(parent.width * 0.50) : 310
                    Layout.fillHeight: true

                    Rectangle {
                        anchors.fill: parent
                        color: win.bgBase
                    }
                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: win.ruleColor
                    }

                    // LEFT = NOTES LIST
                    ColumnLayout {
                        anchors.fill: parent
                        visible: root.studioMode === "notes"
                        spacing: 0

                        Rectangle {
                            Layout.fillWidth: true
                            height: 44
                            color: win.bgBase
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                Text {
                                    text: qsTr("%n notes", "", backend.notes.length)
                                    color: win.inkSecondary
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                    font.capitalization: Font.AllUppercase
                                }
                                Item { Layout.fillWidth: true }
                                AccentButton {
                                    text: qsTr("+ Note")
                                    implicitHeight: 28
                                    onClicked: root.startNewNote()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 38
                            color: win.bgElevated
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                verticalAlignment: Text.AlignVCenter
                                visible: searchField.text.length === 0
                                text: qsTr("Search notes (/)")
                                font.family: win.uiFont
                                font.pixelSize: 12
                                color: win.inkMuted
                            }
                            TextInput {
                                id: searchField
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: win.uiFont
                                font.pixelSize: 12
                                color: win.inkPrimary
                                selectByMouse: true
                                clip: true
                            }
                        }

                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.margins: 8
                            clip: true
                            spacing: 6
                            model: root.filteredNotes()

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: modelData.id === root.activeNoteId
                                width: ListView.view.width
                                height: 72
                                radius: 8
                                color: selected ? win.bgCardHover : (noteHover.hovered ? win.bgCard : "transparent")
                                border.width: selected ? 1 : 0
                                border.color: selected ? win.ruleStrong : "transparent"

                                HoverHandler { id: noteHover }

                                Rectangle {
                                    width: selected ? 3 : 0
                                    height: 28
                                    radius: 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 4
                                    color: win.activeAccent
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 12
                                    anchors.topMargin: 10
                                    anchors.bottomMargin: 10
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            visible: modelData.pinned
                                            text: "★"
                                            color: win.activeAccent
                                            font.family: win.uiFont
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: win.inkPrimary
                                            font.family: win.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.courseCode
                                            color: win.activeAccent
                                            font.family: win.monoFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.body.replace(/\n/g, " ")
                                        color: win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                TapHandler { onTapped: root.loadNote(modelData) }
                            }
                        }
                    }

                    // LEFT = INTEGRATED PDF VIEWER
                    ColumnLayout {
                        anchors.fill: parent
                        visible: root.studioMode === "split"
                        spacing: 0

                        // PDF Toolbar
                        Rectangle {
                            Layout.fillWidth: true
                            height: 44
                            color: win.bgElevated
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 6

                                AccentButton {
                                    text: qsTr("Open PDF")
                                    implicitHeight: 28
                                    onClicked: backend.pickAndOpenPdf(root.selectedCourseId)
                                }

                                BrutalDropdown {
                                    id: pdfSelectBox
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
                                    font.pixelSize: 10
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
                                    color: win.inkSecondary
                                    font.family: win.monoFont
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }

                                BrutalSlider {
                                    visible: pdfDoc.pageCount > 0
                                    Layout.preferredWidth: 120
                                    from: 0.5
                                    to: 2.2
                                    stepSize: 0.1
                                    value: root.pdfScale
                                    onMoved: function(v) { root.pdfScale = v; }
                                }
                                Text {
                                    visible: pdfDoc.pageCount > 0
                                    text: Math.round(root.pdfScale * 100) + "%"
                                    color: win.inkSecondary
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                                Text {
                                    visible: pdfDoc.pageCount > 0
                                    text: (pdfView.currentPage + 1) + "/" + pdfDoc.pageCount
                                    color: win.activeAccent
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        // PDF Empty Prompt
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.activePdfPath.length === 0

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: Math.min(360, parent.width - 40)
                                spacing: 12

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: qsTr("PDF Side-by-Side Workspace")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: qsTr("Open lecture slides, textbooks, or past exam papers on the left while taking Markdown notes & flashcards on the right.")
                                    color: win.inkSecondary
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    lineHeight: 1.4
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    AccentButton {
                                        text: qsTr("Browse PDF")
                                        onClicked: backend.pickAndOpenPdf(root.selectedCourseId)
                                    }
                                }
                            }
                        }

                        // PDF MultiPageView
                        PdfMultiPageView {
                            id: pdfView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.activePdfPath.length > 0
                            document: pdfDoc
                            renderScale: root.pdfScale
                            clip: true
                        }
                    }
                }

                // Right Pane: Distraction-Free Markdown Editor / Preview
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Editor Action Bar
                        Rectangle {
                            Layout.fillWidth: true
                            height: 44
                            color: win.bgBase

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 6

                                BrutalDropdown {
                                    id: noteCourseBox
                                    Layout.preferredWidth: 185
                                    implicitHeight: 28
                                    model: root.courseChoices()
                                    textRole: "label"
                                    font.pixelSize: 11
                                    onActivated: root.dirty = true
                                }

                                BrutalButton {
                                    text: root.previewMode ? qsTr("Edit") : qsTr("Preview")
                                    active: root.previewMode
                                    implicitHeight: 28
                                    onClicked: root.previewMode = !root.previewMode
                                }

                                Item { Layout.fillWidth: true }

                                BrutalButton {
                                    visible: root.activeNoteId.length > 0
                                    text: qsTr("Pin")
                                    flat: true
                                    implicitHeight: 28
                                    onClicked: backend.togglePinNote(root.activeNoteId)
                                }
                                BrutalButton {
                                    visible: root.activeNoteId.length > 0
                                    text: qsTr("Export .md")
                                    flat: true
                                    implicitHeight: 28
                                    onClicked: backend.exportNoteMarkdown(root.activeNoteId)
                                }
                                BrutalButton {
                                    visible: root.activeNoteId.length > 0
                                    text: qsTr("Delete")
                                    flat: true
                                    implicitHeight: 28
                                    onClicked: {
                                        backend.deleteNote(root.activeNoteId);
                                        root.startNewNote();
                                    }
                                }
                                AccentButton {
                                    text: root.dirty ? qsTr("Save *") : qsTr("Save")
                                    implicitHeight: 28
                                    onClicked: root.saveCurrentNote()
                                }
                            }
                        }

                        // Title Band
                        Rectangle {
                            Layout.fillWidth: true
                            height: 48
                            color: win.bgBase
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                verticalAlignment: Text.AlignVCenter
                                visible: titleField.text.length === 0
                                text: qsTr("Note title")
                                font.pixelSize: 17
                                font.bold: true
                                color: win.inkMuted
                            }
                            TextInput {
                                id: titleField
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                verticalAlignment: TextInput.AlignVCenter
                                font.pixelSize: 17
                                font.bold: true
                                color: win.inkPrimary
                                selectByMouse: true
                                clip: true
                                readOnly: root.previewMode
                                onTextEdited: root.dirty = true
                            }
                        }

                        // Editor Body
                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: !root.previewMode
                            clip: true

                            TextArea {
                                id: bodyArea
                                padding: 18
                                placeholderText: qsTr("Write lecture notes, exam formulas, or Q:/A: and Term :: Definition flashcards...")
                                placeholderTextColor: win.inkMuted
                                color: win.inkPrimary
                                wrapMode: TextEdit.Wrap
                                font.family: win.monoFont
                                font.pixelSize: 13
                                selectByMouse: true
                                background: Item {}
                                onTextChanged: if (activeFocus) root.dirty = true
                            }
                        }

                        // Markdown Preview Body
                        ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.previewMode
                            contentWidth: availableWidth
                            clip: true

                            Text {
                                width: parent.width
                                padding: 18
                                text: bodyArea.text.length > 0 ? bodyArea.text : qsTr("Nothing to preview yet.")
                                textFormat: Text.MarkdownText
                                color: bodyArea.text.length > 0 ? win.inkPrimary : win.inkMuted
                                wrapMode: Text.WordWrap
                                font.pixelSize: 14
                                lineHeight: 1.45
                            }
                        }

                        // Micro Telemetry Line
                        Rectangle {
                            Layout.fillWidth: true
                            height: 26
                            color: win.bgElevated
                            Rectangle {
                                anchors.top: parent.top
                                width: parent.width
                                height: 1
                                color: win.ruleColor
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                Text {
                                    text: qsTr("%n words", "", root.wordCount(bodyArea.text)) + " · " + bodyArea.text.length + " chars"
                                    color: win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: "CTRL+S"
                                    color: root.dirty ? win.activeAccent : win.inkMuted
                                    font.family: win.monoFont
                                    font.pixelSize: 10
                                    font.bold: root.dirty
                                }
                            }
                        }
                    }
                }
            }

            // ==========================================================
            // MODE 3: MARKDOWN FLASHCARDS (ACTIVE RECALL)
            // ==========================================================
            ColumnLayout {
                anchors.fill: parent
                visible: root.studioMode === "flashcards"
                spacing: 0

                // Filter & Stats Toolbar
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    color: win.bgElevated
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: win.ruleColor
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        spacing: 10

                        BrutalDropdown {
                            id: cardFilterBox
                            Layout.preferredWidth: 210
                            implicitHeight: 28
                            model: {
                                var arr = [{ id: "", label: qsTr("All Courses") }];
                                for (var i = 0; i < backend.courses.length; i++)
                                    arr.push({ id: backend.courses[i].id, label: backend.courses[i].code + " — " + backend.courses[i].name });
                                return arr;
                            }
                            textRole: "label"
                            font.pixelSize: 11
                            onActivated: function(idx) {
                                var list = model;
                                root.cardCourseFilter = idx >= 0 && idx < list.length ? list[idx].id : "";
                                root.cardIndex = 0;
                                root.cardFlipped = false;
                            }
                        }

                        BrutalButton {
                            text: qsTr("Due Only (%1)").arg(backend.dueFlashcardCount)
                            active: root.dueOnly
                            implicitHeight: 28
                            onClicked: {
                                root.dueOnly = !root.dueOnly;
                                root.cardIndex = 0;
                                root.cardFlipped = false;
                            }
                        }

                        Text {
                            text: qsTr("%1 mastered / %2 total").arg(backend.masteredFlashcardCount).arg(backend.flashcards.length)
                            color: win.inkSecondary
                            font.family: win.monoFont
                            font.pixelSize: 11
                        }

                        Item { Layout.fillWidth: true }

                        AccentButton {
                            text: root.showNewCardForm ? qsTr("Close") : qsTr("+ Card")
                            implicitHeight: 28
                            onClicked: root.showNewCardForm = !root.showNewCardForm
                        }
                    }
                }

                // Inline Quick Flashcard Creator
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.showNewCardForm
                    implicitHeight: newCardRow.implicitHeight + 24
                    color: win.bgBase
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: win.ruleColor
                    }
                    RowLayout {
                        id: newCardRow
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        BrutalField {
                            id: newCardFront
                            Layout.fillWidth: true
                            placeholderText: qsTr("Front (Question / Prompt)")
                        }
                        BrutalField {
                            id: newCardBack
                            Layout.fillWidth: true
                            placeholderText: qsTr("Back (Answer)")
                        }
                        AccentButton {
                            text: qsTr("Add Card")
                            onClicked: {
                                if (backend.addFlashcard(root.cardCourseFilter || root.selectedCourseId, newCardFront.text, newCardBack.text).length > 0) {
                                    newCardFront.text = "";
                                    newCardBack.text = "";
                                }
                            }
                        }
                    }
                }

                // Flashcard Review Stage
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property var cards: root.filteredCards()
                    readonly property var card: root.currentCard()

                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: parent.card === null
                        width: Math.min(440, parent.width - 48)
                        spacing: 12

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: root.dueOnly ? qsTr("All due cards reviewed!") : qsTr("No flashcards yet")
                            color: win.inkPrimary
                            font.family: win.monoFont
                            font.pixelSize: 16
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: qsTr("Add Q: / A: blocks or Term :: Definition lines inside any Markdown note, or click + Card above.")
                            color: win.inkSecondary
                            font.pixelSize: 13
                            lineHeight: 1.4
                        }
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: parent.card !== null
                        width: Math.min(680, parent.width - 64)
                        spacing: 16

                        // Card Header Telemetry
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: parent.parent.card ? parent.parent.card.courseCode : ""
                                color: win.activeAccent
                                font.family: win.monoFont
                                font.pixelSize: 11
                                font.bold: true
                            }
                            Text {
                                text: "·"
                                color: win.inkMuted
                                font.family: win.monoFont
                            }
                            Text {
                                text: parent.parent.card ? (qsTr("Card %1 of %2").arg(Math.min(root.cardIndex + 1, parent.parent.cards.length)).arg(parent.parent.cards.length)) : ""
                                color: win.inkSecondary
                                font.family: win.monoFont
                                font.pixelSize: 11
                            }
                            Item { Layout.fillWidth: true }
                            BrutalButton {
                                text: qsTr("Delete")
                                flat: true
                                implicitHeight: 26
                                onClicked: if (parent.parent.parent.card) backend.deleteFlashcard(parent.parent.parent.card.id)
                            }
                        }

                        // Flashcard Surface
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(240, cardContentCol.implicitHeight + 56)
                            color: win.bgCard
                            border.color: root.cardFlipped ? win.activeAccent : win.ruleStrong
                            border.width: root.cardFlipped ? 2 : 1
                            radius: 12

                            ColumnLayout {
                                id: cardContentCol
                                anchors.centerIn: parent
                                width: parent.width - 56
                                spacing: 14

                                Text {
                                    Layout.fillWidth: true
                                    text: root.cardFlipped ? qsTr("Answer") : qsTr("Question")
                                    color: root.cardFlipped ? win.activeAccent : win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: parent.parent.parent.parent.card
                                          ? (root.cardFlipped ? parent.parent.parent.parent.card.back : parent.parent.parent.parent.card.front)
                                          : ""
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 18
                                    lineHeight: 1.45
                                    wrapMode: Text.WordWrap
                                    horizontalAlignment: Text.AlignHCenter
                                }

                                Text {
                                    visible: !root.cardFlipped
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: qsTr("Click card or press Flip to reveal answer")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 12
                                }
                            }

                            TapHandler { onTapped: root.cardFlipped = !root.cardFlipped }
                        }

                        // Controls Row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            BrutalButton {
                                text: "←"
                                implicitWidth: 42
                                onClicked: root.stepCard(-1)
                            }
                            AccentButton {
                                visible: !root.cardFlipped
                                Layout.fillWidth: true
                                text: qsTr("Flip Card")
                                onClicked: root.cardFlipped = true
                            }
                            RowLayout {
                                visible: root.cardFlipped
                                Layout.fillWidth: true
                                spacing: 8
                                BrutalButton {
                                    Layout.fillWidth: true
                                    text: qsTr("Hard (Today)")
                                    activeBorderColor: win.inkDanger
                                    onClicked: root.rateCurrentCard(1)
                                }
                                BrutalButton {
                                    Layout.fillWidth: true
                                    text: qsTr("Good (+1d)")
                                    onClicked: root.rateCurrentCard(2)
                                }
                                AccentButton {
                                    Layout.fillWidth: true
                                    text: qsTr("Easy (Mastered)")
                                    onClicked: root.rateCurrentCard(3)
                                }
                            }
                            BrutalButton {
                                text: "→"
                                implicitWidth: 42
                                onClicked: root.stepCard(1)
                            }
                        }
                    }
                }
            }

            // ==========================================================
            // MODE 4: FOCUS STUDY ANALYTICS
            // ==========================================================
            ScrollView {
                anchors.fill: parent
                visible: root.studioMode === "analytics"
                contentWidth: availableWidth
                clip: true

                ColumnLayout {
                    width: parent.width
                    anchors.margins: 24
                    spacing: 16

                    // Top 4 KPI Cards
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        Repeater {
                            model: [
                                {
                                    title: qsTr("Today vs Goal"),
                                    value: backend.focusMinutesToday + " / " + backend.dailyStudyGoalMinutes + "m",
                                    sub: Math.round(backend.dailyGoalProgress * 100) + "%",
                                    accent: backend.dailyGoalProgress >= 1.0
                                },
                                {
                                    title: qsTr("Study Streak"),
                                    value: qsTr("%n days", "", backend.studyStreakDays),
                                    sub: qsTr("Consecutive active days"),
                                    accent: backend.studyStreakDays > 0
                                },
                                {
                                    title: qsTr("Syllabus"),
                                    value: Number(backend.overallSyllabusPercent).toLocaleString(Qt.locale(), 'f', 0) + "%",
                                    sub: qsTr("%n units tracked", "", backend.syllabusUnits.length),
                                    accent: false
                                },
                                {
                                    title: qsTr("Flashcards"),
                                    value: backend.masteredFlashcardCount + " / " + backend.flashcards.length,
                                    sub: qsTr("%n due today", "", backend.dueFlashcardCount),
                                    accent: false
                                }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 102
                                color: win.bgCard
                                radius: 10
                                border.width: 1
                                border.color: win.ruleColor

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 4
                                    Text {
                                        text: modelData.title
                                        color: win.inkSecondary
                                        font.family: win.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        text: modelData.value
                                        color: modelData.accent ? win.activeAccent : win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 22
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: modelData.sub
                                        color: win.inkMuted
                                        font.family: win.uiFont
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }

                    // Split Analytics Body: 7-Day Chart | Course Distribution
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        // Left: 7-Day Focus History Card
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: weekCol.implicitHeight + 36
                            color: win.bgCard
                            radius: 10
                            border.width: 1
                            border.color: win.ruleColor

                            ColumnLayout {
                                id: weekCol
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 16

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: qsTr("7-Day Focus History")
                                        color: win.inkPrimary
                                        font.family: win.uiFont
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                    Item { Layout.fillWidth: true }
                                    BrutalButton {
                                        text: "+25m"
                                        implicitHeight: 28
                                        onClicked: backend.logStudySession(root.selectedCourseId, 25)
                                    }
                                    BrutalButton {
                                        text: "+50m"
                                        implicitHeight: 28
                                        onClicked: backend.logStudySession(root.selectedCourseId, 50)
                                    }
                                }

                                // Vertical Bar Chart
                                Item {
                                    Layout.fillWidth: true
                                    height: 190

                                    readonly property int maxM: root.maxWeeklyMinutes()

                                    // Goal threshold rule
                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: win.ruleStrong
                                        y: Math.max(0, 145 - (145 * backend.dailyStudyGoalMinutes / parent.maxM))
                                        Text {
                                            anchors.right: parent.right
                                            anchors.bottom: parent.top
                                            anchors.bottomMargin: 4
                                            text: qsTr("Goal %1m").arg(backend.dailyStudyGoalMinutes)
                                            color: win.inkMuted
                                            font.family: win.uiFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 12

                                        Repeater {
                                            model: backend.weeklyStudyStats
                                            delegate: ColumnLayout {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                spacing: 6

                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 150

                                                    Rectangle {
                                                        anchors.bottom: parent.bottom
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: Math.min(36, parent.width - 6)
                                                        height: Math.max(4, Math.round(145 * modelData.minutes / root.maxWeeklyMinutes()))
                                                        color: modelData.goalMet ? win.inkSafe
                                                             : (modelData.isToday ? win.activeAccent : win.ruleStrong)
                                                        radius: 4
                                                    }
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: modelData.minutes + "m"
                                                    color: modelData.goalMet ? win.activeAccent : win.inkSecondary
                                                    font.family: win.monoFont
                                                    font.pixelSize: 10
                                                    font.bold: modelData.isToday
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
                            }
                        }

                        // Right: Course Time Distribution Card
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: Math.max(weekCol.implicitHeight + 36, distCol.implicitHeight + 36)
                            color: win.bgCard
                            radius: 10
                            border.width: 1
                            border.color: win.ruleColor

                            ColumnLayout {
                                id: distCol
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 14

                                Text {
                                    text: qsTr("Study Time by Course (7d)")
                                    color: win.inkPrimary
                                    font.family: win.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    visible: backend.courseStudyStats.length === 0
                                    text: qsTr("Complete a Focus block or click +25m to start tracking course study hours.")
                                    color: win.inkMuted
                                    font.family: win.uiFont
                                    font.pixelSize: 13
                                    wrapMode: Text.WordWrap
                                    Layout.fillWidth: true
                                }

                                Repeater {
                                    model: backend.courseStudyStats
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 5

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: modelData.courseCode
                                                color: win.inkPrimary
                                                font.family: win.monoFont
                                                font.pixelSize: 11
                                                font.bold: true
                                            }
                                            Text {
                                                text: modelData.courseName
                                                color: win.inkSecondary
                                                font.family: win.uiFont
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: modelData.minutesWeek + "m · " + modelData.minutesTotal + "m"
                                                color: win.inkSecondary
                                                font.family: win.monoFont
                                                font.pixelSize: 10
                                            }
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 6
                                            radius: 3
                                            color: win.bgBase
                                            Rectangle {
                                                width: parent.width * Math.min(1.0, Math.max(0.02, modelData.share))
                                                height: parent.height
                                                radius: 3
                                                color: modelData.courseColor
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
    }
}
