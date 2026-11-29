#include "portal_client.h"

#include <windows.h>
#include <winhttp.h>

#include <stdexcept>
#include <vector>

#include "portal_parse.h"

namespace nauta {

namespace {

constexpr wchar_t kHost[] = L"secure.etecsa.net";
constexpr INTERNET_PORT kPort = 8443;
constexpr int kTimeoutMs = 15000;

[[noreturn]] void Fail(const char* message) {
    throw std::runtime_error(message);
}

std::wstring Widen(const std::string& utf8) {
    if (utf8.empty()) return {};
    const int size = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
    std::wstring out(static_cast<size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), size);
    out.resize(out.find(L'\0'));
    return out;
}

}  // namespace

PortalClient::PortalClient() {
    HINTERNET session = WinHttpOpen(L"NautaConnect-Windows/1.0",
                                    WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
                                    WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (session) {
        WinHttpSetTimeouts(session, kTimeoutMs, kTimeoutMs, kTimeoutMs, kTimeoutMs);
    }
    session_ = session;
}

PortalClient::~PortalClient() {
    if (session_) {
        WinHttpCloseHandle(static_cast<HINTERNET>(session_));
    }
}

std::string PortalClient::Request(const wchar_t* verb, const std::wstring& path,
                                  const std::string& body) {
    if (!session_) Fail("WinHTTP session could not be created.");

    HINTERNET connect = WinHttpConnect(static_cast<HINTERNET>(session_), kHost, kPort, 0);
    if (!connect) Fail("Could not reach the ETECSA portal.");

    HINTERNET request = WinHttpOpenRequest(connect, verb, path.c_str(), nullptr,
                                           WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                           WINHTTP_FLAG_SECURE);
    if (!request) {
        WinHttpCloseHandle(connect);
        Fail("Could not create the portal request.");
    }

    BOOL ok;
    if (!body.empty()) {
        static const wchar_t kHeaders[] = L"Content-Type: application/x-www-form-urlencoded\r\n";
        ok = WinHttpSendRequest(request, kHeaders, static_cast<DWORD>(-1),
                                const_cast<char*>(body.data()), static_cast<DWORD>(body.size()),
                                static_cast<DWORD>(body.size()), 0);
    } else {
        ok = WinHttpSendRequest(request, WINHTTP_NO_ADDITIONAL_HEADERS, 0,
                                WINHTTP_NO_REQUEST_DATA, 0, 0, 0);
    }
    if (ok) {
        ok = WinHttpReceiveResponse(request, nullptr);
    }

    std::string response;
    if (ok) {
        DWORD available = 0;
        while (WinHttpQueryDataAvailable(request, &available) && available > 0) {
            std::vector<char> buffer(available);
            DWORD read = 0;
            if (!WinHttpReadData(request, buffer.data(), available, &read) || read == 0) {
                break;
            }
            response.append(buffer.data(), read);
        }
    }

    WinHttpCloseHandle(request);
    WinHttpCloseHandle(connect);

    if (!ok) Fail("The ETECSA portal is not reachable. Are you on a Nauta network?");
    return response;
}

std::string PortalClient::Get(const std::wstring& path) {
    return Request(L"GET", path, {});
}

std::string PortalClient::PostForm(const std::wstring& path, const std::string& body) {
    return Request(L"POST", path, body);
}

bool PortalClient::IsPortalReachable() {
    try {
        Get(L"/");
        return true;
    } catch (const std::runtime_error&) {
        return false;
    }
}

LoginPage PortalClient::FetchLoginPage() {
    const std::string html = Get(L"/");
    const auto csrfhw = HiddenInputValue(html, "CSRFHW");
    const auto ip = HiddenInputValue(html, "wlanuserip");
    if (!csrfhw || !ip) {
        Fail("Could not find the portal login form. Are you on a Nauta network?");
    }
    LoginPage page;
    page.csrfhw = *csrfhw;
    page.wlanuserip = *ip;
    page.logger_id = HiddenInputValue(html, "loggerId").value_or("");
    return page;
}

PortalSession PortalClient::Login(const std::string& username, const std::string& password) {
    const LoginPage page = FetchLoginPage();
    const std::string body = EncodeForm({
        {"wlanuserip", page.wlanuserip},
        {"wlanacname", ""},
        {"wlanmac", ""},
        {"firsturl", "notFound.jsp"},
        {"ssid", ""},
        {"usertype", ""},
        {"gotopage", "/nauta_etecsa/LoginURL/pc_login.jsp"},
        {"successpage", "/nauta_etecsa/OnlineURL/pc_index.jsp"},
        {"loggerId", page.logger_id + "+" + username},
        {"lang", "es_ES"},
        {"username", username},
        {"password", password},
        {"CSRFHW", page.csrfhw},
    });

    // The double slash in //LoginServlet matches the portal form action exactly.
    const std::string response = PostForm(L"//LoginServlet", body);

    if (const auto uuid = AttributeUuid(response)) {
        PortalSession session;
        session.username = username;
        session.csrfhw = page.csrfhw;
        session.wlanuserip = page.wlanuserip;
        session.attribute_uuid = *uuid;
        session.login_time = std::time(nullptr);
        return session;
    }
    if (const auto alert = AlertMessage(response)) {
        throw std::runtime_error(*alert);
    }
    Fail("Unexpected response from the portal.");
}

void PortalClient::Logout(const PortalSession& session) {
    const std::string query = EncodeForm({
        {"ATTRIBUTE_UUID", session.attribute_uuid},
        {"CSRFHW", session.csrfhw},
        {"wlanuserip", session.wlanuserip},
        {"username", session.username},
        {"remove", "1"},
    });
    std::string response = Get(L"/LogoutServlet?" + Widen(query));
    for (auto& c : response) {
        c = static_cast<char>(toupper(static_cast<unsigned char>(c)));
    }
    if (response.find("SUCCESS") == std::string::npos) {
        Fail("The portal did not confirm the logout.");
    }
}

std::string PortalClient::QueryTimeLeft(const PortalSession& session) {
    const std::string body = EncodeForm({
        {"op", "getLeftTime"},
        {"ATTRIBUTE_UUID", session.attribute_uuid},
        {"CSRFHW", session.csrfhw},
        {"wlanuserip", session.wlanuserip},
        {"username", session.username},
    });
    const std::string response = PostForm(L"/EtecsaQueryServlet", body);
    if (const auto time = TimeString(response)) {
        return *time;
    }
    Fail("Unexpected response from the portal.");
}

}  // namespace nauta
