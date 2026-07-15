#include "portal_parse.h"

#include <regex>

namespace nauta {

namespace {

std::optional<std::string> FirstMatch(const std::string& text, const std::regex& re) {
    std::smatch match;
    if (std::regex_search(text, match, re) && match.size() > 1) {
        return match[1].str();
    }
    return std::nullopt;
}

std::string EscapeForRegex(const std::string& value) {
    static const std::regex kSpecial(R"([.^$|()\[\]{}*+?\\])");
    return std::regex_replace(value, kSpecial, R"(\$&)");
}

}  // namespace

std::optional<std::string> HiddenInputValue(const std::string& html, const std::string& name) {
    const std::regex re("name=[\"']" + EscapeForRegex(name) + "[\"'][^>]*?value=[\"']([^\"']*)[\"']");
    return FirstMatch(html, re);
}

std::optional<std::string> AttributeUuid(const std::string& html) {
    static const std::regex re("ATTRIBUTE_UUID=([A-Fa-f0-9]+)");
    return FirstMatch(html, re);
}

std::optional<std::string> AlertMessage(const std::string& html) {
    static const std::regex re("alert\\s*\\(\\s*[\"']([^\"']+)[\"']");
    return FirstMatch(html, re);
}

std::optional<std::string> TimeString(const std::string& text) {
    static const std::regex re("(\\d{1,3}:\\d{2}:\\d{2})");
    return FirstMatch(text, re);
}

std::string UrlEncode(const std::string& value) {
    static const char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(value.size() * 3);
    for (unsigned char c : value) {
        const bool unreserved = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                                (c >= '0' && c <= '9') || c == '-' || c == '.' ||
                                c == '_' || c == '*';
        if (unreserved) {
            out.push_back(static_cast<char>(c));
        } else {
            out.push_back('%');
            out.push_back(kHex[c >> 4]);
            out.push_back(kHex[c & 0x0F]);
        }
    }
    return out;
}

std::string EncodeForm(const std::vector<std::pair<std::string, std::string>>& form) {
    std::string out;
    for (const auto& [key, value] : form) {
        if (!out.empty()) {
            out.push_back('&');
        }
        out += UrlEncode(key);
        out.push_back('=');
        out += UrlEncode(value);
    }
    return out;
}

}  // namespace nauta
