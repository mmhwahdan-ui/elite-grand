class VoiceDictationService {
  static bool get isSupported => false;

  static void startListening({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String error) onError,
    required void Function() onDone,
  }) {
    onError('الإملاء الصوتي متاح على متصفح الويب (Chrome / Edge / Safari).');
    onDone();
  }

  static void stopListening() {}
}
