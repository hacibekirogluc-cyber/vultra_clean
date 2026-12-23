import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Request only the symbols used on this iOS device. Other platforms keep
/// bundled glyphs. The native bitmap is a mask, so theme changes are instant.
class SystemSymbol extends StatelessWidget {
  const SystemSymbol(this.name, this.fallback, {super.key, required this.size, required this.color});
  final String? name;
  final IconData fallback;
  final double size;
  final Color color;
  static const _channel = MethodChannel('vultra/symbols');
  static final _images = <String, Future<Uint8List?>>{};

  static Future<Uint8List?> _read(String symbol) async {
    try {
      return await _channel.invokeMethod<Uint8List>('render', symbol);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = name;
    final icon = Icon(fallback, size: size, color: color);
    if (symbol == null || kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return icon;
    return SizedBox.square(dimension: size, child: FutureBuilder<Uint8List?>(
      key: ValueKey(symbol),
      future: _images.putIfAbsent(symbol, () => _read(symbol)),
      builder: (_, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return icon;
        return Image.memory(bytes, fit: BoxFit.contain, color: color,
          colorBlendMode: BlendMode.srcIn, excludeFromSemantics: true,
          errorBuilder: (_, error, stack) => icon);
      },
    ));
  }
}
