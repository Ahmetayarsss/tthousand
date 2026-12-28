#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Thousand: tek örnek. "--arka" (penceresiz eşitleme; Görev Zamanlayıcı çağırır) uygulama açıkken hiçbir şey
  // yapmaz; uygulama açılırken arka plan çalışması sürüyorsa bitmesi beklenir; ikinci kez açılırsa açık pencere öne
  // gelir. (İki örnek aynı depoyu aynı anda yazmasın.)
  const bool arka = ::wcsstr(command_line, L"--arka") != nullptr;
  // Deneme (geliştirme) örneği ayrı depo kullanır (lib/cekirdek/deneme.dart); kullanıcının örneğini beklemez/engellemez.
  wchar_t yol[MAX_PATH] = L"";
  ::GetModuleFileNameW(nullptr, yol, MAX_PATH);
  const bool deneme = ::wcsstr(command_line, L"--deneme") || ::wcsstr(yol, L"\\build\\windows\\") ||
                      ::GetEnvironmentVariableW(L"CLAUDE_CODE_SESSION_ID", nullptr, 0) > 0;
  ::CreateMutexW(nullptr, FALSE, deneme ? L"Local\\ThousandDeneme" : L"Local\\ThousandTekOrnek");
  if (!deneme && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (arka) return EXIT_SUCCESS;
    const wchar_t* sinif = L"FLUTTER_RUNNER_WIN32_WINDOW";
    HWND w = ::FindWindowW(sinif, L"Thousand");
    if (w && ::IsWindowVisible(w)) {
      if (::IsIconic(w)) ::ShowWindow(w, SW_RESTORE);
      ::SetForegroundWindow(w);
      return EXIT_SUCCESS;
    }
    for (int i = 0; i < 150 && ::FindWindowW(sinif, L"Thousand"); i++) ::Sleep(200);
  }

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
  window.SetGizli(arka);
  // Thousand: telefon oranında dar ve uzun pencere (eski masaüstü sürümüyle aynı: 520x900, en az 380x600).
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(520, 900);
  if (!window.Create(L"Thousand", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    // Thousand: F11 tam ekranla normal pencere arasında geçer (tuş Flutter'a gitmez).
    if (msg.message == WM_KEYDOWN && msg.wParam == VK_F11) {
      if (!(msg.lParam & (1 << 30))) window.TamEkranDegistir();
      continue;
    }
    if (msg.message == WM_KEYUP && msg.wParam == VK_F11) continue;
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
