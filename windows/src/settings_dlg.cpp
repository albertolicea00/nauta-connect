#include "settings_dlg.h"

#include <string>

#include "../res/resource.h"
#include "credentials.h"
#include "i18n.h"
#include "session_store.h"

namespace nauta {

namespace {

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

std::wstring FieldText(HWND dlg, int id) {
    wchar_t buffer[256] = L"";
    GetDlgItemTextW(dlg, id, buffer, 256);
    return buffer;
}

INT_PTR CALLBACK DlgProc(HWND dlg, UINT msg, WPARAM wp, LPARAM) {
    switch (msg) {
        case WM_INITDIALOG: {
            // Localize captions (the .rc template ships English placeholders).
            SetWindowTextW(dlg, T(Str::kSettingsTitle));
            SetDlgItemTextW(dlg, IDC_USERNAME_LABEL, T(Str::kUsernameLabel));
            SetDlgItemTextW(dlg, IDC_PASSWORD_LABEL, T(Str::kPasswordLabel));
            SetDlgItemTextW(dlg, IDC_LANGUAGE_LABEL, T(Str::kLanguageLabel));
            SetDlgItemTextW(dlg, IDOK, T(Str::kSave));
            SetDlgItemTextW(dlg, IDCANCEL, T(Str::kCancel));

            SetDlgItemTextW(dlg, IDC_USERNAME, Widen(SessionStore::LoadUsername()).c_str());
            if (const auto password = Credentials::LoadPassword()) {
                SetDlgItemTextW(dlg, IDC_PASSWORD, Widen(*password).c_str());
            }

            HWND combo = GetDlgItem(dlg, IDC_LANGUAGE);
            SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(T(Str::kLanguageAuto)));
            SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(L"Español"));
            SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(L"English"));
            const Lang lang = SessionStore::LoadLanguage();
            const int index = lang == Lang::kSpanish ? 1 : lang == Lang::kEnglish ? 2 : 0;
            SendMessageW(combo, CB_SETCURSEL, index, 0);
            return TRUE;
        }
        case WM_COMMAND:
            switch (LOWORD(wp)) {
                case IDOK: {
                    const std::string username = Narrow(FieldText(dlg, IDC_USERNAME));
                    const std::string password = Narrow(FieldText(dlg, IDC_PASSWORD));
                    SessionStore::SaveUsername(username);
                    if (!username.empty() && !password.empty()) {
                        Credentials::SavePassword(username, password);
                    }

                    const int index = static_cast<int>(
                        SendMessageW(GetDlgItem(dlg, IDC_LANGUAGE), CB_GETCURSEL, 0, 0));
                    const Lang lang = index == 1 ? Lang::kSpanish
                                    : index == 2 ? Lang::kEnglish
                                                 : Lang::kAuto;
                    SessionStore::SaveLanguage(lang);
                    SetLanguage(lang);

                    EndDialog(dlg, IDOK);
                    return TRUE;
                }
                case IDCANCEL:
                    EndDialog(dlg, IDCANCEL);
                    return TRUE;
            }
            return FALSE;
    }
    return FALSE;
}

}  // namespace

bool ShowSettingsDialog(HINSTANCE instance, HWND parent) {
    return DialogBoxParamW(instance, MAKEINTRESOURCEW(IDD_SETTINGS), parent, DlgProc, 0) == IDOK;
}

}  // namespace nauta
