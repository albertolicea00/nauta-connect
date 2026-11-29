#include "credentials.h"

#include <windows.h>
#include <wincred.h>

#include <vector>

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

}  // namespace

bool Credentials::SavePassword(const std::string& username, const std::string& password) {
    std::wstring user = Widen(username);
    // The blob is the UTF-8 password; CRED_PERSIST_LOCAL_MACHINE survives reboots.
    CREDENTIALW cred = {};
    cred.Type = CRED_TYPE_GENERIC;
    cred.TargetName = const_cast<wchar_t*>(kTarget);
    cred.UserName = user.data();
    cred.CredentialBlob = reinterpret_cast<BYTE*>(const_cast<char*>(password.data()));
    cred.CredentialBlobSize = static_cast<DWORD>(password.size());
    cred.Persist = CRED_PERSIST_LOCAL_MACHINE;
    return CredWriteW(&cred, 0) != FALSE;
}

std::optional<std::string> Credentials::LoadPassword() {
    PCREDENTIALW cred = nullptr;
    if (!CredReadW(kTarget, CRED_TYPE_GENERIC, 0, &cred)) {
        return std::nullopt;
    }
    std::string password(reinterpret_cast<char*>(cred->CredentialBlob), cred->CredentialBlobSize);
    CredFree(cred);
    if (password.empty()) {
        return std::nullopt;
    }
    return password;
}

void Credentials::DeletePassword() {
    CredDeleteW(kTarget, CRED_TYPE_GENERIC, 0);
}

}  // namespace nauta
