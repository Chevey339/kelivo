import 'dart:convert';

/// Extracts just the display fields from streaming delegate arguments. A long
/// brief is skipped once as it arrives and is never joined for a UI update.
class SubagentTitlePreview {
  final _fields = <String, String>{};
  final _text = StringBuffer();
  int _depth = 0, _index = -1;
  bool _tasks = false, _quoted = false, _escaped = false, _readingValue = false;
  String? _key, _field;

  Map<String, dynamic> get arguments => Map.of(_fields);

  void add(String delta) {
    for (final c in delta.codeUnits) {
      if (_quoted) {
        if (c == 34 && !_escaped) {
          _quoted = false;
          if (!_readingValue) {
            _key = _decode();
          } else {
            _publish();
            _readingValue = false;
            _key = null;
          }
          _field = null;
          continue;
        }
        if ((!_readingValue || _field != null) && _text.length < 512) {
          _text.writeCharCode(c);
        }
        _escaped = c == 92 && !_escaped;
        continue;
      }
      switch (c) {
        case 34:
          _quoted = true;
          _escaped = false;
          _text.clear();
          _field =
              _readingValue &&
                  _tasks &&
                  _depth == 3 &&
                  _index >= 0 &&
                  _index < 8 &&
                  (_key == 'agent' || _key == 'title' || _key == 'model')
              ? '$_key$_index'
              : null;
        case 58:
          _readingValue = true;
        case 91:
          if (_depth == 1 && _key == 'tasks') _tasks = true;
          _depth++;
          _readingValue = false;
        case 123:
          if (_tasks && _depth == 2) _index++;
          _depth++;
          _readingValue = false;
        case 93 || 125:
          _depth--;
          if (_depth <= 1) _tasks = false;
          _readingValue = false;
        case 44:
          _readingValue = false;
          _key = null;
      }
    }
    if (_quoted && _field != null) _publish();
  }

  String? _decode() {
    try {
      return jsonDecode('"${_text.toString()}"') as String;
    } on FormatException {
      return null;
    }
  }

  void _publish() {
    if (_field case final key?) {
      if (_decode() case final value?) _fields[key] = value;
    }
  }
}
