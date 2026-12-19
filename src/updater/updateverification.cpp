#include <algorithm>
#include "updateverification.h"
#include "updateproduct.h"

#include <QCryptographicHash>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QRegularExpression>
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

QStringList releaseCandidates(const QJsonArray &releases, int channel, const QString &asset)
{
    QStringList tags;
    for (const auto &item : releases) {
        const auto release = item.toObject();
        const auto tag = release.value("tag_name").toString();
        const auto candidate = Version::parse(tag);
        if (!candidate.valid() || candidate.channel() > channel || release.value("draft").toBool()
            || (candidate.channel() == 0 && release.value("prerelease").toBool()))
            continue;
        QSet<QString> names;
        for (const auto &file : release.value("assets").toArray())
            names.insert(file.toObject().value("name").toString());
        if (names.contains(asset) && names.contains("TABLETKA-update.json") && names.contains("TABLETKA-update.sig"))
            tags.append(tag);
    }
    std::stable_sort(tags.begin(), tags.end(), [](const QString &left, const QString &right) {
        return Version::parse(left).compare(Version::parse(right)) > 0;
    });
    tags.removeDuplicates();
    return tags;
}

QString selectRelease(const QJsonArray &releases, const Version &current, int channel, const QString &asset)
{
    const auto tags = releaseCandidates(releases, channel, asset);
    return !tags.isEmpty() && eligible(Version::parse(tags.first()), current, channel) ? tags.first() : QString();
}

Package linuxPackage(const QByteArray &manifest, const QString &version, const QString &tag,
                     const QString &architecture, const QString &abi)
{
    const auto root = QJsonDocument::fromJson(manifest).object();
    const auto candidate = Version::parse(version);
    if (!candidate.valid() || abi.isEmpty() || architecture != QStringLiteral("x86_64"))
        return {};
    const auto entry = root.value("packages").toObject().value(packageName()).toObject();
    const QStringList channels{"stable", "beta", "development"};
    if (root.value("channel").toString() != channels.at(candidate.channel())
        || entry.value("platform").toString() != "linux" || entry.value("architecture").toString() != architecture
        || entry.value("type").toString() != "local-desktop" || entry.value("abi").toString() != abi
        || entry.value("settingsEpoch").toInt() != TABLETKA_SETTINGS_EPOCH
        || entry.value("url").toString() != assetUrl(tag, packageName()).toString())
        return {};
    return package(manifest, version, packageName());
}
}
