#pragma once

#include <QString>
#include <QStringList>

// Generates and plays synthesized multi-profile harmonic/alert alarm WAVs without external assets.
class AlarmPlayer {
public:
    explicit AlarmPlayer(const QString &dataDir, const QString &playBinaryOverride = {});

    QString chimePath() const { return m_chimePath; }
    QString soundProfile() const { return m_profile; }
    double volume() const { return m_volume; }

    void setSoundProfile(const QString &profile);
    void setVolume(double volume);

    static QStringList availableProfiles();
    bool ensureChimeFile(bool forceRegenerate = false) const;
    bool playChime() const;

private:
    QString m_dataDir;
    QString m_chimePath;
    QString m_playBinary;
    QString m_profile = "chime";
    double m_volume = 0.85;
};
