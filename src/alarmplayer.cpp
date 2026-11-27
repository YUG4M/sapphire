#include "alarmplayer.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QtEndian>
#include <algorithm>
#include <cmath>

namespace {
struct ToneNote {
    double startSec;
    double durSec;
    double freqHz;
    double harmonicGain;
    double decayRate;
};

QByteArray buildWavForProfile(const QString &profile, double volume) {
    constexpr int sampleRate = 44100;
    double totalSec = 1.40;
    QVector<ToneNote> notes;

    if (profile == "pulse") {
        // Digital Radar: sharp dual-tone brutalist pulse
        totalSec = 1.20;
        notes = {
            {0.00, 0.14, 880.00, 0.15, 3.0},
            {0.18, 0.14, 1174.66, 0.15, 3.0},
            {0.46, 0.14, 880.00, 0.15, 3.0},
            {0.64, 0.22, 1174.66, 0.15, 3.5}
        };
    } else if (profile == "beacon") {
        // Deep Sub-Bell: calm, warm low resonance + crystal overtone
        totalSec = 1.65;
        notes = {
            {0.00, 1.40, 261.63, 0.40, 2.2},
            {0.00, 1.10, 523.25, 0.20, 3.4},
            {0.35, 1.15, 392.00, 0.25, 2.8}
        };
    } else if (profile == "klaxon") {
        // Exam Urgent: high-contrast triad alert
        totalSec = 1.30;
        notes = {
            {0.00, 0.18, 987.77, 0.45, 2.5},
            {0.20, 0.18, 783.99, 0.45, 2.5},
            {0.42, 0.18, 987.77, 0.45, 2.5},
            {0.62, 0.18, 783.99, 0.45, 2.5},
            {0.84, 0.36, 1318.51, 0.40, 3.0}
        };
    } else if (profile == "zen") {
        // Soft Pentatonic: gentle marimba-like morning recall chord
        totalSec = 1.60;
        notes = {
            {0.00, 0.45, 440.00, 0.12, 4.8},
            {0.22, 0.45, 523.25, 0.12, 4.8},
            {0.44, 0.50, 659.25, 0.12, 4.5},
            {0.68, 0.85, 880.00, 0.14, 3.8}
        };
    } else {
        // Default "chime": crisp harmonic ascent (C5 -> E5 -> G5 -> C6)
        totalSec = 1.35;
        notes = {
            {0.00, 0.35, 523.25, 0.30, 5.2},
            {0.18, 0.35, 659.25, 0.30, 5.2},
            {0.36, 0.45, 783.99, 0.30, 5.0},
            {0.56, 0.78, 1046.50, 0.30, 4.6}
        };
    }

    const int totalSamples = static_cast<int>(sampleRate * totalSec);
    const double gain = std::clamp(volume, 0.15, 1.0) * 0.32;

    QByteArray pcm;
    pcm.resize(totalSamples * 2);
    char *raw = pcm.data();

    for (int i = 0; i < totalSamples; ++i) {
        const double t = static_cast<double>(i) / sampleRate;
        double mix = 0.0;
        for (const auto &n : notes) {
            if (t >= n.startSec && t < n.startSec + n.durSec) {
                const double local = t - n.startSec;
                const double attack = std::min(1.0, local / 0.012);
                const double decay = std::exp(-local * n.decayRate);
                const double wave = std::sin(2.0 * M_PI * n.freqHz * local)
                                    + n.harmonicGain * std::sin(4.0 * M_PI * n.freqHz * local);
                mix += gain * attack * decay * wave;
            }
        }
        const double clamped = std::clamp(mix, -0.95, 0.95);
        const qint16 sample = static_cast<qint16>(clamped * 32767.0);
        qToLittleEndian<qint16>(sample, reinterpret_cast<uchar *>(raw + i * 2));
    }

    QByteArray wav;
    wav.reserve(44 + pcm.size());
    auto appendU32 = [&](quint32 v) {
        char buf[4];
        qToLittleEndian<quint32>(v, reinterpret_cast<uchar *>(buf));
        wav.append(buf, 4);
    };
    auto appendU16 = [&](quint16 v) {
        char buf[2];
        qToLittleEndian<quint16>(v, reinterpret_cast<uchar *>(buf));
        wav.append(buf, 2);
    };

    wav.append("RIFF", 4);
    appendU32(static_cast<quint32>(36 + pcm.size()));
    wav.append("WAVE", 4);
    wav.append("fmt ", 4);
    appendU32(16);
    appendU16(1);
    appendU16(1);
    appendU32(sampleRate);
    appendU32(sampleRate * 2);
    appendU16(2);
    appendU16(16);
    wav.append("data", 4);
    appendU32(static_cast<quint32>(pcm.size()));
    wav.append(pcm);
    return wav;
}
}  // namespace

AlarmPlayer::AlarmPlayer(const QString &dataDir, const QString &playBinaryOverride)
    : m_dataDir(dataDir),
      m_chimePath(dataDir + "/alarm-chime.wav") {
    if (!playBinaryOverride.isEmpty()) {
        m_playBinary = playBinaryOverride;
    } else {
        m_playBinary = QStandardPaths::findExecutable("pw-play");
        if (m_playBinary.isEmpty())
            m_playBinary = QStandardPaths::findExecutable("paplay");
    }
}

QStringList AlarmPlayer::availableProfiles() {
    return {"chime", "pulse", "beacon", "klaxon", "zen"};
}

void AlarmPlayer::setSoundProfile(const QString &profile) {
    const QString clean = availableProfiles().contains(profile) ? profile : QStringLiteral("chime");
    if (m_profile == clean)
        return;
    m_profile = clean;
    m_chimePath = m_dataDir + "/alarm-" + m_profile + ".wav";
}

void AlarmPlayer::setVolume(double volume) {
    m_volume = std::clamp(volume, 0.15, 1.0);
}

bool AlarmPlayer::ensureChimeFile(bool forceRegenerate) const {
    if (!forceRegenerate && QFileInfo::exists(m_chimePath))
        return true;
    QDir().mkpath(QFileInfo(m_chimePath).absolutePath());
    QSaveFile out(m_chimePath);
    if (!out.open(QIODevice::WriteOnly))
        return false;
    out.write(buildWavForProfile(m_profile, m_volume));
    return out.commit();
}

bool AlarmPlayer::playChime() const {
    if (m_playBinary.isEmpty() || !ensureChimeFile(false))
        return false;
    return QProcess::startDetached(m_playBinary, {m_chimePath});
}
