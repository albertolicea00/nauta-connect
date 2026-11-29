// Left-click popup near the tray: status, ticking session timer, time left,
// and the connect/disconnect + settings buttons.
#pragma once

#include <windows.h>

#include <string>

namespace nauta {

// Snapshot of everything the flyout renders.
struct FlyoutState {
    bool connected = false;
    bool busy = false;
    std::wstring status;     // localized status line
    std::wstring elapsed;    // H:MM:SS, empty when disconnected
    std::wstring time_left;  // HH:MM:SS or an em dash
};

class Flyout {
public:
    // Posted to the owner window; wParam = one of Action.
    static constexpr UINT WM_ACTION = WM_APP + 2;
    enum Action { kToggleConnection = 1, kOpenSettings = 2 };

    void Create(HINSTANCE instance, HWND owner);
    void Destroy();
    void Toggle();
    void Hide();
    void Update(const FlyoutState& state);

private:
    static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp);
    void OnPaint();
    void Layout();
    void ShowNearTray();

    HWND hwnd_ = nullptr;
    HWND owner_ = nullptr;
    HWND toggle_button_ = nullptr;
    HWND settings_button_ = nullptr;
    HFONT status_font_ = nullptr;
    HFONT elapsed_font_ = nullptr;
    FlyoutState state_;
};

}  // namespace nauta
