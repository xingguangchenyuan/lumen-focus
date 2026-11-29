import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/settings.dart';
import 'wallpaper_catalog.dart';

final wallpaperStorageProvider = Provider<WallpaperStorage>(
  (ref) => WallpaperStorage(),
);

class PreparedWallpaper {
  const PreparedWallpaper({
    required this.image,
    required this.source,
    required this.regionLuminances,
  });
  final ImageProvider image, source;
  final List<double> regionLuminances;
}

class WallpaperStorage {
  final Map<String, Future<PreparedWallpaper>> _prepared = {};
  final Map<String, Uint8List> _webImages = {};

  static bool isManagedPath(String path) =>
      RegExp(r'^wallpapers/[a-zA-Z0-9_-]+\.(jpg|jpeg|png)$').hasMatch(path);

  Future<Directory> _documents() => getApplicationDocumentsDirectory();

  Future<WallpaperChoice?> recoverLostPhoto({
    required double aspectRatio,
    String cropTitle = 'Crop photo',
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    final response = await ImagePicker().retrieveLostData();
    if (response.isEmpty || response.files == null || response.files!.isEmpty) {
      return null;
    }
    return _importPhoto(
      response.files!.first,
      aspectRatio: aspectRatio,
      cropTitle: cropTitle,
    );
  }

  Future<WallpaperChoice?> pickPhoto({
    required double aspectRatio,
    String cropTitle = 'Crop photo',
  }) async {
    final recovered = await recoverLostPhoto(
      aspectRatio: aspectRatio,
      cropTitle: cropTitle,
    );
    if (recovered != null) return recovered;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 4096,
      maxHeight: 4096,
      imageQuality: 94,
    );
    if (picked == null) return null;
    return _importPhoto(picked, aspectRatio: aspectRatio, cropTitle: cropTitle);
  }

  Future<WallpaperChoice?> _importPhoto(
    XFile picked, {
    required double aspectRatio,
    required String cropTitle,
  }) async {
    Uint8List bytes;
    if (kIsWeb) {
      // The web preview can pick photos, but persistent photo storage is mobile-only.
      bytes = await picked.readAsBytes();
    } else {
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: CropAspectRatio(ratioX: aspectRatio, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 92,
        maxWidth: 2160,
        maxHeight: 3840,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: cropTitle,
            toolbarColor: const Color(0xff202746),
            toolbarWidgetColor: Colors.white,
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: cropTitle,
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            rotateButtonsHidden: false,
          ),
        ],
      );
      if (cropped == null) return null;
      bytes = await cropped.readAsBytes();
    }
    final normalized = await compute(_normalizePhoto, {
      'bytes': bytes,
      'ratio': aspectRatio,
    });
    final name =
        'wallpapers/photo_${DateTime.now().microsecondsSinceEpoch}.jpg';
    if (kIsWeb) {
      _webImages[name] = normalized;
    } else {
      final file = File('${(await _documents()).path}/$name');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(normalized, flush: true);
    }
    return WallpaperChoice(kind: WallpaperKind.photo, value: name);
  }

  Future<ImageProvider> sourceImage(WallpaperChoice choice) async {
    if (choice.kind == WallpaperKind.photo && isManagedPath(choice.value)) {
      if (kIsWeb) {
        final bytes = _webImages[choice.value];
        if (bytes != null) return MemoryImage(bytes);
      } else {
        final file = File('${(await _documents()).path}/${choice.value}');
        if (await file.exists()) return FileImage(file);
      }
    }
    return AssetImage(builtinWallpaper(choice.value).asset);
  }

  Future<Uint8List> _sourceBytes(WallpaperChoice choice) async {
    if (choice.kind == WallpaperKind.photo && isManagedPath(choice.value)) {
      if (kIsWeb) {
        final bytes = _webImages[choice.value];
        if (bytes != null) return bytes;
      } else {
        final file = File('${(await _documents()).path}/${choice.value}');
        if (await file.exists()) return file.readAsBytes();
      }
    }
    final data = await rootBundle.load(builtinWallpaper(choice.value).asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  Future<PreparedWallpaper> prepare(
    WallpaperChoice choice, {
    required int width,
    required double blur,
  }) {
    final safeWidth = width.clamp(360, 1440);
    final blurLevel = blur.clamp(0, 20).round();
    final key =
        '${choice.kind.name}_${choice.value}_${choice.colors.join('-')}_${safeWidth}_$blurLevel';
    final cached = _prepared[key];
    if (cached != null) return cached;
    if (_prepared.length >= 10) {
      _prepared.remove(_prepared.keys.first);
    }
    late final Future<PreparedWallpaper> preparation;
    preparation =
        (() async {
          final bytes = await _sourceBytes(choice);
          final analysis = await compute(_processWallpaper, {
            'bytes': bytes,
            'width': safeWidth,
            'blur': blurLevel,
          });
          final source = await sourceImage(choice);
          final processed = analysis['bytes']! as Uint8List;
          ImageProvider image;
          if (kIsWeb) {
            image = MemoryImage(processed);
          } else {
            final cache = Directory(
              '${(await getTemporaryDirectory()).path}/wallpaper_previews',
            );
            await cache.create(recursive: true);
            final filename = 'wall_${_stableHash(key)}.jpg';
            final file = File('${cache.path}/$filename');
            if (!await file.exists()) {
              await file.writeAsBytes(processed, flush: true);
            }
            image = ResizeImage(FileImage(file), width: safeWidth);
          }
          return PreparedWallpaper(
            image: image,
            source: source,
            regionLuminances: List<double>.from(
              analysis['luminances']! as List,
            ),
          );
        })().onError((Object error, StackTrace stack) {
          // A transient failure is not a cache entry. A later attempt must retry,
          // without removing a newer preparation created after a cache reset.
          if (identical(_prepared[key], preparation)) _prepared.remove(key);
          Error.throwWithStackTrace(error, stack);
        });
    _prepared[key] = preparation;
    return preparation;
  }

  Future<Map<String, String>> exportImages(
    List<WallpaperChoice> choices,
  ) async {
    final result = <String, String>{};
    for (final choice in choices.where((c) => c.kind == WallpaperKind.photo)) {
      if (!isManagedPath(choice.value)) {
        throw const FormatException('Invalid wallpaper path');
      }
      Uint8List bytes;
      if (kIsWeb) {
        final saved = _webImages[choice.value];
        if (saved == null) {
          throw const FormatException('Wallpaper photo is missing');
        }
        bytes = saved;
      } else {
        final file = File('${(await _documents()).path}/${choice.value}');
        if (!await file.exists()) {
          throw const FormatException('Wallpaper photo is missing');
        }
        bytes = await file.readAsBytes();
      }
      result[choice.value] = base64Encode(bytes);
    }
    return result;
  }

  /// Returns paths newly created by this import, for rollback with removeImages.
  Future<List<String>> importImages(Map<String, String> images) async {
    final decoded = <String, Uint8List>{};
    var total = 0;
    for (final entry in images.entries) {
      if (!isManagedPath(entry.key)) {
        throw const FormatException('Invalid wallpaper path');
      }
      final bytes = base64Decode(entry.value);
      total += bytes.length;
      if (bytes.length > 5 * 1024 * 1024 || total > 12 * 1024 * 1024) {
        throw const FormatException('Wallpaper backup too large');
      }
      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info == null ||
          info.width > 8192 ||
          info.height > 8192 ||
          info.width * info.height > 16777216) {
        throw const FormatException('Invalid wallpaper dimensions');
      }
      if (decoder!.decodeFrame(0) == null) {
        throw const FormatException('Invalid wallpaper image');
      }
      decoded[entry.key] = bytes;
    }
    final created = <String>[];
    try {
      for (final entry in decoded.entries) {
        if (kIsWeb) {
          final previous = _webImages[entry.key];
          if (previous != null && !listEquals(previous, entry.value)) {
            throw const FormatException('Wallpaper filename collision');
          }
          if (previous == null) {
            _webImages[entry.key] = entry.value;
            created.add(entry.key);
          }
        } else {
          final file = File('${(await _documents()).path}/${entry.key}');
          if (await file.exists()) {
            if (!listEquals(await file.readAsBytes(), entry.value)) {
              throw const FormatException('Wallpaper filename collision');
            }
          } else {
            await file.parent.create(recursive: true);
            await file.writeAsBytes(entry.value, flush: true);
            created.add(entry.key);
          }
        }
      }
      _prepared.clear();
      return created;
    } catch (_) {
      await removeImages(created);
      rethrow;
    }
  }

  Future<void> clearImages() async {
    _webImages.clear();
    _prepared.clear();
    if (kIsWeb) return;
    // These two fixed child directories contain only managed media.
    final documents = await _documents();
    final managed = Directory('${documents.path}/wallpapers');
    if (await managed.exists()) await managed.delete(recursive: true);
    final previews = Directory(
      '${(await getTemporaryDirectory()).path}/wallpaper_previews',
    );
    if (await previews.exists()) await previews.delete(recursive: true);
  }

  Future<void> removeImages(Iterable<String> paths) async {
    for (final path in paths) {
      if (!isManagedPath(path)) {
        throw const FormatException('Invalid wallpaper path');
      }
      _webImages.remove(path);
      if (!kIsWeb) {
        final file = File('${(await _documents()).path}/$path');
        if (await file.exists()) await file.delete();
      }
    }
    _prepared.clear();
  }
}

String _stableHash(String input) {
  var result = 2166136261;
  for (final code in input.codeUnits) {
    result = ((result ^ code) * 16777619) & 0x7fffffff;
  }
  return result.toRadixString(16);
}

Uint8List _normalizePhoto(Map<String, Object> input) {
  final decoded = img.decodeImage(input['bytes']! as Uint8List);
  if (decoded == null) throw const FormatException('Unsupported image');
  final image = img.bakeOrientation(decoded);
  final ratio = input['ratio']! as double;
  var width = image.width, height = image.height;
  if (width / height > ratio) {
    width = (height * ratio).round();
  } else {
    height = (width / ratio).round();
  }
  final cropped = img.copyCrop(
    image,
    x: (image.width - width) ~/ 2,
    y: (image.height - height) ~/ 2,
    width: width,
    height: height,
  );
  final resized = cropped.width > 1440
      ? img.copyResize(cropped, width: 1440)
      : cropped;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 88));
}

Map<String, Object> _processWallpaper(Map<String, Object> input) {
  final decoded = img.decodeImage(input['bytes']! as Uint8List);
  if (decoded == null) throw const FormatException('Unsupported wallpaper');
  final sample = img.copyResize(decoded, width: 48);
  double linear(num channel) {
    final x = channel / 255;
    return x <= .04045
        ? x / 12.92
        : math.pow((x + .055) / 1.055, 2.4).toDouble();
  }

  double region(double start, double end) {
    var luminance = 0.0, count = 0;
    for (
      var y = (sample.height * start).floor();
      y < (sample.height * end).floor();
      y++
    ) {
      for (var x = 0; x < sample.width; x++) {
        final pixel = sample.getPixel(x, y);
        luminance +=
            .2126 * linear(pixel.r) +
            .7152 * linear(pixel.g) +
            .0722 * linear(pixel.b);
        count++;
      }
    }
    return luminance / math.max(1, count);
  }

  final luminances = [region(0, .4), region(.35, .7)];
  final width = input['width']! as int;
  final blur = input['blur']! as int;
  // Blur once into an image; the running timer never uses a fullscreen filter.
  var resized = img.copyResize(decoded, width: math.min(width, decoded.width));
  if (blur > 0) resized = img.gaussianBlur(resized, radius: blur);
  return {
    'bytes': Uint8List.fromList(img.encodeJpg(resized, quality: 86)),
    'luminances': luminances,
  };
}
