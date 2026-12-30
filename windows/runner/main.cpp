#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  // LA VERSION DE DIAGNOSTIC S'ANNONCE DANS SON TITRE, et ce n'est pas
  // cosmetique : c'est ce qui rend l'interrupteur verifiable. Toute copie
  // d'ecran prise avec elle porte la mention -- donc on sait, en la
  // regardant, qu'elle vient d'un binaire capturable. Une version protegee
  // ne peut pas afficher ce titre : elle ne produit aucune copie d'ecran.
#ifdef SIG_ENSOA_CAPTURE_AUTORISEE
  const wchar_t* titre = L"SIG ENSOA - DIAGNOSTIC (capture autorisee)";
#else
  const wchar_t* titre = L"SIG ENSOA";
#endif
  if (!window.Create(titre, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
