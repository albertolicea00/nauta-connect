#include "flyout.h"

#include "i18n.h"

namespace nauta {

namespace {

constexpr wchar_t kClassName[] = L"NautaConnectFlyout";
constexpr int kWidth = 250;
constexpr int kHeight = 158;
constexpr int kMargin = 14;
constexpr COLORREF kNavy = RGB(0x00, 0x00, 0x66);
constexpr COLORREF kCyan = RGB(0x00, 0xCC, 0xFF);
constexpr int IDC_TOGGLE = 1001;
constexpr int IDC_SETTINGS = 1002;

}  // namespace

void Flyout::Create(HINSTANCE instance, HWND owner) {
    owner_ = owner;

    WNDCLASSW wc = {};
    wc.lpfnWndProc = WndProc;
    wc.hInstance = instance;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
    wc.lpszClassName = kClassName;
    RegisterClassW(&wc);

    hwnd_ = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST, kClassName, L"NautaConnect",
                            WS_POPUP | WS_BORDER, 0, 0, kWidth, kHeight,
                            owner, nullptr, instance, this);

    NONCLIENTMETRICSW metrics = {sizeof(metrics)};
    SystemParametersInfoW(SPI_GETNONCLIENTMETRICS, sizeof(metrics), &metrics, 0);
    status_font_ = CreateFontIndirectW(&metrics.lfMessageFont);

    LOGFONTW big = metrics.lfMessageFont;
    big.lfHeight = -30;
    big.lfWeight = FW_BOLD;
    elapsed_font_ = CreateFontIndirectW(&big);

    toggle_button_ = CreateWindowExW(0, L"BUTTON", T(Str::kConnect),
                                     WS_CHILD | WS_VISIBLE | BS_DEFPUSHBUTTON,
                                     kMargin, kHeight - 40, kWidth - 2 * kMargin - 70, 26,
                                     hwnd_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(IDC_TOGGLE)),
                                     instance, nullptr);
    settings_button_ = CreateWindowExW(0, L"BUTTON", L"⚙",
                                       WS_CHILD | WS_VISIBLE | BS_PUSHBUTTON,
                                       kWidth - kMargin - 60, kHeight - 40, 60, 26,
                                       hwnd_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(IDC_SETTINGS)),
                                       instance, nullptr);
    SendMessageW(toggle_button_, WM_SETFONT, reinterpret_cast<WPARAM>(status_font_), TRUE);
    SendMessageW(settings_button_, WM_SETFONT, reinterpret_cast<WPARAM>(status_font_), TRUE);
}

void Flyout::Destroy() {
    if (hwnd_) DestroyWindow(hwnd_);
    if (status_font_) DeleteObject(status_font_);
    if (elapsed_font_) DeleteObject(elapsed_font_);
    hwnd_ = nullptr;
}

void Flyout::Toggle() {
    if (hwnd_ && IsWindowVisible(hwnd_)) {
        Hide();
    } else {
        ShowNearTray();
    }
}

void Flyout::Hide() {
    if (hwnd_) ShowWindow(hwnd_, SW_HIDE);
}

void Flyout::ShowNearTray() {
    if (!hwnd_) return;
    // Anchor to the cursor, clamped to the work area (the tray lives at a
    // screen corner; this follows it on any taskbar position).
    POINT cursor;
    GetCursorPos(&cursor);
    RECT work = {};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    int x = cursor.x - kWidth / 2;
    int y = cursor.y - kHeight - 8;
    if (x + kWidth > work.right) x = work.right - kWidth - 8;
    if (x < work.left) x = work.left + 8;
    if (y < work.top) y = cursor.y + 16;
    if (y + kHeight > work.bottom) y = work.bottom - kHeight - 8;

    SetWindowPos(hwnd_, HWND_TOPMOST, x, y, kWidth, kHeight, SWP_SHOWWINDOW);
    SetForegroundWindow(hwnd_);
}

void Flyout::Update(const FlyoutState& state) {
    state_ = state;
    if (!hwnd_) return;
    SetWindowTextW(toggle_button_, T(state.connected ? Str::kDisconnect : Str::kConnect));
    EnableWindow(toggle_button_, !state.busy);
    InvalidateRect(hwnd_, nullptr, TRUE);
}

void Flyout::Layout() {}

void Flyout::OnPaint() {
    PAINTSTRUCT ps;
    HDC dc = BeginPaint(hwnd_, &ps);
    SetBkMode(dc, TRANSPARENT);

    RECT line = {kMargin, 12, kWidth - kMargin, 32};

    // Status dot + status text.
    HBRUSH dot = CreateSolidBrush(state_.connected ? kCyan : GetSysColor(COLOR_GRAYTEXT));
    RECT dotRect = {kMargin, 16, kMargin + 10, 26};
    HBRUSH old = static_cast<HBRUSH>(SelectObject(dc, dot));
    Ellipse(dc, dotRect.left, dotRect.top, dotRect.right, dotRect.bottom);
    SelectObject(dc, old);
    DeleteObject(dot);

    SelectObject(dc, status_font_);
    SetTextColor(dc, GetSysColor(COLOR_WINDOWTEXT));
    line.left = kMargin + 18;
    DrawTextW(dc, state_.status.c_str(), -1, &line, DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS);

    // Big elapsed timer.
    SelectObject(dc, elapsed_font_);
    SetTextColor(dc, kNavy);
    RECT elapsedRect = {kMargin, 38, kWidth - kMargin, 82};
    const wchar_t* elapsed = state_.connected ? state_.elapsed.c_str() : L"—:——:——";
    DrawTextW(dc, elapsed, -1, &elapsedRect, DT_SINGLELINE | DT_CENTER | DT_VCENTER);

    // Time left line.
    SelectObject(dc, status_font_);
    SetTextColor(dc, GetSysColor(COLOR_GRAYTEXT));
    RECT leftRect = {kMargin, 88, kWidth - kMargin, 106};
    std::wstring left = std::wstring(T(Str::kTimeLeft)) + L": " +
                        (state_.connected && !state_.time_left.empty() ? state_.time_left : L"—");
    DrawTextW(dc, left.c_str(), -1, &leftRect, DT_SINGLELINE | DT_CENTER | DT_VCENTER | DT_END_ELLIPSIS);

    EndPaint(hwnd_, &ps);
}

LRESULT CALLBACK Flyout::WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    Flyout* self;
    if (msg == WM_NCCREATE) {
        self = static_cast<Flyout*>(reinterpret_cast<CREATESTRUCTW*>(lp)->lpCreateParams);
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
        return DefWindowProcW(hwnd, msg, wp, lp);
    }
    self = reinterpret_cast<Flyout*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (!self) return DefWindowProcW(hwnd, msg, wp, lp);

    switch (msg) {
        case WM_PAINT:
            self->OnPaint();
            return 0;
        case WM_COMMAND:
            if (LOWORD(wp) == IDC_TOGGLE) {
                PostMessageW(self->owner_, WM_ACTION, kToggleConnection, 0);
            } else if (LOWORD(wp) == IDC_SETTINGS) {
                self->Hide();
                PostMessageW(self->owner_, WM_ACTION, kOpenSettings, 0);
            }
            return 0;
        case WM_ACTIVATE:
            // Click-away dismissal, like every tray flyout.
            if (LOWORD(wp) == WA_INACTIVE) self->Hide();
            return 0;
        case WM_KEYDOWN:
            if (wp == VK_ESCAPE) self->Hide();
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

}  // namespace nauta
