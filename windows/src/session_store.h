// Persists everything except the password (that lives in the Credential
// Manager). Keeping the session on disk is what makes logout survive app
// restarts. Files live in %APPDATA%\NautaConnect\.
#pragma once

#include <optional>
#include <string>

#include "portal_client.h"

namespace nauta {

enum class Lang { kAuto, kEnglish, kSpanish };

class SessionStore {
public:
    // Session (session.ini)
    static std::optional<PortalSession> LoadSession();
    static void SaveSession(const PortalSession& session);
    static void ClearSession();

    // Preferences (settings.ini)
    static std::string LoadUsername();
    static void SaveUsername(const std::string& username);
    static Lang LoadLanguage();
    static void SaveLanguage(Lang lang);
};

}  // namespace nauta
