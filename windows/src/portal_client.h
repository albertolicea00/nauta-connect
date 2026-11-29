// WinHTTP client for the ETECSA captive portal at secure.etecsa.net:8443.
//
// The flow mirrors what the official web form does:
//   GET / -> tokens, POST //LoginServlet -> ATTRIBUTE_UUID,
//   GET /LogoutServlet -> "SUCCESS", POST /EtecsaQueryServlet -> "HH:MM:SS".
//
// All functions block; call them from a worker thread, never from the UI
// thread. Failures throw std::runtime_error with a UTF-8 message that is
// safe to show to the user.
#pragma once

#include <ctime>
#include <string>

namespace nauta {

// A live (or restored) portal session. Everything needed to log out later.
struct PortalSession {
    std::string username;
    std::string csrfhw;
    std::string wlanuserip;
    std::string attribute_uuid;
    std::time_t login_time = 0;
};

// Tokens scraped from the captive portal login page.
struct LoginPage {
    std::string csrfhw;
    std::string wlanuserip;
    std::string logger_id;
};

class PortalClient {
public:
    PortalClient();
    ~PortalClient();

    PortalClient(const PortalClient&) = delete;
    PortalClient& operator=(const PortalClient&) = delete;

    // Quick probe; the portal only answers from inside an ETECSA network.
    bool IsPortalReachable();

    // GET / and scrape CSRFHW, wlanuserip and loggerId from the login form.
    LoginPage FetchLoginPage();

    // Full login: fetch tokens, POST credentials, extract ATTRIBUTE_UUID.
    PortalSession Login(const std::string& username, const std::string& password);

    // Ends the session. The portal answers logoutcallback('SUCCESS') on success.
    void Logout(const PortalSession& session);

    // Remaining account time as "HH:MM:SS".
    std::string QueryTimeLeft(const PortalSession& session);

private:
    std::string Get(const std::wstring& path);
    std::string PostForm(const std::wstring& path, const std::string& body);
    std::string Request(const wchar_t* verb, const std::wstring& path, const std::string& body);

    void* session_ = nullptr;  // HINTERNET, kept as void* to keep windows.h out of this header
};

}  // namespace nauta
