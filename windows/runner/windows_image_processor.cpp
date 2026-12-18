#include "windows_image_processor.h"

#include <windows.h>
#include <objidl.h>
#include <gdiplus.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cmath>
#include <filesystem>
#include <stdexcept>

using Microsoft::WRL::ComPtr;

namespace {

struct ComInitGuard {
  HRESULT hr;
  ComInitGuard() : hr(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)) {}
  ~ComInitGuard() {
    if (SUCCEEDED(hr)) CoUninitialize();
  }
};

struct GdiplusGuard {
  ULONG_PTR token = 0;
  GdiplusGuard() {
    Gdiplus::GdiplusStartupInput input;
    Gdiplus::GdiplusStartup(&token, &input, nullptr);
  }
  ~GdiplusGuard() {
    if (token) Gdiplus::GdiplusShutdown(token);
  }
};

IWICImagingFactory* GetWicFactory() {
  static ComPtr<IWICImagingFactory> factory;
  if (!factory) {
    HRESULT hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&factory));
    if (FAILED(hr)) {
      throw std::runtime_error("RUNTIME_INIT_FAILED: WIC factory creation failed");
    }
  }
  return factory.Get();
}

int GetEncoderClsid(const WCHAR* format, CLSID* pClsid) {
  UINT num = 0, size = 0;
  Gdiplus::GetImageEncodersSize(&num, &size);
  if (size == 0) return -1;
  std::vector<uint8_t> buf(size);
  auto* encoders = reinterpret_cast<Gdiplus::ImageCodecInfo*>(buf.data());
  Gdiplus::GetImageEncoders(num, size, encoders);
  for (UINT j = 0; j < num; ++j) {
    if (wcscmp(encoders[j].MimeType, format) == 0) {
      *pClsid = encoders[j].Clsid;
      return static_cast<int>(j);
    }
  }
  return -1;
}

void EnsureParentDir(const std::wstring& path) {
  std::filesystem::path p(path);
  if (p.has_parent_path()) {
    std::filesystem::create_directories(p.parent_path());
  }
}

void StackBlurBgra(std::vector<uint8_t>& bgra, int w, int h, int radius) {
  if (radius < 1 || w < 2 || h < 2) return;
  const int wm = w - 1;
  const int hm = h - 1;
  const int wh = w * h;
  const int div = radius + radius + 1;
  std::vector<int> r(wh), g(wh), b(wh);
  std::vector<int> vmin(std::max(w, h));
  int divsum = (div + 1) >> 1;
  divsum *= divsum;
  std::vector<int> dv(256 * divsum);
  for (int i = 0; i < 256 * divsum; ++i) dv[i] = i / divsum;

  int yw = 0, yi = 0;
  std::vector<int> stack(div * 3);
  const int r1 = radius + 1;

  for (int y = 0; y < h; ++y) {
    int rinsum = 0, ginsum = 0, binsum = 0;
    int routsum = 0, goutsum = 0, boutsum = 0;
    int rsum = 0, gsum = 0, bsum = 0;
    for (int i = -radius; i <= radius; ++i) {
      int px_idx = (yi + std::min(wm, std::max(i, 0))) * 4;
      int* sir = &stack[(i + radius) * 3];
      sir[0] = bgra[px_idx + 2];
      sir[1] = bgra[px_idx + 1];
      sir[2] = bgra[px_idx + 0];
      int rbs = r1 - std::abs(i);
      rsum += sir[0] * rbs;
      gsum += sir[1] * rbs;
      bsum += sir[2] * rbs;
      if (i > 0) {
        rinsum += sir[0];
        ginsum += sir[1];
        binsum += sir[2];
      } else {
        routsum += sir[0];
        goutsum += sir[1];
        boutsum += sir[2];
      }
    }
    int stackpointer = radius;
    for (int x = 0; x < w; ++x) {
      r[yi] = dv[rsum];
      g[yi] = dv[gsum];
      b[yi] = dv[bsum];
      rsum -= routsum;
      gsum -= goutsum;
      bsum -= boutsum;
      int stackstart = stackpointer - radius + div;
      int* sir = &stack[(stackstart % div) * 3];
      routsum -= sir[0];
      goutsum -= sir[1];
      boutsum -= sir[2];
      if (y == 0) vmin[x] = std::min(x + radius + 1, wm);
      int p_idx = (yw + vmin[x]) * 4;
      sir[0] = bgra[p_idx + 2];
      sir[1] = bgra[p_idx + 1];
      sir[2] = bgra[p_idx + 0];
      rinsum += sir[0];
      ginsum += sir[1];
      binsum += sir[2];
      rsum += rinsum;
      gsum += ginsum;
      bsum += binsum;
      stackpointer = (stackpointer + 1) % div;
      sir = &stack[(stackpointer % div) * 3];
      routsum += sir[0];
      goutsum += sir[1];
      boutsum += sir[2];
      rinsum -= sir[0];
      ginsum -= sir[1];
      binsum -= sir[2];
      ++yi;
    }
    yw += w;
  }

  for (int x = 0; x < w; ++x) {
    int rinsum = 0, ginsum = 0, binsum = 0;
    int routsum = 0, goutsum = 0, boutsum = 0;
    int rsum = 0, gsum = 0, bsum = 0;
    int yp = -radius * w;
    for (int i = -radius; i <= radius; ++i) {
      yi = std::max(0, yp) + x;
      int* sir = &stack[(i + radius) * 3];
      sir[0] = r[yi];
      sir[1] = g[yi];
      sir[2] = b[yi];
      int rbs = r1 - std::abs(i);
      rsum += r[yi] * rbs;
      gsum += g[yi] * rbs;
      bsum += b[yi] * rbs;
      if (i > 0) {
        rinsum += sir[0];
        ginsum += sir[1];
        binsum += sir[2];
      } else {
        routsum += sir[0];
        goutsum += sir[1];
        boutsum += sir[2];
      }
      if (i < hm) yp += w;
    }
    yi = x;
    int stackpointer = radius;
    for (int y = 0; y < h; ++y) {
      bgra[yi * 4 + 2] = static_cast<uint8_t>(dv[rsum]);
      bgra[yi * 4 + 1] = static_cast<uint8_t>(dv[gsum]);
      bgra[yi * 4 + 0] = static_cast<uint8_t>(dv[bsum]);
      rsum -= routsum;
      gsum -= goutsum;
      bsum -= boutsum;
      int stackstart = stackpointer - radius + div;
      int* sir = &stack[(stackstart % div) * 3];
      routsum -= sir[0];
      goutsum -= sir[1];
      boutsum -= sir[2];
      if (x == 0) vmin[y] = std::min(y + r1, hm) * w;
      int p = x + vmin[y];
      sir[0] = r[p];
      sir[1] = g[p];
      sir[2] = b[p];
      rinsum += sir[0];
      ginsum += sir[1];
      binsum += sir[2];
      rsum += rinsum;
      gsum += ginsum;
      bsum += binsum;
      stackpointer = (stackpointer + 1) % div;
      sir = &stack[stackpointer * 3];
      routsum += sir[0];
      goutsum += sir[1];
      boutsum += sir[2];
      rinsum -= sir[0];
      ginsum -= sir[1];
      binsum -= sir[2];
      yi += w;
    }
  }
}

Gdiplus::Color ArgbToGdipColor(uint32_t argb) {
  return Gdiplus::Color(
      static_cast<BYTE>((argb >> 24) & 0xFF),
      static_cast<BYTE>((argb >> 16) & 0xFF),
      static_cast<BYTE>((argb >> 8) & 0xFF),
      static_cast<BYTE>(argb & 0xFF));
}

}  // namespace

DecodedImage WindowsImageProcessor::DecodeWithExifOrientation(
    const std::wstring& path,
    int max_dim) {
  ComInitGuard com;
  IWICImagingFactory* factory = GetWicFactory();

  ComPtr<IWICBitmapDecoder> decoder;
  HRESULT hr = factory->CreateDecoderFromFilename(
      path.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand,
      &decoder);
  if (FAILED(hr)) {
    throw std::runtime_error("CORRUPTED_IMAGE: Unable to open image file.");
  }

  ComPtr<IWICBitmapFrameDecode> frame;
  hr = decoder->GetFrame(0, &frame);
  if (FAILED(hr)) {
    throw std::runtime_error("CORRUPTED_IMAGE: Unable to decode image frame.");
  }

  // Read EXIF orientation if present
  uint16_t orientation = 1;
  ComPtr<IWICMetadataQueryReader> meta;
  if (SUCCEEDED(frame->GetMetadataQueryReader(&meta))) {
    PROPVARIANT val;
    PropVariantInit(&val);
    if (SUCCEEDED(meta->GetMetadataByName(L"/app1/ifd/{ushort=274}", &val)) ||
        SUCCEEDED(meta->GetMetadataByName(L"System.Photo.Orientation", &val))) {
      if (val.vt == VT_UI2) orientation = val.uiVal;
    }
    PropVariantClear(&val);
  }

  ComPtr<IWICBitmapSource> source = frame;

  // Apply EXIF flip/rotate
  if (orientation != 1) {
    ComPtr<IWICBitmapFlipRotator> rotator;
    if (SUCCEEDED(factory->CreateBitmapFlipRotator(&rotator))) {
      WICBitmapTransformOptions opt = WICBitmapTransformRotate0;
      switch (orientation) {
        case 2: opt = WICBitmapTransformFlipHorizontal; break;
        case 3: opt = WICBitmapTransformRotate180; break;
        case 4: opt = WICBitmapTransformFlipVertical; break;
        case 5: opt = static_cast<WICBitmapTransformOptions>(WICBitmapTransformRotate90 | WICBitmapTransformFlipHorizontal); break;
        case 6: opt = WICBitmapTransformRotate90; break;
        case 7: opt = static_cast<WICBitmapTransformOptions>(WICBitmapTransformRotate270 | WICBitmapTransformFlipHorizontal); break;
        case 8: opt = WICBitmapTransformRotate270; break;
        default: break;
      }
      if (opt != WICBitmapTransformRotate0 &&
          SUCCEEDED(rotator->Initialize(source.Get(), opt))) {
        source = rotator;
      }
    }
  }

  UINT w = 0, h = 0;
  source->GetSize(&w, &h);
  if (w == 0 || h == 0) {
    throw std::runtime_error("CORRUPTED_IMAGE: Invalid image dimensions.");
  }

  if (max_dim > 0 && static_cast<int>(std::max(w, h)) > max_dim) {
    double scale = static_cast<double>(max_dim) / static_cast<double>(std::max(w, h));
    UINT new_w = std::max<UINT>(1, static_cast<UINT>(std::lround(w * scale)));
    UINT new_h = std::max<UINT>(1, static_cast<UINT>(std::lround(h * scale)));
    ComPtr<IWICBitmapScaler> scaler;
    if (SUCCEEDED(factory->CreateBitmapScaler(&scaler)) &&
        SUCCEEDED(scaler->Initialize(source.Get(), new_w, new_h,
                                     WICBitmapInterpolationModeFant))) {
      source = scaler;
      w = new_w;
      h = new_h;
    }
  }

  ComPtr<IWICFormatConverter> converter;
  hr = factory->CreateFormatConverter(&converter);
  if (FAILED(hr) ||
      FAILED(converter->Initialize(source.Get(), GUID_WICPixelFormat32bppBGRA,
                                   WICBitmapDitherTypeNone, nullptr, 0.0,
                                   WICBitmapPaletteTypeCustom))) {
    throw std::runtime_error("CORRUPTED_IMAGE: Pixel format conversion failed.");
  }

  DecodedImage img;
  img.width = static_cast<int>(w);
  img.height = static_cast<int>(h);
  const UINT stride = w * 4;
  img.bgra.resize(static_cast<size_t>(stride) * h);
  hr = converter->CopyPixels(nullptr, stride,
                             static_cast<UINT>(img.bgra.size()),
                             img.bgra.data());
  if (FAILED(hr)) {
    throw std::runtime_error("CORRUPTED_IMAGE: Failed reading pixels.");
  }
  return img;
}

void WindowsImageProcessor::SavePng(const std::wstring& path,
                                    const uint8_t* bgra,
                                    int width,
                                    int height) {
  ComInitGuard com;
  EnsureParentDir(path);
  IWICImagingFactory* factory = GetWicFactory();

  ComPtr<IWICStream> stream;
  HRESULT hr = factory->CreateStream(&stream);
  if (FAILED(hr) ||
      FAILED(stream->InitializeFromFilename(path.c_str(), GENERIC_WRITE))) {
    throw std::runtime_error("EXPORT_FAILED: Cannot open output PNG path.");
  }

  ComPtr<IWICBitmapEncoder> encoder;
  hr = factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder);
  if (FAILED(hr) ||
      FAILED(encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache))) {
    throw std::runtime_error("EXPORT_FAILED: Cannot initialize PNG encoder.");
  }

  ComPtr<IWICBitmapFrameEncode> frame;
  hr = encoder->CreateNewFrame(&frame, nullptr);
  if (FAILED(hr) || FAILED(frame->Initialize(nullptr))) {
    throw std::runtime_error("EXPORT_FAILED: Cannot create PNG frame.");
  }

  frame->SetSize(static_cast<UINT>(width), static_cast<UINT>(height));
  WICPixelFormatGUID fmt = GUID_WICPixelFormat32bppBGRA;
  frame->SetPixelFormat(&fmt);
  const UINT stride = static_cast<UINT>(width) * 4;
  hr = frame->WritePixels(static_cast<UINT>(height), stride,
                          stride * static_cast<UINT>(height),
                          const_cast<BYTE*>(bgra));
  if (FAILED(hr) || FAILED(frame->Commit()) || FAILED(encoder->Commit())) {
    throw std::runtime_error("EXPORT_FAILED: PNG encoding failed.");
  }
}

void WindowsImageProcessor::SaveJpg(const std::wstring& path,
                                    const uint8_t* bgra,
                                    int width,
                                    int height,
                                    int quality) {
  GdiplusGuard gdip;
  EnsureParentDir(path);

  Gdiplus::Bitmap out_bmp(width, height, PixelFormat24bppRGB);
  Gdiplus::Graphics gfx(&out_bmp);
  gfx.Clear(Gdiplus::Color(255, 255, 255, 255));

  Gdiplus::Bitmap fg_bmp(width, height, width * 4, PixelFormat32bppARGB,
                         const_cast<BYTE*>(bgra));
  gfx.DrawImage(&fg_bmp, 0, 0, width, height);

  CLSID jpg_clsid{};
  if (GetEncoderClsid(L"image/jpeg", &jpg_clsid) < 0) {
    throw std::runtime_error("EXPORT_FAILED: JPEG encoder unavailable.");
  }

  ULONG q = static_cast<ULONG>(std::clamp(quality, 10, 100));
  Gdiplus::EncoderParameters params{};
  params.Count = 1;
  params.Parameter[0].Guid = Gdiplus::EncoderQuality;
  params.Parameter[0].Type = Gdiplus::EncoderParameterValueTypeLong;
  params.Parameter[0].NumberOfValues = 1;
  params.Parameter[0].Value = &q;

  if (out_bmp.Save(path.c_str(), &jpg_clsid, &params) != Gdiplus::Ok) {
    throw std::runtime_error("EXPORT_FAILED: JPEG save failed.");
  }
}

DecodedImage WindowsImageProcessor::ComposeWithBackground(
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
    const SubjectFxParams& fx) {
  DecodedImage fg = DecodeWithExifOrientation(foreground_path, 0);
  const int w = fg.width;
  const int h = fg.height;

  // Apply flip & color adjustments to foreground pixels if needed
  if (fx.flip_horizontal) {
    for (int y = 0; y < h; ++y) {
      uint8_t* row = fg.bgra.data() + static_cast<size_t>(y) * w * 4;
      for (int x = 0; x < w / 2; ++x) {
        int rx = w - 1 - x;
        for (int c = 0; c < 4; ++c) {
          std::swap(row[x * 4 + c], row[rx * 4 + c]);
        }
      }
    }
  }

  if (std::abs(fx.brightness) > 0.001f ||
      std::abs(fx.contrast - 1.0f) > 0.001f ||
      std::abs(fx.saturation - 1.0f) > 0.001f) {
    const size_t count = static_cast<size_t>(w) * h;
    const float b_off = fx.brightness * 255.0f;
    for (size_t i = 0; i < count; ++i) {
      uint8_t* px = fg.bgra.data() + i * 4;
      if (px[3] == 0) continue;
      float b = px[0];
      float g = px[1];
      float r = px[2];
      // Contrast + Brightness
      r = (r - 127.5f) * fx.contrast + 127.5f + b_off;
      g = (g - 127.5f) * fx.contrast + 127.5f + b_off;
      b = (b - 127.5f) * fx.contrast + 127.5f + b_off;
      // Saturation
      float lum = 0.2126f * r + 0.7152f * g + 0.0722f * b;
      r = lum + (r - lum) * fx.saturation;
      g = lum + (g - lum) * fx.saturation;
      b = lum + (b - lum) * fx.saturation;
      px[2] = static_cast<uint8_t>(std::clamp(std::lround(r), 0L, 255L));
      px[1] = static_cast<uint8_t>(std::clamp(std::lround(g), 0L, 255L));
      px[0] = static_cast<uint8_t>(std::clamp(std::lround(b), 0L, 255L));
    }
  }

  const bool has_fx = fx.shadow_enabled || fx.outline_width > 0.5f ||
                      std::abs(fx.subject_scale - 1.0f) > 0.005f;
  if (bg_type == "transparent" && !has_fx) {
    return fg;
  }

  GdiplusGuard gdip;

  Gdiplus::Bitmap out_bmp(w, h, PixelFormat32bppARGB);
  Gdiplus::Graphics gfx(&out_bmp);
  gfx.SetSmoothingMode(Gdiplus::SmoothingModeHighQuality);
  gfx.SetInterpolationMode(Gdiplus::InterpolationModeHighQualityBicubic);

  if (bg_type == "transparent") {
    gfx.Clear(Gdiplus::Color(0, 0, 0, 0));
  } else if (bg_type == "solid") {
    gfx.Clear(ArgbToGdipColor(solid_color));
  } else if (bg_type == "gradient") {
    Gdiplus::Color c0 = ArgbToGdipColor(
        gradient_colors.size() > 0 ? gradient_colors[0] : 0xFF1A1F36u);
    Gdiplus::Color c1 = ArgbToGdipColor(
        gradient_colors.size() > 1 ? gradient_colors[1] : 0xFF3A5BA0u);
    if (gradient_radial) {
      Gdiplus::GraphicsPath path;
      float r = std::max(w, h) * 0.75f;
      path.AddEllipse(w / 2.0f - r, h / 2.0f - r, r * 2.0f, r * 2.0f);
      Gdiplus::PathGradientBrush brush(&path);
      brush.SetCenterColor(c0);
      int count = 1;
      brush.SetSurroundColors(&c1, &count);
      gfx.FillRectangle(&brush, 0, 0, w, h);
    } else {
      Gdiplus::LinearGradientBrush brush(
          Gdiplus::PointF(0.0f, 0.0f),
          Gdiplus::PointF(static_cast<float>(w), static_cast<float>(h)),
          c0, c1);
      gfx.FillRectangle(&brush, 0, 0, w, h);
    }
  } else if (bg_type == "image") {
    gfx.Clear(Gdiplus::Color(255, 0, 0, 0));
    if (!bg_image_path.empty()) {
      DecodedImage bg_img =
          DecodeWithExifOrientation(bg_image_path, std::max({w, h, 1024}));
      if (bg_blur_radius > 0.5f) {
        int rad = std::clamp(static_cast<int>(std::lround(bg_blur_radius)), 1, 25);
        StackBlurBgra(bg_img.bgra, bg_img.width, bg_img.height, rad);
      }
      Gdiplus::Bitmap bg_bmp(bg_img.width, bg_img.height, bg_img.width * 4,
                             PixelFormat32bppARGB, bg_img.bgra.data());
      float base_scale = (bg_fit_mode == "fit")
                             ? std::min(static_cast<float>(w) / bg_img.width,
                                        static_cast<float>(h) / bg_img.height)
                             : std::max(static_cast<float>(w) / bg_img.width,
                                        static_cast<float>(h) / bg_img.height);
      float total_scale = base_scale * std::clamp(bg_scale, 0.25f, 4.0f);
      float draw_w = bg_img.width * total_scale;
      float draw_h = bg_img.height * total_scale;
      float left = (w - draw_w) / 2.0f + bg_offset_x * w;
      float top = (h - draw_h) / 2.0f + bg_offset_y * h;
      gfx.DrawImage(&bg_bmp, Gdiplus::RectF(left, top, draw_w, draw_h));
    }
  }

  const float s_scale = std::clamp(fx.subject_scale, 0.4f, 1.5f);
  const float draw_w = w * s_scale;
  const float draw_h = h * s_scale;
  const float draw_x = (w - draw_w) * 0.5f;
  const float draw_y = (h - draw_h) * 0.5f;

  // Optional Drop Shadow derived from foreground alpha
  if (fx.shadow_enabled && fx.shadow_opacity > 0.01f) {
    std::vector<uint8_t> shadow_buf(static_cast<size_t>(w) * h * 4, 0);
    uint8_t sr = static_cast<uint8_t>((fx.shadow_color >> 16) & 0xFF);
    uint8_t sg = static_cast<uint8_t>((fx.shadow_color >> 8) & 0xFF);
    uint8_t sb = static_cast<uint8_t>(fx.shadow_color & 0xFF);
    for (size_t i = 0; i < static_cast<size_t>(w) * h; ++i) {
      uint8_t a = fg.bgra[i * 4 + 3];
      if (a > 0) {
        shadow_buf[i * 4 + 0] = sb;
        shadow_buf[i * 4 + 1] = sg;
        shadow_buf[i * 4 + 2] = sr;
        shadow_buf[i * 4 + 3] = static_cast<uint8_t>(
            std::clamp(std::lround(a * fx.shadow_opacity), 0L, 255L));
      }
    }
    int blur_rad = std::clamp(static_cast<int>(std::lround(fx.shadow_blur)), 0, 35);
    if (blur_rad >= 1) {
      // Blur alpha channel along with RGB using a temporary alpha-only pass
      std::vector<uint8_t> alpha_rgb(static_cast<size_t>(w) * h * 4, 255);
      for (size_t i = 0; i < static_cast<size_t>(w) * h; ++i) {
        uint8_t sa = shadow_buf[i * 4 + 3];
        alpha_rgb[i * 4 + 0] = sa;
        alpha_rgb[i * 4 + 1] = sa;
        alpha_rgb[i * 4 + 2] = sa;
      }
      StackBlurBgra(alpha_rgb, w, h, blur_rad);
      for (size_t i = 0; i < static_cast<size_t>(w) * h; ++i) {
        shadow_buf[i * 4 + 3] = alpha_rgb[i * 4 + 0];
      }
    }
    Gdiplus::Bitmap shadow_bmp(w, h, w * 4, PixelFormat32bppARGB, shadow_buf.data());
    gfx.DrawImage(&shadow_bmp,
                  Gdiplus::RectF(draw_x + fx.shadow_offset_x,
                                 draw_y + fx.shadow_offset_y, draw_w, draw_h));
  }

  // Optional Sticker Outline via morphological alpha dilation
  if (fx.outline_width >= 1.0f) {
    const int rad = std::clamp(static_cast<int>(std::lround(fx.outline_width)), 1, 28);
    const int r2 = rad * rad;
    std::vector<uint8_t> outline_buf(static_cast<size_t>(w) * h * 4, 0);
    uint8_t or_c = static_cast<uint8_t>((fx.outline_color >> 16) & 0xFF);
    uint8_t og_c = static_cast<uint8_t>((fx.outline_color >> 8) & 0xFF);
    uint8_t ob_c = static_cast<uint8_t>(fx.outline_color & 0xFF);
    for (int y = 0; y < h; ++y) {
      for (int x = 0; x < w; ++x) {
        uint8_t max_a = fg.bgra[(static_cast<size_t>(y) * w + x) * 4 + 3];
        if (max_a < 250) {
          int y0 = std::max(0, y - rad);
          int y1 = std::min(h - 1, y + rad);
          int x0 = std::max(0, x - rad);
          int x1 = std::min(w - 1, x + rad);
          for (int ny = y0; ny <= y1 && max_a < 255; ++ny) {
            int dy = ny - y;
            for (int nx = x0; nx <= x1; ++nx) {
              int dx = nx - x;
              if (dx * dx + dy * dy <= r2) {
                uint8_t na = fg.bgra[(static_cast<size_t>(ny) * w + nx) * 4 + 3];
                if (na > max_a) max_a = na;
                if (max_a == 255) break;
              }
            }
          }
        }
        if (max_a > 12) {
          size_t idx = (static_cast<size_t>(y) * w + x) * 4;
          outline_buf[idx + 0] = ob_c;
          outline_buf[idx + 1] = og_c;
          outline_buf[idx + 2] = or_c;
          outline_buf[idx + 3] = max_a;
        }
      }
    }
    Gdiplus::Bitmap outl_bmp(w, h, w * 4, PixelFormat32bppARGB, outline_buf.data());
    gfx.DrawImage(&outl_bmp, Gdiplus::RectF(draw_x, draw_y, draw_w, draw_h));
  }

  Gdiplus::Bitmap fg_bmp(w, h, w * 4, PixelFormat32bppARGB, fg.bgra.data());
  gfx.DrawImage(&fg_bmp, Gdiplus::RectF(draw_x, draw_y, draw_w, draw_h));

  DecodedImage result;
  result.width = w;
  result.height = h;
  result.bgra.resize(static_cast<size_t>(w) * h * 4);
  Gdiplus::BitmapData data{};
  Gdiplus::Rect rect(0, 0, w, h);
  if (out_bmp.LockBits(&rect, Gdiplus::ImageLockModeRead, PixelFormat32bppARGB,
                       &data) == Gdiplus::Ok) {
    const uint8_t* src = static_cast<const uint8_t*>(data.Scan0);
    for (int y = 0; y < h; ++y) {
      std::copy(src + y * data.Stride, src + y * data.Stride + w * 4,
                result.bgra.data() + static_cast<size_t>(y) * w * 4);
    }
    out_bmp.UnlockBits(&data);
  }
  return result;
}

void WindowsImageProcessor::UpdateMaskAndForeground(
    const std::wstring& original_path,
    const std::wstring& mask_path,
    const std::wstring& foreground_path,
    const uint8_t* alpha_bytes,
    int width,
    int height) {
  DecodedImage orig = DecodeWithExifOrientation(original_path, 0);
  if (orig.width != width || orig.height != height) {
    throw std::runtime_error("INVALID_ARGS: Mask dimensions do not match original.");
  }
  const size_t count = static_cast<size_t>(width) * height;
  std::vector<uint8_t> fg_bgra(count * 4);
  std::vector<uint8_t> mask_bgra(count * 4);
  for (size_t i = 0; i < count; ++i) {
    const uint8_t a = alpha_bytes[i];
    fg_bgra[i * 4 + 0] = orig.bgra[i * 4 + 0];
    fg_bgra[i * 4 + 1] = orig.bgra[i * 4 + 1];
    fg_bgra[i * 4 + 2] = orig.bgra[i * 4 + 2];
    fg_bgra[i * 4 + 3] = a;

    mask_bgra[i * 4 + 0] = a;
    mask_bgra[i * 4 + 1] = a;
    mask_bgra[i * 4 + 2] = a;
    mask_bgra[i * 4 + 3] = 255;
  }
  SavePng(mask_path, mask_bgra.data(), width, height);
  SavePng(foreground_path, fg_bgra.data(), width, height);
}

void WindowsImageProcessor::CropProject(const std::wstring& original_path,
                                        const std::wstring& foreground_path,
                                        const std::wstring& mask_path,
                                        double norm_left,
                                        double norm_top,
                                        double norm_width,
                                        double norm_height,
                                        int* out_width,
                                        int* out_height) {
  auto crop_one = [&](const std::wstring& path, int& cw, int& ch) {
    DecodedImage img = DecodeWithExifOrientation(path, 0);
    int x0 = std::clamp(static_cast<int>(std::lround(norm_left * img.width)), 0,
                        img.width - 1);
    int y0 = std::clamp(static_cast<int>(std::lround(norm_top * img.height)), 0,
                        img.height - 1);
    cw = std::clamp(static_cast<int>(std::lround(norm_width * img.width)), 1,
                    img.width - x0);
    ch = std::clamp(static_cast<int>(std::lround(norm_height * img.height)), 1,
                    img.height - y0);
    std::vector<uint8_t> cropped(static_cast<size_t>(cw) * ch * 4);
    for (int y = 0; y < ch; ++y) {
      const uint8_t* row =
          img.bgra.data() + (static_cast<size_t>(y0 + y) * img.width + x0) * 4;
      std::copy(row, row + cw * 4,
                cropped.data() + static_cast<size_t>(y) * cw * 4);
    }
    SavePng(path, cropped.data(), cw, ch);
  };

  int cw = 0, ch = 0;
  crop_one(original_path, cw, ch);
  crop_one(foreground_path, cw, ch);
  crop_one(mask_path, cw, ch);
  if (out_width) *out_width = cw;
  if (out_height) *out_height = ch;
}
