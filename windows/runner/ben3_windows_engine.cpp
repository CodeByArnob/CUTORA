#include "ben3_windows_engine.h"

#include <windows.h>
#include <psapi.h>
#include <onnxruntime_cxx_api.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <stdexcept>
#include <thread>

namespace {

int64_t NowMs() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::steady_clock::now().time_since_epoch())
      .count();
}

int64_t GetProcessWorkingSetMb() {
  PROCESS_MEMORY_COUNTERS pmc{};
  if (GetProcessMemoryInfo(GetCurrentProcess(), &pmc, sizeof(pmc))) {
    return static_cast<int64_t>(pmc.WorkingSetSize / (1024ULL * 1024ULL));
  }
  return 0;
}

// High-quality bilinear resize of BGRA image.
void ResizeBgraBilinear(const uint8_t* src,
                        int src_w,
                        int src_h,
                        uint8_t* dst,
                        int dst_w,
                        int dst_h) {
  if (src_w == dst_w && src_h == dst_h) {
    std::copy(src, src + static_cast<size_t>(src_w) * src_h * 4, dst);
    return;
  }
  const float scale_x = static_cast<float>(src_w) / static_cast<float>(dst_w);
  const float scale_y = static_cast<float>(src_h) / static_cast<float>(dst_h);

  for (int y = 0; y < dst_h; ++y) {
    const float sy = std::clamp((y + 0.5f) * scale_y - 0.5f, 0.0f,
                                static_cast<float>(src_h - 1));
    const int y0 = static_cast<int>(sy);
    const int y1 = std::min(y0 + 1, src_h - 1);
    const float fy = sy - y0;

    for (int x = 0; x < dst_w; ++x) {
      const float sx = std::clamp((x + 0.5f) * scale_x - 0.5f, 0.0f,
                                  static_cast<float>(src_w - 1));
      const int x0 = static_cast<int>(sx);
      const int x1 = std::min(x0 + 1, src_w - 1);
      const float fx = sx - x0;

      const uint8_t* p00 = src + (static_cast<size_t>(y0) * src_w + x0) * 4;
      const uint8_t* p10 = src + (static_cast<size_t>(y0) * src_w + x1) * 4;
      const uint8_t* p01 = src + (static_cast<size_t>(y1) * src_w + x0) * 4;
      const uint8_t* p11 = src + (static_cast<size_t>(y1) * src_w + x1) * 4;

      uint8_t* out = dst + (static_cast<size_t>(y) * dst_w + x) * 4;
      for (int c = 0; c < 4; ++c) {
        const float top = p00[c] + (p10[c] - p00[c]) * fx;
        const float bot = p01[c] + (p11[c] - p01[c]) * fx;
        const float val = top + (bot - top) * fy;
        out[c] = static_cast<uint8_t>(std::clamp(std::lround(val), 0L, 255L));
      }
    }
  }
}

void ResizeGrayBilinear(const float* src,
                        int src_w,
                        int src_h,
                        uint8_t* dst_alpha,
                        int dst_w,
                        int dst_h) {
  const float scale_x = static_cast<float>(src_w) / static_cast<float>(dst_w);
  const float scale_y = static_cast<float>(src_h) / static_cast<float>(dst_h);

  for (int y = 0; y < dst_h; ++y) {
    const float sy = std::clamp((y + 0.5f) * scale_y - 0.5f, 0.0f,
                                static_cast<float>(src_h - 1));
    const int y0 = static_cast<int>(sy);
    const int y1 = std::min(y0 + 1, src_h - 1);
    const float fy = sy - y0;

    for (int x = 0; x < dst_w; ++x) {
      const float sx = std::clamp((x + 0.5f) * scale_x - 0.5f, 0.0f,
                                  static_cast<float>(src_w - 1));
      const int x0 = static_cast<int>(sx);
      const int x1 = std::min(x0 + 1, src_w - 1);
      const float fx = sx - x0;

      const float v00 = std::clamp(src[static_cast<size_t>(y0) * src_w + x0], 0.0f, 1.0f);
      const float v10 = std::clamp(src[static_cast<size_t>(y0) * src_w + x1], 0.0f, 1.0f);
      const float v01 = std::clamp(src[static_cast<size_t>(y1) * src_w + x0], 0.0f, 1.0f);
      const float v11 = std::clamp(src[static_cast<size_t>(y1) * src_w + x1], 0.0f, 1.0f);

      const float top = v00 + (v10 - v00) * fx;
      const float bot = v01 + (v11 - v01) * fx;
      const float val = (top + (bot - top) * fy) * 255.0f;
      dst_alpha[static_cast<size_t>(y) * dst_w + x] =
          static_cast<uint8_t>(std::clamp(std::lround(val), 0L, 255L));
    }
  }
}

}  // namespace

Ben3WindowsEngine::Ben3WindowsEngine() = default;

Ben3WindowsEngine::~Ben3WindowsEngine() {
  CloseSession();
}

void Ben3WindowsEngine::CloseSession() {
  std::lock_guard<std::mutex> lock(mutex_);
  CloseSessionLocked();
}

void Ben3WindowsEngine::CloseSessionLocked() {
  session_.reset();
  loaded_model_path_.clear();
  loaded_threads_ = -1;
}

void Ben3WindowsEngine::EnsureLoaded(const std::wstring& model_path,
                                     int num_threads) {
  std::lock_guard<std::mutex> lock(mutex_);
  DWORD attrs = GetFileAttributesW(model_path.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & FILE_ATTRIBUTE_DIRECTORY)) {
    throw std::runtime_error("MODEL_NOT_INSTALLED: Model file not found.");
  }

  int max_cores = static_cast<int>(std::thread::hardware_concurrency());
  if (max_cores < 1) max_cores = 4;
  int safe_threads = std::clamp(num_threads, 1, std::min(8, max_cores));

  if (session_ && loaded_model_path_ == model_path &&
      loaded_threads_ == safe_threads) {
    return;
  }

  CloseSessionLocked();

  if (!env_) {
    env_ = std::make_unique<Ort::Env>(ORT_LOGGING_LEVEL_WARNING, "cutora_ben3");
  }

  Ort::SessionOptions options;
  options.SetIntraOpNumThreads(safe_threads);
  options.SetInterOpNumThreads(1);
  options.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_BASIC);
  options.DisableCpuMemArena();
  options.DisableMemPattern();
  options.AddConfigEntry("session.disable_prepacking", "1");
  options.AddConfigEntry("session.enable_mem_reuse", "1");
  options.AddConfigEntry("session.set_denormal_as_zero", "1");

  session_ = std::make_unique<Ort::Session>(*env_, model_path.c_str(), options);
  loaded_model_path_ = model_path;
  loaded_threads_ = safe_threads;
}

Ben3InferenceOutput Ben3WindowsEngine::RunInference(
    const uint8_t* source_bgra,
    int orig_width,
    int orig_height,
    const std::wstring& model_path,
    int num_threads,
    const std::atomic<bool>& cancel_flag,
    const std::function<void(const std::string&)>& on_stage) {
  if (cancel_flag.load()) {
    throw std::runtime_error("INFERENCE_CANCELLED");
  }

  on_stage("loading_model");
  EnsureLoaded(model_path, num_threads);
  if (cancel_flag.load()) {
    throw std::runtime_error("INFERENCE_CANCELLED");
  }

  on_stage("preprocessing");
  const int64_t t_pre0 = NowMs();
  const size_t plane_size =
      static_cast<size_t>(kModelInputSize) * kModelInputSize;

  std::vector<uint8_t> resized_bgra(plane_size * 4);
  ResizeBgraBilinear(source_bgra, orig_width, orig_height, resized_bgra.data(),
                     kModelInputSize, kModelInputSize);

  std::vector<float> nchw(plane_size * 3);
  float* r_plane = nchw.data();
  float* g_plane = nchw.data() + plane_size;
  float* b_plane = nchw.data() + plane_size * 2;
  constexpr float kInv255 = 1.0f / 255.0f;

  for (size_t i = 0; i < plane_size; ++i) {
    const uint8_t* px = resized_bgra.data() + i * 4;
    b_plane[i] = static_cast<float>(px[0]) * kInv255;
    g_plane[i] = static_cast<float>(px[1]) * kInv255;
    r_plane[i] = static_cast<float>(px[2]) * kInv255;
  }
  resized_bgra.clear();
  resized_bgra.shrink_to_fit();

  const int64_t preprocess_ms = NowMs() - t_pre0;
  if (cancel_flag.load()) {
    throw std::runtime_error("INFERENCE_CANCELLED");
  }

  on_stage("running_ben3");
  const int64_t t_inf0 = NowMs();

  std::vector<float> best_mask_1024(plane_size);
  std::vector<double> scores_vec;
  int best_idx = 0;

  try {
    Ort::MemoryInfo mem_info =
        Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    const int64_t input_shape[4] = {1, 3, kModelInputSize, kModelInputSize};
    Ort::Value input_tensor = Ort::Value::CreateTensor<float>(
        mem_info, nchw.data(), nchw.size(), input_shape, 4);

    const char* input_names[] = {"images"};
    const char* output_names[] = {"masks", "scores"};

    std::vector<Ort::Value> outputs;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (!session_) {
        throw std::runtime_error("RUNTIME_INIT_FAILED: ORT session unavailable");
      }
      outputs = session_->Run(Ort::RunOptions{nullptr}, input_names,
                              &input_tensor, 1, output_names, 2);
    }

    if (cancel_flag.load()) {
      throw std::runtime_error("INFERENCE_CANCELLED");
    }

    const float* masks_data = outputs[0].GetTensorData<float>();
    const float* scores_data = outputs[1].GetTensorData<float>();
    auto scores_info = outputs[1].GetTensorTypeAndShapeInfo();
    const size_t score_count =
        std::min<size_t>(kNumHypotheses, scores_info.GetElementCount());
    if (score_count == 0) {
      throw std::runtime_error("INFERENCE_FAILED: Empty scores tensor");
    }

    scores_vec.resize(score_count);
    float best_score = -1e30f;
    for (size_t i = 0; i < score_count; ++i) {
      scores_vec[i] = static_cast<double>(scores_data[i]);
      if (scores_data[i] > best_score) {
        best_score = scores_data[i];
        best_idx = static_cast<int>(i);
      }
    }

    const float* chosen_mask =
        masks_data + static_cast<size_t>(best_idx) * plane_size;
    std::copy(chosen_mask, chosen_mask + plane_size, best_mask_1024.begin());
  } catch (...) {
    CloseSession();
    throw;
  }

  const int64_t inference_ms = NowMs() - t_inf0;
  // Release ORT session immediately so ~431 MB weights don't sit idle in RAM.
  CloseSession();

  if (cancel_flag.load()) {
    throw std::runtime_error("INFERENCE_CANCELLED");
  }

  on_stage("postprocessing");
  const int64_t t_post0 = NowMs();

  const size_t out_pixels =
      static_cast<size_t>(orig_width) * static_cast<size_t>(orig_height);
  std::vector<uint8_t> alpha_full(out_pixels);
  ResizeGrayBilinear(best_mask_1024.data(), kModelInputSize, kModelInputSize,
                     alpha_full.data(), orig_width, orig_height);

  Ben3InferenceOutput out;
  out.width = orig_width;
  out.height = orig_height;
  out.selected_hypothesis = best_idx;
  out.scores = std::move(scores_vec);
  out.preprocess_ms = preprocess_ms;
  out.inference_ms = inference_ms;
  out.foreground_bgra.resize(out_pixels * 4);
  out.alpha_mask_bgra.resize(out_pixels * 4);

  for (size_t i = 0; i < out_pixels; ++i) {
    const uint8_t a = alpha_full[i];
    const uint8_t* src_px = source_bgra + i * 4;
    uint8_t* fg_px = out.foreground_bgra.data() + i * 4;
    fg_px[0] = src_px[0];
    fg_px[1] = src_px[1];
    fg_px[2] = src_px[2];
    fg_px[3] = a;

    uint8_t* mask_px = out.alpha_mask_bgra.data() + i * 4;
    mask_px[0] = a;
    mask_px[1] = a;
    mask_px[2] = a;
    mask_px[3] = 255;
  }

  out.postprocess_ms = NowMs() - t_post0;
  out.peak_heap_mb = GetProcessWorkingSetMb();
  return out;
}
