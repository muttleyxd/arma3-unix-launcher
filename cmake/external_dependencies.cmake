include(CheckCXXSourceCompiles)
include(FetchContent)

function(fail_if_downloads_disabled NAME)
    if (A3UL_USE_SYSTEM_DEPS)
        message(FATAL_ERROR "${NAME} was not found on the system and A3UL_USE_SYSTEM_DEPS is ON, "
                            "refusing to download it. Provide ${NAME} (e.g. via the Nix flake) "
                            "or configure with -DA3UL_USE_SYSTEM_DEPS=OFF.")
    endif()
endfunction()

function(setup_library SOURCE_TO_TEST)
    set(boolArgs HEADER_ONLY)
    set(oneValueArgs NAME CXX_FLAGS GIT_REPOSITORY GIT_TAG TEST_DEFINITIONS TEST_LINK_LIBS)
    set(multiValueArgs WHEN)
    cmake_parse_arguments(LIB_SETUP "${boolArgs}" "${oneValueArgs}" "${multiValueArgs}" ${ARGN})

    set(TEST_NAME "SYSTEM_${LIB_SETUP_NAME}_WORKS")
    set(CMAKE_REQUIRED_DEFINITIONS "${LIB_SETUP_TEST_DEFINITIONS}")
    set(CMAKE_REQUIRED_LIBRARIES "${LIB_SETUP_TEST_LINK_LIBS}")
    check_cxx_source_compiles("${SOURCE_TO_TEST}" ${TEST_NAME})

    if (${TEST_NAME})
        if (LIB_SETUP_HEADER_ONLY)
            add_library(${LIB_SETUP_NAME} INTERFACE)
        else()
            find_package(${LIB_SETUP_NAME} REQUIRED)
        endif()
        return()
    endif()

    fail_if_downloads_disabled(${LIB_SETUP_NAME})

    if (NOT LIB_SETUP_GIT_TAG)
        set(LIB_SETUP_GIT_TAG master)
    endif()

    message("-- Downloading ${LIB_SETUP_NAME} from ${LIB_SETUP_GIT_REPOSITORY}")
    FetchContent_Declare(${LIB_SETUP_NAME}
                         GIT_REPOSITORY ${LIB_SETUP_GIT_REPOSITORY}
                         GIT_TAG ${LIB_SETUP_GIT_TAG})

    string(APPEND CMAKE_CXX_FLAGS " ${LIB_SETUP_CXX_FLAGS}")
    FetchContent_MakeAvailable(${LIB_SETUP_NAME})
    message("-- Using external ${LIB_SETUP_NAME}")
endfunction()

function(setup_argparse)
    set(CHECK_SOURCE "#include <argparse/argparse.hpp>
            int main()
            {
              return 0;
            }")
    setup_library("${CHECK_SOURCE}"
                  NAME argparse
                  GIT_REPOSITORY https://github.com/p-ranav/argparse.git
                  GIT_TAG v3.2
                  HEADER_ONLY
                  )
    if (NOT TARGET argparse::argparse)
        # argparse v3.2+ provides argparse target, but we need the alias
        if (TARGET argparse)
            add_library(argparse::argparse ALIAS argparse)
        else()
            # Fallback for external argparse versions
            add_library(argparse INTERFACE)
            target_include_directories(argparse INTERFACE ${argparse_SOURCE_DIR}/include)
            add_library(argparse::argparse ALIAS argparse)
        endif()
    endif()
endfunction()

function(setup_curlpp)
    # curlpp ships no CMake package config, distributions (e.g. Nix) provide a pkg-config file
    find_package(PkgConfig QUIET)
    if (PKG_CONFIG_FOUND)
        pkg_check_modules(CURLPP QUIET IMPORTED_TARGET GLOBAL curlpp)
        if (CURLPP_FOUND)
            add_library(curlpp::curlpp ALIAS PkgConfig::CURLPP)
            return()
        endif()
    endif()

    set(CHECK_SOURCE "#error unimplemented}")
    # Force static library build
    set(BUILD_SHARED_LIBS OFF)
    setup_library("${CHECK_SOURCE}"
                  NAME curlpp
                  GIT_REPOSITORY https://github.com/jpbarrette/curlpp.git
                  )
    if (NOT TARGET curlpp::curlpp)
        add_library(curlpp::curlpp ALIAS curlpp_static)
    endif()
    target_compile_options(curlpp_static PRIVATE -fpermissive)
endfunction()

function(setup_doctest)
    set(CHECK_SOURCE "#define DOCTEST_CONFIG_IMPLEMENT_WITH_MAIN
                      #include <doctest/doctest.h>")
    setup_library("${CHECK_SOURCE}"
                  NAME doctest
                  GIT_REPOSITORY https://github.com/onqtam/doctest.git
                  GIT_TAG v2.4.12
                  HEADER_ONLY
                  )
    if (NOT TARGET doctest::doctest)
        add_library(doctest::doctest ALIAS doctest)
    endif()
endfunction()

function(setup_fmt)
    set(CHECK_SOURCE "#include <fmt/format.h>
        #include <string_view>

        template<typename... Args>
        using format_string_t = fmt::format_string<Args...>; // required by spdlog

        int main()
        {
          std::string_view message = \"hello\";
          fmt::print(\"{}\", message);
          return 0;
        }")
    setup_library("${CHECK_SOURCE}"
                  NAME fmt
                  GIT_REPOSITORY https://github.com/fmtlib/fmt.git
                  GIT_TAG 12.1.0
                  TEST_LINK_LIBS fmt
                  )

    if (NOT TARGET fmt::fmt)
        add_library(fmt::fmt ALIAS fmt)
    endif()
    if (NOT TARGET fmt::fmt-header-only)
        add_library(fmt::fmt-header-only ALIAS fmt::fmt)
    endif()
endfunction()

function(setup_nlohmann_json)
    set(CHECK_SOURCE "#include <nlohmann/json.hpp>
        int main()
        {
          nlohmann::json json;
          json[0] = 1;
          return 0;
        }")
    check_cxx_source_compiles("${CHECK_SOURCE}" SYSTEM_nlohmann_json_WORKS)
    if (SYSTEM_nlohmann_json_WORKS)
        add_library(nlohmann_json INTERFACE)
    else()
        fail_if_downloads_disabled(nlohmann_json)
        FetchContent_Declare(nlohmann_json
                             URL https://github.com/nlohmann/json/releases/download/v3.12.0/include.zip)
        FetchContent_GetProperties(nlohmann_json)
        if (NOT nlohmann_json_POPULATED)
            FetchContent_Populate(nlohmann_json)
            add_library(nlohmann_json INTERFACE)
            target_include_directories(nlohmann_json INTERFACE ${nlohmann_json_SOURCE_DIR}/include)
        endif()
    endif()
    add_library(nlohmann::json ALIAS nlohmann_json)
endfunction()

function(setup_pugixml)
    set(CHECK_SOURCE "#include <pugixml.hpp>
        int main()
        {
            pugi::xml_document doc;
            return 0;
        }")
    setup_library("${CHECK_SOURCE}"
                  NAME pugixml
                  GIT_REPOSITORY https://github.com/muttleyxd/pugixml.git
                  GIT_TAG simple-build-for-a3ul
                  TEST_LINK_LIBS pugixml
                  )
    get_target_property(TARGET_TYPE pugixml TYPE)
    if ("${TARGET_TYPE}" STREQUAL "SHARED_LIBRARY")
        target_compile_options(pugixml INTERFACE "-fpic")
    endif()
    get_target_property(TARGET_IMPORTED pugixml IMPORTED)
    if (TARGET_IMPORTED)
        set_target_properties(pugixml PROPERTIES IMPORTED_GLOBAL TRUE)
    endif()
    if (NOT TARGET pugixml::pugixml)
        add_library(pugixml::pugixml ALIAS pugixml)
    endif()
endfunction()

function(setup_scope_guard)
    add_subdirectory(${CMAKE_SOURCE_DIR}/external/scope_guard)
endfunction()

function(setup_spdlog)
    if (NOT DEFINED SPDLOG_BUILD_SHARED)
        set(SPDLOG_BUILD_SHARED ON)
    endif()
    set(SPDLOG_FMT_EXTERNAL OFF)
    set(SPDLOG_FMT_EXTERNAL_HO ON)
    set(CHECK_SOURCE "#include <spdlog/spdlog.h>
        #if !__has_include(<spdlog/cfg/env.h>) // required by verboseness level setting
        #error libspdlog 1.9 or newer is required
        #endif
        int main()
        {
            spdlog::info(\"hello\");
            return 0;
        }")

    set(FMT_TARGET_NAME "fmt")
    if (TARGET fmt-header-only)
        set(FMT_TARGET_NAME "fmt-header-only")
    endif()

    setup_library("${CHECK_SOURCE}"
                  NAME spdlog
                  GIT_REPOSITORY https://github.com/gabime/spdlog.git
                  GIT_TAG v1.17.0
                  TEST_DEFINITIONS -DSPDLOG_FMT_EXTERNAL
                  TEST_LINK_LIBS ${FMT_TARGET_NAME}
                  CXX_FLAGS "-Wno-attributes -Wno-reorder -Wno-redundant-move"
                  )
endfunction()

function(setup_steamworkssdk)
    set(STEAMWORKS_SDK_DIR "$ENV{STEAMWORKS_SDK_DIR}" CACHE PATH "Path to an extracted Steamworks SDK (skips download)")
    if (STEAMWORKS_SDK_DIR)
        set(steamworkssdk_SOURCE_DIR "${STEAMWORKS_SDK_DIR}")
    else()
        fail_if_downloads_disabled("Steamworks SDK (set STEAMWORKS_SDK_DIR)")
        FetchContent_Declare(steamworkssdk
            URL https://github.com/julianxhokaxhiu/SteamworksSDKCI/releases/download/1.53/SteamworksSDK-v1.53.0_x64.zip
            URL_HASH MD5=322c2c90c3ab76201c92f4a2c443f664
            CONFIGURE_COMMAND ""
            BUILD_COMMAND ""
            )
        FetchContent_MakeAvailable(steamworkssdk)
    endif()


    add_library(steamworks_sdk SHARED IMPORTED GLOBAL)
    target_include_directories(steamworks_sdk SYSTEM INTERFACE ${steamworkssdk_SOURCE_DIR}/include)

    if (APPLE)
        set(STEAMWORKS_LIB_PATH "${steamworkssdk_SOURCE_DIR}/lib/steam/libsteam_api.dylib" PARENT_SCOPE)
        set(STEAMWORKS_LIB_PATH "${steamworkssdk_SOURCE_DIR}/lib/steam/libsteam_api.dylib")
    else()
        set(STEAMWORKS_LIB_PATH "${steamworkssdk_SOURCE_DIR}/bin/steam/libsteam_api.so" PARENT_SCOPE)
        set(STEAMWORKS_LIB_PATH "${steamworkssdk_SOURCE_DIR}/bin/steam/libsteam_api.so")
    endif()
    set_property(TARGET steamworks_sdk PROPERTY IMPORTED_LOCATION "${STEAMWORKS_LIB_PATH}")

    # Steamworks SDK headers contain a bunch of macros ending with additional ';'
    target_compile_options(steamworks_sdk INTERFACE "-Wno-pedantic")

    add_compile_options_to_target(COMPILER_ID Clang
                                  COMPILE_OPTIONS "-Wno-gnu-zero-variadic-macro-arguments"
                                  TARGET steamworks_sdk
                                  WARNING_MESSAGE "Applying workaround for Clang and Steamworks SDK - -Wno-gnu-zero-variadic-macro-arguments")

    add_library(steamworks::sdk ALIAS steamworks_sdk)
endfunction()

function(setup_trompeloeil)
    set(CHECK_SOURCE "#if __has_include(<doctest/trompeloeil.hpp>)
                      #else
                      #error no doctest/trompeloeil.hpp
                      #endif
                      #if __has_include(<trompeloeil.hpp>)
                      #else
                      #error no trompeloeil.hpp
                      #endif
                      int main() { }")
    setup_library("${CHECK_SOURCE}"
                  NAME trompeloeil
                  GIT_REPOSITORY https://github.com/rollbear/trompeloeil.git
                  GIT_TAG v49
                  HEADER_ONLY
                  )
    if (NOT TARGET trompeloeil::trompeloeil)
        add_library(trompeloeil::trompeloeil ALIAS trompeloeil)
    endif()

    add_compile_options_to_target(
        TARGET trompeloeil
        SCOPE INTERFACE
        WHEN "${CMAKE_CXX_STANDARD}" GREATER_EQUAL 20
        OPTIONS -Wno-deprecated
        WARNING_MESSAGE "Suppressing C++20 deprecation warning for trompeloeil implicit 'this' capture"
    )
endfunction()
