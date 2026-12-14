#ifndef RUNNER_HANDWRITING_H_
#define RUNNER_HANDWRITING_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Handwriting recognition with Windows' InkAnalyzer, on the
// "waltzjotter/handwriting" method channel.
//
// recognize(List<Float64List> strokes) -> String
//   Each stroke is flat x, y, pressure triples. Returns the recognised
//   lines, top to bottom, joined by "\n"; empty if nothing was recognised.
//
// Analysis runs on a worker thread (WinRT must not block the UI thread);
// the reply is posted back to |window| and delivered by
// HandleHandwritingMessage on the platform thread.
void RegisterHandwriting(flutter::BinaryMessenger* messenger, HWND window);

// Call from the window procedure. True if |message| was a handwriting
// reply and has been handled.
bool HandleHandwritingMessage(UINT message, LPARAM lparam);

#endif  // RUNNER_HANDWRITING_H_
