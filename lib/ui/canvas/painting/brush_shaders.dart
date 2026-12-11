import 'dart:ui' as ui;

/// Compiled brush shaders, loaded once at startup.
///
/// Painting falls back to flat fills while these are null (before [load]
/// finishes, in tests, or if a shader fails to compile on the device).
abstract final class BrushShaders {
  static ui.FragmentShader? _grain;

  /// Paper-grain fill for pencil and crayon (`brush_grain.frag`). One
  /// instance is reused: each draw call copies the uniforms it is given.
  static ui.FragmentShader? get grain => _grain;

  static Future<void> load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/brush_grain.frag',
      );
      _grain = program.fragmentShader();
    } on Exception {
      _grain = null;
    }
  }
}
