import '../lexer/lexer.dart';
import '../lexer/token.dart';
import 'builtins.dart' show builtinMacros;
import 'expander.dart';

/// The meaning of a macro.
sealed class MacroDefinition {
  const MacroDefinition();
}

/// A macro whose expansion is a list of tokens with `#1`…`#9` parameters.
final class TokenMacro extends MacroDefinition {
  /// Creates a macro from [body] tokens.
  TokenMacro(
    List<Token> body, {
    this.numArgs = 0,
    this.optionalDefault,
    this.delimiters,
  }) : _body = body,
       _source = null;

  /// Creates a macro whose body is lexed from [source] on first use.
  /// [numArgs] defaults to the highest `#n` in [source].
  TokenMacro.parse(
    String source, {
    int? numArgs,
    this.optionalDefault,
    this.delimiters,
  }) : _source = source,
       _body = null,
       numArgs = numArgs ?? highestParameter(source);

  final String? _source;
  List<Token>? _body;

  /// Number of arguments, including an optional first one.
  final int numArgs;

  /// When non-null, the first argument is optional (`[…]`) and defaults to
  /// these tokens.
  final List<Token>? optionalDefault;

  /// For `\def` with delimited parameters: `delimiters[0]` must follow the
  /// macro name, `delimiters[i]` ends argument `i`. Null for undelimited.
  final List<List<Token>>? delimiters;

  /// The body tokens.
  List<Token> get body => _body ??= Lexer(_source!).tokenize();

  /// The highest `#n` used in [source], 0 when none.
  static int highestParameter(String source) {
    var highest = 0;
    for (final m in RegExp(r'#([1-9])').allMatches(source)) {
      final n = int.parse(m[1]!);
      if (n > highest) highest = n;
    }
    return highest;
  }
}

/// A macro implemented in Dart. It may read further tokens through the
/// [MacroExpander] and returns the tokens to expand to (possibly none).
final class FunctionMacro extends MacroDefinition {
  /// Creates a function macro.
  const FunctionMacro(this.expand);

  /// Performs the expansion. [call] is the macro's own token.
  final List<Token> Function(MacroExpander expander, Token call) expand;
}

/// A control sequence made equal to a non-macro token with `\let`, e.g.
/// `\let\foo\frac`. Expanding it yields [token], marked unexpandable.
final class LetMacro extends MacroDefinition {
  /// Creates an alias for [token].
  const LetMacro(this.token);

  /// The token this name now means.
  final Token token;
}

/// Macro maps the package builds once and never changes (extension and
/// fallback tables), which a [MacroTable] may merge into one lookup.
final Map<Map<String, MacroDefinition>, bool> _fixedMacroMaps = Map.identity();

/// Marks [map] as never changing again (see [MacroTable]); returns it.
Map<String, MacroDefinition> fixedMacros(Map<String, MacroDefinition> map) {
  _fixedMacroMaps[map] = true;
  return map;
}

/// Macro definitions with TeX group scoping.
///
/// Local definitions are undone at the end of the group that made them;
/// global ones (`\gdef`, `\global`) survive. Reuse one table across several
/// parses to share definitions between formulas.
final class MacroTable {
  /// Creates a table. [builtins] are consulted when no definition is set.
  MacroTable([Map<String, MacroDefinition>? builtins])
    : _builtins = builtins ?? const {};

  final Map<String, MacroDefinition> _builtins;

  /// Macros of the enabled extensions, consulted after definitions and
  /// before [_builtins]. Set by the parser from its options.
  Map<String, MacroDefinition> get extensions => _extensions;
  set extensions(Map<String, MacroDefinition> value) {
    _extensions = value;
    _forget();
  }

  Map<String, MacroDefinition> _extensions = const {};

  /// Common package commands (`\abs`, `\sgn`, `\sfrac`…), consulted last.
  /// They give a meaning to a name nothing else defines, but do not count
  /// as defined: `\newcommand{\abs}` defines it without a warning, as in a
  /// document that does not load the package. Set by the parser.
  Map<String, MacroDefinition> get fallbacks => _fallbacks;
  set fallbacks(Map<String, MacroDefinition> value) {
    _fallbacks = value;
    _forget();
  }

  Map<String, MacroDefinition> _fallbacks = const {};

  final Map<String, MacroDefinition?> _current = {};

  /// Per group, what to restore at its end: macro meanings by name, and
  /// [state] values under their key prefixed with [_stateMark].
  final List<Map<String, Object?>> _undo = [];

  /// TeX state other than macro meanings (registers, counters, which names
  /// are registers…), scoped by group like definitions. Keys are private
  /// to the code that sets them.
  final Map<String, Object> _state = {};

  static const _stateMark = '\u0000';
  static const Object _absent = _Absent();

  /// [extensions], [_builtins] and [fallbacks] as one map, in that order
  /// of precedence; null until first needed or when they cannot be merged.
  Map<String, MacroDefinition>? _base;
  bool _baseChecked = false;

  /// The last name looked up and its meaning: the parser asks about the
  /// same token several times before it consumes it.
  String? _lastName;
  MacroDefinition? _lastMeaning;

  void _forget() {
    _base = null;
    _baseChecked = false;
    _lastName = null;
  }

  /// Merged lookup tables, by the identity of the maps merged. Only the
  /// package's own tables are merged: they never change after creation
  /// (a caller's map could).
  static final Map<
    (
      Map<String, MacroDefinition>,
      Map<String, MacroDefinition>,
      Map<String, MacroDefinition>,
    ),
    Map<String, MacroDefinition>
  >
  _merged = {};

  Map<String, MacroDefinition>? _mergedBase() {
    if (_baseChecked) return _base;
    _baseChecked = true;
    if (!identical(_builtins, builtinMacros) ||
        !(_extensions.isEmpty || _fixedMacroMaps.containsKey(_extensions)) ||
        !(_fallbacks.isEmpty || _fixedMacroMaps.containsKey(_fallbacks))) {
      return null;
    }
    final key = (_extensions, _builtins, _fallbacks);
    var merged = _merged[key];
    if (merged == null) {
      // Bounded: a handful of extension sets are ever in use.
      if (_merged.length >= 16) _merged.clear();
      merged = _merged[key] = {..._fallbacks, ..._builtins, ..._extensions};
    }
    return _base = merged;
  }

  MacroDefinition? _inherited(String name) {
    final base = _mergedBase();
    if (base != null) return base[name];
    return _extensions[name] ?? _builtins[name] ?? _fallbacks[name];
  }

  /// The current meaning of [name], or null.
  MacroDefinition? operator [](String name) {
    if (identical(name, _lastName)) return _lastMeaning;
    final meaning = _current.isNotEmpty && _current.containsKey(name)
        ? _current[name]
        : _inherited(name);
    _lastName = name;
    _lastMeaning = meaning;
    return meaning;
  }

  /// Whether [name] currently has a meaning.
  bool has(String name) => this[name] != null;

  /// Whether [name] has a meaning other than a fallback's.
  bool hasOwn(String name) => _current.containsKey(name)
      ? _current[name] != null
      : _extensions[name] != null || _builtins[name] != null;

  /// Names currently given a meaning by definitions (not builtins).
  Iterable<String> get definedNames =>
      _current.entries.where((e) => e.value != null).map((e) => e.key);

  /// Whether [name] was defined by the user (not a builtin).
  bool hasUserDefinition(String name) => _current[name] != null;

  /// Sets [name] to [definition] (null undefines it).
  void set(String name, MacroDefinition? definition, {bool global = false}) {
    if (global) {
      for (final frame in _undo) {
        if (frame.containsKey(name)) frame[name] = definition;
      }
    } else if (_undo.isNotEmpty && !_undo.last.containsKey(name)) {
      _undo.last[name] = _current.containsKey(name)
          ? _current[name]
          : _inherited(name);
    }
    _current[name] = definition;
    _lastName = null;
  }

  /// The value of state [key] (a register, a counter…), or null when it was
  /// never set.
  Object? state(String key) => _state[key];

  /// Sets state [key] to [value] (null removes it), until the end of the
  /// current group unless [global].
  void setState(String key, Object? value, {bool global = false}) {
    final mark = '$_stateMark$key';
    if (global) {
      for (final frame in _undo) {
        if (frame.containsKey(mark)) frame[mark] = value ?? _absent;
      }
    } else if (_undo.isNotEmpty && !_undo.last.containsKey(mark)) {
      _undo.last[mark] = _state[key] ?? _absent;
    }
    if (value == null) {
      _state.remove(key);
    } else {
      _state[key] = value;
    }
  }

  /// Whether any state was ever set: lets callers skip state lookups on
  /// formulas that use none.
  bool get hasState => _state.isNotEmpty;

  /// Opens a group.
  void beginGroup() => _undo.add({});

  /// Closes the innermost group, undoing its local definitions.
  void endGroup() {
    if (_undo.isEmpty) return;
    final frame = _undo.removeLast();
    if (frame.isEmpty) return;
    frame.forEach((name, previous) {
      if (name.startsWith(_stateMark)) {
        final key = name.substring(1);
        if (identical(previous, _absent)) {
          _state.remove(key);
        } else {
          _state[key] = previous!;
        }
      } else {
        _current[name] = previous as MacroDefinition?;
      }
    });
    _lastName = null;
  }

  /// Closes every open group.
  void endAllGroups() {
    while (_undo.isNotEmpty) {
      endGroup();
    }
  }

  /// Number of open groups.
  int get depth => _undo.length;
}

final class _Absent {
  const _Absent();
}
