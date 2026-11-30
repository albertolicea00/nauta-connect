// In-code bilingual (EN/ES) string table. A missing translation breaks the
// build (arrays are sized by Str::kCount), never the runtime.
#pragma once

#include "session_store.h"

namespace nauta {

enum class Str {
    kStatusConnected,
    kStatusDisconnected,
    kStatusNotOnNetwork,
    kStatusWorking,
    kConnect,
    kDisconnect,
    kTimeLeft,
    kSessionTime,
    kRefreshTimeLeft,
    kSettings,
    kExit,
    kSettingsTitle,
    kUsernameLabel,
    kPasswordLabel,
    kLanguageLabel,
    kLanguageAuto,
    kSave,
    kCancel,
    kAppName,
    kMissingCredentials,
    kCliUnavailable,
    kInvalidPassword,
    kStatusUnknown,
    kStatusExhausted,
    kCount,
};

// Applies the language override ("auto" follows the Windows UI language).
void SetLanguage(Lang lang);

// Localized string for the current language. Never returns null.
const wchar_t* T(Str id);

}  // namespace nauta
