cmake_minimum_required(VERSION 3.16)
project(NautaConnect VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Portable parser tests: build everywhere (also on macOS/Linux hosts).
add_executable(test_parse
    tests/test_parse.cpp
    src/portal_parse.cpp
)
target_include_directories(test_parse PRIVATE src)

# The Win32 tray app itself.
if(WIN32)
    add_executable(nautaconnect WIN32
        src/main.cpp
        src/tray.cpp
        src/flyout.cpp
        src/settings_dlg.cpp
        src/portal_parse.cpp
        src/portal_client.cpp
        src/session_store.cpp
        src/credentials.cpp
        src/i18n.cpp
        res/app.rc
    )
    target_include_directories(nautaconnect PRIVATE src res)
    target_compile_definitions(nautaconnect PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN)
    target_link_libraries(nautaconnect PRIVATE
        winhttp
        advapi32
        shell32
        user32
        gdi32
        comctl32
    )
    if(MSVC)
        target_compile_options(nautaconnect PRIVATE /utf-8 /W4)
        target_compile_options(test_parse PRIVATE /utf-8)
        # Small static-CRT release binary: no MSVC runtime redistributable needed.
        set_property(TARGET nautaconnect PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    else()
        # MinGW: static libgcc/libstdc++ for a dependency-free exe.
        target_link_options(nautaconnect PRIVATE -static -municode)
    endif()
endif()
