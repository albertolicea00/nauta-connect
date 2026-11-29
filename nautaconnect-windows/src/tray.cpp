#include "tray.h"

#include <cwchar>

namespace nauta {

void TrayIcon::Add(HWND owner, HICON icon, const std::wstring& tooltip) {
    nid_ = {};
    nid_.cbSize = sizeof(nid_);
    nid_.hWnd = owner;
    nid_.uID = 1;
    nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    nid_.uCallbackMessage = WM_TRAYICON;
    nid_.hIcon = icon;
    wcsncpy_s(nid_.szTip, tooltip.c_str(), _TRUNCATE);
    added_ = Shell_NotifyIconW(NIM_ADD, &nid_) != FALSE;
}

void TrayIcon::SetTooltip(const std::wstring& tooltip) {
    if (!added_) return;
    nid_.uFlags = NIF_TIP;
    wcsncpy_s(nid_.szTip, tooltip.c_str(), _TRUNCATE);
    Shell_NotifyIconW(NIM_MODIFY, &nid_);
}

void TrayIcon::Remove() {
    if (added_) {
        Shell_NotifyIconW(NIM_DELETE, &nid_);
        added_ = false;
    }
}

}  // namespace nauta
