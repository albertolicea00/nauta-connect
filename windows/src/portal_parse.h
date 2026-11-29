// Pure parsing helpers for ETECSA captive portal HTML responses.
// PORTABLE: no windows.h — this file is compiled and tested on non-Windows
// hosts too. Keep it that way.
#pragma once

#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace nauta {

// Value of a hidden form input, matched by its name attribute.
std::optional<std::string> HiddenInputValue(const std::string& html, const std::string& name);

// Session handle required by LogoutServlet, present after a successful login.
std::optional<std::string> AttributeUuid(const std::string& html);

// Error message the portal reports through a JavaScript alert().
std::optional<std::string> AlertMessage(const std::string& html);

// Remaining time (HH:MM:SS, hours may exceed two digits).
std::optional<std::string> TimeString(const std::string& text);

// application/x-www-form-urlencoded helpers ('+', '@', '&', '=' must be escaped).
std::string UrlEncode(const std::string& value);
std::string EncodeForm(const std::vector<std::pair<std::string, std::string>>& form);

}  // namespace nauta
