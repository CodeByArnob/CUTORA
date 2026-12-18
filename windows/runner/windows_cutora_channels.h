#ifndef RUNNER_WINDOWS_CUTORA_CHANNELS_H_
#define RUNNER_WINDOWS_CUTORA_CHANNELS_H_

#include <windows.h>
#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "ben3_windows_engine.h"

constexpr UINT WM_CUTORA_DISPATCH = WM_APP + 101;

class WindowsCutoraChannels {
 public:
  WindowsCutoraChannels(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~WindowsCutoraChannels();

  void OnDroppedFiles(const std::vector<std::string>& paths);
  void ExecuteDispatchedCallback(WPARAM wparam, LPARAM lparam);

 private:
  void PostToMainThread(std::function<void()> fn);
  void EmitStage(const std::string& stage);

  void HandleNativeMethod(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleWindowsMethod(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> native_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> stage_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> windows_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> drop_channel_;

  std::mutex sink_mutex_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> stage_sink_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> drop_sink_;

  Ben3WindowsEngine engine_;
  std::atomic<bool> is_processing_{false};
  std::atomic<bool> cancel_requested_{false};
};

#endif  // RUNNER_WINDOWS_CUTORA_CHANNELS_H_
