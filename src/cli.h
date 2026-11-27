#pragma once

#include <QString>
#include <QStringList>

namespace Cli {
// Returns true if the command was handled as a headless CLI subcommand and the
// process should exit with *exitCode without starting the GUI.
bool isHeadlessCommand(const QStringList &args);
int run(int argc, char *argv[], const QString &dataDir = {});
}  // namespace Cli
