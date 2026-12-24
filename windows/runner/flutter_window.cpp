#include "flutter_window.h"

#include <mmsystem.h>

#include <optional>
#include <string>

#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
// Mensaje que manda el ícono junto al reloj, y los comandos de su menú.
constexpr UINT kMsgBandeja = WM_APP + 77;
constexpr UINT kAbrir = 1, kSalir = 2;

// UTF-8 (lo que manda Dart) → texto de Windows.
std::wstring Ancho(const std::string& s) {
  if (s.empty()) return std::wstring();
  const int n = ::MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

// ── SIN ACCESIBILIDAD DE WINDOWS (dic 2026) ─────────────────────────────────────────────
//  POR QUÉ: con Serie JB abierta (sobre todo en Presupuestos) a Javier se le trababan TODAS las
//  ventanas de la PC (no podía maximizar ni cerrar nada, ni Brave) hasta salir de Serie JB, y
//  Windows tenía guardados decenas de cierres forzados de las apps JB. La causa está en el motor
//  de Flutter para Windows: cuando un programa de «UI Automation» (lectores de pantalla y muchas
//  herramientas comunes que leen otras ventanas) le pregunta a la app qué muestra, Flutter arma
//  su árbol de accesibilidad, y ese código tiene fallas conocidas y abiertas:
//    · se cuelga varios segundos con textos de muchas líneas (flutter/flutter#196183): la hoja
//      de Presupuestos y las descripciones largas son justo eso; mientras tanto el programa que
//      preguntó también queda esperando, y si es parte de Windows se traba todo;
//    · cierra la app de golpe (flutter/flutter#175041, #195399, #198684).
//  QUÉ SE HACE: la ventana de Flutter (la hija, la que dibuja) NO contesta los pedidos de
//  accesibilidad (WM_GETOBJECT para UI Automation y para MSAA): contesta Windows por ella, como
//  con cualquier ventana sin contenido accesible. Así Flutter nunca arma ese árbol.
//  QUÉ SE PIERDE: Narrador u otro lector de pantalla no puede leer el contenido de Serie JB en
//  la PC (Javier no los usa). El celular no cambia. Si algún día se necesita, sacar este bloque
//  SOLO cuando Flutter haya arreglado esas fallas, y probarlo con Presupuestos abierto.
WNDPROC g_proc_vista = nullptr;
constexpr LONG kUiaRootObjectId = -25;  // (de uiautomationcoreapi.h)

LRESULT CALLBACK VistaSinAccesibilidad(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_GETOBJECT) {
    const LONG pedido = static_cast<LONG>(lparam);
    if (pedido == kUiaRootObjectId || pedido == static_cast<LONG>(OBJID_CLIENT)) {
      return ::DefWindowProcW(hwnd, message, wparam, lparam);
    }
  }
  return ::CallWindowProcW(g_proc_vista, hwnd, message, wparam, lparam);
}
}  // namespace

// true = no mostrar la ventana al arrancar (ver main.cpp: «--escondida» / «--salir»).
bool g_arrancar_escondida = false;

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  // Canal «seriejb/nav»: los botones laterales del mouse que llegan como comando de Windows
  // (los usa la sección Presupuestos: lib/presupuestos/ui/navegacion.dart).
  nav_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "seriejb/nav",
      &flutter::StandardMethodCodec::GetInstance());
  // Canal «seriejb/abrir»: el acceso directo de una sección con la app ya abierta (main.cpp le
  // manda a esta ventana un WM_COPYDATA con la sección; se le pasa a lib/serie/marco.dart).
  abrir_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "seriejb/abrir",
      &flutter::StandardMethodCodec::GetInstance());
  // Canal «seriejb/bandeja» y el ícono junto al reloj (ver flutter_window.h).
  bandeja_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "seriejb/bandeja",
      &flutter::StandardMethodCodec::GetInstance());
  bandeja_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "aviso") {
          std::string titulo, texto;
          bool fuerte = false;
          if (const auto* m = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto t = m->find(flutter::EncodableValue("titulo"));
            auto x = m->find(flutter::EncodableValue("texto"));
            auto f = m->find(flutter::EncodableValue("fuerte"));
            if (t != m->end()) if (const auto* v = std::get_if<std::string>(&t->second)) titulo = *v;
            if (x != m->end()) if (const auto* v = std::get_if<std::string>(&x->second)) texto = *v;
            if (f != m->end()) if (const auto* v = std::get_if<bool>(&f->second)) fuerte = *v;
          }
          AvisoBandeja(Ancho(titulo), Ancho(texto), fuerte);
          result->Success();
        } else if (call.method_name() == "alarma") {
          // AVISO DEL CALENDARIO (pedido de Javier: «que suene de todo»): suena la alarma de
          // Windows en bucle (hasta «callar» o un minuto, lo corta Dart: lib/calendario/ui/
          // alerta.dart) y el botón de la barra de tareas titila hasta que se mira la ventana.
          const wchar_t* sonidos[] = {L"C:\\Windows\\Media\\Alarm01.wav", L"C:\\Windows\\Media\\Alarm02.wav", L"C:\\Windows\\Media\\Windows Notify Calendar.wav"};
          bool sono = false;
          for (const auto* snd : sonidos) {
            if (::GetFileAttributesW(snd) != INVALID_FILE_ATTRIBUTES) {
              sono = ::PlaySoundW(snd, nullptr, SND_FILENAME | SND_ASYNC | SND_LOOP | SND_NODEFAULT) != FALSE;
              if (sono) break;
            }
          }
          if (!sono) ::PlaySoundW(L"SystemExclamation", nullptr, SND_ALIAS | SND_ASYNC);
          FLASHWINFO fw{};
          fw.cbSize = sizeof(fw);
          fw.hwnd = GetHandle();
          fw.dwFlags = FLASHW_ALL | FLASHW_TIMERNOFG;
          ::FlashWindowEx(&fw);
          result->Success();
        } else if (call.method_name() == "callar") {
          ::PlaySoundW(nullptr, nullptr, 0);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
  msg_barra_creada_ = ::RegisterWindowMessageW(L"TaskbarCreated");
  PonerBandeja();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  // la ventana que dibuja no contesta pedidos de accesibilidad (ver VistaSinAccesibilidad)
  if (HWND vista = flutter_controller_->view()->GetNativeWindow(); vista && !g_proc_vista) {
    g_proc_vista = reinterpret_cast<WNDPROC>(::SetWindowLongPtrW(
        vista, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(VistaSinAccesibilidad)));
  }

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!g_arrancar_escondida) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  SacarBandeja();
  nav_channel_ = nullptr;
  abrir_channel_ = nullptr;
  bandeja_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  // (si el Explorador de Windows se reinicia, el ícono junto al reloj se pone de nuevo)
  if (msg_barra_creada_ != 0 && message == msg_barra_creada_) {
    bandeja_puesta_ = false;
    PonerBandeja();
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    // El ícono junto al reloj: clic → mostrar la ventana; clic derecho → menú.
    case kMsgBandeja:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
          if (bandeja_channel_) bandeja_channel_->InvokeMethod("mostrar", nullptr);
          return 0;
        case WM_RBUTTONUP:
        case WM_CONTEXTMENU:
          MenuBandeja();
          return 0;
      }
      return 0;
    // Otra copia (un acceso directo) pide una sección: llega la clave («gastos», «inicio»...).
    case WM_COPYDATA: {
      const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (cds && cds->dwData == kSerieCopyDataAbrir && cds->lpData && cds->cbData > 0 &&
          cds->cbData < 64 && abrir_channel_) {
        std::string seccion(static_cast<const char*>(cds->lpData), cds->cbData);
        abrir_channel_->InvokeMethod(
            "abrir", std::make_unique<flutter::EncodableValue>(seccion));
        return TRUE;
      }
      break;
    }
    // Botones laterales del mouse (o teclas «Atrás» / «Adelante») que Windows manda como comando:
    // se pasan a la app (lib/serie/marco.dart, botonMouse). Los que llegan como botón del mouse
    // los ve Flutter solo; si llegan por los dos lados, la app descarta el repetido.
    case WM_APPCOMMAND: {
      const int cmd = GET_APPCOMMAND_LPARAM(lparam);
      if ((cmd == APPCOMMAND_BROWSER_BACKWARD || cmd == APPCOMMAND_BROWSER_FORWARD) && nav_channel_) {
        nav_channel_->InvokeMethod(
            "nav", std::make_unique<flutter::EncodableValue>(
                       std::string(cmd == APPCOMMAND_BROWSER_FORWARD ? "adelante" : "atras")));
        return TRUE;
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

// ── Ícono junto al reloj ─────────────────────────────────────────────────────────────

void FlutterWindow::PonerBandeja() {
  if (bandeja_puesta_) return;
  bandeja_ = {};
  bandeja_.cbSize = sizeof(bandeja_);
  bandeja_.hWnd = GetHandle();
  bandeja_.uID = 1;
  bandeja_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  bandeja_.uCallbackMessage = kMsgBandeja;
  bandeja_.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  wcscpy_s(bandeja_.szTip, L"Serie JB (Trabajo)");
  bandeja_puesta_ = ::Shell_NotifyIconW(NIM_ADD, &bandeja_) != FALSE;
}

void FlutterWindow::SacarBandeja() {
  if (!bandeja_puesta_) return;
  ::Shell_NotifyIconW(NIM_DELETE, &bandeja_);
  bandeja_puesta_ = false;
  if (bandeja_.hIcon) {
    ::DestroyIcon(bandeja_.hIcon);
    bandeja_.hIcon = nullptr;
  }
}

void FlutterWindow::MenuBandeja() {
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenuW(menu, MF_STRING, kAbrir, L"Abrir Serie JB");
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kSalir, L"Salir (cerrar del todo)");
  ::SetMenuDefaultItem(menu, kAbrir, FALSE);
  POINT p;
  ::GetCursorPos(&p);
  // (para que el menú se cierre al hacer clic en otro lado)
  ::SetForegroundWindow(GetHandle());
  const UINT elegido = static_cast<UINT>(::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN, p.x, p.y, 0,
      GetHandle(), nullptr));
  ::PostMessageW(GetHandle(), WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  if (!bandeja_channel_) return;
  if (elegido == kAbrir) bandeja_channel_->InvokeMethod("mostrar", nullptr);
  if (elegido == kSalir) bandeja_channel_->InvokeMethod("salir", nullptr);
}

void FlutterWindow::AvisoBandeja(const std::wstring& titulo, const std::wstring& texto, bool fuerte) {
  if (!bandeja_puesta_) return;
  NOTIFYICONDATAW n = bandeja_;
  n.uFlags = NIF_INFO;
  // (los avisos del Calendario —«fuerte»— van como advertencia grande y sin respetar el «no
  //  molestar»: Javier pidió que se vean sí o sí)
  n.dwInfoFlags = fuerte ? (NIIF_WARNING | NIIF_LARGE_ICON) : (NIIF_INFO | NIIF_RESPECT_QUIET_TIME);
  wcsncpy_s(n.szInfoTitle, titulo.c_str(), _TRUNCATE);
  wcsncpy_s(n.szInfo, texto.c_str(), _TRUNCATE);
  ::Shell_NotifyIconW(NIM_MODIFY, &n);
}
