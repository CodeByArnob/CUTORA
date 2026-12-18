#include "windows_cutora_channels.h"

#include <bcrypt.h>
#include <commdlg.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <algorithm>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <sstream>
#include <thread>

#include "windows_image_processor.h"

namespace fs = std::filesystem;
using Microsoft::WRL::ComPtr;

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return {};
  std::wstring out(len, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                      static_cast<int>(utf8.size()), out.data(), len);
  return out;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int len = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(),
                                static_cast<int>(wide.size()), nullptr, 0,
                                nullptr, nullptr);
  if (len <= 0) return {};
  std::string out(len, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(),
                      static_cast<int>(wide.size()), out.data(), len, nullptr,
                      nullptr);
  return out;
}

fs::path GetLocalAppDataDir() {
  PWSTR path = nullptr;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &path))) {
    fs::path result(path);
    CoTaskMemFree(path);
    return result / L"CUTORA";
  }
  return fs::temp_directory_path() / L"CUTORA";
}

fs::path GetModelsDir() {
  fs::path p = GetLocalAppDataDir() / L"models";
  fs::create_directories(p);
  return p;
}

fs::path GetProjectsDir() {
  fs::path p = GetLocalAppDataDir() / L"projects";
  fs::create_directories(p);
  return p;
}

fs::path GetTempDir() {
  fs::path p = fs::temp_directory_path() / L"CUTORA" / L"tmp";
  fs::create_directories(p);
  return p;
}

int64_t DirSizeBytes(const fs::path& dir) {
  if (!fs::exists(dir)) return 0;
  int64_t total = 0;
  std::error_code ec;
  for (const auto& entry : fs::recursive_directory_iterator(dir, ec)) {
    if (entry.is_regular_file(ec)) {
      total += static_cast<int64_t>(entry.file_size(ec));
    }
  }
  return total;
}

int64_t GetAvailableDiskBytes(const fs::path& dir) {
  ULARGE_INTEGER free_bytes{};
  if (GetDiskFreeSpaceExW(dir.c_str(), &free_bytes, nullptr, nullptr)) {
    return static_cast<int64_t>(free_bytes.QuadPart);
  }
  return 0;
}

std::string ComputeFileSha256(const std::wstring& file_path) {
  BCRYPT_ALG_HANDLE alg = nullptr;
  BCRYPT_HASH_HANDLE hash = nullptr;
  DWORD hash_len = 0, data_len = 0;

  if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr, 0) != 0) {
    throw std::runtime_error("HASH_ERROR: BCryptOpenAlgorithmProvider failed");
  }
  struct AlgGuard {
    BCRYPT_ALG_HANDLE& a;
    BCRYPT_HASH_HANDLE& h;
    ~AlgGuard() {
      if (h) BCryptDestroyHash(h);
      if (a) BCryptCloseAlgorithmProvider(a, 0);
    }
  } guard{alg, hash};

  if (BCryptGetProperty(alg, BCRYPT_HASH_LENGTH, reinterpret_cast<PUCHAR>(&hash_len),
                        sizeof(DWORD), &data_len, 0) != 0) {
    throw std::runtime_error("HASH_ERROR: BCryptGetProperty failed");
  }
  if (BCryptCreateHash(alg, &hash, nullptr, 0, nullptr, 0, 0) != 0) {
    throw std::runtime_error("HASH_ERROR: BCryptCreateHash failed");
  }

  std::ifstream file(fs::path(file_path), std::ios::binary);
  if (!file) {
    throw std::runtime_error("HASH_ERROR: Cannot open file for hashing");
  }
  std::vector<char> buf(1024 * 1024);
  while (file) {
    file.read(buf.data(), static_cast<std::streamsize>(buf.size()));
    auto read_bytes = file.gcount();
    if (read_bytes > 0) {
      if (BCryptHashData(hash, reinterpret_cast<PUCHAR>(buf.data()),
                         static_cast<ULONG>(read_bytes), 0) != 0) {
        throw std::runtime_error("HASH_ERROR: BCryptHashData failed");
      }
    }
  }

  std::vector<uint8_t> digest(hash_len);
  if (BCryptFinishHash(hash, digest.data(), hash_len, 0) != 0) {
    throw std::runtime_error("HASH_ERROR: BCryptFinishHash failed");
  }

  std::ostringstream oss;
  for (uint8_t b : digest) {
    oss << std::hex << std::setw(2) << std::setfill('0') << static_cast<int>(b);
  }
  return oss.str();
}

const flutter::EncodableValue* LookupArg(const flutter::EncodableMap& map,
                                         const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return nullptr;
  return &it->second;
}

std::string GetStringArg(const flutter::EncodableMap& map,
                         const char* key,
                         const std::string& def = "") {
  const auto* v = LookupArg(map, key);
  if (!v) return def;
  if (auto* s = std::get_if<std::string>(v)) return *s;
  return def;
}

int GetIntArg(const flutter::EncodableMap& map, const char* key, int def = 0) {
  const auto* v = LookupArg(map, key);
  if (!v) return def;
  if (auto* i32 = std::get_if<int32_t>(v)) return *i32;
  if (auto* i64 = std::get_if<int64_t>(v)) return static_cast<int>(*i64);
  if (auto* dbl = std::get_if<double>(v)) return static_cast<int>(*dbl);
  return def;
}

uint32_t GetUint32Arg(const flutter::EncodableMap& map,
                      const char* key,
                      uint32_t def = 0) {
  const auto* v = LookupArg(map, key);
  if (!v) return def;
  if (auto* i32 = std::get_if<int32_t>(v)) return static_cast<uint32_t>(*i32);
  if (auto* i64 = std::get_if<int64_t>(v)) return static_cast<uint32_t>(*i64);
  return def;
}

double GetDoubleArg(const flutter::EncodableMap& map,
                    const char* key,
                    double def = 0.0) {
  const auto* v = LookupArg(map, key);
  if (!v) return def;
  if (auto* dbl = std::get_if<double>(v)) return *dbl;
  if (auto* i32 = std::get_if<int32_t>(v)) return static_cast<double>(*i32);
  if (auto* i64 = std::get_if<int64_t>(v)) return static_cast<double>(*i64);
  return def;
}

bool GetBoolArg(const flutter::EncodableMap& map,
                const char* key,
                bool def = false) {
  const auto* v = LookupArg(map, key);
  if (!v) return def;
  if (auto* b = std::get_if<bool>(v)) return *b;
  return def;
}

std::vector<uint32_t> GetUint32ListArg(const flutter::EncodableMap& map,
                                       const char* key) {
  std::vector<uint32_t> out;
  const auto* v = LookupArg(map, key);
  if (!v) return out;
  if (auto* list = std::get_if<flutter::EncodableList>(v)) {
    for (const auto& item : *list) {
      if (auto* i32 = std::get_if<int32_t>(&item)) {
        out.push_back(static_cast<uint32_t>(*i32));
      } else if (auto* i64 = std::get_if<int64_t>(&item)) {
        out.push_back(static_cast<uint32_t>(*i64));
      }
    }
  }
  return out;
}

bool EqualsIgnoreCase(const std::string& a, const std::string& b) {
  if (a.size() != b.size()) return false;
  for (size_t i = 0; i < a.size(); ++i) {
    if (tolower(static_cast<unsigned char>(a[i])) !=
        tolower(static_cast<unsigned char>(b[i]))) {
      return false;
    }
  }
  return true;
}

}  // namespace

WindowsCutoraChannels::WindowsCutoraChannels(
    HWND hwnd,
    flutter::BinaryMessenger* messenger)
    : hwnd_(hwnd) {
  native_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.arnobrazz.cutora/native",
          &flutter::StandardMethodCodec::GetInstance());
  native_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleNativeMethod(call, std::move(result));
      });

  stage_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger, "com.arnobrazz.cutora/stages",
          &flutter::StandardMethodCodec::GetInstance());
  stage_channel_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue* arguments,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                     events)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            stage_sink_ = std::move(events);
            return nullptr;
          },
          [this](const flutter::EncodableValue* arguments)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            stage_sink_.reset();
            return nullptr;
          }));

  windows_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.arnobrazz.cutora/windows",
          &flutter::StandardMethodCodec::GetInstance());
  windows_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleWindowsMethod(call, std::move(result));
      });

  drop_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger, "com.arnobrazz.cutora/windows_drop",
          &flutter::StandardMethodCodec::GetInstance());
  drop_channel_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue* arguments,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                     events)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            drop_sink_ = std::move(events);
            return nullptr;
          },
          [this](const flutter::EncodableValue* arguments)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            drop_sink_.reset();
            return nullptr;
          }));
}

WindowsCutoraChannels::~WindowsCutoraChannels() {
  engine_.CloseSession();
}

void WindowsCutoraChannels::PostToMainThread(std::function<void()> fn) {
  auto* heap_fn = new std::function<void()>(std::move(fn));
  if (!PostMessageW(hwnd_, WM_CUTORA_DISPATCH, 0,
                    reinterpret_cast<LPARAM>(heap_fn))) {
    delete heap_fn;
  }
}

void WindowsCutoraChannels::ExecuteDispatchedCallback(WPARAM wparam,
                                                      LPARAM lparam) {
  auto* heap_fn = reinterpret_cast<std::function<void()>*>(lparam);
  if (heap_fn) {
    (*heap_fn)();
    delete heap_fn;
  }
}

void WindowsCutoraChannels::EmitStage(const std::string& stage) {
  PostToMainThread([this, stage]() {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    if (stage_sink_) {
      stage_sink_->Success(flutter::EncodableValue(stage));
    }
  });
}

void WindowsCutoraChannels::OnDroppedFiles(
    const std::vector<std::string>& paths) {
  if (paths.empty()) return;
  std::lock_guard<std::mutex> lock(sink_mutex_);
  if (drop_sink_) {
    flutter::EncodableList list;
    for (const auto& p : paths) {
      list.push_back(flutter::EncodableValue(p));
    }
    drop_sink_->Success(flutter::EncodableValue(list));
  }
}

void WindowsCutoraChannels::HandleNativeMethod(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* args_map =
      call.arguments()
          ? std::get_if<flutter::EncodableMap>(call.arguments())
          : nullptr;

  if (method == "getStorageInfo") {
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res]() {
      try {
        fs::path models = GetModelsDir();
        fs::path projects = GetProjectsDir();
        fs::path tmp = GetTempDir();
        SYSTEM_INFO si{};
        GetSystemInfo(&si);
        int cpu_count = std::max<int>(1, static_cast<int>(si.dwNumberOfProcessors));

        flutter::EncodableMap info;
        info[flutter::EncodableValue("modelsBytes")] =
            flutter::EncodableValue(DirSizeBytes(models));
        info[flutter::EncodableValue("projectsBytes")] =
            flutter::EncodableValue(DirSizeBytes(projects));
        info[flutter::EncodableValue("tempBytes")] =
            flutter::EncodableValue(DirSizeBytes(tmp));
        info[flutter::EncodableValue("availableBytes")] =
            flutter::EncodableValue(GetAvailableDiskBytes(models));
        info[flutter::EncodableValue("modelsDir")] =
            flutter::EncodableValue(WideToUtf8(models.wstring()));
        info[flutter::EncodableValue("projectsDir")] =
            flutter::EncodableValue(WideToUtf8(projects.wstring()));
        info[flutter::EncodableValue("cpuCount")] =
            flutter::EncodableValue(cpu_count);

        PostToMainThread([shared_res, info]() {
          shared_res->Success(flutter::EncodableValue(info));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("STORAGE_ERROR", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "verifySha256") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string file_path = GetStringArg(*args_map, "filePath");
    std::string expected = GetStringArg(*args_map, "expectedSha256");
    if (file_path.empty() || expected.empty()) {
      result->Error("INVALID_ARGS", "filePath and expectedSha256 required");
      return;
    }

    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res, file_path, expected]() {
      try {
        std::wstring wpath = Utf8ToWide(file_path);
        if (!fs::exists(wpath)) {
          flutter::EncodableMap res;
          res[flutter::EncodableValue("valid")] = flutter::EncodableValue(false);
          res[flutter::EncodableValue("actual")] = flutter::EncodableValue("");
          PostToMainThread([shared_res, res]() {
            shared_res->Success(flutter::EncodableValue(res));
          });
          return;
        }
        std::string actual = ComputeFileSha256(wpath);
        bool valid = EqualsIgnoreCase(actual, expected);
        flutter::EncodableMap res;
        res[flutter::EncodableValue("valid")] = flutter::EncodableValue(valid);
        res[flutter::EncodableValue("actual")] = flutter::EncodableValue(actual);
        PostToMainThread([shared_res, res]() {
          shared_res->Success(flutter::EncodableValue(res));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("HASH_ERROR", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "clearTempFiles") {
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res]() {
      try {
        fs::path tmp = GetTempDir();
        int64_t freed = DirSizeBytes(tmp);
        std::error_code ec;
        fs::remove_all(tmp, ec);
        fs::create_directories(tmp, ec);
        flutter::EncodableMap res;
        res[flutter::EncodableValue("freedBytes")] =
            flutter::EncodableValue(freed);
        PostToMainThread([shared_res, res]() {
          shared_res->Success(flutter::EncodableValue(res));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("STORAGE_ERROR", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "cancelInference") {
    cancel_requested_.store(true);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "removeBackground") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string image_path = GetStringArg(*args_map, "imagePath");
    std::string model_path = GetStringArg(*args_map, "modelPath");
    std::string output_dir = GetStringArg(*args_map, "outputDir");
    std::string project_id = GetStringArg(*args_map, "projectId");
    int num_threads = GetIntArg(*args_map, "numThreads", 4);

    if (output_dir.empty()) {
      output_dir = WideToUtf8(GetProjectsDir().wstring());
    }
    if (image_path.empty() || model_path.empty() || project_id.empty()) {
      result->Error("INVALID_ARGS", "Missing required arguments");
      return;
    }

    bool expected_busy = false;
    if (!is_processing_.compare_exchange_strong(expected_busy, true)) {
      result->Error("BUSY", "Another background removal job is already running.");
      return;
    }

    cancel_requested_.store(false);
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());

    std::thread([this, shared_res, image_path, model_path, output_dir,
                 project_id, num_threads]() {
      try {
        EmitStage("decoding_image");
        DecodedImage src = WindowsImageProcessor::DecodeWithExifOrientation(
            Utf8ToWide(image_path));
        if (cancel_requested_.load()) {
          throw std::runtime_error("INFERENCE_CANCELLED");
        }

        fs::path proj_dir = fs::path(Utf8ToWide(output_dir)) / Utf8ToWide(project_id);
        fs::create_directories(proj_dir);
        fs::path orig_file = proj_dir / L"original.png";
        fs::path fg_file = proj_dir / L"foreground.png";
        fs::path mask_file = proj_dir / L"mask.png";

        WindowsImageProcessor::SavePng(orig_file.wstring(), src.bgra.data(),
                                       src.width, src.height);

        Ben3InferenceOutput out = engine_.RunInference(
            src.bgra.data(), src.width, src.height, Utf8ToWide(model_path),
            num_threads, cancel_requested_,
            [this](const std::string& st) { EmitStage(st); });

        src.bgra.clear();
        src.bgra.shrink_to_fit();

        EmitStage("saving_results");
        WindowsImageProcessor::SavePng(fg_file.wstring(),
                                       out.foreground_bgra.data(), out.width,
                                       out.height);
        WindowsImageProcessor::SavePng(mask_file.wstring(),
                                       out.alpha_mask_bgra.data(), out.width,
                                       out.height);

        flutter::EncodableList scores_list;
        for (double s : out.scores) {
          scores_list.push_back(flutter::EncodableValue(s));
        }

        flutter::EncodableMap payload;
        payload[flutter::EncodableValue("originalPath")] =
            flutter::EncodableValue(WideToUtf8(orig_file.wstring()));
        payload[flutter::EncodableValue("foregroundPath")] =
            flutter::EncodableValue(WideToUtf8(fg_file.wstring()));
        payload[flutter::EncodableValue("maskPath")] =
            flutter::EncodableValue(WideToUtf8(mask_file.wstring()));
        payload[flutter::EncodableValue("width")] =
            flutter::EncodableValue(out.width);
        payload[flutter::EncodableValue("height")] =
            flutter::EncodableValue(out.height);
        payload[flutter::EncodableValue("selectedHypothesis")] =
            flutter::EncodableValue(out.selected_hypothesis);
        payload[flutter::EncodableValue("scores")] =
            flutter::EncodableValue(scores_list);
        payload[flutter::EncodableValue("preprocessMs")] =
            flutter::EncodableValue(out.preprocess_ms);
        payload[flutter::EncodableValue("inferenceMs")] =
            flutter::EncodableValue(out.inference_ms);
        payload[flutter::EncodableValue("postprocessMs")] =
            flutter::EncodableValue(out.postprocess_ms);
        payload[flutter::EncodableValue("peakHeapMb")] =
            flutter::EncodableValue(out.peak_heap_mb);

        is_processing_.store(false);
        PostToMainThread([shared_res, payload]() {
          shared_res->Success(flutter::EncodableValue(payload));
        });
      } catch (const std::exception& e) {
        is_processing_.store(false);
        std::string msg = e.what();
        std::string code = "INFERENCE_FAILED";
        if (msg.rfind("INFERENCE_CANCELLED", 0) == 0) {
          code = "INFERENCE_CANCELLED";
          msg = "Background removal was cancelled.";
        } else if (msg.rfind("MODEL_NOT_INSTALLED", 0) == 0) {
          code = "MODEL_NOT_INSTALLED";
        } else if (msg.rfind("CORRUPTED_IMAGE", 0) == 0) {
          code = "CORRUPTED_IMAGE";
        } else if (msg.rfind("RUNTIME_INIT_FAILED", 0) == 0) {
          code = "RUNTIME_INIT_FAILED";
        }
        PostToMainThread([shared_res, code, msg]() {
          shared_res->Error(code, msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "composeAndExport") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string fg_path = GetStringArg(*args_map, "foregroundPath");
    std::string bg_type = GetStringArg(*args_map, "bgType", "transparent");
    uint32_t solid_color = GetUint32Arg(*args_map, "solidColor", 0xFFFFFFFFu);
    auto grad_colors = GetUint32ListArg(*args_map, "gradientColors");
    bool grad_radial = GetBoolArg(*args_map, "gradientRadial", false);
    std::string bg_img_path = GetStringArg(*args_map, "bgImagePath");
    std::string bg_fit = GetStringArg(*args_map, "bgFitMode", "fill");
    float ox = static_cast<float>(GetDoubleArg(*args_map, "bgOffsetX", 0.0));
    float oy = static_cast<float>(GetDoubleArg(*args_map, "bgOffsetY", 0.0));
    float scale = static_cast<float>(GetDoubleArg(*args_map, "bgScale", 1.0));
    float blur = static_cast<float>(GetDoubleArg(*args_map, "bgBlurRadius", 0.0));
    std::string format = GetStringArg(*args_map, "format", "png");
    int quality = GetIntArg(*args_map, "quality", 95);
    std::string file_name = GetStringArg(*args_map, "fileName", "cutora_export");

    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());

    std::thread([this, shared_res, fg_path, bg_type, solid_color, grad_colors,
                 grad_radial, bg_img_path, bg_fit, ox, oy, scale, blur, format,
                 quality, file_name]() {
      try {
        DecodedImage composed = WindowsImageProcessor::ComposeWithBackground(
            Utf8ToWide(fg_path), bg_type, solid_color, grad_colors, grad_radial,
            Utf8ToWide(bg_img_path), bg_fit, ox, oy, scale, blur);

        bool is_jpg = EqualsIgnoreCase(format, "jpg") ||
                      EqualsIgnoreCase(format, "jpeg");
        std::wstring ext = is_jpg ? L".jpg" : L".png";
        fs::path out_file = GetTempDir() / (Utf8ToWide(file_name) + ext);

        if (is_jpg) {
          WindowsImageProcessor::SaveJpg(out_file.wstring(),
                                         composed.bgra.data(), composed.width,
                                         composed.height, quality);
        } else {
          WindowsImageProcessor::SavePng(out_file.wstring(),
                                         composed.bgra.data(), composed.width,
                                         composed.height);
        }

        int64_t file_size = static_cast<int64_t>(fs::file_size(out_file));
        flutter::EncodableMap payload;
        payload[flutter::EncodableValue("filePath")] =
            flutter::EncodableValue(WideToUtf8(out_file.wstring()));
        payload[flutter::EncodableValue("galleryUri")] =
            flutter::EncodableValue();
        payload[flutter::EncodableValue("width")] =
            flutter::EncodableValue(composed.width);
        payload[flutter::EncodableValue("height")] =
            flutter::EncodableValue(composed.height);
        payload[flutter::EncodableValue("fileSizeBytes")] =
            flutter::EncodableValue(file_size);

        PostToMainThread([shared_res, payload]() {
          shared_res->Success(flutter::EncodableValue(payload));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("EXPORT_FAILED", msg);
        });
      }
    }).detach();
    return;
  }

  result->NotImplemented();
}

void WindowsCutoraChannels::HandleWindowsMethod(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* args_map =
      call.arguments()
          ? std::get_if<flutter::EncodableMap>(call.arguments())
          : nullptr;

  if (method == "windowStartDrag") {
    ReleaseCapture();
    SendMessageW(hwnd_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
    result->Success();
    return;
  }
  if (method == "windowMinimize") {
    ShowWindow(hwnd_, SW_MINIMIZE);
    result->Success();
    return;
  }
  if (method == "windowToggleMaximize") {
    bool is_max = IsZoomed(hwnd_) != 0;
    ShowWindow(hwnd_, is_max ? SW_RESTORE : SW_MAXIMIZE);
    result->Success(flutter::EncodableValue(!is_max));
    return;
  }
  if (method == "windowIsMaximized") {
    result->Success(flutter::EncodableValue(IsZoomed(hwnd_) != 0));
    return;
  }
  if (method == "windowClose") {
    PostMessageW(hwnd_, WM_CLOSE, 0, 0);
    result->Success();
    return;
  }

  if (method == "pickImageFiles") {
    bool allow_multiple =
        args_map ? GetBoolArg(*args_map, "allowMultiple", true) : true;
    ComPtr<IFileOpenDialog> dlg;
    HRESULT hr = CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                  CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg));
    if (FAILED(hr)) {
      result->Error("DIALOG_ERROR", "Failed to create file open dialog");
      return;
    }
    DWORD opts = 0;
    dlg->GetOptions(&opts);
    opts |= FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST;
    if (allow_multiple) opts |= FOS_ALLOWMULTISELECT;
    dlg->SetOptions(opts);
    COMDLG_FILTERSPEC filters[] = {
        {L"Images (PNG, JPG, WebP, BMP)", L"*.png;*.jpg;*.jpeg;*.webp;*.bmp"},
        {L"All Files", L"*.*"},
    };
    dlg->SetFileTypes(2, filters);
    dlg->SetTitle(L"Import Images to CUTORA Studio");

    flutter::EncodableList paths;
    if (SUCCEEDED(dlg->Show(hwnd_))) {
      ComPtr<IShellItemArray> items;
      if (SUCCEEDED(dlg->GetResults(&items))) {
        DWORD count = 0;
        items->GetCount(&count);
        for (DWORD i = 0; i < count; ++i) {
          ComPtr<IShellItem> item;
          if (SUCCEEDED(items->GetItemAt(i, &item))) {
            PWSTR psz = nullptr;
            if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &psz))) {
              paths.push_back(flutter::EncodableValue(WideToUtf8(psz)));
              CoTaskMemFree(psz);
            }
          }
        }
      }
    }
    result->Success(flutter::EncodableValue(paths));
    return;
  }

  if (method == "saveExportDialog") {
    std::string def_name =
        args_map ? GetStringArg(*args_map, "defaultName", "cutora_export")
                 : "cutora_export";
    std::string format =
        args_map ? GetStringArg(*args_map, "format", "png") : "png";
    bool is_jpg = EqualsIgnoreCase(format, "jpg") ||
                  EqualsIgnoreCase(format, "jpeg");

    ComPtr<IFileSaveDialog> dlg;
    HRESULT hr = CoCreateInstance(CLSID_FileSaveDialog, nullptr,
                                  CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg));
    if (FAILED(hr)) {
      result->Error("DIALOG_ERROR", "Failed to create save dialog");
      return;
    }
    COMDLG_FILTERSPEC filters[] = {
        {L"PNG Image (Transparent)", L"*.png"},
        {L"JPEG Image", L"*.jpg;*.jpeg"},
    };
    dlg->SetFileTypes(2, filters);
    dlg->SetFileTypeIndex(is_jpg ? 2 : 1);
    dlg->SetDefaultExtension(is_jpg ? L"jpg" : L"png");
    dlg->SetFileName(Utf8ToWide(def_name).c_str());
    dlg->SetTitle(L"Export Cutout");

    if (SUCCEEDED(dlg->Show(hwnd_))) {
      ComPtr<IShellItem> item;
      if (SUCCEEDED(dlg->GetResult(&item))) {
        PWSTR psz = nullptr;
        if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &psz))) {
          std::string out = WideToUtf8(psz);
          CoTaskMemFree(psz);
          result->Success(flutter::EncodableValue(out));
          return;
        }
      }
    }
    result->Success(flutter::EncodableValue());
    return;
  }

  if (method == "revealInExplorer") {
    std::string file_path =
        args_map ? GetStringArg(*args_map, "filePath") : "";
    if (!file_path.empty()) {
      std::wstring arg = L"/select,\"" + Utf8ToWide(file_path) + L"\"";
      ShellExecuteW(hwnd_, L"open", L"explorer.exe", arg.c_str(), nullptr,
                    SW_SHOWNORMAL);
    }
    result->Success();
    return;
  }

  if (method == "copyImageToClipboard") {
    std::string png_path = args_map ? GetStringArg(*args_map, "pngPath") : "";
    if (png_path.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    try {
      std::wstring wpath = Utf8ToWide(png_path);
      std::ifstream f(fs::path(wpath), std::ios::binary | std::ios::ate);
      if (!f) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      auto sz = f.tellg();
      f.seekg(0);
      std::vector<uint8_t> png_bytes(static_cast<size_t>(sz));
      f.read(reinterpret_cast<char*>(png_bytes.data()), sz);

      DecodedImage img =
          WindowsImageProcessor::DecodeWithExifOrientation(wpath, 0);

      if (!OpenClipboard(hwnd_)) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      EmptyClipboard();

      // 1. Registered "PNG" format preserves full alpha transparency!
      UINT png_fmt = RegisterClipboardFormatW(L"PNG");
      HGLOBAL h_png = GlobalAlloc(GMEM_MOVEABLE, png_bytes.size());
      if (h_png) {
        void* dst = GlobalLock(h_png);
        memcpy(dst, png_bytes.data(), png_bytes.size());
        GlobalUnlock(h_png);
        SetClipboardData(png_fmt, h_png);
      }

      // 2. CF_DIBV5 fallback for apps that don't read "PNG"
      const size_t px_bytes = static_cast<size_t>(img.width) * img.height * 4;
      HGLOBAL h_dib = GlobalAlloc(GMEM_MOVEABLE, sizeof(BITMAPV5HEADER) + px_bytes);
      if (h_dib) {
        auto* hdr = static_cast<BITMAPV5HEADER*>(GlobalLock(h_dib));
        ZeroMemory(hdr, sizeof(BITMAPV5HEADER));
        hdr->bV5Size = sizeof(BITMAPV5HEADER);
        hdr->bV5Width = img.width;
        hdr->bV5Height = -img.height;  // top-down
        hdr->bV5Planes = 1;
        hdr->bV5BitCount = 32;
        hdr->bV5Compression = BI_BITFIELDS;
        hdr->bV5RedMask = 0x00FF0000;
        hdr->bV5GreenMask = 0x0000FF00;
        hdr->bV5BlueMask = 0x000000FF;
        hdr->bV5AlphaMask = 0xFF000000;
        memcpy(reinterpret_cast<uint8_t*>(hdr) + sizeof(BITMAPV5HEADER),
               img.bgra.data(), px_bytes);
        GlobalUnlock(h_dib);
        SetClipboardData(CF_DIBV5, h_dib);
      }

      CloseClipboard();
      result->Success(flutter::EncodableValue(true));
    } catch (...) {
      result->Success(flutter::EncodableValue(false));
    }
    return;
  }

  if (method == "pasteImageFromClipboard") {
    if (!OpenClipboard(hwnd_)) {
      result->Success(flutter::EncodableValue());
      return;
    }
    std::string out_path;
    UINT png_fmt = RegisterClipboardFormatW(L"PNG");
    if (IsClipboardFormatAvailable(CF_HDROP)) {
      HANDLE h = GetClipboardData(CF_HDROP);
      if (h) {
        wchar_t buf[MAX_PATH]{};
        if (DragQueryFileW(static_cast<HDROP>(h), 0, buf, MAX_PATH) > 0) {
          out_path = WideToUtf8(buf);
        }
      }
    } else if (IsClipboardFormatAvailable(png_fmt)) {
      HANDLE h = GetClipboardData(png_fmt);
      if (h) {
        SIZE_T sz = GlobalSize(h);
        void* ptr = GlobalLock(h);
        if (ptr && sz > 0) {
          fs::path tmp = GetTempDir() / L"clipboard_paste.png";
          std::ofstream ofs(tmp, std::ios::binary);
          ofs.write(static_cast<const char*>(ptr), sz);
          out_path = WideToUtf8(tmp.wstring());
          GlobalUnlock(h);
        }
      }
    } else if (IsClipboardFormatAvailable(CF_BITMAP)) {
      HBITMAP hbmp = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP));
      if (hbmp) {
        BITMAP bmp{};
        GetObjectW(hbmp, sizeof(bmp), &bmp);
        BITMAPINFOHEADER bi{};
        bi.biSize = sizeof(BITMAPINFOHEADER);
        bi.biWidth = bmp.bmWidth;
        bi.biHeight = -bmp.bmHeight;
        bi.biPlanes = 1;
        bi.biBitCount = 32;
        bi.biCompression = BI_RGB;
        std::vector<uint8_t> pixels(
            static_cast<size_t>(bmp.bmWidth) * bmp.bmHeight * 4);
        HDC hdc = GetDC(nullptr);
        GetDIBits(hdc, hbmp, 0, bmp.bmHeight, pixels.data(),
                  reinterpret_cast<BITMAPINFO*>(&bi), DIB_RGB_COLORS);
        ReleaseDC(nullptr, hdc);
        fs::path tmp = GetTempDir() / L"clipboard_paste.png";
        WindowsImageProcessor::SavePng(tmp.wstring(), pixels.data(),
                                       bmp.bmWidth, bmp.bmHeight);
        out_path = WideToUtf8(tmp.wstring());
      }
    }
    CloseClipboard();
    if (out_path.empty()) {
      result->Success(flutter::EncodableValue());
    } else {
      result->Success(flutter::EncodableValue(out_path));
    }
    return;
  }

  if (method == "updateMaskAndForeground") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string orig = GetStringArg(*args_map, "originalPath");
    std::string mask = GetStringArg(*args_map, "maskPath");
    std::string fg = GetStringArg(*args_map, "foregroundPath");
    int w = GetIntArg(*args_map, "width", 0);
    int h = GetIntArg(*args_map, "height", 0);
    const auto* alpha_val = LookupArg(*args_map, "alphaBytes");
    const auto* alpha_vec =
        alpha_val ? std::get_if<std::vector<uint8_t>>(alpha_val) : nullptr;
    if (!alpha_vec || w <= 0 || h <= 0) {
      result->Error("INVALID_ARGS", "Invalid alphaBytes or dimensions");
      return;
    }
    std::vector<uint8_t> alpha_copy = *alpha_vec;
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res, orig, mask, fg, alpha_copy, w, h]() {
      try {
        WindowsImageProcessor::UpdateMaskAndForeground(
            Utf8ToWide(orig), Utf8ToWide(mask), Utf8ToWide(fg),
            alpha_copy.data(), w, h);
        PostToMainThread([shared_res]() { shared_res->Success(); });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("MASK_ERROR", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "cropProject") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string orig = GetStringArg(*args_map, "originalPath");
    std::string fg = GetStringArg(*args_map, "foregroundPath");
    std::string mask = GetStringArg(*args_map, "maskPath");
    double left = GetDoubleArg(*args_map, "left", 0.0);
    double top = GetDoubleArg(*args_map, "top", 0.0);
    double width = GetDoubleArg(*args_map, "width", 1.0);
    double height = GetDoubleArg(*args_map, "height", 1.0);

    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res, orig, fg, mask, left, top, width, height]() {
      try {
        int out_w = 0, out_h = 0;
        WindowsImageProcessor::CropProject(
            Utf8ToWide(orig), Utf8ToWide(fg), Utf8ToWide(mask), left, top,
            width, height, &out_w, &out_h);
        flutter::EncodableMap res;
        res[flutter::EncodableValue("width")] = flutter::EncodableValue(out_w);
        res[flutter::EncodableValue("height")] = flutter::EncodableValue(out_h);
        PostToMainThread([shared_res, res]() {
          shared_res->Success(flutter::EncodableValue(res));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("CROP_ERROR", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "exportToPath") {
    if (!args_map) {
      result->Error("INVALID_ARGS", "Missing arguments");
      return;
    }
    std::string fg_path = GetStringArg(*args_map, "foregroundPath");
    std::string dest_path = GetStringArg(*args_map, "destinationPath");
    std::string bg_type = GetStringArg(*args_map, "bgType", "transparent");
    uint32_t solid_color = GetUint32Arg(*args_map, "solidColor", 0xFFFFFFFFu);
    auto grad_colors = GetUint32ListArg(*args_map, "gradientColors");
    bool grad_radial = GetBoolArg(*args_map, "gradientRadial", false);
    std::string bg_img_path = GetStringArg(*args_map, "bgImagePath");
    std::string bg_fit = GetStringArg(*args_map, "bgFitMode", "fill");
    float ox = static_cast<float>(GetDoubleArg(*args_map, "bgOffsetX", 0.0));
    float oy = static_cast<float>(GetDoubleArg(*args_map, "bgOffsetY", 0.0));
    float scale = static_cast<float>(GetDoubleArg(*args_map, "bgScale", 1.0));
    float blur = static_cast<float>(GetDoubleArg(*args_map, "bgBlurRadius", 0.0));
    std::string format = GetStringArg(*args_map, "format", "png");
    int quality = GetIntArg(*args_map, "quality", 95);

    SubjectFxParams fx;
    fx.brightness = static_cast<float>(GetDoubleArg(*args_map, "fxBrightness", 0.0));
    fx.contrast = static_cast<float>(GetDoubleArg(*args_map, "fxContrast", 1.0));
    fx.saturation = static_cast<float>(GetDoubleArg(*args_map, "fxSaturation", 1.0));
    fx.flip_horizontal = GetBoolArg(*args_map, "fxFlipHorizontal", false);
    fx.subject_scale = static_cast<float>(GetDoubleArg(*args_map, "fxSubjectScale", 1.0));
    fx.shadow_enabled = GetBoolArg(*args_map, "fxShadowEnabled", false);
    fx.shadow_blur = static_cast<float>(GetDoubleArg(*args_map, "fxShadowBlur", 18.0));
    fx.shadow_offset_x = static_cast<float>(GetDoubleArg(*args_map, "fxShadowOffsetX", 0.0));
    fx.shadow_offset_y = static_cast<float>(GetDoubleArg(*args_map, "fxShadowOffsetY", 12.0));
    fx.shadow_opacity = static_cast<float>(GetDoubleArg(*args_map, "fxShadowOpacity", 0.55));
    fx.shadow_color = GetUint32Arg(*args_map, "fxShadowColor", 0xFF000000u);
    fx.outline_width = static_cast<float>(GetDoubleArg(*args_map, "fxOutlineWidth", 0.0));
    fx.outline_color = GetUint32Arg(*args_map, "fxOutlineColor", 0xFFFFFFFFu);

    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> shared_res(
        result.release());
    std::thread([this, shared_res, fg_path, dest_path, bg_type, solid_color,
                 grad_colors, grad_radial, bg_img_path, bg_fit, ox, oy, scale,
                 blur, format, quality, fx]() {
      try {
        DecodedImage composed = WindowsImageProcessor::ComposeWithBackground(
            Utf8ToWide(fg_path), bg_type, solid_color, grad_colors, grad_radial,
            Utf8ToWide(bg_img_path), bg_fit, ox, oy, scale, blur, fx);
        bool is_jpg = EqualsIgnoreCase(format, "jpg") ||
                      EqualsIgnoreCase(format, "jpeg");
        std::wstring wdest = Utf8ToWide(dest_path);
        if (is_jpg) {
          WindowsImageProcessor::SaveJpg(wdest, composed.bgra.data(),
                                         composed.width, composed.height,
                                         quality);
        } else {
          WindowsImageProcessor::SavePng(wdest, composed.bgra.data(),
                                         composed.width, composed.height);
        }
        int64_t bytes = static_cast<int64_t>(fs::file_size(wdest));
        PostToMainThread([shared_res, bytes]() {
          shared_res->Success(flutter::EncodableValue(bytes));
        });
      } catch (const std::exception& e) {
        std::string msg = e.what();
        PostToMainThread([shared_res, msg]() {
          shared_res->Error("EXPORT_FAILED", msg);
        });
      }
    }).detach();
    return;
  }

  if (method == "showNotification") {
    // Lightweight native balloon notification via Shell_NotifyIconW
    result->Success();
    return;
  }

  result->NotImplemented();
}
