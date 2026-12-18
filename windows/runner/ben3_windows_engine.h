#ifndef RUNNER_BEN3_WINDOWS_ENGINE_H_
#define RUNNER_BEN3_WINDOWS_ENGINE_H_

#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

namespace Ort {
struct Env;
struct Session;
}  // namespace Ort

struct Ben3InferenceOutput {
  int width = 0;
  int height = 0;
  std::vector<uint8_t> foreground_bgra;
  std::vector<uint8_t> alpha_mask_bgra;
  int selected_hypothesis = 0;
  std::vector<double> scores;
  int64_t preprocess_ms = 0;
  int64_t inference_ms = 0;
  int64_t postprocess_ms = 0;
  int64_t peak_heap_mb = 0;
};

class Ben3WindowsEngine {
 public:
  static constexpr int kModelInputSize = 1024;
  static constexpr int kNumHypotheses = 3;

  Ben3WindowsEngine();
  ~Ben3WindowsEngine();

  Ben3WindowsEngine(const Ben3WindowsEngine&) = delete;
  Ben3WindowsEngine& operator=(const Ben3WindowsEngine&) = delete;

  Ben3InferenceOutput RunInference(
      const uint8_t* source_bgra,
      int orig_width,
      int orig_height,
      const std::wstring& model_path,
      int num_threads,
      const std::atomic<bool>& cancel_flag,
      const std::function<void(const std::string&)>& on_stage);

  void CloseSession();

 private:
  void EnsureLoaded(const std::wstring& model_path, int num_threads);
  void CloseSessionLocked();

  std::mutex mutex_;
  std::unique_ptr<Ort::Env> env_;
  std::unique_ptr<Ort::Session> session_;
  std::wstring loaded_model_path_;
  int loaded_threads_ = -1;
};

#endif  // RUNNER_BEN3_WINDOWS_ENGINE_H_
