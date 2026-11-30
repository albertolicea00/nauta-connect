// NautaConnect for Windows — tray app entry point and state machine.
//
// UI runs on the main thread. Every portal operation (login/logout/time-left)
// runs on a detached worker thread and posts its result back to the hidden
// message window, so the tray never freezes.
#include <windows.h>

#include <algorithm>
#include <chrono>
#include <memory>
#include <optional>
#include <string>
#include <thread>

#include "../res/resource.h"
#include "cli_client.h"
#include "credentials.h"
#include "flyout.h"
#include "i18n.h"
#include "portal_client.h"
#include "session_store.h"
#include "settings_dlg.h"
#include "tray.h"

namespace nauta {
namespace {

// Worker → UI thread notification. lParam owns a heap-allocated OpResult.
constexpr UINT WM_APP_OP_DONE = WM_APP + 3;

constexpr UINT_PTR kTimerId = 1;

constexpr int IDM_STATUS = 100;
constexpr int IDM_TIMELEFT = 101;
constexpr int IDM_TOGGLE = 102;
constexpr int IDM_REFRESH = 103;
constexpr int IDM_SETTINGS = 104;
constexpr int IDM_EXIT = 105;

enum class Op { kLogin, kLogout, kStatus };
enum class State { kDisconnected, kConnecting, kConnected, kDisconnecting };

struct OpResult {
    Op op;
    bool ok = false;
    std::string error;
    std::optional<CliStatus> status;
};

HINSTANCE g_instance;
HWND g_hwnd;
TrayIcon g_tray;
Flyout g_flyout;
CliClient g_client;

State g_state = State::kDisconnected;
std::optional<PortalSession> g_legacy;
std::optional<CliStatus> g_status;
bool g_status_pending = false;
unsigned g_ticks = 0;
std::chrono::steady_clock::time_point g_status_at;
std::wstring g_time_left;

std::wstring Widen(const std::string& utf8) {
    if (utf8.empty()) return {};
    const int size = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
    std::wstring out(static_cast<size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), size);
    out.resize(out.find(L'\0'));
    return out;
}

std::wstring FormatElapsed() {
    long long total = 0;
    if (g_status && g_status->state != CliStatus::State::kInactive) {
        if (!g_status->elapsed_seconds) return {};
        total = *g_status->elapsed_seconds;
        if (g_status->state == CliStatus::State::kActive) {
            total += std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::steady_clock::now() - g_status_at).count();
        }
    } else if (g_legacy) {
        total = std::max(0LL, static_cast<long long>(std::time(nullptr) - g_legacy->login_time));
    } else {
        return {};
    }
    wchar_t buffer[32];
    swprintf_s(buffer, L"%lld:%02lld:%02lld", total / 3600, (total % 3600) / 60, total % 60);
    return buffer;
}

std::wstring StatusLine() {
    switch (g_state) {
        case State::kConnected:
            if (g_status && g_status->state == CliStatus::State::kUnknown) return T(Str::kStatusUnknown);
            if (g_status && g_status->state == CliStatus::State::kExhausted) return T(Str::kStatusExhausted);
            return T(Str::kStatusConnected);
        case State::kDisconnected:
            return T(Str::kStatusDisconnected);
        default:
            return T(Str::kStatusWorking);
    }
}

void PostResult(std::unique_ptr<OpResult> result) {
    if (!PostMessageW(g_hwnd, WM_APP_OP_DONE, 0, reinterpret_cast<LPARAM>(result.get()))) {
        return;  // window gone; leak-free shutdown path handles this in practice
    }
    result.release();  // ownership transferred to the message loop
}

void RefreshUi() {
    const bool busy = g_status_pending || g_state == State::kConnecting || g_state == State::kDisconnecting;

    std::wstring tooltip = L"NautaConnect — " + StatusLine();
    if (g_state == State::kConnected) {
        const auto elapsed = FormatElapsed();
        if (!elapsed.empty()) tooltip += L" " + elapsed;
    }
    g_tray.SetTooltip(tooltip);

    FlyoutState flyout;
    flyout.connected = g_state == State::kConnected;
    flyout.busy = busy;
    flyout.status = StatusLine();
    flyout.elapsed = FormatElapsed();
    flyout.time_left = g_time_left;
    g_flyout.Update(flyout);
}

void ShowError(const std::wstring& message) {
    MessageBoxW(g_hwnd, message.c_str(), T(Str::kAppName), MB_OK | MB_ICONWARNING | MB_SETFOREGROUND);
}

void StartStatusQuery() {
    if (g_status_pending || g_state == State::kConnecting || g_state == State::kDisconnecting) return;
    g_status_pending = true;
    std::thread([] {
        auto result = std::make_unique<OpResult>();
        result->op = Op::kStatus;
        try {
            result->status = g_client.Status();
            result->ok = true;
        } catch (const std::exception& e) {
            result->error = e.what();
        }
        PostResult(std::move(result));
    }).detach();
}

void StartConnect() {
    const std::string username = SessionStore::LoadUsername();
    const auto password = Credentials::LoadPassword();
    if (username.empty() || !password) {
        ShowError(T(Str::kMissingCredentials));
        PostMessageW(g_hwnd, Flyout::WM_ACTION, Flyout::kOpenSettings, 0);
        return;
    }

    g_state = State::kConnecting;
    RefreshUi();

    const std::string pass = *password;
    std::thread([username, pass] {
        auto result = std::make_unique<OpResult>();
        result->op = Op::kLogin;
        try {
            g_client.Login(username, pass);
            result->ok = true;
        } catch (const std::exception& e) {
            result->error = e.what();
        }
        PostResult(std::move(result));
    }).detach();
}

void StartDisconnect() {
    g_state = State::kDisconnecting;
    RefreshUi();

    // Older builds stored a tray-only session. Let users close it after upgrading.
    const auto legacy = (!g_status || g_status->state == CliStatus::State::kInactive) ?
        g_legacy : std::nullopt;
    std::thread([legacy] {
        auto result = std::make_unique<OpResult>();
        result->op = Op::kLogout;
        try {
            if (legacy) {
                PortalClient().Logout(*legacy);
                SessionStore::ClearSession();
            } else {
                g_client.Logout();
            }
            result->ok = true;
        } catch (const std::exception& e) {
            result->error = e.what();
        }
        PostResult(std::move(result));
    }).detach();
}

void HandleOpResult(OpResult* raw) {
    std::unique_ptr<OpResult> result(raw);
    switch (result->op) {
        case Op::kLogin:
            g_state = result->ok ? State::kConnected : State::kDisconnected;
            if (!result->ok) ShowError(Widen(result->error));
            StartStatusQuery();
            break;
        case Op::kLogout:
            if (result->ok) {
                if (!g_status || g_status->state == CliStatus::State::kInactive) g_legacy.reset();
                g_status.reset();
                g_time_left.clear();
                g_state = g_legacy ? State::kConnected : State::kDisconnected;
            } else {
                g_state = State::kConnected;
                ShowError(Widen(result->error));
            }
            StartStatusQuery();
            break;
        case Op::kStatus:
            g_status_pending = false;
            if (result->status) {
                g_status = *result->status;
                g_status_at = std::chrono::steady_clock::now();
                g_time_left = Widen(g_status->remaining);
                g_state = g_status->state != CliStatus::State::kInactive || g_legacy ?
                    State::kConnected : State::kDisconnected;
            } else if (g_status && g_status->state != CliStatus::State::kInactive) {
                g_status->state = CliStatus::State::kUnknown;
                g_time_left.clear();
            }
            break;
    }
    RefreshUi();
}

void ShowContextMenu() {
    HMENU menu = CreatePopupMenu();

    std::wstring status = StatusLine();
    if (g_state == State::kConnected) {
        const auto elapsed = FormatElapsed();
        if (!elapsed.empty()) status += L" — " + elapsed;
    }
    AppendMenuW(menu, MF_STRING | MF_GRAYED, IDM_STATUS, status.c_str());
    if (g_state == State::kConnected) {
        std::wstring left = std::wstring(T(Str::kTimeLeft)) + L": " +
                            (g_time_left.empty() ? L"—" : g_time_left.c_str());
        AppendMenuW(menu, MF_STRING | MF_GRAYED, IDM_TIMELEFT, left.c_str());
        AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
        AppendMenuW(menu, MF_STRING | (g_status_pending ? MF_GRAYED : 0u), IDM_TOGGLE, T(Str::kDisconnect));
        AppendMenuW(menu, MF_STRING, IDM_REFRESH, T(Str::kRefreshTimeLeft));
    } else {
        AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
        const UINT flags = MF_STRING | (g_state == State::kDisconnected && !g_status_pending ? 0u : MF_GRAYED);
        AppendMenuW(menu, flags, IDM_TOGGLE, T(Str::kConnect));
    }
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, IDM_SETTINGS, T(Str::kSettings));
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, IDM_EXIT, T(Str::kExit));

    // Required quirk: without SetForegroundWindow the menu never dismisses.
    SetForegroundWindow(g_hwnd);
    POINT cursor;
    GetCursorPos(&cursor);
    TrackPopupMenu(menu, TPM_RIGHTBUTTON, cursor.x, cursor.y, 0, g_hwnd, nullptr);
    DestroyMenu(menu);
}

void ToggleConnection() {
    if (g_status_pending) return;
    if (g_state == State::kConnected) {
        StartDisconnect();
    } else if (g_state == State::kDisconnected) {
        StartConnect();
    }
}

LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_TRAYICON:
            switch (LOWORD(lp)) {
                case WM_LBUTTONUP:
                    g_flyout.Toggle();
                    break;
                case WM_RBUTTONUP:
                case WM_CONTEXTMENU:
                    ShowContextMenu();
                    break;
            }
            return 0;
        case Flyout::WM_ACTION:
            if (wp == Flyout::kToggleConnection) {
                ToggleConnection();
            } else if (wp == Flyout::kOpenSettings) {
                if (ShowSettingsDialog(g_instance, hwnd)) {
                    RefreshUi();
                }
            }
            return 0;
        case WM_APP_OP_DONE:
            HandleOpResult(reinterpret_cast<OpResult*>(lp));
            return 0;
        case WM_COMMAND:
            switch (LOWORD(wp)) {
                case IDM_TOGGLE:
                    ToggleConnection();
                    break;
                case IDM_REFRESH:
                    StartStatusQuery();
                    break;
                case IDM_SETTINGS:
                    if (ShowSettingsDialog(g_instance, hwnd)) {
                        RefreshUi();
                    }
                    break;
                case IDM_EXIT:
                    DestroyWindow(hwnd);
                    break;
            }
            return 0;
        case WM_TIMER:
            if (wp == kTimerId) {
                if (++g_ticks % 15 == 0) StartStatusQuery();
                RefreshUi();
            }
            return 0;
        case WM_DESTROY:
            g_tray.Remove();
            g_flyout.Destroy();
            PostQuitMessage(0);
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int Run(HINSTANCE instance) {
    g_instance = instance;

    // Single instance: a second launch just exits quietly.
    CreateMutexW(nullptr, TRUE, L"NautaConnectSingleInstance");
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        return 0;
    }

    SetLanguage(SessionStore::LoadLanguage());

    WNDCLASSW wc = {};
    wc.lpfnWndProc = WndProc;
    wc.hInstance = instance;
    wc.lpszClassName = L"NautaConnectHidden";
    RegisterClassW(&wc);
    g_hwnd = CreateWindowExW(0, wc.lpszClassName, L"NautaConnect", 0, 0, 0, 0, 0,
                             HWND_MESSAGE, nullptr, instance, nullptr);

    HICON icon = LoadIconW(instance, MAKEINTRESOURCEW(IDI_APPICON));
    g_tray.Add(g_hwnd, icon, L"NautaConnect");
    g_flyout.Create(instance, g_hwnd);

    g_legacy = SessionStore::LoadSession();
    if (g_legacy) g_state = State::kConnected;
    SetTimer(g_hwnd, kTimerId, 1000, nullptr);
    StartStatusQuery();
    RefreshUi();

    MSG msg;
    while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return static_cast<int>(msg.wParam);
}

}  // namespace
}  // namespace nauta

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int) {
    return nauta::Run(instance);
}
