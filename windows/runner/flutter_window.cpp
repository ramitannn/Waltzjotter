#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "handwriting.h"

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
  RegisterHandwriting(flutter_controller_->engine()->messenger(), GetHandle());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "waltzjotter/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() != "setCaption" || !args) {
          result->NotImplemented();
          return;
        }
        const auto color = args->find(flutter::EncodableValue("color"));
        const auto dark = args->find(flutter::EncodableValue("dark"));
        if (color == args->end() || dark == args->end() ||
            !std::holds_alternative<bool>(dark->second)) {
          result->Error("bad_args", "setCaption needs color and dark");
          return;
        }
        const auto argb = static_cast<uint32_t>(color->second.LongValue());
        caption_ = Caption{RGB((argb >> 16) & 0xFF, (argb >> 8) & 0xFF,
                               argb & 0xFF),
                           std::get<bool>(dark->second)};
        ApplyCaption();
        result->Success();
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::ApplyCaption() {
  if (!caption_) return;
  // Attribute ids from dwmapi.h; older SDKs lack the names.
  constexpr DWORD kDarkMode = 20;
  constexpr DWORD kCaptionColor = 35;
  constexpr DWORD kTextColor = 36;
  HWND hwnd = GetHandle();
  BOOL dark = caption_->dark;
  DwmSetWindowAttribute(hwnd, kDarkMode, &dark, sizeof(dark));
  COLORREF color = caption_->color;
  DwmSetWindowAttribute(hwnd, kCaptionColor, &color, sizeof(color));
  COLORREF text = dark ? RGB(0xF2, 0xF2, 0xF7) : RGB(0x1C, 0x1C, 0x1E);
  DwmSetWindowAttribute(hwnd, kTextColor, &text, sizeof(text));
}

void FlutterWindow::OnDestroy() {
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

  if (HandleHandwritingMessage(message, lparam)) {
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_DWMCOLORIZATIONCOLORCHANGED: {
      // The base class resets the bar to the Windows theme; put ours back.
      LRESULT r = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      ApplyCaption();
      return r;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
