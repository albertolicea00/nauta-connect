// Modal settings dialog: credentials + language.
#pragma once

#include <windows.h>

namespace nauta {

// Returns true when the user saved (credentials/language may have changed).
bool ShowSettingsDialog(HINSTANCE instance, HWND parent);

}  // namespace nauta
