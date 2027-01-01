import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// خدمة الإملاء الصوتي باللهجة المصرية (ar-EG) عبر Web Speech API بدون أي مكتبات خارجية
class VoiceDictationService {
  static JSObject? _activeRecognition;

  static JSFunction? _getCtor() {
    final g = globalContext;
    final sr = g.getProperty('SpeechRecognition'.toJS);
    if (sr != null && sr.isA<JSFunction>()) return sr as JSFunction;
    final wsr = g.getProperty('webkitSpeechRecognition'.toJS);
    if (wsr != null && wsr.isA<JSFunction>()) return wsr as JSFunction;
    return null;
  }

  static bool get isSupported => _getCtor() != null;

  static void startListening({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String error) onError,
    required void Function() onDone,
  }) {
    stopListening();
    final ctor = _getCtor();
    if (ctor == null) {
      onError('متصفحك الحالي لا يدعم الإملاء الصوتي المباشر — جرّب Chrome أو Edge أو ميكروفون لوحة المفاتيح.');
      onDone();
      return;
    }

    try {
      final rec = ctor.callAsConstructor<JSObject>();
      rec.setProperty('lang'.toJS, 'ar-EG'.toJS);
      rec.setProperty('interimResults'.toJS, true.toJS);
      rec.setProperty('continuous'.toJS, false.toJS);
      rec.setProperty('maxAlternatives'.toJS, 1.toJS);

      rec.setProperty(
        'onresult'.toJS,
        ((JSObject event) {
          try {
            final results = event.getProperty('results'.toJS);
            if (results == null || !results.isA<JSObject>()) return;
            final resObj = results as JSObject;
            final lenVal = resObj.getProperty('length'.toJS);
            final len = lenVal != null && lenVal.isA<JSNumber>() ? (lenVal as JSNumber).toDartInt : 0;
            final buf = StringBuffer();
            bool anyFinal = false;
            for (int i = 0; i < len; i++) {
              final item = resObj.getProperty(i.toJS);
              if (item == null || !item.isA<JSObject>()) continue;
              final itemObj = item as JSObject;
              final isFin = itemObj.getProperty('isFinal'.toJS);
              if (isFin != null && isFin.isA<JSBoolean>() && (isFin as JSBoolean).toDart) {
                anyFinal = true;
              }
              final alt0 = itemObj.getProperty(0.toJS);
              if (alt0 != null && alt0.isA<JSObject>()) {
                final tr = (alt0 as JSObject).getProperty('transcript'.toJS);
                if (tr != null && tr.isA<JSString>()) {
                  if (buf.isNotEmpty) buf.write(' ');
                  buf.write((tr as JSString).toDart);
                }
              }
            }
            final transcript = buf.toString().trim();
            if (transcript.isNotEmpty) {
              onResult(transcript, anyFinal);
            }
          } catch (_) {}
        }).toJS,
      );

      rec.setProperty(
        'onerror'.toJS,
        ((JSObject event) {
          String msg = 'تعذر التقاط الصوت — تأكد من السماح للمتصفح باستخدام الميكروفون.';
          try {
            final err = event.getProperty('error'.toJS);
            final code = err != null && err.isA<JSString>() ? (err as JSString).toDart : '';
            if (code == 'not-allowed' || code == 'service-not-allowed') {
              msg = 'يرجى السماح بصلاحية الميكروفون في المتصفح ثم المحاولة مرة أخرى.';
            } else if (code == 'no-speech') {
              msg = 'لم يتم سماع صوت — اضغط الميكروفون وتكلم بوضوح.';
            }
          } catch (_) {}
          onError(msg);
        }).toJS,
      );

      rec.setProperty(
        'onend'.toJS,
        (() {
          _activeRecognition = null;
          onDone();
        }).toJS,
      );

      _activeRecognition = rec;
      rec.callMethod('start'.toJS);
    } catch (e) {
      _activeRecognition = null;
      onError('تعذر تشغيل الميكروفون: $e');
      onDone();
    }
  }

  static void stopListening() {
    if (_activeRecognition != null) {
      try {
        _activeRecognition!.callMethod('stop'.toJS);
      } catch (_) {}
      _activeRecognition = null;
    }
  }
}
