import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../config/app_config.dart';
import 'export_service.dart';
import 'storage_service.dart';

class PollinationsException implements Exception {
  final String message;
  PollinationsException(this.message);
  @override
  String toString() => message;
}

class PollinationsImageResult {
  final String url;
  final String? localPath;
  final String prompt;
  final String model;
  final int width;
  final int height;
  final int seed;

  const PollinationsImageResult({
    required this.url,
    this.localPath,
    required this.prompt,
    required this.model,
    required this.width,
    required this.height,
    required this.seed,
  });
}

/// Pollinations AI text-to-image service.
/// Uses the free public `image.pollinations.ai` endpoint by default, and
/// upgrades to `gen.pollinations.ai` when a Pollinations API key is provided
/// (with automatic fallback to the free public endpoint if needed).
class PollinationsService {
  final http.Client client;
  PollinationsService({http.Client? client}) : client = client ?? http.Client();

  static const Map<String, String> availableModels = {
    'flux': 'Flux (Default)',
    'sana': 'Sana (Fast)',
    'turbo': 'Turbo',
    'tongyi-mai/z-image-turbo': 'Z-Image Turbo',
    'black-forest-labs/flux-3-1-image': 'FLUX 3.1 (API key)',
    'stability-ai/stable-diffusion-3.5-large': 'SD 3.5 Large (API key)',
  };

  static const Map<String, String> availableSizes = {
    '1024x1024': 'Square 1:1 (1024×1024)',
    '1280x720': 'Landscape 16:9 (1280×720)',
    '720x1280': 'Portrait 9:16 (720×1280)',
    '1024x768': 'Standard 4:3 (1024×768)',
    '768x1024': 'Portrait 3:4 (768×1024)',
  };

  static String configuredModel() =>
      StorageService.setting('pollinationsModel', pollinationsDefaultModel);

  static String configuredSize() =>
      StorageService.setting('pollinationsSize', pollinationsDefaultSize);

  static bool configuredEnhance() =>
      StorageService.setting('pollinationsEnhance', false);

  static String configuredApiKey() {
    final saved = StorageService.setting('pollinationsApiKey', '').trim();
    return saved.isNotEmpty ? saved : pollinationsApiKey;
  }

  /// Parses `WxH` (e.g. `1280x720`) into `(width, height)`, clamping safely.
  static (int, int) parseDimensions(String? size) {
    final parts = (size ?? pollinationsDefaultSize).toLowerCase().split('x');
    final w = (parts.isNotEmpty ? int.tryParse(parts[0].trim()) : null) ?? 1024;
    final h = (parts.length > 1 ? int.tryParse(parts[1].trim()) : null) ?? 1024;
    return (w.clamp(256, 2048), h.clamp(256, 2048));
  }

  /// Builds a Pollinations AI image generation URL.
  /// If [useGateway] is true, targets `gen.pollinations.ai/image/{prompt}`;
  /// otherwise targets the keyless `image.pollinations.ai/prompt/{prompt}`.
  static String buildImageUrl({
    required String prompt,
    int width = 1024,
    int height = 1024,
    String model = pollinationsDefaultModel,
    int? seed,
    bool nologo = true,
    bool enhance = false,
    String? negativePrompt,
    bool useGateway = false,
  }) {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) {
      throw PollinationsException('Prompt is required for image generation.');
    }
    final actualSeed = seed ?? (DateTime.now().millisecondsSinceEpoch % 1000000);
    final encoded = Uri.encodeComponent(cleanPrompt);
    final base = useGateway ? pollinationsApiEndpoint : pollinationsPublicEndpoint;

    final params = <String, String>{
      'width': '$width',
      'height': '$height',
      'nologo': '$nologo',
      'seed': '$actualSeed',
      'model': model,
    };
    if (enhance) params['enhance'] = 'true';
    final neg = negativePrompt?.trim() ?? '';
    if (neg.isNotEmpty) params['negative'] = neg;

    final query = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return '$base/$encoded?$query';
  }

  /// Generates an image via Pollinations AI, downloads & caches it locally
  /// when storage is available, and returns URL + local file path metadata.
  Future<PollinationsImageResult> generateImage({
    required String prompt,
    String? model,
    String? size,
    int? seed,
    bool nologo = true,
    bool? enhance,
    String? negativePrompt,
    String? apiKey,
  }) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) {
      throw PollinationsException('Prompt is required for image generation.');
    }

    final useModel = (model ?? configuredModel()).trim();
    final effectiveModel = useModel.isEmpty ? pollinationsDefaultModel : useModel;
    final (w, h) = parseDimensions(size ?? configuredSize());
    final useEnhance = enhance ?? configuredEnhance();
    final actualSeed = seed ?? (DateTime.now().millisecondsSinceEpoch % 1000000);
    final effectiveKey = (apiKey ?? configuredApiKey()).trim();

    final publicUrl = buildImageUrl(
      prompt: cleanPrompt,
      width: w,
      height: h,
      model: effectiveModel,
      seed: actualSeed,
      nologo: nologo,
      enhance: useEnhance,
      negativePrompt: negativePrompt,
      useGateway: false,
    );

    if (effectiveKey.isNotEmpty) {
      final gatewayUrl = buildImageUrl(
        prompt: cleanPrompt,
        width: w,
        height: h,
        model: effectiveModel,
        seed: actualSeed,
        nologo: nologo,
        enhance: useEnhance,
        negativePrompt: negativePrompt,
        useGateway: true,
      );
      try {
        final bytes = await _fetchImageBytes(
          gatewayUrl,
          headers: {'Authorization': 'Bearer $effectiveKey'},
        );
        final path = await _tryCacheBytes(bytes, actualSeed);
        return PollinationsImageResult(
          url: gatewayUrl,
          localPath: path,
          prompt: cleanPrompt,
          model: effectiveModel,
          width: w,
          height: h,
          seed: actualSeed,
        );
      } catch (_) {
        // Fall back to the keyless public endpoint if the gateway fails.
      }
    }

    final bytes = await _fetchImageBytesWithRetry(publicUrl);
    final path = await _tryCacheBytes(bytes, actualSeed);
    return PollinationsImageResult(
      url: publicUrl,
      localPath: path,
      prompt: cleanPrompt,
      model: effectiveModel,
      width: w,
      height: h,
      seed: actualSeed,
    );
  }

  /// Downloads image bytes from a Pollinations URL (attaching API key if needed).
  Future<Uint8List> downloadImageBytes(String url, {String? apiKey}) async {
    final key = (apiKey ?? configuredApiKey()).trim();
    final headers = key.isNotEmpty && url.contains('gen.pollinations.ai')
        ? {'Authorization': 'Bearer $key'}
        : <String, String>{};
    return _fetchImageBytesWithRetry(url, headers: headers);
  }

  Future<Uint8List> _fetchImageBytesWithRetry(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    try {
      return await _fetchImageBytes(url, headers: headers);
    } on _TransientPollinationsException {
      await Future.delayed(const Duration(seconds: 2));
      return _fetchImageBytes(url, headers: headers);
    }
  }

  Future<Uint8List> _fetchImageBytes(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    http.Response res;
    try {
      res = await client
          .get(Uri.parse(url), headers: headers)
          .timeout(AppConfig.httpTimeout);
    } on TimeoutException {
      throw PollinationsException(
        'Pollinations AI timed out while generating the image. Please retry.',
      );
    } catch (e) {
      throw PollinationsException('Pollinations AI connection failed: $e');
    }

    if (res.statusCode != 200) {
      final detail = _parseErrorMessage(res.body);
      final msg = detail != null
          ? 'Pollinations AI (${res.statusCode}): $detail'
          : 'Pollinations AI returned HTTP ${res.statusCode}.';
      if (res.statusCode == 502 ||
          res.statusCode == 503 ||
          res.statusCode == 504) {
        throw _TransientPollinationsException(msg);
      }
      throw PollinationsException(msg);
    }
    final ct = (res.headers['content-type'] ?? '').toLowerCase();
    if (ct.isNotEmpty && !ct.startsWith('image/')) {
      throw PollinationsException(
        'Unexpected response type ($ct) from Pollinations AI.',
      );
    }
    if (res.bodyBytes.isEmpty) {
      throw PollinationsException('Pollinations AI returned empty image data.');
    }
    return res.bodyBytes;
  }

  static String? _parseErrorMessage(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map && err['message'] != null) {
          return err['message'].toString();
        }
        if (err is String && err.trim().isNotEmpty) return err.trim();
        if (decoded['message'] != null) return decoded['message'].toString();
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _tryCacheBytes(Uint8List bytes, int seed) async {
    try {
      return await ExportService.saveBytesFile('pollinations_$seed.jpg', bytes);
    } catch (_) {
      return null;
    }
  }
}

class _TransientPollinationsException extends PollinationsException {
  _TransientPollinationsException(super.message);
}
