#include "flutter_window.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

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
  cutora_channels_ = std::make_unique<WindowsCutoraChannels>(
      GetHandle(), flutter_controller_->engine()->messenger());
  DragAcceptFiles(GetHandle(), TRUE);

  // Force dark immersive window frame & crisp rounded corners on Windows 11.
  BOOL dark_mode = TRUE;
  DwmSetWindowAttribute(GetHandle(), DWMWA_USE_IMMERSIVE_DARK_MODE, &dark_mode,
                        sizeof(dark_mode));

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

void FlutterWindow::OnDestroy() {
  cutora_channels_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_CUTORA_DISPATCH && cutora_channels_) {
    cutora_channels_->ExecuteDispatchedCallback(wparam, lparam);
    return 0;
  }

  if (message == WM_NCCALCSIZE && wparam == TRUE) {
    // Extend client area into the top non-client titlebar while keeping
    // native DWM border, rounded corners, and Aero Snap intact.
    auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    if (IsZoomed(hwnd)) {
      HMONITOR mon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      MONITORINFO mi{sizeof(mi)};
      if (GetMonitorInfoW(mon, &mi)) {
        params->rgrc[0] = mi.rcWork;
      }
    }
    return 0;
  }

  if (message == WM_GETMINMAXINFO) {
    auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
    UINT dpi = GetDpiForWindow(hwnd);
    double scale = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
    mmi->ptMinTrackSize.x = static_cast<LONG>(1040 * scale);
    mmi->ptMinTrackSize.y = static_cast<LONG>(680 * scale);
    return 0;
  }

  if (message == WM_NCHITTEST && !IsZoomed(hwnd)) {
    POINT pt{static_cast<short>(LOWORD(lparam)),
             static_cast<short>(HIWORD(lparam))};
    ScreenToClient(hwnd, &pt);
    RECT rc{};
    GetClientRect(hwnd, &rc);
    constexpr int border = 6;
    bool left = pt.x < border;
    bool right = pt.x >= rc.right - border;
    bool top = pt.y < border;
    bool bottom = pt.y >= rc.bottom - border;
    if (top && left) return HTTOPLEFT;
    if (top && right) return HTTOPRIGHT;
    if (bottom && left) return HTBOTTOMLEFT;
    if (bottom && right) return HTBOTTOMRIGHT;
    if (left) return HTLEFT;
    if (right) return HTRIGHT;
    if (top) return HTTOP;
    if (bottom) return HTBOTTOM;
  }

  if (message == WM_DROPFILES && cutora_channels_) {
    HDROP hdrop = reinterpret_cast<HDROP>(wparam);
    UINT count = DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
    std::vector<std::string> paths;
    paths.reserve(count);
    for (UINT i = 0; i < count; ++i) {
      UINT len = DragQueryFileW(hdrop, i, nullptr, 0);
      if (len > 0) {
        std::wstring wpath(len + 1, L'\0');
        DragQueryFileW(hdrop, i, wpath.data(), len + 1);
        wpath.resize(len);
        int utf8_len = WideCharToMultiByte(CP_UTF8, 0, wpath.c_str(),
                                           static_cast<int>(wpath.size()),
                                           nullptr, 0, nullptr, nullptr);
        if (utf8_len > 0) {
          std::string utf8(utf8_len, '\0');
          WideCharToMultiByte(CP_UTF8, 0, wpath.c_str(),
                              static_cast<int>(wpath.size()), utf8.data(),
                              utf8_len, nullptr, nullptr);
          paths.push_back(std::move(utf8));
        }
      }
    }
    DragFinish(hdrop);
    cutora_channels_->OnDroppedFiles(paths);
    return 0;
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

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
