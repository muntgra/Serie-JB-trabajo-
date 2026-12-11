#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shobjidl.h>
#include <windows.h>

#include <cwchar>
#include <cwctype>
#include <string>

#include "flutter_window.h"
#include "utils.h"

// =====================================================================================
//  ARRANQUE DE SERIE JB EN WINDOWS
// =====================================================================================
//  · UNA SOLA COPIA: si Serie JB ya está abierta, esta copia le pasa la sección pedida
//    («--seccion=gastos», la pone el acceso directo de cada sección; sin nada = la pantalla
//    general) con un WM_COPYDATA, la trae al frente y termina. La ventana abierta se pasa a esa
//    sección (flutter_window.cpp → canal «seriejb/abrir» → lib/serie/marco.dart).
//    Excepción: «--salir» (lo usa el instalador antes de actualizar) sigue, escondida, para que
//    la parte en Dart le pida a la copia abierta que guarde y se cierre (lib/serie/timbre.dart).
//  · BARRA DE TAREAS: cada acceso directo tiene su «identidad» (AppUserModelID, la misma que le
//    pone el instalador al acceso). Así, si Javier ancla «Gastos» a la barra de tareas y abre
//    la app desde ahí, la ventana aparece en ESE ícono anclado.
// =====================================================================================

namespace {

// La sección de «--seccion=gastos» (o "inicio" si no vino ninguna). Solo letras: nada raro llega
// a la otra ventana.
std::string SeccionPedida(const wchar_t* command_line) {
  const wchar_t* p = wcsstr(command_line, L"--seccion=");
  if (!p) return "inicio";
  p += wcslen(L"--seccion=");
  std::string s;
  while (*p && s.size() < 20 && ((*p >= L'a' && *p <= L'z') || (*p >= L'A' && *p <= L'Z'))) {
    s.push_back(static_cast<char>(towlower(*p)));
    ++p;
  }
  if (s == "trabajo" || s == "gastos" || s == "presupuestos") return s;
  return "inicio";
}

// Identidad en la barra de tareas (tiene que ser IGUAL a la del acceso directo: serie.iss).
const wchar_t* IdentidadDe(const std::string& seccion) {
  if (seccion == "trabajo") return L"Boccanera.SerieJB.Trabajo";
  if (seccion == "gastos") return L"Boccanera.SerieJB.Gastos";
  if (seccion == "presupuestos") return L"Boccanera.SerieJB.Presupuestos";
  return L"Boccanera.SerieJB";
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const bool salir = wcsstr(command_line, L"--salir") != nullptr;
  const std::string seccion = SeccionPedida(command_line);
  HANDLE instance_mutex = ::CreateMutexW(nullptr, TRUE, L"SerieJB.InstanciaUnica");
  if (::GetLastError() == ERROR_ALREADY_EXISTS && !salir) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Serie JB (Trabajo)");
    if (existing) {
      COPYDATASTRUCT cds{};
      cds.dwData = kSerieCopyDataAbrir;
      cds.cbData = static_cast<DWORD>(seccion.size());
      cds.lpData = const_cast<char*>(seccion.data());
      DWORD_PTR resultado = 0;
      ::SendMessageTimeoutW(existing, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&cds),
                            SMTO_ABORTIFHUNG, 3000, &resultado);
      if (!::IsWindowVisible(existing)) {
        ::ShowWindow(existing, SW_SHOWMAXIMIZED);
      } else if (::IsIconic(existing)) {
        ::ShowWindow(existing, SW_RESTORE);
      }
      ::SetForegroundWindow(existing);
    }
    return EXIT_SUCCESS;
  }
  // («--salir» arranca escondida: solo le pide a la copia abierta que guarde y se cierre.)
  g_arrancar_escondida = salir;

  // (antes de crear la ventana: así la barra de tareas la agrupa con su acceso directo)
  ::SetCurrentProcessExplicitAppUserModelID(IdentidadDe(seccion));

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
  // Tamaño al "restaurar" la ventana; al abrir se muestra maximizada
  // (ver Win32Window::Show).
  Win32Window::Point origin(80, 40);
  Win32Window::Size size(1440, 900);
  if (!window.Create(L"Serie JB (Trabajo)", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
