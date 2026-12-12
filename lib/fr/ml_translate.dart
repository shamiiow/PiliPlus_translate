// Traduction à la volée (sur l'appareil) des contenus chinois via Google ML Kit.
// Anglais par défaut, français en option.
import 'dart:async';
import 'dart:collection';
import 'dart:io' show Platform;

import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

abstract final class MlTranslate {
  static const String keyEnabled = 'mlTranslateEnabled';
  static const String keyFrench = 'mlTranslateFrench';

  static final RegExp _han = RegExp(r'[\u4e00-\u9fff]');
  static final LinkedHashMap<String, String> _cache =
      LinkedHashMap<String, String>();
  static final Map<String, Future<String?>> _pending = {};

  static OnDeviceTranslator? _translator;
  static bool? _translatorFrench;
  static Future<bool>? _ready;
  static DateTime? _lastFail;

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  static bool get enabled =>
      supported &&
      (GStorage.setting.get(keyEnabled, defaultValue: true) as bool? ?? true);

  static bool get french =>
      GStorage.setting.get(keyFrench, defaultValue: false) as bool? ?? false;

  static String get buttonLabel => french ? 'Traduire' : 'Translate';

  static String _key(String text) => '${french ? 'fr' : 'en'}|$text';

  static bool needs(String? text) =>
      text != null && text.isNotEmpty && _han.hasMatch(text);

  static String? cached(String text) => _cache[_key(text)];

  /// À appeler quand la langue cible change.
  static void reset() {
    _cache.clear();
    _pending.clear();
    _lastFail = null;
  }

  static Future<bool> _ensure() {
    final fr = french;
    if (_translator != null && _translatorFrench == fr) {
      return Future.value(true);
    }
    if (_ready != null && _translatorFrench == fr) return _ready!;
    if (_lastFail != null &&
        DateTime.now().difference(_lastFail!) < const Duration(seconds: 60)) {
      return Future.value(false);
    }
    _translatorFrench = fr;
    return _ready = _init(fr);
  }

  static Future<bool> _init(bool fr) async {
    try {
      final target = fr ? TranslateLanguage.french : TranslateLanguage.english;
      final manager = OnDeviceTranslatorModelManager();
      for (final lang in [TranslateLanguage.chinese, target]) {
        if (!await manager.isModelDownloaded(lang.bcpCode)) {
          await manager.downloadModel(lang.bcpCode, isWifiRequired: false);
        }
      }
      final old = _translator;
      _translator = OnDeviceTranslator(
        sourceLanguage: TranslateLanguage.chinese,
        targetLanguage: target,
      );
      unawaited(old?.close());
      _lastFail = null;
      return true;
    } catch (e) {
      debugPrint('MlTranslate init error: $e');
      _ready = null;
      _translatorFrench = null;
      _lastFail = DateTime.now();
      return false;
    }
  }

  static Future<String?> translate(String text) {
    if (!enabled || !needs(text)) return Future.value(null);
    final key = _key(text);
    final hit = _cache[key];
    if (hit != null) return Future.value(hit);
    return _pending[key] ??= _run(text, key);
  }

  static Future<String?> _run(String text, String key) async {
    try {
      if (!await _ensure()) return null;
      final result = await _translator!.translateText(text);
      if (_key(text) != key) return null; // langue changée entre-temps
      _cache[key] = result;
      if (_cache.length > 3000) _cache.remove(_cache.keys.first);
      return result;
    } catch (e) {
      debugPrint('MlTranslate error: $e');
      return null;
    } finally {
      _pending.remove(key);
    }
  }
}

/// Affiche le texte original, puis le remplace par sa traduction dès qu'elle est prête.
class MlTranslatedText extends StatefulWidget {
  const MlTranslatedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<MlTranslatedText> createState() => _MlTranslatedTextState();
}

class _MlTranslatedTextState extends State<MlTranslatedText> {
  String? _translated;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MlTranslatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _translated = null;
      _load();
    }
  }

  void _load() {
    if (!MlTranslate.enabled || !MlTranslate.needs(widget.text)) return;
    final text = widget.text;
    final hit = MlTranslate.cached(text);
    if (hit != null) {
      _translated = hit;
      return;
    }
    MlTranslate.translate(text).then((value) {
      if (value != null && mounted && widget.text == text) {
        setState(() => _translated = value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _translated ?? widget.text,
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }
}

/// Ligne de traduction affichée sous un texte original.
/// [auto] = traduit tout de suite ; sinon affiche un petit bouton « Traduire ».
class MlTranslationLine extends StatefulWidget {
  const MlTranslationLine(
    this.text, {
    super.key,
    this.auto = true,
    this.fontSize = 14,
  });

  final String? text;
  final bool auto;
  final double fontSize;

  @override
  State<MlTranslationLine> createState() => _MlTranslationLineState();
}

class _MlTranslationLineState extends State<MlTranslationLine> {
  String? _translated;
  bool _loading = false;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(MlTranslationLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _translated = null;
      _loading = false;
      _requested = false;
      _init();
    }
  }

  void _init() {
    final text = widget.text;
    if (text == null || !MlTranslate.enabled || !MlTranslate.needs(text)) {
      return;
    }
    final hit = MlTranslate.cached(text);
    if (hit != null) {
      _translated = hit;
      _requested = true;
    } else if (widget.auto) {
      _start();
    }
  }

  void _start() {
    final text = widget.text;
    if (text == null) return;
    _requested = true;
    _loading = true;
    MlTranslate.translate(text).then((value) {
      if (!mounted || widget.text != text) return;
      setState(() {
        _loading = false;
        _translated = value;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    if (text == null || !MlTranslate.enabled || !MlTranslate.needs(text)) {
      return const SizedBox.shrink();
    }
    final colorScheme = Theme.of(context).colorScheme;
    if (_translated != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          _translated!,
          style: TextStyle(
            fontSize: widget.fontSize,
            height: 1.5,
            color: colorScheme.outline,
          ),
        ),
      );
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_requested) return const SizedBox.shrink(); // échec : on n'insiste pas
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(_start),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: Text(
          MlTranslate.buttonLabel,
          style: TextStyle(fontSize: 13, color: colorScheme.primary),
        ),
      ),
    );
  }
}
