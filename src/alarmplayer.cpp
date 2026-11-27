#include "alarmplayer.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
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
        // Digital Radar: crisp high-audibility dual radar pulse
        totalSec = 1.25;
        notes = {
            {0.00, 0.16, 880.00, 0.35, 2.4},
            {0.19, 0.16, 1174.66, 0.35, 2.4},
            {0.48, 0.16, 880.00, 0.35, 2.4},
            {0.67, 0.28, 1174.66, 0.35, 2.8}
        };
    } else if (profile == "beacon") {
        // Deep Sub-Bell: rich low resonance + bright crystal overtone
        totalSec = 1.65;
        notes = {
            {0.00, 1.35, 329.63, 0.45, 2.2},
            {0.00, 1.15, 659.25, 0.25, 3.0},
            {0.34, 1.20, 493.88, 0.30, 2.5}
        };
    } else if (profile == "klaxon") {
        // Exam Urgent: unmistakable sharp triad alert
        totalSec = 1.35;
        notes = {
            {0.00, 0.19, 1046.50, 0.50, 2.0},
            {0.21, 0.19, 830.61, 0.50, 2.0},
            {0.44, 0.19, 1046.50, 0.50, 2.0},
            {0.65, 0.19, 830.61, 0.50, 2.0},
            {0.88, 0.40, 1318.51, 0.45, 2.4}
        };
    } else if (profile == "zen") {
        // Soft Pentatonic: clear morning chime recall chord
        totalSec = 1.60;
        notes = {
            {0.00, 0.48, 523.25, 0.22, 4.0},
            {0.20, 0.48, 659.25, 0.22, 4.0},
            {0.40, 0.55, 783.99, 0.22, 3.8},
            {0.62, 0.90, 1046.50, 0.24, 3.2}
        };
    } else {
        // Default "chime": crisp harmonic ascent (C5 -> E5 -> G5 -> C6)
        totalSec = 1.40;
        notes = {
            {0.00, 0.38, 523.25, 0.38, 4.0},
            {0.17, 0.38, 659.25, 0.38, 4.0},
            {0.34, 0.48, 783.99, 0.38, 3.8},
            {0.52, 0.84, 1046.50, 0.40, 3.4}
        };
    }

    const int totalSamples = static_cast<int>(sampleRate * totalSec);
    const double gain = std::clamp(volume, 0.15, 1.0) * 0.65;

    QByteArray pcm;
    pcm.resize(totalSamples * 2);
    char *raw = pcm.data();

    for (int i = 0; i < totalSamples; ++i) {
        const double t = static_cast<double>(i) / sampleRate;
        double mix = 0.0;
        for (const auto &n : notes) {
            if (t >= n.startSec && t < n.startSec + n.durSec) {
                const double local = t - n.startSec;
                const double attack = std::min(1.0, local / 0.008);
                const double decay = std::exp(-local * n.decayRate);
                const double wave = std::sin(2.0 * M_PI * n.freqHz * local)
                                    + n.harmonicGain * std::sin(4.0 * M_PI * n.freqHz * local)
                                    + (n.harmonicGain * 0.35) * std::sin(6.0 * M_PI * n.freqHz * local);
                mix += gain * attack * decay * wave;
            }
        }
        const double clamped = std::clamp(mix, -0.96, 0.96);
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

QString findAudioBinary() {
    for (const char *name : {"pw-play", "paplay", "aplay", "ffplay", "mpv"}) {
        const QString found = QStandardPaths::findExecutable(QLatin1String(name));
        if (!found.isEmpty())
            return found;
    }
    return {};
}
}  // namespace

AlarmPlayer::AlarmPlayer(const QString &dataDir, const QString &playBinaryOverride)
    : m_dataDir(dataDir),
      m_chimePath(dataDir + "/alarm-chime.wav") {
    if (!playBinaryOverride.isEmpty()) {
        m_playBinary = playBinaryOverride;
    } else {
        m_playBinary = findAudioBinary();
    }
}

AlarmPlayer::~AlarmPlayer() {
    stop();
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
    const bool stale = forceRegenerate
                       || !QFileInfo::exists(m_chimePath)
                       || QFileInfo(m_chimePath).size() < 4096
                       || std::abs(m_cachedVolume - m_volume) > 0.01
                       || m_cachedProfile != m_profile;
    if (!stale)
        return true;

    QDir().mkpath(QFileInfo(m_chimePath).absolutePath());
    QSaveFile out(m_chimePath);
    if (!out.open(QIODevice::WriteOnly))
        return false;
    out.write(buildWavForProfile(m_profile, m_volume));
    if (!out.commit())
        return false;

    m_cachedVolume = m_volume;
    m_cachedProfile = m_profile;
    return true;
}

void AlarmPlayer::stop() const {
    if (!m_activeProcess.isNull()) {
        if (m_activeProcess->state() != QProcess::NotRunning) {
            m_activeProcess->terminate();
            m_activeProcess->waitForFinished(120);
            if (!m_activeProcess.isNull() && m_activeProcess->state() != QProcess::NotRunning)
                m_activeProcess->kill();
        }
        if (!m_activeProcess.isNull())
            m_activeProcess->deleteLater();
        m_activeProcess.clear();
    }
}

bool AlarmPlayer::playChime() const {
    if (m_playBinary.isEmpty() || !ensureChimeFile(false))
        return false;

    stop();

    const QString binName = QFileInfo(m_playBinary).fileName();
    QStringList args;
    if (binName == "ffplay")
        args << "-nodisp" << "-autoexit" << "-loglevel" << "quiet" << m_chimePath;
    else if (binName == "mpv")
        args << "--no-video" << "--really-quiet" << m_chimePath;
    else
        args << m_chimePath;

    // Allow unit-test fake binaries invoked in temporary harnesses without QCoreApplication event loops
    if (binName != "pw-play" && binName != "paplay" && binName != "aplay" && binName != "ffplay" && binName != "mpv") {
        return QProcess::startDetached(m_playBinary, args);
    }

    auto *proc = new QProcess();
    QObject::connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                     proc, [this, proc](int, QProcess::ExitStatus) {
                         if (m_activeProcess == proc)
                             m_activeProcess = nullptr;
                         proc->deleteLater();
                     });
    proc->start(m_playBinary, args);
    if (!proc->waitForStarted(250)) {
        proc->deleteLater();
        return QProcess::startDetached(m_playBinary, args);
    }
    m_activeProcess = proc;
    return true;
}
