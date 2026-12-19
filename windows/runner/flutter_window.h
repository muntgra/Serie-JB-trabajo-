#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "win32_window.h"

#include <shellapi.h>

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

  // ÍCONO JUNTO AL RELOJ (segundo plano, como Drive, Mega u OBS): lo hace el runner mismo con
  // Shell_NotifyIcon, sin plugins (el plugin tray_manager atendía TODOS los WM_COMMAND de la
  // ventana; acá el menú se resuelve con TPM_RETURNCMD y no pasa ningún WM_COMMAND).
  // Canal «seriejb/bandeja»: el runner le avisa a Dart «mostrar» (clic o «Abrir») y «salir»;
  // Dart le pide «aviso» (un globito la primera vez que la X la deja acá).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> bandeja_channel_;
  NOTIFYICONDATAW bandeja_{};
  bool bandeja_puesta_ = false;
  UINT msg_barra_creada_ = 0;
  void PonerBandeja();
  void SacarBandeja();
  void MenuBandeja();
  void AvisoBandeja(const std::wstring& titulo, const std::wstring& texto, bool fuerte = false);

};

#endif  // RUNNER_FLUTTER_WINDOW_H_
