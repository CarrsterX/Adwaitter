import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../core/adw_scrollbar.dart';
import '../controls/adw_text_selection.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_popover.dart';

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

/// Single-terminal GNOME Console (`kgx`) style widget.
///
/// Renders a virtualized monospace terminal backed by [AdwTerminalController]
/// with blinking cursor, mouse/touch text selection, platform-native copy/paste
/// shortcuts (`Ctrl+Shift+C`/`V` on Linux, `Ctrl+C`/`V` on Windows when text is
/// selected, `Cmd+C`/`V` on macOS), and a right-click / long-press context menu.
///
/// **Use cases:** Embedded shells, build/CI log viewers, SSH clients,
/// developer tools, or as the terminal canvas inside `AdwConsoleView`.
///
/// ```dart
/// final controller = AdwTerminalController();
/// AdwTerminalView(
///   controller: controller,
///   onInput: (data) => pty.write(data),
/// )
/// ```
///
/// {@category Display}
class AdwTerminalView extends StatefulWidget {
  final AdwTerminalController controller;
  final ValueChanged<String>? onInput;
  final void Function(int cols, int rows)? onResize;
  final bool readOnly;
  final bool autofocus;
  final double fontSize;
  final EdgeInsets padding;
  final VoidCallback? onOpenInFileManager;
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? contextMenuBuilder;

  const AdwTerminalView({
    super.key,
    required this.controller,
    this.onInput,
    this.onResize,
    this.readOnly = false,
    this.autofocus = true,
    this.fontSize = 14.0,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 8),
    this.onOpenInFileManager,
    this.contextMenuBuilder,
  });

  @override
  State<AdwTerminalView> createState() => _AdwTerminalViewState();
}

class _AdwTerminalViewState extends State<AdwTerminalView>
    with WidgetsBindingObserver
    implements TextInputClient {
  static const MethodChannel _portalChannel =
      MethodChannel('libadwaitter/portal');
  static const MethodChannel _textActionsChannel =
      MethodChannel('libadwaitter/text_actions');

  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _cursorBlinkNotifier = ValueNotifier<bool>(true);
  final MagnifierController _magnifierController = MagnifierController();
  final ValueNotifier<MagnifierInfo> _magnifierInfo =
      ValueNotifier<MagnifierInfo>(MagnifierInfo.empty);
  final ContextMenuController _touchToolbarController = ContextMenuController();
  TextInputConnection? _textInputConnection;
  ModalRoute<dynamic>? _observedRoute;
  Animation<double>? _routeAnimation;
  ValueNotifier<bool>? _userGestureNotifier;
  Timer? _blinkTimer;
  double _fontSize = 14.0;
  double _cellWidth = 8.4;
  double _cellHeight = 18.0;
  int _lastTotalLines = 0;
  int _lastBlockCount = 0;
  bool _lastHasSelection = false;
  bool _pinnedToBottom = true;
  bool _touchSelectionActive = false;
  bool _attachedResponseCallback = false;

  AdwTerminalPosition? _dragAnchor;
  AdwTerminalPosition? _longPressAnchor;
  int? _secondaryPointer;
  Offset? _secondaryOrigin;
  int _tapCount = 0;
  DateTime? _lastTapTime;
  Offset? _lastTapPos;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fontSize = widget.fontSize;
    _lastTotalLines = widget.controller.totalLines;
    _lastBlockCount = widget.controller.blocks.length;
    _lastHasSelection = widget.controller.hasSelection;
    widget.controller.addListener(_handleControllerChanged);
    if (widget.controller.onTerminalResponse == null) {
      widget.controller.onTerminalResponse = _sendInput;
      _attachedResponseCallback = true;
    }
    _scrollController.addListener(_handleScroll);
    _focusNode.addListener(_handleFocusChanged);
    _startBlinkTimer();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null &&
            (!route.isCurrent ||
                (route.navigator?.userGestureInProgress ?? false) ||
                route.animation?.status == AnimationStatus.reverse ||
                route.animation?.status == AnimationStatus.dismissed)) {
          return;
        }
        _focusNode.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _observedRoute)) {
      _detachRouteListeners();
      _observedRoute = route;
      _routeAnimation = route?.animation;
      _routeAnimation?.addStatusListener(_handleRouteAnimationStatusChanged);
      _userGestureNotifier = route?.navigator?.userGestureInProgressNotifier;
      _userGestureNotifier?.addListener(_handleRouteUserGestureChanged);
    }
    if (route != null && !route.isCurrent) {
      _dismissSoftKeyboard();
    }
  }

  void _detachRouteListeners() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatusChanged);
    _routeAnimation = null;
    _userGestureNotifier?.removeListener(_handleRouteUserGestureChanged);
    _userGestureNotifier = null;
    _observedRoute = null;
  }

  void _handleRouteAnimationStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      _dismissSoftKeyboard();
    }
  }

  void _handleRouteUserGestureChanged() {
    if (_userGestureNotifier?.value ?? false) {
      _dismissSoftKeyboard();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _closeTextInput();
    }
  }

  @override
  void didUpdateWidget(covariant AdwTerminalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      if (_attachedResponseCallback &&
          oldWidget.controller.onTerminalResponse == _sendInput) {
        oldWidget.controller.onTerminalResponse = null;
      }
      _attachedResponseCallback = false;
      _lastTotalLines = widget.controller.totalLines;
      _lastBlockCount = widget.controller.blocks.length;
      _lastHasSelection = widget.controller.hasSelection;
      widget.controller.addListener(_handleControllerChanged);
      if (widget.controller.onTerminalResponse == null) {
        widget.controller.onTerminalResponse = _sendInput;
        _attachedResponseCallback = true;
      }
    }
    if (oldWidget.fontSize != widget.fontSize) {
      _fontSize = widget.fontSize;
    }
    if (widget.readOnly && !oldWidget.readOnly) {
      _closeTextInput(forceHide: true);
    }
  }

  @override
  void deactivate() {
    _dismissSoftKeyboard();
    super.deactivate();
  }

  @override
  void dispose() {
    _detachRouteListeners();
    WidgetsBinding.instance.removeObserver(this);
    if (_attachedResponseCallback &&
        widget.controller.onTerminalResponse == _sendInput) {
      widget.controller.onTerminalResponse = null;
    }
    _blinkTimer?.cancel();
    _magnifierController.hide();
    _magnifierInfo.dispose();
    _touchToolbarController.remove();
    _focusNode.removeListener(_handleFocusChanged);
    final bool hadFocus = _focusNode.hasFocus;
    final bool hadConnection = _textInputConnection != null;
    if (hadFocus) {
      _focusNode.unfocus();
    }
    _closeTextInput(forceHide: hadFocus || hadConnection);
    widget.controller.removeListener(_handleControllerChanged);
    _scrollController.removeListener(_handleScroll);
    _cursorBlinkNotifier.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startBlinkTimer() {
    _blinkTimer?.cancel();
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 530), (_) {
      if (!mounted || !_focusNode.hasFocus) return;
      _cursorBlinkNotifier.value = !_cursorBlinkNotifier.value;
    });
  }

  void _handleFocusChanged() {
    if (_focusNode.hasFocus) {
      _cursorBlinkNotifier.value = true;
      if (!widget.readOnly && _isTouchPlatform) {
        _openTextInput();
      }
    } else {
      _closeTextInput();
      _cursorBlinkNotifier.value = false;
    }
  }

  bool get _isTouchPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool _canAttachTextInput() {
    if (!mounted || widget.readOnly || !_isTouchPlatform) return false;
    final route = _observedRoute ?? ModalRoute.of(context);
    if (route != null) {
      if (!route.isCurrent) return false;
      if (route.navigator?.userGestureInProgress ?? false) return false;
      final anim = route.animation;
      if (anim != null &&
          (anim.status == AnimationStatus.reverse ||
              anim.status == AnimationStatus.dismissed)) {
        return false;
      }
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    return true;
  }

  void _openTextInput() {
    if (!_canAttachTextInput() || !_focusNode.hasFocus) return;
    if (_textInputConnection != null && _textInputConnection!.attached) {
      _textInputConnection!.show();
      return;
    }
    _textInputConnection = TextInput.attach(
      this,
      const TextInputConfiguration(
        inputType: TextInputType.text,
        autocorrect: false,
        enableSuggestions: false,
        inputAction: TextInputAction.newline,
      ),
    );
    _textInputConnection!
      ..setEditingState(TextEditingValue.empty)
      ..show();
  }

  void _dismissSoftKeyboard() {
    final bool hadFocus = _focusNode.hasFocus;
    final bool hadConnection = _textInputConnection != null;
    if (hadFocus) {
      _focusNode.unfocus();
    }
    _closeTextInput(forceHide: hadFocus || hadConnection);
  }

  void _closeTextInput({bool forceHide = false}) {
    final conn = _textInputConnection;
    final bool hadConnection = conn != null;
    _textInputConnection = null;
    if (conn != null && conn.attached) {
      conn.close();
    }
    if (_isTouchPlatform && (hadConnection || forceHide)) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary == null || primary == _focusNode) {
        unawaited(
          SystemChannels.textInput
              .invokeMethod<void>('TextInput.hide')
              .catchError((_) {}),
        );
      }
    }
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    _pinnedToBottom = (pos.maxScrollExtent - pos.pixels) <= _cellHeight * 1.5;
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    _cursorBlinkNotifier.value = true;
    final nextTotal = widget.controller.totalLines;
    final nextBlocks = widget.controller.blocks.length;
    final nextHasSel = widget.controller.hasSelection;
    final bool grew = nextTotal > _lastTotalLines;
    final bool shrunk = nextTotal < _lastTotalLines;
    final bool structuralChanged = nextTotal != _lastTotalLines ||
        nextBlocks != _lastBlockCount ||
        nextHasSel != _lastHasSelection;
    _lastTotalLines = nextTotal;
    _lastBlockCount = nextBlocks;
    _lastHasSelection = nextHasSel;
    if (!nextHasSel) {
      _touchSelectionActive = false;
    }
    if (shrunk) {
      _pinnedToBottom = true;
    }
    if ((_pinnedToBottom && grew) || shrunk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
    }
    if (structuralChanged) {
      setState(() {});
    }
  }

  void _sendInput(String text) {
    if (widget.readOnly || text.isEmpty) return;
    widget.onInput?.call(text);
  }

  Future<void> _copySelection() async {
    final text = widget.controller.selectedText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _pasteFromClipboard() async {
    if (widget.readOnly) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      _sendInput(text);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final bool ctrl = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    final bool shift = keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
    final bool meta = keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
    final bool alt = keys.contains(LogicalKeyboardKey.altLeft) ||
        keys.contains(LogicalKeyboardKey.altRight);
    final key = event.logicalKey;

    // Platform-native copy / paste shortcuts:
    // - macOS: Cmd+C / Cmd+V
    // - Windows: Ctrl+C copies when selection exists (otherwise SIGINT), Ctrl+Shift+C copies, Ctrl+V pastes
    // - Linux/Web: Ctrl+Shift+C copies, Ctrl+Shift+V pastes, Ctrl+C always sends SIGINT
    if (defaultTargetPlatform == TargetPlatform.macOS && meta) {
      if (key == LogicalKeyboardKey.keyC) {
        _copySelection();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _pasteFromClipboard();
        return KeyEventResult.handled;
      }
    }

    if (ctrl && shift) {
      if (key == LogicalKeyboardKey.keyC) {
        _copySelection();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _pasteFromClipboard();
        return KeyEventResult.handled;
      }
    }

    if (ctrl && !shift && !alt && !meta) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        if (key == LogicalKeyboardKey.keyC && widget.controller.hasSelection) {
          _copySelection();
          widget.controller.clearSelection();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyV) {
          _pasteFromClipboard();
          return KeyEventResult.handled;
        }
      }
      // Font zoom shortcuts.
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.numpadAdd) {
        setState(() => _fontSize = (_fontSize + 1.0).clamp(9.0, 28.0));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        setState(() => _fontSize = (_fontSize - 1.0).clamp(9.0, 28.0));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit0) {
        setState(() => _fontSize = widget.fontSize);
        return KeyEventResult.handled;
      }
    }

    if (widget.readOnly) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _sendInput('\r');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _sendInput('\x7f');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      _sendInput('\t');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _sendInput('\x1b');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _sendInput('\x1b[A');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _sendInput('\x1b[B');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _sendInput('\x1b[C');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _sendInput('\x1b[D');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _sendInput('\x1b[H');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _sendInput('\x1b[F');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete) {
      _sendInput('\x1b[3~');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      _sendInput('\x1b[5~');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown) {
      _sendInput('\x1b[6~');
      return KeyEventResult.handled;
    }

    // Ctrl+A .. Ctrl+Z -> 0x01 .. 0x1A
    if (ctrl && !alt && !meta && key.keyLabel.length == 1) {
      final int upper = key.keyLabel.toUpperCase().codeUnitAt(0);
      if (upper >= 0x41 && upper <= 0x5A) {
        _sendInput(String.fromCharCode(upper - 0x40));
        return KeyEventResult.handled;
      }
    }

    final String? ch = event.character;
    if (ch != null && ch.isNotEmpty && !ctrl && !meta) {
      _sendInput(alt ? '\x1b$ch' : ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isPointInBlock(Offset localPosition) {
    final double scrollY =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final double y = localPosition.dy + scrollY;
    for (final block in widget.controller.blocks) {
      final double top = widget.padding.top + block.startRow * _cellHeight;
      final double bottom = top + block.rowSpan * _cellHeight;
      if (y >= top && y <= bottom) {
        return true;
      }
    }
    return false;
  }

  AdwTerminalPosition _hitTestCell(Offset localPosition) {
    final double scrollY =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final int row =
        ((localPosition.dy + scrollY - widget.padding.top) / _cellHeight)
            .floor()
            .clamp(0, math.max(0, widget.controller.totalLines - 1));
    final int col = ((localPosition.dx - widget.padding.left) / _cellWidth)
        .floor()
        .clamp(0, widget.controller.cols);
    return AdwTerminalPosition(row, col);
  }

  void _showMagnifierAt(Offset globalPosition, AdwTerminalPosition cell) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final scrollOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final localTopLeft = Offset(
      widget.padding.left + cell.col * _cellWidth,
      widget.padding.top + cell.row * _cellHeight - scrollOffset,
    );
    final globalTopLeft = box.localToGlobal(localTopLeft);
    final caretRect = Rect.fromLTWH(
      globalTopLeft.dx,
      globalTopLeft.dy,
      math.max(2.0, _cellWidth),
      _cellHeight,
    );
    final fieldTopLeft = box.localToGlobal(Offset.zero);
    final fieldBounds = fieldTopLeft & box.size;
    final lineGlobalY = box.localToGlobal(Offset(0, localTopLeft.dy)).dy;
    final currentLineBoundaries = Rect.fromLTWH(
      fieldBounds.left,
      lineGlobalY,
      fieldBounds.width,
      _cellHeight,
    );
    _magnifierInfo.value = MagnifierInfo(
      globalGesturePosition: globalPosition,
      caretRect: caretRect,
      fieldBounds: fieldBounds,
      currentLineBoundaries: currentLineBoundaries,
    );
    if (!_magnifierController.shown) {
      _magnifierController.show(
        context: context,
        builder: (ctx) =>
            AdwTextSelectionControls.magnifierConfiguration.magnifierBuilder(
              ctx,
              _magnifierController,
              _magnifierInfo,
            ) ??
            const SizedBox.shrink(),
      );
    }
  }

  void _hideMagnifier() {
    _magnifierController.hide();
    _magnifierInfo.value = MagnifierInfo.empty;
  }

  void _showTouchSelectionToolbar() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final s = widget.controller.selectionStart;
    final e = widget.controller.selectionEnd;
    if (s == null || e == null || s == e) return;
    final start = s <= e ? s : e;
    final end = s <= e ? e : s;
    final scrollOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final midCol = ((start.col + end.col) / 2.0);
    final primaryLocal = Offset(
      widget.padding.left + midCol * _cellWidth,
      widget.padding.top + start.row * _cellHeight - scrollOffset,
    );
    final secondaryLocal = Offset(
      widget.padding.left + midCol * _cellWidth,
      widget.padding.top + (end.row + 1) * _cellHeight - scrollOffset,
    );
    final primaryAnchor = box.localToGlobal(primaryLocal);
    final secondaryAnchor = box.localToGlobal(secondaryLocal);

    final items = <ContextMenuButtonItem>[
      if (widget.controller.hasSelection)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () {
            _touchToolbarController.remove();
            _copySelection();
          },
        ),
      if (!widget.readOnly)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: () {
            _touchToolbarController.remove();
            _pasteFromClipboard();
          },
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.selectAll,
        onPressed: () {
          widget.controller.selectAll();
          _showTouchSelectionToolbar();
        },
      ),
      if (widget.onOpenInFileManager != null)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.custom,
          label: AdwLocalizations.of(context).openInFileManagerLabel,
          onPressed: () {
            _touchToolbarController.remove();
            widget.onOpenInFileManager!();
          },
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.custom,
        label: AdwLocalizations.of(context).clearLabel,
        onPressed: () {
          _touchToolbarController.remove();
          widget.controller.clear();
        },
      ),
    ];

    _touchToolbarController.show(
      context: context,
      contextMenuBuilder: (_) => AdwTextSelectionControls.buildCustomToolbar(
        anchors: TextSelectionToolbarAnchors(
          primaryAnchor: primaryAnchor,
          secondaryAnchor: secondaryAnchor,
        ),
        buttonItems: items,
        selectedText: widget.controller.selectedText,
        readOnly: widget.readOnly,
        isEditable: !widget.readOnly,
        isTouchMode: true,
        onPasteRequested: widget.readOnly ? null : _pasteFromClipboard,
      ),
    );
  }

  Future<void> _openContextMenu(Offset globalPosition) async {
    final theme = AdwTheme.of(context);
    List<Map<String, String>> processTextActions = const [];
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        widget.controller.hasSelection) {
      try {
        final raw = await _textActionsChannel
            .invokeMethod<List<dynamic>>('queryProcessTextActions');
        if (raw != null) {
          processTextActions = raw
              .whereType<Map<dynamic, dynamic>>()
              .map((m) => <String, String>{
                    'id': (m['id'] ?? '').toString(),
                    'label': (m['label'] ?? '').toString(),
                  })
              .where((m) => m['id']!.isNotEmpty && m['label']!.isNotEmpty)
              .toList(growable: false);
        }
      } catch (_) {}
    }
    if (!mounted) return;

    showAdwPopover(
      context: context,
      anchorRect: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      owner: Object(),
      parentAnchor: AdwPopoverAnchor.bottomLeft,
      childAnchor: AdwPopoverAnchor.topLeft,
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
      builder: (popoverContext, handle) => AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.none,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.contextMenuBuilder != null
                ? widget.contextMenuBuilder!(popoverContext, handle)
                : [
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).copyLabel,
                      trailing: Text(
                        defaultTargetPlatform == TargetPlatform.windows
                            ? 'Ctrl+C'
                            : 'Ctrl+Shift+C',
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.secondaryForeground,
                        ),
                      ),
                      onTap: widget.controller.hasSelection
                          ? () {
                              handle.dismiss();
                              _copySelection();
                            }
                          : null,
                    ),
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).pasteLabel,
                      trailing: Text(
                        defaultTargetPlatform == TargetPlatform.windows
                            ? 'Ctrl+V'
                            : 'Ctrl+Shift+V',
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.secondaryForeground,
                        ),
                      ),
                      onTap: !widget.readOnly
                          ? () {
                              handle.dismiss();
                              _pasteFromClipboard();
                            }
                          : null,
                    ),
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).selectAllLabel,
                      onTap: () {
                        handle.dismiss();
                        widget.controller.selectAll();
                      },
                    ),
                    if (widget.onOpenInFileManager != null)
                      AdwPopoverMenuItem(
                        label: AdwLocalizations.of(popoverContext)
                            .openInFileManagerLabel,
                        onTap: () {
                          handle.dismiss();
                          widget.onOpenInFileManager!();
                        },
                      ),
                    if (widget.controller.hasSelection)
                      AdwPopoverMenuItem(
                        label: AdwLocalizations.of(popoverContext).shareLabel,
                        onTap: () async {
                          final text = widget.controller.selectedText;
                          handle.dismiss();
                          if (text.isEmpty) return;
                          try {
                            await _portalChannel.invokeMethod<void>(
                              'share',
                              <String, dynamic>{'text': text},
                            );
                          } catch (_) {}
                        },
                      ),
                    if (!widget.readOnly &&
                        !kIsWeb &&
                        (defaultTargetPlatform == TargetPlatform.linux ||
                            defaultTargetPlatform == TargetPlatform.windows))
                      AdwPopoverMenuItem(
                        label: 'Insert Emoji',
                        onTap: () async {
                          handle.dismiss();
                          try {
                            await _textActionsChannel
                                .invokeMethod<void>('showEmojiPanel');
                          } catch (_) {}
                        },
                      ),
                    for (final action in processTextActions)
                      AdwPopoverMenuItem(
                        label: action['label']!,
                        onTap: () async {
                          final text = widget.controller.selectedText;
                          handle.dismiss();
                          if (text.isEmpty) return;
                          try {
                            await _textActionsChannel.invokeMethod<void>(
                              'launchProcessTextAction',
                              <String, dynamic>{
                                'id': action['id'],
                                'text': text,
                                'readonly': widget.readOnly,
                              },
                            );
                          } catch (_) {}
                        },
                      ),
                    AdwPopoverMenuItem(
                      label: 'Clear',
                      onTap: () {
                        handle.dismiss();
                        widget.controller.clear();
                      },
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final baseStyle = theme.typography.body.copyWith(
      fontFamily: 'AdwaitaMono',
      package: 'adwaitter',
      fontSize: _fontSize,
      height: 1.3,
      color: theme.colors.terminalForeground,
    );

    final painter = TextPainter(
      text: TextSpan(text: 'M', style: baseStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    _cellWidth = math.max(1.0, painter.width);
    _cellHeight = math.max(1.0, painter.height);

    final bottomInset = adwBottomSystemInset(context);

    return ColoredBox(
      color: theme.colors.terminalBackground,
      child: Focus(
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        onKeyEvent: _handleKeyEvent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double availW = math.max(
              0.0,
              constraints.maxWidth - widget.padding.horizontal,
            );
            final double availH = math.max(
              0.0,
              constraints.maxHeight - widget.padding.vertical - bottomInset,
            );
            final int cols = math.max(1, (availW / _cellWidth).floor());
            final int rows = math.max(1, (availH / _cellHeight).floor());

            if (cols != widget.controller.cols ||
                rows != widget.controller.rows) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                widget.controller.resize(cols, rows);
                widget.onResize?.call(cols, rows);
              });
            }

            final double contentHeight = math.max(
              constraints.maxHeight,
              widget.padding.vertical +
                  widget.controller.totalLines * _cellHeight +
                  bottomInset,
            );

            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                _touchToolbarController.remove();
                _hideMagnifier();
                if (event.kind == PointerDeviceKind.mouse) {
                  _touchSelectionActive = false;
                }
                if (event.kind != PointerDeviceKind.touch &&
                    event.kind != PointerDeviceKind.stylus) {
                  _focusNode.requestFocus();
                }
                if ((event.buttons & kSecondaryMouseButton) != 0) {
                  _secondaryPointer = event.pointer;
                  _secondaryOrigin = event.position;
                  return;
                }
                if (event.kind == PointerDeviceKind.touch) {
                  _dragAnchor = null;
                  if (widget.controller.hasSelection &&
                      !_isPointInBlock(event.localPosition)) {
                    widget.controller.clearSelection();
                  }
                  return;
                }
                if ((event.buttons & kPrimaryMouseButton) != 0) {
                  if (_isPointInBlock(event.localPosition)) {
                    _dragAnchor = null;
                    return;
                  }
                  final now = DateTime.now();
                  if (_lastTapTime != null &&
                      _lastTapPos != null &&
                      now.difference(_lastTapTime!) <
                          const Duration(milliseconds: 350) &&
                      (event.localPosition - _lastTapPos!).distance < 12.0) {
                    _tapCount++;
                  } else {
                    _tapCount = 1;
                  }
                  _lastTapTime = now;
                  _lastTapPos = event.localPosition;
                  final cell = _hitTestCell(event.localPosition);
                  if (_tapCount == 2) {
                    widget.controller.selectWordAt(cell.row, cell.col);
                  } else if (_tapCount >= 3) {
                    widget.controller.selectLineAt(cell.row);
                    _tapCount = 0;
                  } else {
                    _dragAnchor = cell;
                    widget.controller.clearSelection();
                  }
                }
              },
              onPointerMove: (event) {
                if (event.kind != PointerDeviceKind.touch &&
                    _dragAnchor != null &&
                    (event.buttons & kPrimaryMouseButton) != 0) {
                  widget.controller.setSelection(
                    _dragAnchor!,
                    _hitTestCell(event.localPosition),
                  );
                }
              },
              onPointerUp: (event) {
                _dragAnchor = null;
                if (event.pointer == _secondaryPointer) {
                  final origin = _secondaryOrigin;
                  _secondaryPointer = null;
                  _secondaryOrigin = null;
                  if (origin != null &&
                      (event.position - origin).distance <= 24.0) {
                    _openContextMenu(event.position);
                  }
                }
              },
              onPointerCancel: (event) {
                _dragAnchor = null;
                if (event.pointer == _secondaryPointer) {
                  _secondaryPointer = null;
                  _secondaryOrigin = null;
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (!_focusNode.hasFocus) {
                    _focusNode.requestFocus();
                  } else if (!widget.readOnly && _isTouchPlatform) {
                    _openTextInput();
                  }
                },
                onLongPressStart: (details) {
                  if (!_isPointInBlock(details.localPosition)) {
                    final cell = _hitTestCell(details.localPosition);
                    _longPressAnchor = cell;
                    if (!widget.controller.hasSelection) {
                      widget.controller.selectWordAt(cell.row, cell.col);
                    }
                    _touchSelectionActive = true;
                    HapticFeedback.heavyImpact();
                    _touchToolbarController.remove();
                    _showMagnifierAt(details.globalPosition, cell);
                  }
                },
                onLongPressMoveUpdate: (details) {
                  if (_longPressAnchor != null) {
                    final cell = _hitTestCell(details.localPosition);
                    widget.controller.setSelection(_longPressAnchor!, cell);
                    _showMagnifierAt(details.globalPosition, cell);
                  }
                },
                onLongPressEnd: (details) {
                  _longPressAnchor = null;
                  _hideMagnifier();
                  if (widget.controller.hasSelection) {
                    _showTouchSelectionToolbar();
                  } else {
                    _openContextMenu(details.globalPosition);
                  }
                },
                onLongPressCancel: () {
                  _longPressAnchor = null;
                  _hideMagnifier();
                },
                child: AdwScrollbar(
                  axisDirection: AxisDirection.down,
                  controller: _scrollController,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: contentHeight,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _AdwTerminalPainter(
                                  repaint: Listenable.merge([
                                    widget.controller,
                                    _cursorBlinkNotifier,
                                    _scrollController,
                                  ]),
                                  controller: widget.controller,
                                  baseStyle: baseStyle,
                                  cellWidth: _cellWidth,
                                  cellHeight: _cellHeight,
                                  padding: widget.padding,
                                  viewportHeight: constraints.maxHeight,
                                  getScrollOffset: () =>
                                      _scrollController.hasClients
                                          ? _scrollController.offset
                                          : 0.0,
                                  foreground: theme.colors.terminalForeground,
                                  background: theme.colors.terminalBackground,
                                  cursorColor: theme.colors.terminalCursorColor,
                                  selectionColor:
                                      theme.colors.terminalSelectionBackground,
                                  selectionForeground:
                                      theme.colors.terminalSelectionForeground,
                                  ansiPalette: theme.colors.terminalAnsiPalette,
                                  isCursorVisible: () =>
                                      widget.controller.cursorVisible &&
                                      _focusNode.hasFocus &&
                                      _cursorBlinkNotifier.value &&
                                      TickerMode.valuesOf(context).enabled,
                                ),
                              ),
                            ),
                          ),
                          for (final block in widget.controller.blocks)
                            Positioned(
                              left: widget.padding.left,
                              right: widget.padding.right,
                              top: widget.padding.top +
                                  block.startRow * _cellHeight,
                              height: block.rowSpan * _cellHeight,
                              child: Padding(
                                padding: block.padding,
                                child: block.widget,
                              ),
                            ),
                          if ((_touchSelectionActive || _isTouchPlatform) &&
                              widget.controller.hasSelection)
                            ..._buildSelectionHandles(theme),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildSelectionHandles(AdwThemeData theme) {
    final s = widget.controller.selectionStart;
    final e = widget.controller.selectionEnd;
    if (s == null || e == null || s == e) return const <Widget>[];
    final start = s <= e ? s : e;
    final end = s <= e ? e : s;
    final controls = AdwTextSelectionControls.forPlatform(context);
    final handleSize = controls.getHandleSize(_cellHeight);

    Widget buildHandle({
      required AdwTerminalPosition pos,
      required bool isStart,
    }) {
      final type = isStart
          ? TextSelectionHandleType.left
          : TextSelectionHandleType.right;
      final anchor = controls.getHandleAnchor(type, _cellHeight);
      final double x = widget.padding.left + pos.col * _cellWidth - anchor.dx;
      final double y =
          widget.padding.top + (pos.row + 1) * _cellHeight - anchor.dy;
      return Positioned(
        left: x,
        top: y,
        width: handleSize.width,
        height: handleSize.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (details) {
            _touchToolbarController.remove();
            _showMagnifierAt(details.globalPosition, pos);
          },
          onPanUpdate: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(details.globalPosition);
            final next = _hitTestCell(local);
            if (isStart) {
              widget.controller.setSelection(next, end);
            } else {
              widget.controller.setSelection(start, next);
            }
            _showMagnifierAt(details.globalPosition, next);
          },
          onPanEnd: (_) {
            _hideMagnifier();
            _showTouchSelectionToolbar();
          },
          onPanCancel: _hideMagnifier,
          child: controls.buildHandle(context, type, _cellHeight),
        ),
      );
    }

    return [
      buildHandle(pos: start, isStart: true),
      buildHandle(pos: end, isStart: false),
    ];
  }

  // --- TextInputClient (mobile soft keyboard) ---

  @override
  TextEditingValue? get currentTextEditingValue => TextEditingValue.empty;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  void updateEditingValue(TextEditingValue value) {
    if (value.text.isNotEmpty) {
      _sendInput(value.text);
      _textInputConnection?.setEditingState(TextEditingValue.empty);
    }
  }

  @override
  void performAction(TextInputAction action) {
    if (action == TextInputAction.newline || action == TextInputAction.done) {
      _sendInput('\r');
    }
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() => _textInputConnection = null;

  @override
  void didChangeInputControl(
    TextInputControl? oldControl,
    TextInputControl? newControl,
  ) {}

  @override
  void insertContent(KeyboardInsertedContent content) {}

  @override
  void insertTextPlaceholder(Size size) {}

  @override
  void removeTextPlaceholder() {}

  @override
  bool onFocusReceived() => false;

  @override
  void performSelector(String selectorName) {}

  @override
  void showToolbar() {}
}

class _AdwTerminalPainter extends CustomPainter {
  final AdwTerminalController controller;
  final TextStyle baseStyle;
  final double cellWidth;
  final double cellHeight;
  final EdgeInsets padding;
  final double viewportHeight;
  final double Function() getScrollOffset;
  final Color foreground;
  final Color background;
  final Color cursorColor;
  final Color selectionColor;
  final Color selectionForeground;
  final List<Color> ansiPalette;
  final bool Function() isCursorVisible;

  _AdwTerminalPainter({
    required Listenable repaint,
    required this.controller,
    required this.baseStyle,
    required this.cellWidth,
    required this.cellHeight,
    required this.padding,
    required this.viewportHeight,
    required this.getScrollOffset,
    required this.foreground,
    required this.background,
    required this.cursorColor,
    required this.selectionColor,
    required this.selectionForeground,
    required this.ansiPalette,
    required this.isCursorVisible,
  }) : super(repaint: repaint);

  Color _resolveColor(int? index, Color? rgb, Color fallback) {
    if (rgb != null) return rgb;
    if (index != null && index >= 0 && index < ansiPalette.length) {
      return ansiPalette[index];
    }
    return fallback;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final total = controller.totalLines;
    if (total == 0) return;

    final double scrollY = getScrollOffset();
    final int firstRow =
        ((scrollY - padding.top) / cellHeight).floor().clamp(0, total - 1);
    final int lastRow = ((scrollY + viewportHeight - padding.top) / cellHeight)
        .ceil()
        .clamp(firstRow, total - 1);

    final selStart = controller.selectionStart;
    final selEnd = controller.selectionEnd;
    AdwTerminalPosition? normStart;
    AdwTerminalPosition? normEnd;
    if (selStart != null && selEnd != null && selStart != selEnd) {
      if (selStart <= selEnd) {
        normStart = selStart;
        normEnd = selEnd;
      } else {
        normStart = selEnd;
        normEnd = selStart;
      }
    }

    final bgPaint = Paint();
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int r = firstRow; r <= lastRow; r++) {
      final double y = padding.top + r * cellHeight;
      final line = controller.lineAt(r);
      final List<TextSpan> spans = <TextSpan>[];
      final StringBuffer runBuf = StringBuffer();
      Color? runFg;
      bool runBold = false;
      bool runItalic = false;
      bool runUnderline = false;

      void flushRun() {
        if (runBuf.isEmpty) return;
        spans.add(
          TextSpan(
            text: runBuf.toString(),
            style: baseStyle.copyWith(
              color: runFg,
              fontWeight: runBold ? FontWeight.w700 : null,
              fontStyle: runItalic ? FontStyle.italic : null,
              decoration: runUnderline ? TextDecoration.underline : null,
            ),
          ),
        );
        runBuf.clear();
      }

      Color? bgRunColor;
      int bgRunStart = 0;

      void flushBgRun(int endCol) {
        if (bgRunColor != null && endCol > bgRunStart) {
          bgPaint.color = bgRunColor!;
          canvas.drawRect(
            Rect.fromLTWH(
              padding.left + bgRunStart * cellWidth,
              y,
              (endCol - bgRunStart) * cellWidth,
              cellHeight,
            ),
            bgPaint,
          );
        }
        bgRunColor = null;
      }

      for (int c = 0; c < line.length; c++) {
        final cell = line[c];
        final pos = AdwTerminalPosition(r, c);
        final bool isSelected = normStart != null &&
            normEnd != null &&
            pos >= normStart &&
            pos < normEnd;

        Color fg = _resolveColor(cell.fgIndex, cell.fgColor, foreground);
        Color? bg = cell.bgIndex != null || cell.bgColor != null
            ? _resolveColor(cell.bgIndex, cell.bgColor, background)
            : null;
        if (cell.inverse) {
          final tmp = fg;
          fg = bg ?? background;
          bg = tmp;
        }
        if (cell.dim) {
          fg = fg.withValues(alpha: 0.6);
        }
        if (isSelected) {
          fg = selectionForeground;
        }

        if (bg != bgRunColor) {
          flushBgRun(c);
          bgRunColor = bg;
          bgRunStart = c;
        }

        final bool sameStyle = runBuf.isNotEmpty &&
            runFg == fg &&
            runBold == cell.bold &&
            runItalic == cell.italic &&
            runUnderline == cell.underline;
        if (!sameStyle) {
          flushRun();
          runFg = fg;
          runBold = cell.bold;
          runItalic = cell.italic;
          runUnderline = cell.underline;
        }
        runBuf.write(cell.char);
      }
      flushBgRun(line.length);
      flushRun();

      if (normStart != null &&
          normEnd != null &&
          r >= normStart.row &&
          r <= normEnd.row) {
        final int selStartCol =
            (r == normStart.row ? normStart.col : 0).clamp(0, line.length);
        final int selEndCol = (r == normEnd.row ? normEnd.col : line.length)
            .clamp(0, line.length);
        if (selEndCol > selStartCol) {
          bgPaint.color = selectionColor;
          canvas.drawRect(
            Rect.fromLTWH(
              padding.left + selStartCol * cellWidth,
              y,
              (selEndCol - selStartCol) * cellWidth,
              cellHeight,
            ),
            bgPaint,
          );
        }
      }

      if (spans.isNotEmpty) {
        textPainter.text = TextSpan(children: spans);
        textPainter.layout();
        textPainter.paint(canvas, Offset(padding.left, y));
      }
    }

    if (isCursorVisible()) {
      final double cx = padding.left + controller.cursorCol * cellWidth;
      final double cy = padding.top + controller.absoluteCursorRow * cellHeight;
      bgPaint.color = cursorColor.withValues(alpha: 0.75);
      canvas.drawRect(Rect.fromLTWH(cx, cy, 2.0, cellHeight), bgPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AdwTerminalPainter oldDelegate) =>
      oldDelegate.controller != controller ||
      oldDelegate.baseStyle != baseStyle ||
      oldDelegate.viewportHeight != viewportHeight ||
      oldDelegate.foreground != foreground ||
      oldDelegate.background != background;
}
