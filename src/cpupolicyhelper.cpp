#include "cpupolicy.h"

#include <QCoreApplication>
#include <QRegularExpression>
#include <cstdio>
#include <unistd.h>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    if (::geteuid() != 0 || args.size() < 3 || args.size() > 7 || args.size() % 2 != 1)
        return 2;
    QVariantMap values;
    static const QRegularExpression token(QStringLiteral("^[a-z0-9_]{1,32}$"));
    for (int index = 1; index < args.size(); index += 2) {
        const auto key = args[index];
        const auto value = args[index + 1];
        if ((key != "boost" && key != "epp" && key != "governor") || values.contains(key) || !token.match(value).hasMatch())
            return 2;
        values.insert(key, value);
    }
    const auto result = CpuPolicy::apply(CpuPolicy::systemRoot, values);
    if (result.isEmpty())
        return 0;
    std::fprintf(stderr, "%s\n", qPrintable(result));
    return 1;
}
