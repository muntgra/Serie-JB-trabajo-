#include "flutter_window.h"

#include <optional>
#include <string>

#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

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
  nav_channel_ = nullptr;
  abrir_channel_ = nullptr;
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

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    // Botones laterales del mouse (o teclas «Atrás» / «Adelante») que Windows manda como comando:
    // se pasan a la app (lib/ui/navegacion.dart). Los que llegan como botón del mouse los ve
    // Flutter solo; si llegan por los dos lados, la app descarta el repetido.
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
