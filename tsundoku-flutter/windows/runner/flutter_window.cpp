#include "flutter_window.h"

#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"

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
  flutter_controller_.reset();
  explicitly_hidden_ = false;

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
