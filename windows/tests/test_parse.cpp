// Portable tests for src/portal_parse.{h,cpp}. No windows.h — this compiles
// and runs on any host with a C++17 compiler.
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>

#include "portal_parse.h"

namespace {

int g_failures = 0;

void Check(bool condition, const std::string& label) {
    if (condition) {
        std::cout << "PASS " << label << "\n";
    } else {
        std::cerr << "FAIL " << label << "\n";
        ++g_failures;
    }
}

std::string Fixture(const std::string& dir, const std::string& name) {
    std::ifstream file(dir + "/" + name);
    if (!file) {
        std::cerr << "Cannot open fixture: " << dir << "/" << name << "\n";
        std::exit(2);
    }
    std::ostringstream out;
    out << file.rdbuf();
    return out.str();
}

}  // namespace

int main(int argc, char** argv) {
    // Fixture dir defaults to tests/fixtures relative to the repo root;
    // CI and local runs can override it with the first argument.
    const std::string dir = argc > 1 ? argv[1] : "tests/fixtures";

    const std::string login = Fixture(dir, "login_page.html");
    const std::string online = Fixture(dir, "online_page.html");
    const std::string failed = Fixture(dir, "login_failed.html");

    Check(nauta::HiddenInputValue(login, "CSRFHW") == "39dd52d464cb68d8e512d64a56f274d9",
          "parses CSRFHW");
    Check(nauta::HiddenInputValue(login, "wlanuserip") == "10.181.141.250",
          "parses wlanuserip");
    Check(nauta::HiddenInputValue(login, "loggerId") == "20260715163945368",
          "parses loggerId");
    Check(!nauta::HiddenInputValue(login, "doesNotExist").has_value(),
          "missing input returns nullopt");

    Check(nauta::AttributeUuid(online) == "B2F6AAB9A9868BABC0BDA09B7F0E26FF",
          "parses ATTRIBUTE_UUID from online page");
    Check(!nauta::AttributeUuid(login).has_value(),
          "login page has no ATTRIBUTE_UUID");

    Check(nauta::AlertMessage(failed) ==
              "Entre el nombre de usuario y contrase\xC3\xB1"
              "a correctos.",
          "parses alert message from failed login");

    Check(nauta::TimeString("04:29:37") == "04:29:37", "parses plain time");
    Check(nauta::TimeString("<div>123:00:05</div>") == "123:00:05", "parses long-hour time");
    Check(!nauta::TimeString("errorop").has_value(), "no time in error body");

    Check(nauta::UrlEncode("user@nauta.com.cu") == "user%40nauta.com.cu", "url-encodes @");
    Check(nauta::EncodeForm({{"loggerId", "20260715163945368+user@nauta.com.cu"}}) ==
              "loggerId=20260715163945368%2Buser%40nauta.com.cu",
          "form-encodes + and @");

    if (g_failures == 0) {
        std::cout << "All tests passed.\n";
        return 0;
    }
    std::cerr << g_failures << " test(s) failed.\n";
    return 1;
}
