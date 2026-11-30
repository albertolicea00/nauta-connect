#include "cli_client.h"
#include "i18n.h"

#include <exception>
#include <iostream>

int main() {
    nauta::SetLanguage(nauta::Lang::kEnglish);
    nauta::CliClient client;
    try {
        const auto status = client.Status();
        if (status.state != nauta::CliStatus::State::kInactive ||
            status.elapsed_seconds || !status.remaining.empty()) {
            std::cerr << "Expected a clean CLI session directory\n";
            return 1;
        }
        client.Logout();
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
    std::cout << "Bundled CLI status and idempotent logout passed\n";
    return 0;
}
