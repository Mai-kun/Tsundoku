#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <windows.ui.viewmanagement.h>
#include <wrl/client.h>
#include <wrl/wrappers/corewrappers.h>

#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"

namespace {

// Get the accent itself. DWM's window tint can include a different opacity
// and is used only as a notification that the preference may have changed.
flutter::EncodableValue ReadAccent() {
  using namespace ABI::Windows::UI::ViewManagement;
  Microsoft::WRL::Wrappers::RoInitializeWrapper runtime(RO_INIT_SINGLETHREADED);
  if (FAILED(runtime)) {
    return flutter::EncodableValue();
  }
  Microsoft::WRL::ComPtr<IInspectable> instance;
  Microsoft::WRL::ComPtr<IUISettings3> settings;
  ABI::Windows::UI::Color color{};
  if (FAILED(RoActivateInstance(
          Microsoft::WRL::Wrappers::HStringReference(
              RuntimeClass_Windows_UI_ViewManagement_UISettings).Get(),
          instance.GetAddressOf())) ||
      FAILED(instance.As(&settings)) ||
      FAILED(settings->GetColorValue(UIColorType_Accent, &color)) ||
      color.A != 255) {
    return flutter::EncodableValue();
  }
  return flutter::EncodableValue((color.R << 16) | (color.G << 8) | color.B);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {
  // WM_QUIT can end the loop without WM_DESTROY. Release the view while
  // dispatch can still reach this class's OnDestroy.
  Destroy();
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  auto controller = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // A failed controller has no view and cannot dispatch window messages.
  if (!controller->engine() || !controller->view() || !GetHandle()) {
    return false;
  }
  flutter_controller_ = std::move(controller);
  RegisterPlugins(flutter_controller_->engine());
  if (!flutter_controller_) {
    return false;
  }
  accent_channel_ = std::make_unique<flutter::MethodChannel<>>(
      flutter_controller_->engine()->messenger(), "dev.tsundoku/system_accent",
      &flutter::StandardMethodCodec::GetInstance());
  accent_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "read") {
      watching_accent_ = true;
      result->Success(ReadAccent());
    } else if (call.method_name() == "stop") {
      watching_accent_ = false;
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  if (!flutter_controller_) {
    return false;
  }

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (flutter_controller_ && GetHandle()) {
      Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  watching_accent_ = false;
  if (accent_channel_) {
    accent_channel_->SetMethodCallHandler(nullptr);
    accent_channel_.reset();
  }
  flutter_controller_.reset();
  explicitly_hidden_ = false;

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Broadcasts arrive on this window's platform thread. No asynchronous
  // WinRT event handler or post-destruction HWND callback is needed.
  if (watching_accent_ && accent_channel_ &&
      (message == WM_DWMCOLORIZATIONCOLORCHANGED || message == WM_SETTINGCHANGE)) {
    accent_channel_->InvokeMethod("changed", nullptr);
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  // Broadcasts can arrive before OnCreate or during controller teardown.
  if (message == WM_FONTCHANGE && flutter_controller_) {
    flutter_controller_->engine()->ReloadSystemFonts();
  }

  const LRESULT result = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  if (!flutter_controller_) {
    return result;
  }

  // Flutter tracks the host and its child HWND separately. SW_HIDE can leave
  // the child at full size, and a later resize can mark it visible again.
  // Reconcile after DefWindowProc has dispatched any nested WM_SIZE.
  const auto* position = message == WM_WINDOWPOSCHANGED
                             ? reinterpret_cast<const WINDOWPOS*>(lparam)
                             : nullptr;
  if ((position && (position->flags & (SWP_HIDEWINDOW | SWP_SHOWWINDOW))) ||
      (message == WM_SIZE && explicitly_hidden_)) {
    explicitly_hidden_ = !IsWindowVisible(hwnd);
    const bool visible = !explicitly_hidden_ && !IsIconic(hwnd);
    auto* engine = flutter_controller_->engine();
    const HWND child = flutter_controller_->view()->GetNativeWindow();
    engine->ProcessExternalWindowMessage(hwnd, WM_SHOWWINDOW, visible, 0);
    engine->ProcessExternalWindowMessage(child, WM_SHOWWINDOW, visible, 0);
  }
  return result;
}
