// ignore_for_file: file_names

import 'package:flutter/material.dart';

class LoadBoard {
  static List<List<dynamic>> pieces =
      List.generate(8, (_) => List.generate(8, (_) => ['', Colors.transparent]));
  static List<List<int>> moves = List.generate(8, (_) => List<int>.filled(8, 0));
  static int x = -1, y = -1;
  static bool isPieceSelected = false;

  /// Odd = White's turn, Even = Black's turn.
  static int player = 1;

  /// [blackQueenRook, blackKing, blackKingRook, whiteQueenRook, whiteKing, whiteKingRook]
  static List<bool> isCastle = List.generate(6, (_) => true);

  /// Target square available for en passant capture on the current turn.
  static int? enPassantRow;
  static int? enPassantCol;

  /// Coordinates of the most recent move for board highlighting.
  static int? lastMoveFromRow;
  static int? lastMoveFromCol;
  static int? lastMoveToRow;
  static int? lastMoveToCol;

  static int halfMoveClock = 0;
  static int fullMoveNumber = 1;
  static bool hasGeminiApiKey = false;

  static const Color lightSquareColor = Color(0xFFE6ECF0);
  static const Color darkSquareColor = Color(0xFF546E7A);

  static Color getSquareColor(int index) {
    final int i = index ~/ 8;
    final int j = index % 8;
    final bool isLight = (i + j) % 2 == 0;
    return isLight ? lightSquareColor : darkSquareColor;
  }

  static Color getSquereColor(int index) => getSquareColor(index);

  static String getPieceValue(int i, int j) {
    if ((i == 0 || i == 7) && (j == 0 || j == 7)) {
      return '♜';
    } else if ((i == 0 || i == 7) && (j == 1 || j == 6)) {
      return '♞';
    } else if ((i == 0 || i == 7) && (j == 2 || j == 5)) {
      return '♝';
    } else if ((i == 0 && j == 3) || (i == 7 && j == 3)) {
      return '♛';
    } else if ((i == 0 && j == 4) || (i == 7 && j == 4)) {
      return '♚';
    } else if (i == 1 || i == 6) {
      return '♙';
    }
    return '';
  }

  static Color getPieceColor(int i) {
    if (i == 0 || i == 1) {
      return Colors.black;
    }
    if (i == 6 || i == 7) {
      return Colors.white;
    }
    return Colors.transparent;
  }

  static void resetBoard() {
    for (int i = 0; i < 8; ++i) {
      for (int j = 0; j < 8; ++j) {
        pieces[i][j] = [getPieceValue(i, j), getPieceColor(i)];
      }
    }
    resetMoves();
    x = -1;
    y = -1;
    isPieceSelected = false;
    player = 1;
    isCastle = List.generate(6, (_) => true);
    enPassantRow = null;
    enPassantCol = null;
    lastMoveFromRow = null;
    lastMoveFromCol = null;
    lastMoveToRow = null;
    lastMoveToCol = null;
    halfMoveClock = 0;
    fullMoveNumber = 1;
  }

  static void resetMoves() {
    for (int i = 0; i < 8; ++i) {
      moves[i] = List<int>.filled(8, 0);
    }
  }

  static List<List<dynamic>> clonePieces() {
    return List.generate(
      8,
      (i) => List.generate(8, (j) => [pieces[i][j][0], pieces[i][j][1]]),
    );
  }

  static void restorePieces(List<List<dynamic>> snapshot) {
    for (int i = 0; i < 8; ++i) {
      for (int j = 0; j < 8; ++j) {
        pieces[i][j] = [snapshot[i][j][0], snapshot[i][j][1]];
      }
    }
  }

  static Color currentTurnColor() =>
      player % 2 == 1 ? Colors.white : Colors.black;

  static String toUciSquare(int row, int col) {
    return String.fromCharCode(col + 97) + String.fromCharCode(56 - row);
  }

  static String toFen() {
    final buffer = StringBuffer();
    for (int i = 0; i < 8; i++) {
      int emptyCount = 0;
      for (int j = 0; j < 8; j++) {
        final String symbol = pieces[i][j][0] as String;
        final Color color = pieces[i][j][1] as Color;
        if (symbol.isEmpty) {
          emptyCount++;
        } else {
          if (emptyCount > 0) {
            buffer.write(emptyCount);
            emptyCount = 0;
          }
          buffer.write(_pieceToFenChar(symbol, color));
        }
      }
      if (emptyCount > 0) {
        buffer.write(emptyCount);
      }
      if (i < 7) buffer.write('/');
    }

    buffer.write(player % 2 == 1 ? ' w ' : ' b ');

    final castling = StringBuffer();
    if (isCastle[4] &&
        isCastle[5] &&
        pieces[7][4][0] == '♚' &&
        pieces[7][4][1] == Colors.white &&
        pieces[7][7][0] == '♜' &&
        pieces[7][7][1] == Colors.white) {
      castling.write('K');
    }
    if (isCastle[4] &&
        isCastle[3] &&
        pieces[7][4][0] == '♚' &&
        pieces[7][4][1] == Colors.white &&
        pieces[7][0][0] == '♜' &&
        pieces[7][0][1] == Colors.white) {
      castling.write('Q');
    }
    if (isCastle[1] &&
        isCastle[2] &&
        pieces[0][4][0] == '♚' &&
        pieces[0][4][1] == Colors.black &&
        pieces[0][7][0] == '♜' &&
        pieces[0][7][1] == Colors.black) {
      castling.write('k');
    }
    if (isCastle[1] &&
        isCastle[0] &&
        pieces[0][4][0] == '♚' &&
        pieces[0][4][1] == Colors.black &&
        pieces[0][0][0] == '♜' &&
        pieces[0][0][1] == Colors.black) {
      castling.write('q');
    }
    buffer.write(castling.isEmpty ? '-' : castling.toString());

    if (enPassantRow != null && enPassantCol != null) {
      buffer.write(' ${toUciSquare(enPassantRow!, enPassantCol!)}');
    } else {
      buffer.write(' -');
    }

    buffer.write(' $halfMoveClock $fullMoveNumber');
    return buffer.toString();
  }

  static String toAsciiBoard() {
    final buffer = StringBuffer();
    for (int i = 0; i < 8; i++) {
      buffer.write('${8 - i} ');
      for (int j = 0; j < 8; j++) {
        final String symbol = pieces[i][j][0] as String;
        final Color color = pieces[i][j][1] as Color;
        buffer.write(symbol.isEmpty ? '.' : _pieceToFenChar(symbol, color));
        if (j < 7) buffer.write(' ');
      }
      buffer.writeln();
    }
    buffer.write('  a b c d e f g h');
    return buffer.toString();
  }

  static String _pieceToFenChar(String symbol, Color color) {
    String ch;
    switch (symbol) {
      case '♙':
        ch = 'p';
        break;
      case '♜':
        ch = 'r';
        break;
      case '♞':
        ch = 'n';
        break;
      case '♝':
        ch = 'b';
        break;
      case '♛':
        ch = 'q';
        break;
      case '♚':
        ch = 'k';
        break;
      default:
        ch = '.';
    }
    return color == Colors.white ? ch.toUpperCase() : ch;
  }
}
