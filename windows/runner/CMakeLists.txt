cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# La capture d'ecran : fermee par defaut, ouverte seulement sur demande.
#
# L'application montre des dossiers d'eleves, des consultations medicales et
# des inventaires d'armement. Une capture les sort sans laisser de trace au
# journal d'audit.
#
# Pour une version de DIAGNOSTIC -- celle qu'on utilise pour envoyer une
# copie d'ecran decrivant une anomalie :
#
#   .\outils\installateur_windows.ps1 -Diagnostic
#
# Le script pose la variable d'environnement lue plus bas, puis vide le cache
# CMake. A la main, si besoin :
#
#   $env:SIG_ENSOA_CAPTURE_AUTORISEE = '1'
#   Remove-Item build\windows\x64\CMakeCache.txt
#   flutter build windows --release
#
# L'oubli se fait du bon cote : sans drapeau, la version est protegee.
option(SIG_ENSOA_CAPTURE_AUTORISEE
  "Produire une version de diagnostic, capturable a l'ecran" OFF)
# `flutter build windows` n'offre aucun moyen de passer un -D a CMake : le
# script d'empaquetage passe donc par l'environnement, et vide le cache
# CMake pour que le changement soit relu.
if(DEFINED ENV{SIG_ENSOA_CAPTURE_AUTORISEE})
  set(SIG_ENSOA_CAPTURE_AUTORISEE ON)
endif()
if(SIG_ENSOA_CAPTURE_AUTORISEE)
  target_compile_definitions(${BINARY_NAME} PRIVATE "SIG_ENSOA_CAPTURE_AUTORISEE")
  message(WARNING
    "SIG ENSOA : version de DIAGNOSTIC, la capture d'ecran est AUTORISEE. "
    "Ne la distribuez pas.")
endif()

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
