// Dedicated API configuration file.
// All chat and vision requests route through the Render backend gateway.
// No hardcoded provider API keys are embedded in source code.

// ── Render Backend Gateway ──────────────────────────────────────────────────
const String nvidiaBackendBaseUrl = 'https://nvidia-backend-gsgj.onrender.com';
const String nvidiaApiEndpoint = '$nvidiaBackendBaseUrl/v1/chat/completions';
const String nvidiaImagesEndpoint = '$nvidiaBackendBaseUrl/v1/images/generations';

// Empty by default (no embedded API keys in source). Optional runtime key
// can be configured by the user in Settings -> Gateway API key.
const String nvidiaApiKey = '';
const String groqApiKey = '';
const String mistralApiKey = '';
const String geminiApiKey = '';
const String tavilyApiKey = '';

// ── Active Backend Chat & Image-Understanding Models ────────────────────────
const List<String> backendChatModels = [
  'poolside/laguna-xs-2.1',
  'thinkingmachines/inkling-2-small',
  'nvidia/nemotron-3-ultra-550b-a55b',
  'minimaxai/minimax-m3.1-flash',
  'stepfun-ai/step-5-preview',
];

const Map<String, String> backendChatModelLabels = {
  'poolside/laguna-xs-2.1': 'Laguna XS 2.1',
  'thinkingmachines/inkling-2-small': 'Inkling 2 Small (Chat + Vision)',
  'nvidia/nemotron-3-ultra-550b-a55b': 'Nemotron 3 Ultra 550B',
  'minimaxai/minimax-m3.1-flash': 'MiniMax M3.1 Flash (Chat + Vision)',
  'stepfun-ai/step-5-preview': 'Step 5 Preview (Chat + Vision)',
};

const Map<String, String> modelGatewayPaths = {
  'poolside/laguna-xs-2.1': '/v1/chat/laguna-xs-2.1',
  'thinkingmachines/inkling-2-small': '/v1/chat/inkling-2-small',
  'nvidia/nemotron-3-ultra-550b-a55b': '/v1/chat/nemotron-3-ultra-550b',
  'minimaxai/minimax-m3.1-flash': '/v1/chat/minimax-m3.1-flash',
  'stepfun-ai/step-5-preview': '/v1/chat/step-5-preview',
};

// Image understanding (vision) models — used whenever an image is attached.
const List<String> imageUnderstandingModels = [
  'thinkingmachines/inkling-2-small',
  'minimaxai/minimax-m3.1-flash',
  'stepfun-ai/step-5-preview',
];

// Default chat model — used by general personas.
const String nvidiaModel = 'poolside/laguna-xs-2.1';

// Coding-specialist model — used by the Coder persona.
const String nvidiaCoderModel = 'nvidia/nemotron-3-ultra-550b-a55b';

// Vision models for image-input (multimodal) messages.
const String nvidiaVisionModel = 'thinkingmachines/inkling-2-small';
const String nvidiaVisionFallbackModel = 'minimaxai/minimax-m3.1-flash';

// Legacy provider aliases mapped to active backend models.
const String groqModel = 'minimaxai/minimax-m3.1-flash';
const String groqApiEndpoint = nvidiaApiEndpoint;
const String mistralModel = 'poolside/laguna-xs-2.1';
const String mistralCoderModel = nvidiaCoderModel;
const String mistralApiEndpoint = nvidiaApiEndpoint;
const String geminiModel = nvidiaVisionModel;
const String geminiApiEndpoint = nvidiaApiEndpoint;

// Image-generation model (Pollinations AI).
const String nvidiaImageModel = 'flux.2-klein-4b';

// ── Pollinations AI (Image Generation) ──────────────────────────────────────
const String pollinationsPublicEndpoint = 'https://image.pollinations.ai/prompt';
const String pollinationsApiEndpoint = 'https://gen.pollinations.ai/image';
const String pollinationsDefaultModel = 'flux';
const String pollinationsDefaultSize = '1024x1024';
const String pollinationsApiKey = '';

// ── Per-feature model registry ──────────────────────────────────────────────
const String nvidiaReasoningModel = nvidiaModel;
const String nvidiaMathModel = nvidiaModel;
const String nvidiaScienceModel = nvidiaModel;
const String nvidiaExplainModel = nvidiaModel;
const String nvidiaWritingModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaSummarizeModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaRewriteModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaTranslationModel = 'thinkingmachines/inkling-2-small';
const String nvidiaHumorModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaStyleModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaResearchModel = 'thinkingmachines/inkling-2-small';
const String nvidiaDeepResearchModel = nvidiaModel;
const String nvidiaFactCheckModel = 'thinkingmachines/inkling-2-small';
const String nvidiaFollowUpModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaMultiAgentModel = nvidiaModel;
const String nvidiaNewsModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaXPostsModel = 'minimaxai/minimax-m3.1-flash';
const String nvidiaPlannerModel = nvidiaModel;
const String nvidiaToolRouterModel = nvidiaModel;
const String nvidiaMemoryModel = nvidiaModel;
const String nvidiaDiagramModel = nvidiaVisionModel;
const String nvidiaVisualQAModel = nvidiaVisionModel;
const String nvidiaImageEditModel = nvidiaImageModel;
const String nvidiaImg2ImgModel = nvidiaImageModel;
// File-type models: every supported type maps to a real model.
// Video intentionally has NO model (unsupported by design).
const String nvidiaPdfModel = nvidiaSummarizeModel;
const String nvidiaDocModel = nvidiaWritingModel;
const String nvidiaHtmlModel = nvidiaCoderModel;
const String nvidiaJsModel = nvidiaCoderModel;
const String nvidiaCssModel = nvidiaCoderModel;
const String nvidiaZipModel = nvidiaResearchModel;
const String nvidiaPptModel = nvidiaSummarizeModel;
const String nvidiaExcelModel = nvidiaResearchModel;
const String nvidiaAudioFileModel = groqWhisperModel;
const String nvidiaContactModel = nvidiaModel;
// Video generation explicitly NOT included per request (no video models).
// ── Voice / audio engines (on-device, no remote key needed) ─────────────────
const String sttEngine = 'speech_to_text (on-device)';
const String ttsEngine = 'flutter_tts (on-device)';
const String groqWhisperEndpoint =
    'https://api.groq.com/openai/v1/audio/transcriptions';
const String groqWhisperModel = 'whisper-large-v3-turbo';
// ── Optional xAI hook for "Grok Bot" teammates (bring your own key) ──────────
const String xaiApiKey = '';
const String xaiEndpoint = 'https://api.x.ai/v1/chat/completions';
const String xaiModel = 'grok-4';

/// Feature -> model lookup used by services/UI and tests.
const Map<String, String> featureModels = {
  'chat': nvidiaModel,
  'followUpChat': nvidiaFollowUpModel,
  'reasoning': nvidiaReasoningModel,
  'math': nvidiaMathModel,
  'science': nvidiaScienceModel,
  'coding': nvidiaCoderModel,
  'explain': nvidiaExplainModel,
  'writing': nvidiaWritingModel,
  'summarize': nvidiaSummarizeModel,
  'rewrite': nvidiaRewriteModel,
  'translation': nvidiaTranslationModel,
  'humor': nvidiaHumorModel,
  'styles': nvidiaStyleModel,
  'customInstructions': nvidiaModel,
  'webSearch': groqModel,
  'xPosts': nvidiaXPostsModel,
  'deepResearch': nvidiaDeepResearchModel,
  'citations': nvidiaResearchModel,
  'news': nvidiaNewsModel,
  'factCheck': nvidiaFactCheckModel,
  'followUpResearch': nvidiaFollowUpModel,
  'multiAgent': nvidiaMultiAgentModel,
  'imageGen': nvidiaImageModel,
  'imageEdit': nvidiaImageEditModel,
  'bgObjectEdit': nvidiaImageEditModel,
  'img2img': nvidiaImg2ImgModel,
  'photoAnalysis': nvidiaVisionModel,
  'diagram': nvidiaDiagramModel,
  'visualQA': nvidiaVisualQAModel,
  'stt': sttEngine,
  'tts': ttsEngine,
  'audioTranscription': groqWhisperModel,
  'voiceChat': nvidiaModel,
  'handsFree': sttEngine,
  'pdfAnalysis': nvidiaSummarizeModel,
  'docSummarize': nvidiaSummarizeModel,
  'spreadsheet': nvidiaResearchModel,
  'codeFile': nvidiaCoderModel,
  'longDocQA': nvidiaDeepResearchModel,
  'canvas': nvidiaWritingModel,
  'fileGen': nvidiaWritingModel,
  'memory': nvidiaMemoryModel,
  'planner': nvidiaPlannerModel,
  'tools': nvidiaToolRouterModel,
  'pdfFile': nvidiaPdfModel,
  'docFile': nvidiaDocModel,
  'htmlFile': nvidiaHtmlModel,
  'jsFile': nvidiaJsModel,
  'cssFile': nvidiaCssModel,
  'zipFile': nvidiaZipModel,
  'pptFile': nvidiaPptModel,
  'excelFile': nvidiaExcelModel,
  'audioFile': nvidiaAudioFileModel,
  'imageFile': nvidiaVisionModel,
  'contacts': nvidiaContactModel,
  'projects': nvidiaMemoryModel,
};

// ── Web Search Providers ────────────────────────────────────────────────────
const String tavilyEndpoint = 'https://api.tavily.com/search';

// Default SearXNG instance (user can override in Settings).
const String defaultSearxngInstance = 'https://searx.be';
