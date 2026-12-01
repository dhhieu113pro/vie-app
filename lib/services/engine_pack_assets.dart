class EngineAsset {
  const EngineAsset(this.url, this.path, this.bytes);

  final String url;
  final String path;
  final int bytes;

  bool get isVoice =>
      path.startsWith('voices/') ||
      path.startsWith('kokoro/voices/') ||
      path.startsWith('supertonic/voice_styles/');
}

// Exact file sizes from the pinned upstream trees. Install each engine's
// readiness marker last so a partial download cannot register as installed.
const _kokoroBase =
    'https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/'
    'resolve/1939ad2a8e416c0acfeecc08a694d14ef25f2231';
const _supertonicBase =
    'https://huggingface.co/supertone-oss-archive/supertonic-3/'
    'resolve/aafc6e32416a594460b32413efc49d7fe4ce6d46';
const _turboBase =
    'https://huggingface.co/dhhieu114/vieneu-v3-turbo-enhanced/'
    'resolve/72c9a645ef18513ec5996f34ec0b3e03849da3e8';
const _mossBase =
    'https://huggingface.co/OpenMOSS-Team/MOSS-Audio-Tokenizer-Nano-ONNX/'
    'resolve/ceff0d0749bfb3fa2d61149794ec6feef0d1e1ae';
const _voicesBase =
    'https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo/'
    'resolve/61b85e3d937fbbacb387714180e8182823512523';

final kokoroAssets = <EngineAsset>[
  for (final (path, bytes) in const [
    ('voices/af_alloy.bin', 522240),
    ('voices/af_aoede.bin', 522240),
    ('voices/af_bella.bin', 522240),
    ('voices/af_heart.bin', 522240),
    ('voices/af_jessica.bin', 522240),
    ('voices/af_kore.bin', 522240),
    ('voices/af_nicole.bin', 522240),
    ('voices/af_nova.bin', 522240),
    ('voices/af_river.bin', 522240),
    ('voices/af_sarah.bin', 522240),
    ('voices/af_sky.bin', 522240),
    ('voices/am_adam.bin', 522240),
    ('voices/am_echo.bin', 522240),
    ('voices/am_eric.bin', 522240),
    ('voices/am_fenrir.bin', 522240),
    ('voices/am_liam.bin', 522240),
    ('voices/am_michael.bin', 522240),
    ('voices/am_onyx.bin', 522240),
    ('voices/am_puck.bin', 522240),
    ('voices/am_santa.bin', 522240),
    ('voices/bf_alice.bin', 522240),
    ('voices/bf_emma.bin', 522240),
    ('voices/bf_isabella.bin', 522240),
    ('voices/bf_lily.bin', 522240),
    ('voices/bm_daniel.bin', 522240),
    ('voices/bm_fable.bin', 522240),
    ('voices/bm_george.bin', 522240),
    ('voices/bm_lewis.bin', 522240),
    ('onnx/model.onnx', 325532232),
  ])
    EngineAsset('$_kokoroBase/$path', 'kokoro/$path', bytes),
];

final supertonicAssets = <EngineAsset>[
  for (final (path, bytes) in const [
    ('onnx/duration_predictor.onnx', 3700147),
    ('onnx/text_encoder.onnx', 36416150),
    ('onnx/unicode_indexer.json', 277676),
    ('onnx/vector_estimator.onnx', 256534781),
    ('onnx/vocoder.onnx', 101424195),
    ('voice_styles/F1.json', 292046),
    ('voice_styles/F2.json', 292423),
    ('voice_styles/F3.json', 290794),
    ('voice_styles/F4.json', 291808),
    ('voice_styles/F5.json', 291479),
    ('voice_styles/M1.json', 291748),
    ('voice_styles/M2.json', 292055),
    ('voice_styles/M3.json', 290198),
    ('voice_styles/M4.json', 291522),
    ('voice_styles/M5.json', 291469),
    ('onnx/tts.json', 8253),
  ])
    EngineAsset('$_supertonicBase/$path', 'supertonic/$path', bytes),
];

final vieneuAssets = <EngineAsset>[
  const EngineAsset(
    'https://raw.githubusercontent.com/pnnbao97/sea-g2p/e825173/python/sea_g2p/sea_g2p.bin',
    'sea_g2p.bin',
    62829820,
  ),
  for (final (path, bytes) in const [
    ('moss_audio_tokenizer_decode_full.onnx', 681902),
    ('moss_audio_tokenizer_decode_shared.data', 44198912),
    ('moss_audio_tokenizer_decode_step.onnx', 351400),
    ('moss_audio_tokenizer_encode.data', 44507136),
    ('moss_audio_tokenizer_encode.onnx', 815775),
  ])
    EngineAsset('$_mossBase/$path', 'moss_onnx/$path', bytes),
  for (final (path, bytes) in const [
    ('gguf/voices/adam/ref_codes.txt', 2426),
    ('gguf/voices/adam/speaker.emb.txt', 2232),
    ('gguf/voices/adam_bua/ref_codes.txt', 5811),
    ('gguf/voices/adam_bua/speaker.emb.txt', 2214),
    ('gguf/voices/anh_khoi/ref_codes.txt', 3373),
    ('gguf/voices/anh_khoi/speaker.emb.txt', 2211),
    ('gguf/voices/doan_trang/ref_codes.txt', 3647),
    ('gguf/voices/doan_trang/speaker.emb.txt', 2209),
    ('gguf/voices/duc_tri/ref_codes.txt', 4864),
    ('gguf/voices/duc_tri/speaker.emb.txt', 2204),
    ('gguf/voices/kim_thanh/ref_codes.txt', 4587),
    ('gguf/voices/kim_thanh/speaker.emb.txt', 2209),
    ('gguf/voices/mai_anh/ref_codes.txt', 4635),
    ('gguf/voices/mai_anh/speaker.emb.txt', 2212),
    ('gguf/voices/manh_dung/ref_codes.txt', 3635),
    ('gguf/voices/manh_dung/speaker.emb.txt', 2216),
    ('gguf/voices/minh_duc/ref_codes.txt', 3191),
    ('gguf/voices/minh_duc/speaker.emb.txt', 2214),
    ('gguf/voices/minh_quan_pro/ref_codes.txt', 4348),
    ('gguf/voices/minh_quan_pro/speaker.emb.txt', 2206),
    ('gguf/voices/minh_triet/ref_codes.txt', 3559),
    ('gguf/voices/minh_triet/speaker.emb.txt', 2209),
    ('gguf/voices/my_duyen/ref_codes.txt', 4729),
    ('gguf/voices/my_duyen/speaker.emb.txt', 2215),
    ('gguf/voices/ngoc_huyen/ref_codes.txt', 4019),
    ('gguf/voices/ngoc_huyen/speaker.emb.txt', 2218),
    ('gguf/voices/ngoc_linh/ref_codes.txt', 3705),
    ('gguf/voices/ngoc_linh/speaker.emb.txt', 2207),
    ('gguf/voices/ngoc_tran/ref_codes.txt', 2869),
    ('gguf/voices/ngoc_tran/speaker.emb.txt', 2204),
    ('gguf/voices/pham_tuyen/ref_codes.txt', 3957),
    ('gguf/voices/pham_tuyen/speaker.emb.txt', 2215),
    ('gguf/voices/quang_son/ref_codes.txt', 2738),
    ('gguf/voices/quang_son/speaker.emb.txt', 2217),
    ('gguf/voices/quynh_anh/ref_codes.txt', 4460),
    ('gguf/voices/quynh_anh/speaker.emb.txt', 2211),
    ('gguf/voices/thai_son/ref_codes.txt', 3117),
    ('gguf/voices/thai_son/speaker.emb.txt', 2209),
    ('gguf/voices/thanh_binh/ref_codes.txt', 2655),
    ('gguf/voices/thanh_binh/speaker.emb.txt', 2226),
    ('gguf/voices/thien_tam_duc/ref_codes.txt', 6224),
    ('gguf/voices/thien_tam_duc/speaker.emb.txt', 2215),
    ('gguf/voices/thuc_doan/ref_codes.txt', 2499),
    ('gguf/voices/thuc_doan/speaker.emb.txt', 2205),
    ('gguf/voices/thuy_dung/ref_codes.txt', 3460),
    ('gguf/voices/thuy_dung/speaker.emb.txt', 2206),
    ('gguf/voices/truc_ly/ref_codes.txt', 3737),
    ('gguf/voices/truc_ly/speaker.emb.txt', 2211),
    ('gguf/voices/xuan_vinh/ref_codes.txt', 763),
    ('gguf/voices/xuan_vinh/speaker.emb.txt', 2221),
  ])
    EngineAsset('$_voicesBase/$path', path.substring('gguf/'.length), bytes),
  for (final (path, bytes) in const [
    ('denoiser.onnx', 42661414),
    ('onnx_update/tokenizer.json', 22320),
    ('onnx_update/vieneu_acoustic_cached.onnx', 7207223),
    ('onnx_update/vieneu_backbone_shared.data', 415319040),
    ('onnx_update/vieneu_decode_step.onnx', 306134),
    ('onnx_update/vieneu_prefill.onnx', 324499),
    ('onnx_update/vieneu_v3_heads.npz', 52219622),
    ('speaker_encoder.onnx', 28303423),
    ('onnx_update/config.json', 2152),
  ])
    EngineAsset(
      '$_turboBase/$path',
      'vieneu_turbo/${path.split('/').last}',
      bytes,
    ),
];
