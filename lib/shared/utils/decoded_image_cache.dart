import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Bounded LRU cache for Base64 `data:image/...` payloads so scrollables and
/// keyboard animations never re-run `base64Decode` on every widget rebuild.
class DecodedImageCache {
  DecodedImageCache._();

  static const int maxEntries = 64;
  static final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();

  @visibleForTesting
  static int get length => _cache.length;

  @visibleForTesting
  static void clear() => _cache.clear();

  /// Decodes and caches raw image bytes from a Base64 data URI.
  /// Returns `null` safely if the URI is empty or invalid Base64.
  static Uint8List? resolveDataUrlBytes(String dataUrl) {
    final trimmed = dataUrl.trim();
    if (!trimmed.startsWith('data:image')) return null;

    final commaIdx = trimmed.indexOf(',');
    final rawPayload =
        commaIdx >= 0 ? trimmed.substring(commaIdx + 1) : trimmed;
    final cleaned =
        rawPayload.replaceAll('\n', '').replaceAll('\r', '').trim();
    if (cleaned.isEmpty) return null;

    final len = cleaned.length;
    final prefix = cleaned.substring(0, math.min(24, len));
    final suffix = cleaned.substring(math.max(0, len - 24));
    final cacheKey = '$len:${cleaned.hashCode}:$prefix:$suffix';

    final existing = _cache.remove(cacheKey);
    if (existing != null) {
      _cache[cacheKey] = existing;
      return existing;
    }

    try {
      final decoded = base64Decode(cleaned);
      if (decoded.isEmpty) return null;
      if (_cache.length >= maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[cacheKey] = decoded;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  /// Resolves an [ImageProvider] with optional decode-time resizing so dense
  /// avatar/thumbnail slots don't keep full-resolution textures in GPU memory.
  static ImageProvider? resolveProvider(
    String? source, {
    Uint8List? directBytes,
    int? cacheWidth,
  }) {
    if (directBytes != null && directBytes.isNotEmpty) {
      return ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        MemoryImage(directBytes),
      );
    }
    if (source == null || source.trim().isEmpty) {
      return null;
    }
    final url = source.trim();
    if (url.contains('ui-avatars.com') ||
        url.contains('example.com') ||
        url.contains('pravatar.cc') ||
        url.contains('dicebear.com') ||
        url.contains('picsum.photos')) {
      return null;
    }
    if (url.startsWith('data:image')) {
      final bytes = resolveDataUrlBytes(url);
      if (bytes == null) return null;
      return ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        MemoryImage(bytes),
      );
    }
    if (url.startsWith('assets/')) {
      return ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        AssetImage(url),
      );
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        NetworkImage(url),
      );
    }
    return null;
  }
}

/// Drop-in image renderer for chat bubbles and full-screen previews that uses
/// [DecodedImageCache] for Base64 data URIs and `cacheWidth` + `gaplessPlayback`
/// for smooth 120 FPS scrolling.
class CachedChatImage extends StatelessWidget {
  final String imageUrl;
  final BoxFit fit;
  final double? width;
  final int? cacheWidth;
  final bool isDark;
  final double? loadingHeight;

  const CachedChatImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.cacheWidth,
    this.isDark = true,
    this.loadingHeight,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl.trim();
    if (trimmed.startsWith('data:image')) {
      final bytes = DecodedImageCache.resolveDataUrlBytes(trimmed);
      if (bytes == null) {
        return Container(
          height: loadingHeight ?? 140,
          color: isDark ? const Color(0xFF071B2C) : const Color(0xFFE0F2FE),
          child: Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: isDark ? Colors.white38 : const Color(0xFF64748B),
            ),
          ),
        );
      }
      return Image.memory(
        bytes,
        fit: fit,
        width: width,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
      );
    }

    return Image.network(
      trimmed,
      fit: fit,
      width: width,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        final loader = const Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF38BDF8),
          ),
        );
        if (loadingHeight != null) {
          return Container(
            height: loadingHeight,
            color: isDark ? const Color(0xFF071B2C) : const Color(0xFFE0F2FE),
            child: loader,
          );
        }
        return loader;
      },
    );
  }
}
