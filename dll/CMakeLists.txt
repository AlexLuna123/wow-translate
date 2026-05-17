cmake_minimum_required(VERSION 3.20)
project(WoWTranslate VERSION 0.1.0)

# Set C++ standard
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Set output directory
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

# Create the WoWTranslate DLL
add_library(WoWTranslate SHARED
    src/dllmain.cpp
    src/lua_interface.cpp
    src/translator_core.cpp
    src/logging.cpp
    src/utils.cpp
    src/WoWTranslate.def
)

# Include directories
target_include_directories(WoWTranslate PRIVATE
    include
    third_party
)

# MinHook - build from source to always match the current MSVC toolset.
# This avoids the C1900 IL version mismatch caused by linking a pre-built
# MinHook.x86.lib compiled with a different MSVC update.
set(MINHOOK_SRC "${CMAKE_CURRENT_SOURCE_DIR}/third_party/minhook-master/src")

if(EXISTS "${MINHOOK_SRC}/hook.c")
    add_library(minhook STATIC
        ${MINHOOK_SRC}/hook.c
        ${MINHOOK_SRC}/buffer.c
        ${MINHOOK_SRC}/trampoline.c
        ${MINHOOK_SRC}/hde/hde32.c
        ${MINHOOK_SRC}/hde/hde64.c
    )
    target_include_directories(minhook PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}/third_party/minhook-master/include
    )
    # Match runtime to the parent project
    set_property(TARGET minhook PROPERTY
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

    message(STATUS "Building MinHook from source: ${MINHOOK_SRC}")
    add_compile_definitions(MINHOOK_AVAILABLE)
    set(MINHOOK_TARGET minhook)
else()
    message(WARNING "MinHook source not found at ${MINHOOK_SRC} - hooks disabled")
    set(MINHOOK_TARGET "")
endif()

# Link libraries - winhttp for LibreTranslate HTTP calls
target_link_libraries(WoWTranslate PRIVATE
    kernel32
    user32
    shell32
    winhttp
)

if(MINHOOK_TARGET)
    target_link_libraries(WoWTranslate PRIVATE ${MINHOOK_TARGET})
    target_include_directories(WoWTranslate PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/third_party/minhook-master/include
    )
endif()

# Compiler-specific settings
if(MSVC)
    # Set static runtime library for release builds
    set_property(TARGET WoWTranslate PROPERTY
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

    # Additional MSVC settings
    target_compile_options(WoWTranslate PRIVATE
        /W4
        /permissive-
    )

    # Enable larger object files for complex translation logic
    target_compile_options(WoWTranslate PRIVATE /bigobj)
endif()

# Debug configurations
set_target_properties(WoWTranslate PROPERTIES
    DEBUG_POSTFIX "_d"
)

# Install rules
install(TARGETS WoWTranslate
    RUNTIME DESTINATION bin
    LIBRARY DESTINATION lib
)
