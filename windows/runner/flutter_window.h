#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

// Marca del WM_COPYDATA con el que main.cpp le pasa la sección pedida a la ventana abierta.
constexpr ULONG_PTR kSerieCopyDataAbrir = 0x53524A42;  // «SRJB»

// A window that does nothing but host a Flutter view.
// true = no mostrar la ventana al arrancar (ver main.cpp).
extern bool g_arrancar_escondida;

class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Botones Atrás / Adelante que Windows manda como comando (WM_APPCOMMAND): ver lib/ui/navegacion.dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> nav_channel_;

  // Acceso directo de una sección con la app ya abierta (WM_COPYDATA): ver lib/serie/marco.dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> abrir_channel_;

};

#endif  // RUNNER_FLUTTER_WINDOW_H_
