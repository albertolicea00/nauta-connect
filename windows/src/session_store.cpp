#include "session_store.h"

#include <windows.h>
#include <shlobj.h>

#include <cstdlib>

namespace nauta {

namespace {

constexpr wchar_t kSessionSection[] = L"session";
constexpr wchar_t kSettingsSection[] = L"settings";

std::wstring Widen(const std::string& utf8) {
    if (utf8.empty()) return {};
    const int size = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
    std::wstring out(static_cast<size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), size);
    out.resize(out.find(L'\0'));
    return out;
}

std::string Narrow(const std::wstring& wide) {
    if (wide.empty()) return {};
    const int size = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, nullptr, 0, nullptr, nullptr);
    std::string out(static_cast<size_t>(size), '\0');
    WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, out.data(), size, nullptr, nullptr);
    out.resize(out.find('\0'));
    return out;
}

// %APPDATA%\NautaConnect\<name>, creating the directory on first use.
std::wstring IniPath(const wchar_t* name) {
    wchar_t appdata[MAX_PATH] = L"";
    if (FAILED(SHGetFolderPathW(nullptr, CSIDL_APPDATA, nullptr, SHGFP_TYPE_CURRENT, appdata))) {
        return name;
    }
    std::wstring dir = std::wstring(appdata) + L"\\NautaConnect";
    CreateDirectoryW(dir.c_str(), nullptr);
    return dir + L"\\" + name;
}

std::wstring SessionIni() { return IniPath(L"session.ini"); }
std::wstring SettingsIni() { return IniPath(L"settings.ini"); }

std::string ReadValue(const std::wstring& file, const wchar_t* section, const wchar_t* key) {
    wchar_t buffer[512] = L"";
    GetPrivateProfileStringW(section, key, L"", buffer, 512, file.c_str());
    return Narrow(buffer);
}

void WriteValue(const std::wstring& file, const wchar_t* section, const wchar_t* key,
                const std::string& value) {
    WritePrivateProfileStringW(section, key, Widen(value).c_str(), file.c_str());
}

}  // namespace

std::optional<PortalSession> SessionStore::LoadSession() {
    const std::wstring file = SessionIni();
    PortalSession session;
    session.username = ReadValue(file, kSessionSection, L"username");
    session.csrfhw = ReadValue(file, kSessionSection, L"csrfhw");
    session.wlanuserip = ReadValue(file, kSessionSection, L"wlanuserip");
    session.attribute_uuid = ReadValue(file, kSessionSection, L"attribute_uuid");
    session.login_time = static_cast<std::time_t>(
        std::strtoll(ReadValue(file, kSessionSection, L"login_time").c_str(), nullptr, 10));
    if (session.username.empty() || session.attribute_uuid.empty()) {
        return std::nullopt;
    }
    return session;
}

void SessionStore::SaveSession(const PortalSession& session) {
    const std::wstring file = SessionIni();
    WriteValue(file, kSessionSection, L"username", session.username);
    WriteValue(file, kSessionSection, L"csrfhw", session.csrfhw);
    WriteValue(file, kSessionSection, L"wlanuserip", session.wlanuserip);
    WriteValue(file, kSessionSection, L"attribute_uuid", session.attribute_uuid);
    WriteValue(file, kSessionSection, L"login_time", std::to_string(session.login_time));
}

void SessionStore::ClearSession() {
    // Removing the whole section wipes every stored token.
    WritePrivateProfileStringW(kSessionSection, nullptr, nullptr, SessionIni().c_str());
}

std::string SessionStore::LoadUsername() {
    return ReadValue(SettingsIni(), kSettingsSection, L"username");
}

void SessionStore::SaveUsername(const std::string& username) {
    WriteValue(SettingsIni(), kSettingsSection, L"username", username);
}

Lang SessionStore::LoadLanguage() {
    const std::string lang = ReadValue(SettingsIni(), kSettingsSection, L"lang");
    if (lang == "en") return Lang::kEnglish;
    if (lang == "es") return Lang::kSpanish;
    return Lang::kAuto;
}

void SessionStore::SaveLanguage(Lang lang) {
    const char* value = lang == Lang::kEnglish ? "en" : lang == Lang::kSpanish ? "es" : "auto";
    WriteValue(SettingsIni(), kSettingsSection, L"lang", value);
}

}  // namespace nauta
