#include "i18n.h"

#include <windows.h>
#include <atomic>

namespace nauta {

namespace {

constexpr size_t kCount = static_cast<size_t>(Str::kCount);

const wchar_t* kEnglish[kCount] = {
    L"Connected",
    L"Disconnected",
    L"Not on a Nauta network",
    L"Working…",
    L"Connect",
    L"Disconnect",
    L"Time left",
    L"Session",
    L"Refresh time left",
    L"Settings…",
    L"Exit",
    L"NautaConnect Settings",
    L"Username:",
    L"Password:",
    L"Language:",
    L"Auto (system language)",
    L"Save",
    L"Cancel",
    L"NautaConnect",
    L"Enter your Nauta username and password in Settings first.",
    L"The Nauta command could not be started or returned an invalid response.",
    L"Enter a password without line breaks.",
    L"Saved session · Status unavailable",
    L"Session time exhausted",
};

const wchar_t* kSpanish[kCount] = {
    L"Conectado",
    L"Desconectado",
    L"No estás en una red Nauta",
    L"Procesando…",
    L"Conectar",
    L"Desconectar",
    L"Tiempo disponible",
    L"Sesión",
    L"Actualizar tiempo disponible",
    L"Ajustes…",
    L"Salir",
    L"Ajustes de NautaConnect",
    L"Usuario:",
    L"Contraseña:",
    L"Idioma:",
    L"Automático (idioma del sistema)",
    L"Guardar",
    L"Cancelar",
    L"NautaConnect",
    L"Primero escribe tu usuario y contraseña de Nauta en Ajustes.",
    L"No se pudo ejecutar el comando Nauta o devolvió una respuesta inesperada.",
    L"Escribe una contraseña sin saltos de línea.",
    L"Sesión guardada · Estado no disponible",
    L"Tiempo de sesión agotado",
};

std::atomic<const wchar_t**> g_table{kEnglish};

bool SystemPrefersSpanish() {
    wchar_t locale[LOCALE_NAME_MAX_LENGTH] = L"";
    if (GetUserDefaultLocaleName(locale, LOCALE_NAME_MAX_LENGTH) > 0) {
        return locale[0] == L'e' && locale[1] == L's';
    }
    return false;
}

}  // namespace

void SetLanguage(Lang lang) {
    switch (lang) {
        case Lang::kEnglish:
            g_table = kEnglish;
            break;
        case Lang::kSpanish:
            g_table = kSpanish;
            break;
        case Lang::kAuto:
            g_table = SystemPrefersSpanish() ? kSpanish : kEnglish;
            break;
    }
}

const wchar_t* T(Str id) {
    return g_table.load()[static_cast<size_t>(id)];
}

}  // namespace nauta
