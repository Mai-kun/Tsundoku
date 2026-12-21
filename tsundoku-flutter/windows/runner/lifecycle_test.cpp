#include "flutter_window.h"

#include "flutter/generated_plugin_registrant.h"

// No plugins or Dart isolate are needed to dispatch pre-controller messages.
void RegisterPlugins(flutter::PluginRegistry*) {}

class TestWindow : public FlutterWindow {
 public:
  using FlutterWindow::FlutterWindow;

  bool FontChange(HWND hwnd) {
    // Capture the original null-controller failure without triggering WER.
    __try {
      MessageHandler(hwnd, WM_FONTCHANGE, 0, 0);
      MessageHandler(hwnd, WM_SETTINGCHANGE, 0, 0);
      return true;
    } __except (GetExceptionCode() == EXCEPTION_ACCESS_VIOLATION
                    ? EXCEPTION_EXECUTE_HANDLER
                    : EXCEPTION_CONTINUE_SEARCH) {
      return false;
    }
  }

  bool teardown_ok = false;

 protected:
  LRESULT MessageHandler(HWND hwnd, UINT message, WPARAM wparam,
                         LPARAM lparam) noexcept override {
    auto result = FlutterWindow::MessageHandler(hwnd, message, wparam, lparam);
    if (message == WM_DESTROY) {
      teardown_ok = FontChange(hwnd);
    }
    return result;
  }

  bool OnCreate() override { return FontChange(GetHandle()); }
};

int main() {
  flutter::DartProject project(L"data");
  TestWindow window(project);
  if (!window.Create(L"Runner lifecycle test", {0, 0}, {100, 100})) {
    return 1;
  }
  window.Destroy();
  return window.teardown_ok ? 0 : 2;
}
