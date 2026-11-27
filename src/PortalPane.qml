import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine

Item {
    id: root
    property string activePortal: "moodle" // "moodle", "gmail", "classroom", "drive", "docs", "timetable"
    property bool webLoaded: false
    property bool popupOpen: false
    property bool pendingAttendanceSync: false
    readonly property string moodleAttendanceUrl: backend.moodleAttendanceUrl || "https://lms.sicsr.ac.in/mod/attendance/view.php?mode=2&sesscourses=all&id=10139&view=5"

    function openService(key, overrideUrl) {
        activePortal = key;
        var target = (overrideUrl && overrideUrl.length > 0) ? overrideUrl : urlForKey(key);
        webLoaded = true;
        if (webView && target.length > 0)
            webView.url = target;
    }

    function syncAttendanceFromMoodle() {
        var cur = webView ? webView.url.toString() : "";
        if (webLoaded && cur.indexOf("mod/attendance/view.php") !== -1) {
            extractMoodleAttendanceFromPage(false);
        } else {
            pendingAttendanceSync = true;
            openService("moodle", moodleAttendanceUrl);
        }
    }

    function isMoodleAttendanceUrl(u) {
        return u.indexOf("mod/attendance/view.php") !== -1;
    }

    function extractMoodleAttendanceFromPage(silent) {
        if (!webView || !root.webLoaded)
            return;
        var u = webView.url.toString();
        if (u.indexOf("login") !== -1) {
            if (!silent)
                backend.importMoodleAttendanceJson(JSON.stringify({ needsLogin: true, rows: [] }));
            return;
        }
        var js = "(function(){"
            + "var rows=[];"
            + "function txt(el){ return el ? (el.innerText||el.textContent||'').replace(/\\s+/g,' ').trim() : ''; }"
            + "var tables=document.querySelectorAll('table.generaltable, table.attlist, table');"
            + "for(var t=0; t<tables.length; t++){"
            + "  var tbl=tables[t];"
            + "  var headers=[];"
            + "  tbl.querySelectorAll('thead th, tr:first-child th').forEach(function(th){ headers.push(txt(th).toLowerCase()); });"
            + "  var bodyRows=tbl.querySelectorAll('tbody tr');"
            + "  if(!bodyRows || bodyRows.length===0) bodyRows=tbl.querySelectorAll('tr');"
            + "  for(var i=0; i<bodyRows.length; i++){"
            + "    var cells=bodyRows[i].querySelectorAll('td');"
            + "    if(!cells || cells.length<2) continue;"
            + "    var vals=[]; for(var c=0; c<cells.length; c++) vals.push(txt(cells[c]));"
            + "    var courseText=''; var pct=-1; var attended=-1; var total=-1; var pts=''; var cUrl='';"
            + "    var link=bodyRows[i].querySelector('a[href]');"
            + "    if(link){ cUrl=link.href||''; }"
            + "    for(var c=0; c<vals.length; c++){"
            + "      var h=headers[c]||''; var v=vals[c];"
            + "      if(c===0 || h.indexOf('course')!==-1 || h.indexOf('subject')!==-1 || h.indexOf('description')!==-1){"
            + "        if(!courseText && v.length>2 && !/^[\\d.%\\/\\s]+$/.test(v)) courseText=v;"
            + "      }"
            + "      var ratio=v.match(/(\\d+)\\s*\\/\\s*(\\d+)/);"
            + "      if(ratio && (h.indexOf('point')!==-1 || h.indexOf('session')!==-1 || h.indexOf('mark')!==-1 || attended<0)){"
            + "        attended=parseFloat(ratio[1]); total=parseFloat(ratio[2]); pts=v;"
            + "      }"
            + "      var pm=v.match(/(\\d+(?:\\.\\d+)?)\\s*%/);"
            + "      if(pm){ pct=parseFloat(pm[1]); }"
            + "    }"
            + "    if(!courseText && link) courseText=txt(link);"
            + "    if(!courseText) continue;"
            + "    if(courseText.toLowerCase()==='total' || courseText.toLowerCase()==='all courses') continue;"
            + "    if(pct<0 && attended>=0 && total>0) pct=(100.0*attended/total);"
            + "    if(pct<0 && total<=0) continue;"
            + "    rows.push({courseName:courseText, attended:attended, total:total, percent:pct, pointsText:pts, courseUrl:cUrl});"
            + "  }"
            + "}"
            + "return JSON.stringify({needsLogin:false, url:window.location.href, rows:rows});"
            + "})()";
        webView.runJavaScript(js, function(res) {
            if (res) backend.importMoodleAttendanceJson(res);
        });
    }

    function urlForKey(key) {
        if (key === "moodle") return backend.moodleUrl || "https://lms.sicsr.ac.in/my/";
        if (key === "gmail") return backend.mailUrl || "https://mail.google.com/mail/u/0/#inbox";
        if (key === "classroom") return backend.classroomUrl || "https://classroom.google.com";
        if (key === "drive") return backend.driveUrl || "https://drive.google.com";
        if (key === "docs") return backend.docsUrl || "https://docs.google.com";
        if (key === "timetable") return "http://time-table.sicsr.ac.in";
        return backend.moodleUrl || "https://lms.sicsr.ac.in/my/";
    }

    function labelForKey(key) {
        if (key === "classroom") return qsTr("Classroom ▾");
        if (key === "drive") return qsTr("Drive ▾");
        if (key === "docs") return qsTr("Docs ▾");
        if (key === "timetable") return qsTr("SICSR TT ▾");
        return qsTr("More ▾");
    }

    function isGmailInboxUrl(u) {
        return u.indexOf("mail.google.com/mail") !== -1 && u.indexOf("accounts.google.com") === -1;
    }

    function isMoodleUrl(u) {
        return u.indexOf("lms.sicsr") !== -1 || u.indexOf("moodle") !== -1;
    }

    function extractGmailFromPage(silent) {
        if (!webView || !root.webLoaded)
            return;
        var js = "(function(){"
            + "var emails=[]; var seen={};"
            + "function txt(el){ return el ? (el.innerText||el.textContent||'').replace(/\\s+/g,' ').trim() : ''; }"
            + "var rows=document.querySelectorAll('tr.zA');"
            + "if(!rows || rows.length===0) rows=document.querySelectorAll('div[role=\"main\"] [role=\"row\"]');"
            + "for(var i=0; i<rows.length && emails.length<20; i++){"
            + "  var r=rows[i];"
            + "  var senderEl=r.querySelector('.yX .yW span[email], .yX .yW .yP, .yX .yW .zF, .yP, .zF, [data-hovercard-id]');"
            + "  var sender=txt(senderEl) || (senderEl ? (senderEl.getAttribute('name')||senderEl.getAttribute('email')||'') : '');"
            + "  var subjEl=r.querySelector('.bog, .y6 span[id], .bqe, [data-thread-id]');"
            + "  var subject=txt(subjEl);"
            + "  var snipEl=r.querySelector('.y2');"
            + "  var snippet=txt(snipEl).replace(/^\\s*[\\-–—]\\s*/, '');"
            + "  var dateEl=r.querySelector('.xW span[title], .xW span, td.xW');"
            + "  var dateLabel=txt(dateEl) || (dateEl ? (dateEl.getAttribute('title')||'') : '');"
            + "  var unread=(r.className && r.className.indexOf('zE')!==-1) || !!r.querySelector('.zF');"
            + "  var tidEl=r.querySelector('[data-legacy-thread-id], [data-thread-id]');"
            + "  var tid=tidEl ? (tidEl.getAttribute('data-legacy-thread-id') || tidEl.getAttribute('data-thread-id') || '') : '';"
            + "  tid=tid.replace(/^#thread-[a-z]:/, '');"
            + "  var tUrl=tid ? ('https://mail.google.com/mail/u/0/#inbox/' + tid) : window.location.href;"
            + "  if(!subject && !sender) continue;"
            + "  var k=(sender+'|'+subject).toLowerCase();"
            + "  if(seen[k]) continue; seen[k]=1;"
            + "  emails.push({sender:sender||'Unknown', subject:subject||'(No subject)', snippet:snippet, dateLabel:dateLabel, unread:unread, threadUrl:tUrl});"
            + "}"
            + "return JSON.stringify({emails:emails});"
            + "})()";
        webView.runJavaScript(js, function(res) {
            if (!res) return;
            var count = backend.importGmailScrapedJson(res);
            if (!silent && count === 0) backend.clearFeedback();
        });
    }

    function syncMoodleFromPage() {
        if (!webView || !root.webLoaded)
            return;
        var js = "(function(){"
            + "var courses=[]; var seenC={};"
            + "document.querySelectorAll('a[href*=\"course/view.php\"]').forEach(function(a){"
            + "  var name=(a.innerText||a.textContent||'').trim().replace(/\\s+/g,' ');"
            + "  if(name.length>2 && !seenC[a.href]){ seenC[a.href]=1; courses.push({name:name, url:a.href}); }"
            + "});"
            + "var events=[]; var seenE={};"
            + "document.querySelectorAll('[data-region=\"event-item\"], .event, .timeline-event-list-item').forEach(function(el){"
            + "  var link=el.querySelector('a[href*=\"mod/\"], a[href*=\"calendar\"]');"
            + "  var title=link ? (link.innerText||'').trim() : (el.innerText||'').split('\\n')[0].trim();"
            + "  var cEl=el.querySelector('.course-name, small, .text-muted');"
            + "  var cName=cEl ? (cEl.innerText||'').trim() : '';"
            + "  var tEl=el.querySelector('time[datetime], [data-timestamp]');"
            + "  var dueIso=tEl ? (tEl.getAttribute('datetime')||'') : '';"
            + "  var dEl=el.querySelector('.date, time, small');"
            + "  var dueText=dEl ? (dEl.innerText||'').trim() : '';"
            + "  var href=link ? link.href : '';"
            + "  if(title && !seenE[title+href]){ seenE[title+href]=1; events.push({title:title, courseName:cName, dueIso:dueIso, dueText:dueText, url:href}); }"
            + "});"
            + "return JSON.stringify({courses:courses, events:events});"
            + "})()";
        webView.runJavaScript(js, function(res) {
            if (res) backend.importMoodleScrapedJson(res);
        });
    }

    Timer {
        id: autoExtractTimer
        interval: 2200
        repeat: false
        onTriggered: {
            var u = webView.url.toString();
            if (root.pendingAttendanceSync) {
                root.pendingAttendanceSync = false;
                root.extractMoodleAttendanceFromPage(false);
                return;
            }
            if (!backend.autoExtractPortal) return;
            if (root.isGmailInboxUrl(u)) root.extractGmailFromPage(true);
            else if (root.isMoodleAttendanceUrl(u) && u.indexOf("login") === -1) root.extractMoodleAttendanceFromPage(true);
            else if (root.isMoodleUrl(u) && u.indexOf("login") === -1) root.syncMoodleFromPage();
        }
    }

    WebEngineProfile {
        id: persistentProfile
        storageName: "sapphire"
        persistentStoragePath: backend.webEngineProfilePath
        cachePath: backend.webEngineProfilePath + "/cache"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        httpUserAgent: "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            height: 50
            color: win.bgBase
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: win.uiPad
                anchors.rightMargin: win.uiPad
                spacing: 8

                BrutalButton { text: qsTr("Moodle"); active: root.activePortal === "moodle"; implicitHeight: 32; onClicked: root.openService("moodle") }
                BrutalButton { text: qsTr("Gmail"); active: root.activePortal === "gmail"; implicitHeight: 32; onClicked: root.openService("gmail") }

                BrutalButton {
                    id: morePortalsBtn
                    text: root.labelForKey(root.activePortal)
                    active: root.activePortal !== "moodle" && root.activePortal !== "gmail"
                    implicitHeight: 32
                    onClicked: moreMenu.open()
                    Menu {
                        id: moreMenu
                        y: morePortalsBtn.height + 4
                        width: 190
                        background: Rectangle { color: win.bgCard; border.width: 1; border.color: win.ruleStrong; radius: 8 }
                        MenuItem { text: qsTr("Google Classroom"); onTriggered: root.openService("classroom") }
                        MenuItem { text: qsTr("Google Drive"); onTriggered: root.openService("drive") }
                        MenuItem { text: qsTr("Google Docs"); onTriggered: root.openService("docs") }
                        MenuItem { text: qsTr("SICSR Timetable"); onTriggered: root.openService("timetable") }
                    }
                }

                BrutalButton { text: "←"; flat: true; implicitWidth: 30; implicitHeight: 30; leftPadding: 0; rightPadding: 0; enabled: webView.canGoBack; onClicked: webView.goBack() }
                BrutalButton {
                    text: "↻"
                    flat: true
                    implicitWidth: 30
                    implicitHeight: 30
                    leftPadding: 0
                    rightPadding: 0
                    onClicked: {
                        root.webLoaded = true;
                        var cur = webView.url.toString();
                        if (cur.length === 0 || cur === "about:blank") webView.url = root.urlForKey(root.activePortal);
                        else webView.reload();
                    }
                }

                BrutalField {
                    id: urlBar
                    Layout.fillWidth: true
                    implicitHeight: 32
                    text: root.webLoaded ? webView.url.toString() : root.urlForKey(root.activePortal)
                    placeholderText: "https://..."
                    onAccepted: {
                        root.webLoaded = true;
                        var u = text.trim();
                        if (u.indexOf("://") === -1) u = "https://" + u;
                        webView.url = u;
                    }
                }

                AccentButton {
                    visible: root.activePortal === "gmail" || root.isGmailInboxUrl(webView.url.toString())
                    text: qsTr("Sync Mail")
                    implicitHeight: 32
                    onClicked: root.extractGmailFromPage(false)
                }

                AccentButton {
                    visible: root.activePortal === "moodle" || root.isMoodleUrl(webView.url.toString())
                    text: qsTr("Sync Attendance")
                    implicitHeight: 32
                    onClicked: root.syncAttendanceFromMoodle()
                }

                BrutalButton {
                    visible: root.activePortal === "moodle" || root.isMoodleUrl(webView.url.toString())
                    text: qsTr("Sync Moodle")
                    implicitHeight: 32
                    onClicked: root.syncMoodleFromPage()
                }

                BrutalButton {
                    text: "↗"
                    flat: true
                    implicitWidth: 30
                    implicitHeight: 30
                    leftPadding: 0
                    rightPadding: 0
                    onClicked: {
                        var cur = webView.url.toString();
                        backend.openExternalUrl((cur && cur !== "about:blank") ? cur : root.urlForKey(root.activePortal));
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 2
            color: win.bgBase
            Rectangle {
                visible: webView.loading
                height: 2
                width: parent.width * (webView.loadProgress / 100.0)
                color: win.activeAccent
                Behavior on width { NumberAnimation { duration: 120 } }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            WebEngineView {
                id: webView
                anchors.fill: parent
                profile: persistentProfile
                visible: root.webLoaded
                settings.javascriptEnabled: true
                settings.localStorageEnabled: true
                settings.allowRunningInsecureContent: true
                settings.javascriptCanOpenWindows: true
                settings.javascriptCanAccessClipboard: true
                settings.focusOnNavigationEnabled: true

                onUrlChanged: {
                    var u = url.toString();
                    if (u && u !== "about:blank") urlBar.text = u;
                }

                onLoadingChanged: function(loadRequest) {
                    if (loadRequest.status === WebEngineView.LoadSucceededStatus) {
                        var u = webView.url.toString();
                        if (root.isGmailInboxUrl(u) || (root.isMoodleUrl(u) && u.indexOf("login") === -1))
                            autoExtractTimer.restart();
                    }
                }

                onNewWindowRequested: function(request) {
                    if (request.destination === WebEngineView.NewWindowInDialog
                        || request.destination === WebEngineView.NewWindowInTab
                        || request.destination === WebEngineView.NewWindowInBackgroundTab) {
                        root.popupOpen = true;
                        request.openIn(popupView);
                    } else {
                        webView.url = request.requestedUrl;
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 28
                visible: root.popupOpen
                color: win.bgBase
                border.width: 1
                border.color: win.activeAccent
                radius: 10
                z: 20

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    Item {
                        Layout.fillWidth: true
                        height: 40
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.ruleColor }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            Text { text: qsTr("Sign In"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            BrutalButton { text: qsTr("Close"); implicitHeight: 26; onClicked: { root.popupOpen = false; popupView.url = "about:blank"; } }
                        }
                    }
                    WebEngineView {
                        id: popupView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        profile: persistentProfile
                        settings.javascriptEnabled: true
                        settings.localStorageEnabled: true
                        settings.javascriptCanOpenWindows: true
                        onWindowCloseRequested: { root.popupOpen = false; popupView.url = "about:blank"; }
                    }
                }
            }

            ScrollView {
                id: portalWelcomeScroll
                anchors.fill: parent
                visible: !root.webLoaded
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    width: portalWelcomeScroll.availableWidth
                    height: Math.max(portalWelcomeScroll.height, portalCardRect.height + 48)

                    Rectangle {
                        id: portalCardRect
                        anchors.centerIn: parent
                        width: Math.min(500, parent.width - 48)
                        height: portalCardCol.implicitHeight + 56
                        radius: 12
                        color: win.bgCard
                        border.width: 1
                        border.color: win.ruleColor

                        ColumnLayout {
                            id: portalCardCol
                            anchors.centerIn: parent
                            width: parent.width - 56
                            spacing: 14

                            Text { text: qsTr("College Portal"); color: win.inkPrimary; font.family: win.uiFont; font.pixelSize: 18; font.weight: Font.Bold }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: win.inkSecondary
                                font.family: win.uiFont
                                font.pixelSize: 13
                                lineHeight: 1.45
                                text: qsTr("Sign in once with your college Google account. Session cookies stay saved across Moodle, Gmail, Classroom, Drive, and Docs.")
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 8
                                AccentButton { text: qsTr("Moodle"); onClicked: root.openService("moodle") }
                                BrutalButton { text: qsTr("Gmail"); onClicked: root.openService("gmail") }
                                BrutalButton { text: qsTr("Classroom"); onClicked: root.openService("classroom") }
                                BrutalButton { text: qsTr("Drive"); onClicked: root.openService("drive") }
                            }
                        }
                    }
                }
            }
        }
    }
}
