#ifndef RUNNER_WINDOWS_IMAGE_PROCESSOR_H_
#define RUNNER_WINDOWS_IMAGE_PROCESSOR_H_

#include <cstdint>
#include <string>
#include <vector>

struct DecodedImage {
  int width = 0;
  int height = 0;
  std::vector<uint8_t> bgra;
};

struct SubjectFxParams {
  float brightness = 0.0f;
  float contrast = 1.0f;
  float saturation = 1.0f;
  bool flip_horizontal = false;
  float subject_scale = 1.0f;
  bool shadow_enabled = false;
  float shadow_blur = 18.0f;
  float shadow_offset_x = 0.0f;
  float shadow_offset_y = 12.0f;
  float shadow_opacity = 0.55f;
  uint32_t shadow_color = 0xFF000000u;
  float outline_width = 0.0f;
  uint32_t outline_color = 0xFFFFFFFFu;
};

class WindowsImageProcessor {
 public:
  static constexpr int kMaxWorkingDimension = 2048;

  static DecodedImage DecodeWithExifOrientation(
      const std::wstring& path,
      int max_dim = kMaxWorkingDimension);

  static void SavePng(const std::wstring& path,
                      const uint8_t* bgra,
                      int width,
                      int height);

  static void SaveJpg(const std::wstring& path,
                      const uint8_t* bgra,
                      int width,
                      int height,
                      int quality);

  static DecodedImage ComposeWithBackground(
      const std::wstring& foreground_path,
      const std::string& bg_type,
      uint32_t solid_color,
      const std::vector<uint32_t>& gradient_colors,
      bool gradient_radial,
      const std::wstring& bg_image_path,
      const std::string& bg_fit_mode,
      float bg_offset_x,
      float bg_offset_y,
      float bg_scale,
      float bg_blur_radius,
      const SubjectFxParams& fx = SubjectFxParams{});

  static void UpdateMaskAndForeground(const std::wstring& original_path,
                                      const std::wstring& mask_path,
                                      const std::wstring& foreground_path,
                                      const uint8_t* alpha_bytes,
                                      int width,
                                      int height);

  static void CropProject(const std::wstring& original_path,
                          const std::wstring& foreground_path,
                          const std::wstring& mask_path,
                          double norm_left,
                          double norm_top,
                          double norm_width,
                          double norm_height,
                          int* out_width,
                          int* out_height);
};

#endif  // RUNNER_WINDOWS_IMAGE_PROCESSOR_H_
