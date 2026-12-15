#include "updateverification.h"
#include "updateproduct.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QRegularExpression>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif
#include <memory>
#include <openssl/evp.h>

namespace {
bool numeric(const QString &value)
{
    static const QRegularExpression digits(QStringLiteral("\\A[0-9]+\\z"));
    return digits.match(value).hasMatch();
}

int compareNumber(const QString &left, const QString &right)
{
    if (left.size() != right.size())
        return left.size() > right.size() ? 1 : -1;
    return QString::compare(left, right, Qt::CaseSensitive);
}
}

namespace Update {
Version Version::parse(QString text)
{
    if (text.startsWith(QLatin1Char('v')))
        text.remove(0, 1);
    static const QRegularExpression version(QStringLiteral(
        "\\A(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)"
        "(?:-([0-9A-Za-z-]+(?:\\.[0-9A-Za-z-]+)*))?"
        "(?:\\+[0-9A-Za-z-]+(?:\\.[0-9A-Za-z-]+)*)?\\z"));
    const auto match = version.match(text);
    if (!match.hasMatch())
        return {};
    Version result{{match.captured(1), match.captured(2), match.captured(3)},
                   match.captured(4).split(QLatin1Char('.'), Qt::SkipEmptyParts)};
    for (const auto &part : result.pre) {
        if (part.size() > 1 && part.startsWith(QLatin1Char('0')) && numeric(part))
            return {};
    }
    return result;
}

int Version::compare(const Version &other) const
{
    if (!valid() || !other.valid())
        return int(valid()) - int(other.valid());
    for (int i = 0; i < 3; ++i) {
        if (const int result = compareNumber(core.at(i), other.core.at(i)); result != 0)
            return result;
    }
    if (pre.isEmpty() != other.pre.isEmpty())
        return pre.isEmpty() ? 1 : -1;
    // TABLETKA promotes dev builds to beta before the stable release.
    if (!pre.isEmpty() && !other.pre.isEmpty() && channel() != other.channel())
        return other.channel() - channel();
    for (qsizetype i = 0; i < qMin(pre.size(), other.pre.size()); ++i) {
        const auto &left = pre.at(i);
        const auto &right = other.pre.at(i);
        const bool leftNumeric = numeric(left);
        const bool rightNumeric = numeric(right);
        if (leftNumeric != rightNumeric)
            return leftNumeric ? -1 : 1;
        const int result = leftNumeric ? compareNumber(left, right) : QString::compare(left, right);
        if (result != 0)
            return result;
    }
    return (pre.size() > other.pre.size()) - (pre.size() < other.pre.size());
}

int Version::channel() const
{
    if (pre.isEmpty())
        return 0;
    return pre.first() == QStringLiteral("beta") || pre.first() == QStringLiteral("rc") ? 1 : 2;
}

bool verifySignature(const QByteArray &manifest, const QByteArray &signature, const QByteArray &key)
{
    if (key.size() != 32 || signature.size() != 64 || manifest.isEmpty())
        return false;
    const std::unique_ptr<EVP_PKEY, decltype(&EVP_PKEY_free)> publicKey(
        EVP_PKEY_new_raw_public_key(EVP_PKEY_ED25519, nullptr,
                                   reinterpret_cast<const unsigned char *>(key.constData()), key.size()), EVP_PKEY_free);
    const std::unique_ptr<EVP_MD_CTX, decltype(&EVP_MD_CTX_free)> context(EVP_MD_CTX_new(), EVP_MD_CTX_free);
    return publicKey && context && EVP_DigestVerifyInit(context.get(), nullptr, nullptr, nullptr, publicKey.get()) == 1
        && EVP_DigestVerify(context.get(), reinterpret_cast<const unsigned char *>(signature.constData()), signature.size(),
                            reinterpret_cast<const unsigned char *>(manifest.constData()), manifest.size()) == 1;
}

Package package(const QByteArray &manifest, const QString &version, const QString &name)
{
    const auto root = QJsonDocument::fromJson(manifest).object();
    if (root.value(QStringLiteral("schema")).toInt() != 1
        || root.value(QStringLiteral("version")).toString() != version)
        return {};
    const auto entry = root.value(QStringLiteral("packages")).toObject().value(name).toObject();
    const auto hash = entry.value(QStringLiteral("sha256")).toString();
    const auto size = entry.value(QStringLiteral("size")).toInteger();
    static const QRegularExpression sha256(QStringLiteral("\\A[0-9a-f]{64}\\z"));
    if (size <= 0 || size > 1024LL * 1024 * 1024 || !sha256.match(hash).hasMatch())
        return {};
    return {QByteArray::fromHex(hash.toLatin1()), size};
}

bool verifyFile(const QString &path, const Package &expected)
{
    QFile file(path);
    QCryptographicHash hash(QCryptographicHash::Sha256);
    return expected.size > 0 && file.size() == expected.size && file.open(QIODevice::ReadOnly)
        && hash.addData(&file) && hash.result() == expected.digest;
}

QString packageName()
{
    return QStringLiteral("TABLETKA-Linux-x86_64.tar.gz");
}

QUrl assetUrl(const QString &tag, const QString &name)
{
    return QUrl(QStringLiteral("https://github.com/Arlechino228/TABLETKA/releases/download/%1/%2")
                    .arg(QString::fromLatin1(QUrl::toPercentEncoding(tag)), name));
}

bool eligible(const Version &candidate, const Version &current, int channel)
{
    return candidate.valid() && current.valid() && candidate.channel() <= channel
        && candidate.compare(current) > 0;
}

QString selectRelease(const QJsonArray &releases, const Version &current, int channel, const QString &asset)
{
    auto best = current;
    QString selected;
    for (const auto &item : releases) {
        const auto release = item.toObject();
        const auto tag = release.value("tag_name").toString();
        const auto candidate = Version::parse(tag);
        if (!candidate.valid() || (!candidate.pre.isEmpty() && !QStringList{"dev","beta","rc"}.contains(candidate.pre.first()))
            || candidate.channel() > channel
            || (best.valid() && candidate.compare(best) <= 0) || release.value("draft").toBool()
            || (candidate.channel() == 0 && release.value("prerelease").toBool()))
            continue;
        QSet<QString> names;
        for (const auto &file : release.value("assets").toArray())
            names.insert(file.toObject().value("name").toString());
        if (!names.contains(asset) || !names.contains("TABLETKA-update.json") || !names.contains("TABLETKA-update.sig"))
            continue;
        best = candidate;
        selected = tag;
    }
    return selected;
}

QString packageName(const QString &mode)
{
#ifdef Q_PROCESSOR_X86_64
#ifdef Q_OS_WIN
    return mode == QStringLiteral("inno") ? QStringLiteral("TABLETKA-Setup-x64.exe")
                                           : QStringLiteral("TABLETKA-Portable-x64.zip");
#else
    Q_UNUSED(mode)
    return QStringLiteral("TABLETKA-Linux-x86_64.tar.gz");
#endif
#else
    Q_UNUSED(mode)
    return {};
#endif
}

Package windowsPackage(const QByteArray &manifest, const QString &version, const QString &mode)
{
    if (mode != QStringLiteral("inno") && mode != QStringLiteral("portable"))
        return {};
    const auto name = packageName(mode);
    const auto root = QJsonDocument::fromJson(manifest).object();
    const auto entry = root.value("packages").toObject().value(name).toObject();
    // Older Windows schema 1 releases contain only the asset size and digest.
    if (!root.contains("channel") && entry.size() == 2)
        return package(manifest, version, name);
    const auto candidate = Version::parse(version);
    const QStringList channels{"stable", "beta", "development"};
    if (!candidate.valid() || root.value("channel").toString() != channels.at(candidate.channel())
        || entry.value("platform").toString() != "windows" || entry.value("architecture").toString() != "x86_64"
        || entry.value("type").toString() != mode)
        return {};
    return package(manifest, version, name);
}

QString installMode(const QString &directory)
{
    const QDir root(directory);
    const QFileInfo target(directory);
    if (!target.isWritable() || target.isSymLink() || target.isJunction()
        || !QFileInfo(root.absoluteFilePath(QStringLiteral(".."))).isWritable())
        return {};
    const auto marked = [&root](const QString &name) {
        QFile marker(root.filePath(name));
        return !QFileInfo(marker).isSymLink() && marker.open(QIODevice::ReadOnly)
            && marker.read(32).trimmed() == "TABLETKA";
    };
#ifdef Q_OS_WIN
    if (marked(QStringLiteral("tabletka.inno"))) {
        // A probe must never create an uninstall key for an unregistered copy.
        constexpr auto subkey = L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\TABLETKA_is1";
        wchar_t path[32768] = {};
        DWORD bytes = sizeof(path);
        if (RegGetValueW(HKEY_CURRENT_USER, subkey, L"InstallLocation",
                         RRF_RT_REG_SZ | RRF_SUBKEY_WOW6464KEY, nullptr, path, &bytes) != ERROR_SUCCESS
            || !path[0])
            return {};
        const auto location = QDir::cleanPath(QDir::fromNativeSeparators(QString::fromWCharArray(path)));
        return location.compare(root.absolutePath(), Qt::CaseInsensitive) == 0 ? QStringLiteral("inno") : QString();
    }
#endif
    if (marked(QStringLiteral("tabletka.portable")))
        return QStringLiteral("portable");
    return {};
}

void acknowledgeStartup()
{
    const auto args = QCoreApplication::arguments();
    const auto index = args.indexOf(QStringLiteral("--update-health"));
    if (index < 0 || index + 2 >= args.size() || args.at(index + 2) != QStringLiteral(TABLETKA_VERSION))
        return;
    QFile marker(args.at(index + 1));
    if (!marker.exists() && marker.open(QIODevice::WriteOnly | QIODevice::NewOnly))
        marker.write(TABLETKA_VERSION);
}
}
