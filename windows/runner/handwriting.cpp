#include "handwriting.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Input.Inking.Analysis.h>
#include <winrt/Windows.UI.Input.Inking.h>

#include <algorithm>
#include <memory>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;
using flutter::MethodResult;
namespace inking = winrt::Windows::UI::Input::Inking;
namespace analysis = winrt::Windows::UI::Input::Inking::Analysis;

constexpr UINT kReplyMessage = WM_APP + 0x57;

struct Reply {
  std::unique_ptr<MethodResult<EncodableValue>> result;
  std::string text;
  std::string error;
};

std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;
HWND g_window = nullptr;

// Runs on a worker thread.
std::string Recognize(const std::vector<std::vector<double>>& strokes) {
  winrt::init_apartment(winrt::apartment_type::multi_threaded);
  inking::InkStrokeBuilder builder;
  std::vector<inking::InkStroke> ink;
  // Stroke times are stored relative to each stroke's first sample, so the
  // pauses between strokes are lost.
  // shortcut: fixed 150 ms gap between strokes, store absolute start times
  // in the page format if the analyzer turns out to need real gaps.
  constexpr int64_t kGapMs = 150;
  const auto start = winrt::clock::now();
  int64_t clock_ms = 0;
  for (const auto& flat : strokes) {
    std::vector<inking::InkPoint> points;
    double last_ms = 0;
    for (size_t i = 0; i + 3 < flat.size(); i += 4) {
      last_ms = flat[i + 3];
      points.emplace_back(
          winrt::Windows::Foundation::Point(static_cast<float>(flat[i]),
                                            static_cast<float>(flat[i + 1])),
          static_cast<float>(flat[i + 2]), 0.0f, 0.0f,
          // Microseconds; offset so no point has timestamp 0.
          static_cast<uint64_t>((1000 + clock_ms + last_ms) * 1000));
    }
    if (points.size() < 2) continue;
    auto stroke = builder.CreateStrokeFromInkPoints(
        winrt::single_threaded_vector(std::move(points)),
        winrt::Windows::Foundation::Numerics::float3x2::identity());
    stroke.StrokeStartedTime(start + std::chrono::milliseconds(clock_ms));
    stroke.StrokeDuration(winrt::Windows::Foundation::TimeSpan(
        std::chrono::milliseconds(static_cast<int64_t>(last_ms))));
    ink.push_back(stroke);
    clock_ms += static_cast<int64_t>(last_ms) + kGapMs;
  }
  if (ink.empty()) return "";

  analysis::InkAnalyzer analyzer;
  analyzer.AddDataForStrokes(winrt::single_threaded_vector(std::vector(ink)));
  // The user asked for text, so never let a stroke count as a drawing.
  for (const auto& stroke : ink) {
    analyzer.SetStrokeDataKind(stroke.Id(),
                               analysis::InkAnalysisStrokeKind::Writing);
  }
  analyzer.AnalyzeAsync().get();

  struct Line {
    double top;
    double left;
    std::string text;
  };
  std::vector<Line> lines;
  for (const auto& node :
       analyzer.AnalysisRoot().FindNodes(analysis::InkAnalysisNodeKind::Line)) {
    const auto line = node.as<analysis::InkAnalysisLine>();
    const auto box = node.BoundingRect();
    lines.push_back({box.Y, box.X, winrt::to_string(line.RecognizedText())});
  }
  std::sort(lines.begin(), lines.end(), [](const Line& a, const Line& b) {
    return a.top != b.top ? a.top < b.top : a.left < b.left;
  });
  std::string text;
  for (const auto& l : lines) {
    if (!text.empty()) text += "\n";
    text += l.text;
  }
  return text;
}

void OnCall(const flutter::MethodCall<EncodableValue>& call,
            std::unique_ptr<MethodResult<EncodableValue>> result) {
  if (call.method_name() != "recognize") {
    result->NotImplemented();
    return;
  }
  const auto* args = std::get_if<EncodableList>(call.arguments());
  if (args == nullptr) {
    result->Error("bad_args", "Expected a list of strokes");
    return;
  }
  std::vector<std::vector<double>> strokes;
  for (const auto& s : *args) {
    const auto* flat = std::get_if<std::vector<double>>(&s);
    if (flat == nullptr) {
      result->Error("bad_args", "Each stroke must be a Float64List");
      return;
    }
    strokes.push_back(*flat);
  }

  auto* reply = new Reply{std::move(result), "", ""};
  std::thread([reply, strokes = std::move(strokes)]() {
    try {
      reply->text = Recognize(strokes);
    } catch (const winrt::hresult_error& e) {
      reply->error = winrt::to_string(e.message());
      if (reply->error.empty()) reply->error = "Recognition failed";
    } catch (...) {
      reply->error = "Recognition failed";
    }
    if (!PostMessage(g_window, kReplyMessage, 0,
                     reinterpret_cast<LPARAM>(reply))) {
      delete reply;  // window gone: nobody to answer
    }
  }).detach();
}

}  // namespace

void RegisterHandwriting(flutter::BinaryMessenger* messenger, HWND window) {
  g_window = window;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "waltzjotter/handwriting",
      &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(OnCall);
}

bool HandleHandwritingMessage(UINT message, LPARAM lparam) {
  if (message != kReplyMessage) return false;
  std::unique_ptr<Reply> reply(reinterpret_cast<Reply*>(lparam));
  if (reply->error.empty()) {
    reply->result->Success(EncodableValue(reply->text));
  } else {
    reply->result->Error("recognition_failed", reply->error);
  }
  return true;
}
