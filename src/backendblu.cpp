#include "backend.h"
#include <QJsonArray>
#include <algorithm>

void Backend::setBluActiveCourseId(const QString &id) {
    if ((!id.isEmpty() && !findCourse(id)) || id == m_bluActiveCourseId) return;
    m_bluActiveCourseId = id;
    // Attachments belong to the conversation in which they were selected.
    m_bluAttachments.clear();
    emit bluChanged();
}
QVariantList Backend::bluMessages() const {
    QVariantList messages;
    for (const auto &v : m_bluMessages)
        if (v.toMap().value("conversationId").toString() == m_bluActiveCourseId) messages.append(v);
    return messages;
}
QVariantList Backend::bluDrafts() const {
    QVariantList drafts;
    for (const auto &v : m_bluDrafts)
        if (v.toMap().value("courseId").toString() == m_bluActiveCourseId) drafts.append(v);
    return drafts;
}
QString Backend::bluConnectionStatus() const {
    if (m_bluBusy || m_aiBusy) return tr("Working…");
    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) return tr("Offline · local summaries only");
    if (!m_bluConnectionError.isEmpty()) return tr("Last AI request failed · check Settings");
    return tr("AI configured · connection checked on request");
}
void Backend::createBluDraft(const QString &kind, const QString &courseId, const QString &title,
                              const QString &body, bool external) {
    if (body.trimmed().isEmpty()) return;
    m_bluDrafts.append(QVariantMap{{"id", makeId()}, {"kind", kind}, {"courseId", courseId},
        {"title", title}, {"body", body}, {"wantsExternalFile", external}});
    saveToDisk(); emit bluChanged(); emit bluDraftReady(courseId);
}
void Backend::updateBluDraft(const QString &id, const QString &title, const QString &body) {
    for (auto &v : m_bluDrafts) {
        auto draft = v.toMap(); if (draft.value("id").toString() != id) continue;
        draft["title"] = title; draft["body"] = body; v = draft;
        saveToDisk(); emit bluChanged(); return;
    }
}
void Backend::discardBluDraft(const QString &id) {
    for (int i = 0; i < m_bluDrafts.size(); ++i) {
        if (m_bluDrafts[i].toMap().value("id").toString() != id) continue;
        m_bluDrafts.removeAt(i); saveToDisk(); emit bluChanged(); return;
    }
}
bool Backend::applyBluDraft(const QString &id) {
    for (int i = 0; i < m_bluDrafts.size(); ++i) {
        const auto draft = m_bluDrafts[i].toMap();
        if (draft.value("id").toString() != id) continue;
        const QString courseId = draft.value("courseId").toString();
        if (!courseId.isEmpty() && !findCourse(courseId)) { setError(tr("This draft's course was removed.")); return false; }
        const QString body = draft.value("body").toString().trimmed();
        if (body.isEmpty()) { setError(tr("The draft is empty.")); return false; }
        if (draft.value("kind").toString() == "flashcards") {
            const auto pairs = extractFlashcardsFromMarkdown(body);
            if (pairs.isEmpty()) { setError(tr("Use Question :: Answer lines in the flashcard draft.")); return false; }
            pushUndoSnapshot();
            int count = 0;
            for (const auto &pair : pairs) {
                const bool exists = std::any_of(m_flashcards.cbegin(), m_flashcards.cend(), [&](const Flashcard &f) {
                    return f.courseId == courseId && f.front == pair.first && f.back == pair.second;
                });
                if (exists) continue;
                Flashcard f; f.id = makeId(); f.courseId = courseId; f.front = pair.first; f.back = pair.second;
                f.nextReviewDate = now().date().toString(Qt::ISODate); m_flashcards.append(f); ++count;
            }
            m_bluDrafts.removeAt(i);
            if (!commitMutation()) return false;
            emit bluChanged();
            setStatus(tr("Saved %n flashcards. Undo is available.", "", count)); return true;
        }
        const QString title = draft.value("title").toString().trimmed();
        const QString noteId = saveNoteAndConsumeDraft({}, courseId, title, body, id);
        if (noteId.isEmpty()) return false;
        emit bluChanged();
        QString external;
        if (draft.value("wantsExternalFile").toBool()) external = exportStudyGuideFile(courseId, title, body, false);
        emit openStudyNoteRequested(noteId, courseId, title, external, m_bluAutoGuideToStudy);
        if (!draft.value("wantsExternalFile").toBool() || !external.isEmpty())
            setStatus(tr("Saved the reviewed study note and its recall cards. Undo is available."));
        return true;
    }
    return false;
}

void Backend::setBluPaneRatio(double ratio) {
    m_bluPaneRatio = std::clamp(ratio, 0.25, 0.6); saveToDisk(); emit settingsChanged();
}
