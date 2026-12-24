part of 'adw_terminal_view.dart';

/// Zero-based `(row, col)` coordinate in an [AdwTerminalController] buffer.
///
/// {@category Display}
@immutable
class AdwTerminalPosition {
  final int row;
  final int col;

  const AdwTerminalPosition(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwTerminalPosition && row == other.row && col == other.col;

  @override
  int get hashCode => Object.hash(row, col);

  bool operator <(AdwTerminalPosition other) =>
      row < other.row || (row == other.row && col < other.col);

  bool operator <=(AdwTerminalPosition other) => this == other || this < other;

  bool operator >=(AdwTerminalPosition other) =>
      this == other || !(this < other);
}

/// Immutable styled character cell in an [AdwTerminalController] grid.
///
/// {@category Display}
@immutable
class AdwTerminalCell {
  final int charCode;
  final int? fgIndex;
  final int? bgIndex;
  final Color? fgColor;
  final Color? bgColor;
  final bool bold;
  final bool dim;
  final bool italic;
  final bool underline;
  final bool inverse;

  const AdwTerminalCell({
    this.charCode = 0x20,
    this.fgIndex,
    this.bgIndex,
    this.fgColor,
    this.bgColor,
    this.bold = false,
    this.dim = false,
    this.italic = false,
    this.underline = false,
    this.inverse = false,
  });

  static const AdwTerminalCell empty = AdwTerminalCell();

  String get char {
    if (charCode <= 0 ||
        charCode > 0x10FFFF ||
        (charCode >= 0xD800 && charCode <= 0xDFFF)) {
      return ' ';
    }
    return String.fromCharCode(charCode);
  }
}

/// Inline Flutter widget block embedded inside an [AdwTerminalController] stream.
///
/// {@category Display}
@immutable
class AdwTerminalBlock {
  final int startRow;
  final int rowSpan;
  final Widget widget;
  final EdgeInsets padding;

  const AdwTerminalBlock({
    required this.startRow,
    required this.rowSpan,
    required this.widget,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
  });

  AdwTerminalBlock shiftRow(int delta) => AdwTerminalBlock(
        startRow: startRow + delta,
        rowSpan: rowSpan,
        widget: widget,
        padding: padding,
      );
}

enum _VtParseState { ground, escape, escapeIntermediate, csi, osc, oscEsc }

/// Controller and VT100/ANSI terminal buffer for [AdwTerminalView].
///
/// Supports scrollback history, 16/256/24-bit SGR colors, cursor positioning,
/// alternate screen buffer, OSC window title updates, and text selection.
///
/// {@category Display}
class AdwTerminalController extends ChangeNotifier {
  int _cols;
  int _rows;
  final int maxScrollback;
  final Widget? Function(String payload)? onCustomOsc;
  void Function(String data)? onTerminalResponse;
  void Function(int? exitCode)? onCommandFinished;

  late List<List<AdwTerminalCell>> _screen;
  final List<List<AdwTerminalCell>> _scrollback = <List<AdwTerminalCell>>[];
  final List<AdwTerminalBlock> _blocks = <AdwTerminalBlock>[];
  List<List<AdwTerminalCell>>? _savedMainScreen;
  int _savedCursorRow = 0;
  int _savedCursorCol = 0;
  int _savedEscCursorRow = 0;
  int _savedEscCursorCol = 0;

  int _cursorRow = 0;
  int _cursorCol = 0;
  bool _cursorVisible = true;
  bool _isAltScreen = false;
  String _title = 'Terminal';
  String? _currentDirectory;

  // Active SGR attributes.
  int? _fgIndex;
  int? _bgIndex;
  Color? _fgColor;
  Color? _bgColor;
  bool _bold = false;
  bool _dim = false;
  bool _italic = false;
  bool _underline = false;
  bool _inverse = false;

  // Selection state (absolute row indices across scrollback + screen).
  AdwTerminalPosition? _selectionStart;
  AdwTerminalPosition? _selectionEnd;

  // Incremental VT parser state.
  _VtParseState _parseState = _VtParseState.ground;
  final StringBuffer _csiBuffer = StringBuffer();
  final StringBuffer _oscBuffer = StringBuffer();

  /// Creates a terminal buffer controller with initial [cols] × [rows].
  AdwTerminalController({
    int cols = 80,
    int rows = 24,
    this.maxScrollback = 2000,
    this.onCustomOsc,
    this.onTerminalResponse,
    this.onCommandFinished,
  })  : _cols = math.max(1, cols),
        _rows = math.max(1, rows) {
    _screen = _createBlankScreen(_cols, _rows);
  }

  int get cols => _cols;
  int get rows => _rows;
  int get cursorRow => _cursorRow;
  int get cursorCol => _cursorCol;
  bool get cursorVisible => _cursorVisible;
  bool get isAltScreen => _isAltScreen;
  String get title => _title;
  String? get currentDirectory => _currentDirectory;
  int get scrollbackLength => _isAltScreen ? 0 : _scrollback.length;
  int get totalLines => scrollbackLength + _rows;
  int get absoluteCursorRow => scrollbackLength + _cursorRow;
  List<AdwTerminalBlock> get blocks => _isAltScreen
      ? const <AdwTerminalBlock>[]
      : List<AdwTerminalBlock>.unmodifiable(_blocks);

  AdwTerminalPosition? get selectionStart => _selectionStart;
  AdwTerminalPosition? get selectionEnd => _selectionEnd;
  bool get hasSelection =>
      _selectionStart != null &&
      _selectionEnd != null &&
      _selectionStart != _selectionEnd;

  static List<AdwTerminalCell> _createBlankLine(int cols) =>
      List<AdwTerminalCell>.filled(cols, AdwTerminalCell.empty, growable: true);

  static List<List<AdwTerminalCell>> _createBlankScreen(int cols, int rows) =>
      List<List<AdwTerminalCell>>.generate(
        rows,
        (_) => _createBlankLine(cols),
        growable: true,
      );

  /// Returns the cell line at [absoluteRow] (`0 .. totalLines - 1`).
  List<AdwTerminalCell> lineAt(int absoluteRow) {
    if (absoluteRow < 0 || absoluteRow >= totalLines) {
      return _createBlankLine(_cols);
    }
    if (!_isAltScreen && absoluteRow < _scrollback.length) {
      return _scrollback[absoluteRow];
    }
    return _screen[absoluteRow - scrollbackLength];
  }

  /// Writes raw terminal output (including ANSI/VT100 escape sequences).
  void write(String data) {
    if (data.isEmpty) return;
    for (final int rawRune in data.runes) {
      final int code =
          (rawRune >= 0xD800 && rawRune <= 0xDFFF) ? 0xFFFD : rawRune;
      switch (_parseState) {
        case _VtParseState.ground:
          _handleGroundChar(code);
        case _VtParseState.escape:
          if (code == 0x5B) {
            // '[' -> CSI
            _csiBuffer.clear();
            _parseState = _VtParseState.csi;
          } else if (code == 0x5D) {
            // ']' -> OSC
            _oscBuffer.clear();
            _parseState = _VtParseState.osc;
          } else if (code == 0x4D) {
            // 'M' -> Reverse Index
            if (_cursorRow > 0) {
              _cursorRow--;
            } else {
              _screen.removeLast();
              _screen.insert(0, _createBlankLine(_cols));
            }
            _parseState = _VtParseState.ground;
          } else if (code == 0x37) {
            // '7' -> DECSC (Save Cursor)
            _savedEscCursorRow = _cursorRow;
            _savedEscCursorCol = _cursorCol;
            _parseState = _VtParseState.ground;
          } else if (code == 0x38) {
            // '8' -> DECRC (Restore Cursor)
            _cursorRow = _savedEscCursorRow.clamp(0, _rows - 1);
            _cursorCol = _savedEscCursorCol.clamp(0, _cols - 1);
            _parseState = _VtParseState.ground;
          } else if (code == 0x63) {
            // 'c' -> RIS (Full Reset)
            _savedMainScreen = null;
            _isAltScreen = false;
            _scrollback.clear();
            _blocks.clear();
            _screen = _createBlankScreen(_cols, _rows);
            _cursorRow = 0;
            _cursorCol = 0;
            _selectionStart = null;
            _selectionEnd = null;
            _resetAttributes();
            _parseState = _VtParseState.ground;
          } else if (code >= 0x20 && code <= 0x2F) {
            _parseState = _VtParseState.escapeIntermediate;
          } else {
            _parseState = _VtParseState.ground;
          }
        case _VtParseState.escapeIntermediate:
          if (code >= 0x30) {
            _parseState = _VtParseState.ground;
          }
        case _VtParseState.csi:
          if (code == 0x18 || code == 0x1A) {
            _parseState = _VtParseState.ground;
          } else if (code == 0x1B) {
            _parseState = _VtParseState.escape;
          } else if (code >= 0x40 && code <= 0x7E) {
            _handleCsi(_csiBuffer.toString(), String.fromCharCode(code));
            _parseState = _VtParseState.ground;
          } else {
            _csiBuffer.writeCharCode(code);
          }
        case _VtParseState.osc:
          if (code == 0x07 || code == 0x9C) {
            _handleOsc(_oscBuffer.toString());
            _parseState = _VtParseState.ground;
          } else if (code == 0x18 || code == 0x1A) {
            _parseState = _VtParseState.ground;
          } else if (code == 0x1B) {
            _parseState = _VtParseState.oscEsc;
          } else {
            _oscBuffer.writeCharCode(code);
          }
        case _VtParseState.oscEsc:
          if (code == 0x5C) {
            _handleOsc(_oscBuffer.toString());
            _parseState = _VtParseState.ground;
          } else if (code == 0x5B) {
            _csiBuffer.clear();
            _parseState = _VtParseState.csi;
          } else if (code == 0x5D) {
            _oscBuffer.clear();
            _parseState = _VtParseState.osc;
          } else {
            _parseState = _VtParseState.ground;
          }
      }
    }
    notifyListeners();
  }

  /// Writes [line] followed by `\r\n`.
  void writeln([String line = '']) => write('$line\r\n');

  /// Embeds an arbitrary Flutter [widget] inline at the current cursor row,
  /// reserving [rowSpan] terminal rows so subsequent output continues below it.
  void writeWidget(
    Widget widget, {
    int rowSpan = 6,
    EdgeInsets padding = const EdgeInsets.symmetric(vertical: 4),
    bool triggerPrompt = false,
  }) {
    if (_isAltScreen) return;
    if (_cursorCol > 0) {
      _cursorCol = 0;
      _lineFeed();
    }
    final int span = math.max(1, rowSpan);
    final int startRow = absoluteCursorRow;
    _blocks.add(
      AdwTerminalBlock(
        startRow: startRow,
        rowSpan: span,
        widget: widget,
        padding: padding,
      ),
    );
    for (int i = 0; i < span; i++) {
      _lineFeed();
    }
    _cursorCol = 0;
    notifyListeners();
    if (triggerPrompt) {
      onTerminalResponse?.call('\r');
    }
  }

  void _handleGroundChar(int code) {
    switch (code) {
      case 0x1B: // ESC
        _parseState = _VtParseState.escape;
      case 0x0D: // CR
        _cursorCol = 0;
      case 0x0A: // LF
      case 0x0B: // VT
      case 0x0C: // FF
        _lineFeed();
      case 0x08: // BS
        if (_cursorCol > 0) _cursorCol--;
      case 0x09: // TAB
        final int nextTab = ((_cursorCol ~/ 8) + 1) * 8;
        _cursorCol = math.min(_cols - 1, nextTab);
      case 0x07: // BEL
        break;
      default:
        if (code < 0x20) return;
        if (_cursorCol >= _cols) {
          _cursorCol = 0;
          _lineFeed();
        }
        _screen[_cursorRow][_cursorCol] = AdwTerminalCell(
          charCode: code,
          fgIndex: _fgIndex,
          bgIndex: _bgIndex,
          fgColor: _fgColor,
          bgColor: _bgColor,
          bold: _bold,
          dim: _dim,
          italic: _italic,
          underline: _underline,
          inverse: _inverse,
        );
        _cursorCol++;
    }
  }

  void _lineFeed() {
    if (_cursorRow < _rows - 1) {
      _cursorRow++;
    } else {
      final top = _screen.removeAt(0);
      if (!_isAltScreen) {
        _scrollback.add(top);
        if (_scrollback.length > maxScrollback) {
          _scrollback.removeAt(0);
          for (int i = _blocks.length - 1; i >= 0; i--) {
            final shifted = _blocks[i].shiftRow(-1);
            if (shifted.startRow + shifted.rowSpan <= 0) {
              _blocks.removeAt(i);
            } else {
              _blocks[i] = shifted;
            }
          }
          if (_selectionStart != null && _selectionEnd != null) {
            _selectionStart = AdwTerminalPosition(
              math.max(0, _selectionStart!.row - 1),
              _selectionStart!.col,
            );
            _selectionEnd = AdwTerminalPosition(
              math.max(0, _selectionEnd!.row - 1),
              _selectionEnd!.col,
            );
          }
        }
      }
      _screen.add(_createBlankLine(_cols));
    }
  }

  static String? _parseOsc7FileUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'file' || uri.path.isEmpty) {
      return null;
    }
    try {
      final decoded = Uri.decodeFull(uri.path);
      if (RegExp(r'^/[A-Za-z]:').hasMatch(decoded)) {
        return decoded.substring(1);
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  void _handleOsc(String payload) {
    final semi = payload.indexOf(';');
    if (semi == -1) return;
    final code = payload.substring(0, semi);
    if (code == '0' || code == '2') {
      final nextTitle = payload.substring(semi + 1).trim();
      if (nextTitle.isNotEmpty) {
        _title = nextTitle;
      }
    } else if (code == '7') {
      final parsed = _parseOsc7FileUri(payload.substring(semi + 1));
      if (parsed != null && parsed.isNotEmpty) {
        _currentDirectory = parsed;
      }
    } else if (code == '133') {
      final body = payload.substring(semi + 1);
      if (body == 'D' || body.startsWith('D;')) {
        final exitCode = body.length > 2
            ? int.tryParse(body.substring(2).split(';').first)
            : null;
        onCommandFinished?.call(exitCode);
      }
    } else if (code == '1337' && onCustomOsc != null) {
      final widget = onCustomOsc!(payload.substring(semi + 1));
      if (widget != null) {
        writeWidget(widget);
      }
    }
  }

  void _handleCsi(String paramsRaw, String finalChar) {
    final bool isPrivate = paramsRaw.startsWith('?');
    final bool isSecondary = paramsRaw.startsWith('>');
    final String cleanParams =
        (isPrivate || isSecondary) ? paramsRaw.substring(1) : paramsRaw;
    final List<int> params = cleanParams.isEmpty
        ? <int>[]
        : cleanParams.split(';').map((s) => int.tryParse(s) ?? 0).toList();
    int p(int index, [int fallback = 1]) =>
        (index < params.length && params[index] > 0) ? params[index] : fallback;

    if (isPrivate) {
      final int mode = params.isEmpty ? 0 : params.first;
      if (mode == 25) {
        _cursorVisible = finalChar == 'h';
      } else if (mode == 1049 || mode == 47 || mode == 1047) {
        if (finalChar == 'h' && !_isAltScreen) {
          _savedMainScreen = _screen;
          _savedCursorRow = _cursorRow;
          _savedCursorCol = _cursorCol;
          _isAltScreen = true;
          _screen = _createBlankScreen(_cols, _rows);
          _cursorRow = 0;
          _cursorCol = 0;
        } else if (finalChar == 'l' && _isAltScreen) {
          _screen = _savedMainScreen ?? _createBlankScreen(_cols, _rows);
          _savedMainScreen = null;
          _isAltScreen = false;
          _cursorRow = _savedCursorRow.clamp(0, _rows - 1);
          _cursorCol = _savedCursorCol.clamp(0, _cols - 1);
        }
      }
      return;
    }

    switch (finalChar) {
      case 'm':
        _applySgr(params);
      case 'A':
        _cursorRow = math.max(0, _cursorRow - p(0));
      case 'B':
        _cursorRow = math.min(_rows - 1, _cursorRow + p(0));
      case 'C':
        _cursorCol = math.min(_cols - 1, _cursorCol + p(0));
      case 'D':
        _cursorCol = math.max(0, _cursorCol - p(0));
      case 'E':
        _cursorRow = math.min(_rows - 1, _cursorRow + p(0));
        _cursorCol = 0;
      case 'F':
        _cursorRow = math.max(0, _cursorRow - p(0));
        _cursorCol = 0;
      case 'G':
        _cursorCol = (p(0) - 1).clamp(0, _cols - 1);
      case 'd':
        _cursorRow = (p(0) - 1).clamp(0, _rows - 1);
      case 'H':
      case 'f':
        _cursorRow = (p(0) - 1).clamp(0, _rows - 1);
        _cursorCol = (p(1) - 1).clamp(0, _cols - 1);
      case 'J':
        final mode = params.isEmpty ? 0 : params.first;
        if (mode == 2) {
          _screen = _createBlankScreen(_cols, _rows);
          if (!_isAltScreen) {
            _scrollback.clear();
            _blocks.clear();
          }
          _selectionStart = null;
          _selectionEnd = null;
          _cursorRow = 0;
          _cursorCol = 0;
        } else if (mode == 3) {
          _scrollback.clear();
          _blocks.clear();
          _selectionStart = null;
          _selectionEnd = null;
        } else if (mode == 0) {
          _blocks.removeWhere((b) => b.startRow >= absoluteCursorRow);
          for (int c = _cursorCol; c < _cols; c++) {
            _screen[_cursorRow][c] = AdwTerminalCell.empty;
          }
          for (int r = _cursorRow + 1; r < _rows; r++) {
            _screen[r] = _createBlankLine(_cols);
          }
        } else if (mode == 1) {
          for (int r = 0; r < _cursorRow; r++) {
            _screen[r] = _createBlankLine(_cols);
          }
          for (int c = 0; c <= _cursorCol && c < _cols; c++) {
            _screen[_cursorRow][c] = AdwTerminalCell.empty;
          }
        }
      case 'K':
        final mode = params.isEmpty ? 0 : params.first;
        if (mode == 0) {
          for (int c = _cursorCol; c < _cols; c++) {
            _screen[_cursorRow][c] = AdwTerminalCell.empty;
          }
        } else if (mode == 1) {
          for (int c = 0; c <= _cursorCol && c < _cols; c++) {
            _screen[_cursorRow][c] = AdwTerminalCell.empty;
          }
        } else if (mode == 2) {
          _screen[_cursorRow] = _createBlankLine(_cols);
        }
      case 'P':
        final count = p(0);
        final line = _screen[_cursorRow];
        for (int i = 0; i < count && _cursorCol < line.length; i++) {
          line.removeAt(_cursorCol);
          line.add(AdwTerminalCell.empty);
        }
      case 'c':
        final mode = params.isEmpty ? 0 : params.first;
        if (mode == 0) {
          if (isSecondary) {
            onTerminalResponse?.call('\x1b[>1;10;0c');
          } else if (!isPrivate) {
            onTerminalResponse?.call('\x1b[?62;22c');
          }
        }
      case 'n':
        final mode = params.isEmpty ? 0 : params.first;
        if (mode == 6) {
          onTerminalResponse?.call('\x1b[${_cursorRow + 1};${_cursorCol + 1}R');
        } else if (mode == 5) {
          onTerminalResponse?.call('\x1b[0n');
        }
      case 'X':
        final count = p(0);
        for (int i = 0; i < count && _cursorCol + i < _cols; i++) {
          _screen[_cursorRow][_cursorCol + i] = AdwTerminalCell.empty;
        }
      case 'S':
        final count = math.min(_rows, p(0));
        for (int i = 0; i < count; i++) {
          final top = _screen.removeAt(0);
          if (!_isAltScreen) {
            _scrollback.add(top);
            while (_scrollback.length > maxScrollback) {
              _scrollback.removeAt(0);
            }
          }
          _screen.add(_createBlankLine(_cols));
        }
      case 'T':
        final count = math.min(_rows, p(0));
        for (int i = 0; i < count; i++) {
          _screen.removeLast();
          _screen.insert(0, _createBlankLine(_cols));
        }
      case 'L':
        final count = math.min(_rows - _cursorRow, p(0));
        for (int i = 0; i < count; i++) {
          _screen.removeLast();
          _screen.insert(_cursorRow, _createBlankLine(_cols));
        }
      case 'M':
        final count = math.min(_rows - _cursorRow, p(0));
        for (int i = 0; i < count; i++) {
          _screen.removeAt(_cursorRow);
          _screen.add(_createBlankLine(_cols));
        }
      case 's':
        _savedEscCursorRow = _cursorRow;
        _savedEscCursorCol = _cursorCol;
      case 'u':
        _cursorRow = _savedEscCursorRow.clamp(0, _rows - 1);
        _cursorCol = _savedEscCursorCol.clamp(0, _cols - 1);
      case '@':
        final count = p(0);
        final line = _screen[_cursorRow];
        for (int i = 0; i < count; i++) {
          line.insert(_cursorCol, AdwTerminalCell.empty);
          if (line.length > _cols) line.removeLast();
        }
    }
  }

  void _applySgr(List<int> params) {
    if (params.isEmpty) {
      _resetAttributes();
      return;
    }
    int i = 0;
    while (i < params.length) {
      final int code = params[i];
      if (code == 0) {
        _resetAttributes();
      } else if (code == 1) {
        _bold = true;
      } else if (code == 2) {
        _dim = true;
      } else if (code == 3) {
        _italic = true;
      } else if (code == 4) {
        _underline = true;
      } else if (code == 7) {
        _inverse = true;
      } else if (code == 22) {
        _bold = false;
        _dim = false;
      } else if (code == 23) {
        _italic = false;
      } else if (code == 24) {
        _underline = false;
      } else if (code == 27) {
        _inverse = false;
      } else if (code >= 30 && code <= 37) {
        _fgIndex = code - 30;
        _fgColor = null;
      } else if (code == 39) {
        _fgIndex = null;
        _fgColor = null;
      } else if (code >= 40 && code <= 47) {
        _bgIndex = code - 40;
        _bgColor = null;
      } else if (code == 49) {
        _bgIndex = null;
        _bgColor = null;
      } else if (code >= 90 && code <= 97) {
        _fgIndex = (code - 90) + 8;
        _fgColor = null;
      } else if (code >= 100 && code <= 107) {
        _bgIndex = (code - 100) + 8;
        _bgColor = null;
      } else if ((code == 38 || code == 48) && i + 1 < params.length) {
        final bool isFg = code == 38;
        final int mode = params[i + 1];
        if (mode == 5 && i + 2 < params.length) {
          final color = _xterm256Color(params[i + 2]);
          if (isFg) {
            _fgColor = color;
            _fgIndex = null;
          } else {
            _bgColor = color;
            _bgIndex = null;
          }
          i += 2;
        } else if (mode == 2 && i + 4 < params.length) {
          final color = Color.fromARGB(
            255,
            params[i + 2].clamp(0, 255),
            params[i + 3].clamp(0, 255),
            params[i + 4].clamp(0, 255),
          );
          if (isFg) {
            _fgColor = color;
            _fgIndex = null;
          } else {
            _bgColor = color;
            _bgIndex = null;
          }
          i += 4;
        }
      }
      i++;
    }
  }

  void _resetAttributes() {
    _fgIndex = null;
    _bgIndex = null;
    _fgColor = null;
    _bgColor = null;
    _bold = false;
    _dim = false;
    _italic = false;
    _underline = false;
    _inverse = false;
  }

  static Color _xterm256Color(int index) {
    final idx = index.clamp(0, 255);
    if (idx < 16) {
      const base = <Color>[
        Color(0xFF000000),
        Color(0xFFCD0000),
        Color(0xFF00CD00),
        Color(0xFFCDCD00),
        Color(0xFF0000EE),
        Color(0xFFCD00CD),
        Color(0xFF00CDCD),
        Color(0xFFE5E5E5),
        Color(0xFF7F7F7F),
        Color(0xFFFF0000),
        Color(0xFF00FF00),
        Color(0xFFFFFF00),
        Color(0xFF5C5CFF),
        Color(0xFFFF00FF),
        Color(0xFF00FFFF),
        Color(0xFFFFFFFF),
      ];
      return base[idx];
    }
    if (idx < 232) {
      final int c = idx - 16;
      final int r = c ~/ 36;
      final int g = (c % 36) ~/ 6;
      final int b = c % 6;
      int ch(int v) => v == 0 ? 0 : 55 + v * 40;
      return Color.fromARGB(255, ch(r), ch(g), ch(b));
    }
    final int gray = 8 + (idx - 232) * 10;
    return Color.fromARGB(255, gray, gray, gray);
  }

  /// Resizes the terminal grid to [cols] × [rows].
  void resize(int cols, int rows) {
    final nextCols = math.max(1, cols);
    final nextRows = math.max(1, rows);
    if (nextCols == _cols && nextRows == _rows) return;

    for (final line in _screen) {
      if (line.length < nextCols) {
        line.addAll(
          List<AdwTerminalCell>.filled(
            nextCols - line.length,
            AdwTerminalCell.empty,
          ),
        );
      } else if (line.length > nextCols) {
        line.removeRange(nextCols, line.length);
      }
    }
    if (_screen.length < nextRows) {
      while (_screen.length < nextRows) {
        _screen.add(_createBlankLine(nextCols));
      }
    } else if (_screen.length > nextRows) {
      int excess = _screen.length - nextRows;
      while (excess > 0 && _screen.length - 1 > _cursorRow) {
        _screen.removeLast();
        excess--;
      }
      if (excess > 0) {
        if (!_isAltScreen) {
          for (int i = 0; i < excess; i++) {
            _scrollback.add(_screen[i]);
          }
          while (_scrollback.length > maxScrollback) {
            _scrollback.removeAt(0);
          }
        }
        _screen.removeRange(0, excess);
        _cursorRow = math.max(0, _cursorRow - excess);
      }
    }

    _cols = nextCols;
    _rows = nextRows;
    _cursorRow = _cursorRow.clamp(0, _rows - 1);
    _cursorCol = _cursorCol.clamp(0, _cols - 1);
    notifyListeners();
  }

  /// Clears screen and scrollback history.
  void clear() {
    _scrollback.clear();
    _blocks.clear();
    _screen = _createBlankScreen(_cols, _rows);
    _cursorRow = 0;
    _cursorCol = 0;
    _selectionStart = null;
    _selectionEnd = null;
    notifyListeners();
  }

  /// Sets the selection range in absolute coordinates.
  void setSelection(AdwTerminalPosition start, AdwTerminalPosition end) {
    _selectionStart = start;
    _selectionEnd = end;
    notifyListeners();
  }

  /// Selects the word at ([row], [col]).
  void selectWordAt(int row, int col) {
    if (row < 0 || row >= totalLines) return;
    final line = lineAt(row);
    final c = col.clamp(0, _cols - 1);
    bool isWordChar(int code) =>
        (code >= 0x30 && code <= 0x39) ||
        (code >= 0x41 && code <= 0x5A) ||
        (code >= 0x61 && code <= 0x7A) ||
        code == 0x5F ||
        code == 0x2D ||
        code == 0x2E ||
        code == 0x2F;
    if (!isWordChar(line[c].charCode)) {
      setSelection(
        AdwTerminalPosition(row, c),
        AdwTerminalPosition(row, c + 1),
      );
      return;
    }
    int start = c;
    int end = c + 1;
    while (start > 0 && isWordChar(line[start - 1].charCode)) {
      start--;
    }
    while (end < _cols && isWordChar(line[end].charCode)) {
      end++;
    }
    setSelection(
      AdwTerminalPosition(row, start),
      AdwTerminalPosition(row, end),
    );
  }

  /// Selects the entire [row].
  void selectLineAt(int row) {
    if (row < 0 || row >= totalLines) return;
    setSelection(
      AdwTerminalPosition(row, 0),
      AdwTerminalPosition(row, _cols),
    );
  }

  /// Selects all lines in the buffer.
  void selectAll() {
    if (totalLines == 0) return;
    setSelection(
      const AdwTerminalPosition(0, 0),
      AdwTerminalPosition(totalLines - 1, _cols),
    );
  }

  /// Clears any active text selection.
  void clearSelection() {
    if (_selectionStart == null && _selectionEnd == null) return;
    _selectionStart = null;
    _selectionEnd = null;
    notifyListeners();
  }

  /// Returns the currently selected text with trailing line spaces trimmed.
  String get selectedText {
    if (!hasSelection) return '';
    final a = _selectionStart!;
    final b = _selectionEnd!;
    final start = a <= b ? a : b;
    final end = a <= b ? b : a;
    final buffer = StringBuffer();
    for (int r = start.row; r <= end.row && r < totalLines; r++) {
      final line = lineAt(r);
      final int cStart = (r == start.row ? start.col : 0).clamp(0, line.length);
      final int cEnd =
          (r == end.row ? end.col : line.length).clamp(0, line.length);
      final lineBuf = StringBuffer();
      for (int c = cStart; c < cEnd; c++) {
        lineBuf.write(line[c].char);
      }
      buffer.write(lineBuf.toString().trimRight());
      if (r < end.row) {
        buffer.writeln();
      }
    }
    return buffer.toString();
  }
}
