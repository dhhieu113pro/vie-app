enum VoiceGender {
  female,
  male;

  static VoiceGender? fromApi(Object? value) => switch (value) {
    'female' => female,
    'male' => male,
    _ => null,
  };
}

const vieneuVoiceGenders = {
  'adam': VoiceGender.male,
  'adam_bua': VoiceGender.male,
  'anh_khoi': VoiceGender.male,
  'doan_trang': VoiceGender.female,
  'duc_tri': VoiceGender.male,
  'kim_thanh': VoiceGender.female,
  'mai_anh': VoiceGender.female,
  'manh_dung': VoiceGender.male,
  'minh_duc': VoiceGender.male,
  'minh_quan_pro': VoiceGender.male,
  'minh_triet': VoiceGender.male,
  'my_duyen': VoiceGender.female,
  'ngoc_huyen': VoiceGender.female,
  'ngoc_linh': VoiceGender.female,
  'ngoc_tran': VoiceGender.female,
  'pham_tuyen': VoiceGender.male,
  'quang_son': VoiceGender.male,
  'quynh_anh': VoiceGender.female,
  'thai_son': VoiceGender.male,
  'thanh_binh': VoiceGender.male,
  'thien_tam_duc': VoiceGender.male,
  'thuc_doan': VoiceGender.female,
  'thuy_dung': VoiceGender.female,
  'truc_ly': VoiceGender.female,
  'xuan_vinh': VoiceGender.male,
};

const kokoroVoiceNames = {
  'af_alloy': 'Aly',
  'af_aoede': 'Aoi',
  'af_bella': 'Bella',
  'af_heart': 'Hana',
  'af_jessica': 'Jessie',
  'af_kore': 'Kora',
  'af_nicole': 'Nicole',
  'af_nova': 'Nova',
  'af_river': 'River',
  'af_sarah': 'Sarah',
  'af_sky': 'Sky',
  'am_adam': 'Adam',
  'am_echo': 'Ethan',
  'am_eric': 'Eric',
  'am_fenrir': 'Finn',
  'am_liam': 'Liam',
  'am_michael': 'Michael',
  'am_onyx': 'Owen',
  'am_puck': 'Percy',
  'am_santa': 'Santino',
  'bf_alice': 'Alice',
  'bf_emma': 'Emma',
  'bf_isabella': 'Isabella',
  'bf_lily': 'Lily',
  'bm_daniel': 'Daniel',
  'bm_fable': 'Felix',
  'bm_george': 'George',
  'bm_lewis': 'Lewis',
};

const kokoroVoiceGenders = {
  'af_alloy': VoiceGender.female,
  'af_aoede': VoiceGender.female,
  'af_bella': VoiceGender.female,
  'af_heart': VoiceGender.female,
  'af_jessica': VoiceGender.female,
  'af_kore': VoiceGender.female,
  'af_nicole': VoiceGender.female,
  'af_nova': VoiceGender.female,
  'af_river': VoiceGender.female,
  'af_sarah': VoiceGender.female,
  'af_sky': VoiceGender.female,
  'bf_alice': VoiceGender.female,
  'bf_emma': VoiceGender.female,
  'bf_isabella': VoiceGender.female,
  'bf_lily': VoiceGender.female,
  'am_adam': VoiceGender.male,
  'am_echo': VoiceGender.male,
  'am_eric': VoiceGender.male,
  'am_fenrir': VoiceGender.male,
  'am_liam': VoiceGender.male,
  'am_michael': VoiceGender.male,
  'am_onyx': VoiceGender.male,
  'am_puck': VoiceGender.male,
  'am_santa': VoiceGender.male,
  'bm_daniel': VoiceGender.male,
  'bm_fable': VoiceGender.male,
  'bm_george': VoiceGender.male,
  'bm_lewis': VoiceGender.male,
};

const supertonicVoiceNames = {
  'F1': 'Maya',
  'F2': 'Clara',
  'F3': 'Luna',
  'F4': 'Sofia',
  'F5': 'Ivy',
  'M1': 'Noah',
  'M2': 'Leo',
  'M3': 'Milo',
  'M4': 'Elias',
  'M5': 'Kai',
};

typedef VoicePortrait = ({String asset, String file});

VoicePortrait? voicePortrait(String? modelId, String id) => switch (modelId) {
  'kokoro' when kokoroVoiceNames.containsKey(id) => (
    asset: 'assets/voices/kokoro/$id.webp',
    file: 'kokoro/voices/$id/avatar.webp',
  ),
  'vieneu-turbo' || 'vieneu-nano' when vieneuVoiceGenders.containsKey(id) => (
    asset: 'assets/voices/vieneu/$id.webp',
    file: 'voices/$id/avatar.webp',
  ),
  'supertonic-3' when supertonicVoiceNames.containsKey(id) => (
    asset: 'assets/voices/supertonic/$id.webp',
    file: 'supertonic/voice_styles/avatars/$id.webp',
  ),
  _ => null,
};

Set<String> voicePortraitFiles(String modelId) => switch (modelId) {
  'kokoro' => {
    for (final id in kokoroVoiceNames.keys) voicePortrait(modelId, id)!.file,
  },
  'vieneu-turbo' => {
    for (final id in vieneuVoiceGenders.keys) voicePortrait(modelId, id)!.file,
  },
  'supertonic-3' => {
    for (final id in supertonicVoiceNames.keys)
      voicePortrait(modelId, id)!.file,
  },
  _ => const {},
};

String voicePreviewText(String id, String name, {required String language}) {
  const english = [
    'A bright blue kite floated above the rooftops.',
    'The bakery smelled like warm bread this morning.',
    'A little rain made the garden sparkle.',
    'The train rolled quietly past the fields.',
  ];
  const vietnamese = [
    'Một cánh diều xanh bay qua những mái nhà.',
    'Sáng nay, tiệm bánh thơm mùi bánh mì mới nướng.',
    'Cơn mưa nhẹ làm khu vườn lấp lánh.',
    'Đoàn tàu lặng lẽ chạy qua cánh đồng.',
  ];
  final isVietnamese = language == 'vi';
  final sentences = isVietnamese ? vietnamese : english;
  // Keep the text stable across launches so the saved WAV can be reused.
  final index =
      id.codeUnits.fold(0, (sum, unit) => sum + unit) % sentences.length;
  final intro = isVietnamese
      ? 'Xin chào! Mình là $name.'
      : "Hi, hello! I'm $name.";
  return '$intro ${sentences[index]}';
}
