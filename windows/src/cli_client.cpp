#include "cli_client.h"

#include <windows.h>

#include <regex>
#include <stdexcept>
#include <utility>
#include <vector>

#include "i18n.h"

namespace nauta {
namespace {

class Handle {
public:
    HANDLE value = nullptr;
    ~Handle() { Close(); }
    Handle() = default;
    Handle(const Handle&) = delete;
    Handle& operator=(const Handle&) = delete;
    void Close() {
        if (value) CloseHandle(std::exchange(value, nullptr));
    }
};

std::string Utf8(const wchar_t* value) {
    const int length = WideCharToMultiByte(CP_UTF8, 0, value, -1, nullptr, 0, nullptr, nullptr);
    if (length <= 1) return {};
    std::string out(static_cast<size_t>(length), '\0');
    WideCharToMultiByte(CP_UTF8, 0, value, -1, out.data(), length, nullptr, nullptr);
    out.pop_back();
    return out;
}

[[noreturn]] void Unavailable() {
    throw std::runtime_error(Utf8(T(Str::kCliUnavailable)));
}

std::wstring Wide(const std::string& value) {
    if (value.empty()) return {};
    const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                                           static_cast<int>(value.size()), nullptr, 0);
    if (length == 0) Unavailable();
    std::wstring out(static_cast<size_t>(length), L'\0');
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                        static_cast<int>(value.size()), out.data(), length);
    return out;
}

// Quote one argument for the Windows command-line parser, without invoking a shell.
std::wstring Quote(const std::wstring& arg) {
    std::wstring quoted = L"\"";
    size_t slashes = 0;
    for (wchar_t ch : arg) {
        if (ch == L'\\') {
            ++slashes;
            continue;
        }
        quoted.append(ch == L'"' ? 2 * slashes + 1 : slashes, L'\\');
        slashes = 0;
        quoted += ch;
    }
    quoted.append(2 * slashes, L'\\');
    return quoted + L'"';
}

struct Result {
    DWORD code;
    std::string output;
};

Result Run(const std::vector<std::wstring>& arguments, const std::string& input = {}) {
    std::wstring executable(32768, L'\0');
    const DWORD length = GetModuleFileNameW(nullptr, executable.data(), static_cast<DWORD>(executable.size()));
    if (length == 0 || length >= executable.size()) Unavailable();
    executable.resize(length);
    executable.resize(executable.find_last_of(L'\\') + 1);
    executable += L"nauta.exe";
    const auto language = SessionStore::LoadLanguage();
    const bool spanish = language == Lang::kSpanish ||
                         (language == Lang::kAuto && PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_SPANISH);
    std::wstring command = Quote(executable) + (spanish ? L" --lang es" : L" --lang en");
    for (const auto& argument : arguments) command += L" " + Quote(argument);

    SECURITY_ATTRIBUTES security{sizeof(security), nullptr, TRUE};
    Handle child_input, input_writer, output_reader, child_output;
    if (!CreatePipe(&child_input.value, &input_writer.value, &security, 0) ||
        !CreatePipe(&output_reader.value, &child_output.value, &security, 0) ||
        !SetHandleInformation(input_writer.value, HANDLE_FLAG_INHERIT, 0) ||
        !SetHandleInformation(output_reader.value, HANDLE_FLAG_INHERIT, 0)) {
        Unavailable();
    }
    STARTUPINFOW startup{};
    startup.cb = sizeof(startup);
    startup.dwFlags = STARTF_USESTDHANDLES;
    startup.hStdInput = child_input.value;
    startup.hStdOutput = child_output.value;
    startup.hStdError = child_output.value;
    PROCESS_INFORMATION process{};
    if (!CreateProcessW(executable.c_str(), command.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW,
                        nullptr, nullptr, &startup, &process)) {
        Unavailable();
    }
    Handle child, thread;
    child.value = process.hProcess;
    thread.value = process.hThread;
    child_input.Close();
    child_output.Close();

    DWORD written = 0;
    const bool wrote = input.empty() ||
        (WriteFile(input_writer.value, input.data(), static_cast<DWORD>(input.size()), &written, nullptr) &&
         written == input.size());
    input_writer.Close();

    std::string output;
    char buffer[4096];
    DWORD count = 0;
    while (ReadFile(output_reader.value, buffer, sizeof(buffer), &count, nullptr) && count) {
        if (output.size() < 65536) output.append(buffer, count);
    }
    DWORD code = 0;
    if (WaitForSingleObject(child.value, INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeProcess(child.value, &code) || (!wrote && code == 0)) {
        Unavailable();
    }
    return {code, std::move(output)};
}

void Check(const Result& result) {
    if (result.code == 0) return;
    if (result.output.empty()) Unavailable();
    const auto newline = result.output.find_last_not_of("\r\n");
    if (newline == std::string::npos) Unavailable();
    const auto previous = result.output.find_last_of('\n', newline);
    const auto start = previous == std::string::npos ? 0 : previous + 1;
    throw std::runtime_error(result.output.substr(start, newline - start + 1));
}

}  // namespace

CliStatus CliClient::Status() const {
    const auto result = Run({L"status", L"--json"});
    const std::regex status_pattern(R"json(^\s*\{"status":"(inactive|active|unknown|exhausted)",(?=.*"elapsed_seconds":(null|[0-9]+),)(?=.*"remaining":(null|"[0-9]+:[0-5][0-9]:[0-5][0-9]")\}))json");
    std::smatch match;
    if (result.code > 1 || !std::regex_search(result.output, match, status_pattern)) {
        Check(result);
        Unavailable();
    }
    const auto state = match[1].str();
    CliStatus status{CliStatus::State::kInactive, std::nullopt, {}};
    if (state == "active") status.state = CliStatus::State::kActive;
    if (state == "unknown") status.state = CliStatus::State::kUnknown;
    if (state == "exhausted") status.state = CliStatus::State::kExhausted;
    if (match[2] != "null") status.elapsed_seconds = std::stoll(match[2]);
    if (match[3] != "null") {
        const auto remaining = match[3].str();
        status.remaining = remaining.substr(1, remaining.size() - 2);
    }
    return status;
}

void CliClient::Login(const std::string& username, const std::string& password) const {
    if (password.find_first_of("\r\n") != std::string::npos) {
        throw std::runtime_error(Utf8(T(Str::kInvalidPassword)));
    }
    Check(Run({L"login", L"--user=" + Wide(username), L"--password-stdin"}, password + "\n"));
}

void CliClient::Logout() const {
    Check(Run({L"logout"}));
}

}  // namespace nauta
