// Windows Credential Manager wrapper. The Nauta password never touches INI
// files, the registry, or logs.
#pragma once

#include <optional>
#include <string>

namespace nauta {

class Credentials {
public:
    static constexpr wchar_t kTarget[] = L"NautaConnect";

    static bool SavePassword(const std::string& username, const std::string& password);
    static std::optional<std::string> LoadPassword();
    static void DeletePassword();
};

}  // namespace nauta
