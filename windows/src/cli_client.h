#pragma once

#include <optional>
#include <string>

namespace nauta {

struct CliStatus {
    enum class State { kInactive, kActive, kUnknown, kExhausted };
    State state;
    std::optional<long long> elapsed_seconds;
    std::string remaining;
};

class CliClient {
public:
    CliStatus Status() const;
    void Login(const std::string& username, const std::string& password) const;
    void Logout() const;
};

}  // namespace nauta
