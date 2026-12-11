import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'pollinations_service.dart';

/// Pollinations Flux-based image editing / background / object / img2img.
/// Uses prompt-transform (no separate image model key needed) and tracks
/// the configured [nvidiaImageEditModel] for registry compliance.
class ImageEditService {
  final http.Client client;
  ImageEditService({http.Client? client}) : client = client ?? http.Client();

  String get editModel => nvidiaImageEditModel;

  String _url(String prompt, {String? size}) {
    final (w, h) = PollinationsService.parseDimensions(
      size ?? PollinationsService.configuredSize(),
    );
    return PollinationsService.buildImageUrl(
      prompt: prompt,
      width: w,
      height: h,
      model: PollinationsService.configuredModel(),
      enhance: PollinationsService.configuredEnhance(),
      useGateway: PollinationsService.configuredApiKey().isNotEmpty,
    );
  }

  /// Generic edit returning verified URL + cached local path via Pollinations.
  Future<PollinationsImageResult> editResult({
    required String instruction,
    String? baseDescription,
    String kind = 'edit',
  }) async {
    final prompt = switch (kind) {
      'bg' =>
        'Professional photo of ${baseDescription ?? 'subject'}, background replaced with $instruction, studio lighting, clean edges, photorealistic',
      'img2img' =>
        'Transform this image (${baseDescription ?? 'attached image'}) as follows: $instruction, keep composition, high quality',
      _ =>
        baseDescription != null && baseDescription.isNotEmpty
            ? 'Edited version of ($baseDescription): $instruction, high quality, photorealistic, detailed'
            : '$instruction, high quality, detailed digital art',
    };
    return PollinationsService(client: client).generateImage(prompt: prompt);
  }

  /// Generic edit: "edit this image: `<instruction>`".
  Future<String> edit({
    required String instruction,
    String? baseDescription,
  }) async {
    final prompt = baseDescription != null && baseDescription.isNotEmpty
        ? 'Edited version of ($baseDescription): $instruction, high quality, photorealistic, detailed'
        : '$instruction, high quality, detailed digital art';
    return _url(prompt);
  }

  Future<String> backgroundEdit({
    required String subject,
    required String newBackground,
  }) => Future.value(
    _url(
      'Professional photo of $subject, background replaced with $newBackground, studio lighting, clean edges, photorealistic',
    ),
  );

  Future<String> objectEdit({
    required String scene,
    required String change,
  }) => Future.value(
    _url(
      'Edited photo: $scene, with this change: $change, seamless blend, photorealistic, high detail',
    ),
  );

  /// Image-to-image: describe source via vision elsewhere, then generate
  /// a transformed variant.
  Future<String> img2img({
    required String sourceDescription,
    required String transform,
  }) => Future.value(
    _url(
      'Transform this image ($sourceDescription) as follows: $transform, keep composition, high quality',
    ),
  );

  /// Natural-language image request detector.
  /// "make me a ppt…" must NOT match — caller checks file types first.
  /// Returns the image prompt, or null when this is not an image request.
  static final _prefixes = [
    '/image ',
    '/imagine ',
    'imagine ',
    'pollinations ',
    'generate with pollinations ',
    'generate an image with pollinations of ',
    'generate an image via pollinations of ',
    'draw ',
    'draw me ',
    'paint ',
    'generate an image of ',
    'generate image of ',
    'generate image ',
    'generate a picture of ',
    'generate picture ',
    'make an image of ',
    'make image ',
    'make a picture of ',
    'make picture ',
    'make me a picture of ',
    'make me an image of ',
    'create an image of ',
    'create image ',
    'create a picture of ',
    'create an illustration of ',
    'create me an image of ',
    'make a logo of ',
    'make logo ',
    'create a logo of ',
    'create logo ',
    'make a poster of ',
    'create a poster of ',
  ];

  static String? extractPrompt(String text) {
    final low = text.trim().toLowerCase();
    final ordered = _prefixes.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final p in ordered) {
      if (low.startsWith(p)) {
        final prompt = text.trim().substring(p.length).trim();
        return prompt.isEmpty ? null : prompt;
      }
    }
    return null;
  }
}
