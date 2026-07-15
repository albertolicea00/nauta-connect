// Thin wrapper around Shell_NotifyIcon.
#pragma once

#include <windows.h>
#include <shellapi.h>

#include <string>

namespace nauta {

// Sent to the owner window for tray mouse events (lParam = mouse message).
constexpr UINT WM_TRAYICON = WM_APP + 1;

class TrayIcon {
public:
    void Add(HWND owner, HICON icon, const std::wstring& tooltip);
    void SetTooltip(const std::wstring& tooltip);
    void Remove();

private:
    NOTIFYICONDATAW nid_ = {};
    bool added_ = false;
};

}  // namespace nauta
