// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'LoadBoard.dart';

class Validations {
  static void findPossibleMoves(int i, int j) {
    if (!isValidSquare(i, j)) return;
    if (LoadBoard.pieces[i][j][0] == '') return;
    if ((LoadBoard.player % 2 == 0 &&
            LoadBoard.pieces[i][j][1] == Colors.white) ||
        (LoadBoard.player % 2 == 1 &&
            LoadBoard.pieces[i][j][1] == Colors.black)) {
      return;
    }

    _generatePseudoLegalMoves(i, j, includeCastling: true);
    chkForKingCheck(i, j);
  }

  static void _generatePseudoLegalMoves(
    int i,
    int j, {
    required bool includeCastling,
  }) {
    final String piece = LoadBoard.pieces[i][j][0] as String;
    if (piece == '♙') {
      findPossibleMovesPawn(i, j);
    } else if (piece == '♜') {
      findPossibleMovesRook(i, j);
    } else if (piece == '♞') {
      findPossibleMovesKnight(i, j);
    } else if (piece == '♝') {
      findPossibleMovesBishop(i, j);
    } else if (piece == '♚') {
      if (includeCastling) {
        findPossibleMovesKing(i, j);
      } else {
        findKingAttackSquares(i, j);
      }
    } else if (piece == '♛') {
      findPossibleMovesQueen(i, j);
    }
  }

  static void findPossibleMovesPawn(int i, int j) {
    final Color myColor = LoadBoard.pieces[i][j][1] as Color;
    final int chance = myColor == Colors.black ? 1 : -1;

    if (isValidSquare(i + chance, j) &&
        LoadBoard.pieces[i + chance][j][0] == '') {
      LoadBoard.moves[i + chance][j] = 1;
      if ((i == 1 && chance == 1) || (i == 6 && chance == -1)) {
        if (isValidSquare(i + 2 * chance, j) &&
            LoadBoard.pieces[i + 2 * chance][j][0] == '') {
          LoadBoard.moves[i + 2 * chance][j] = 1;
        }
      }
    }

    for (final int dj in [-1, 1]) {
      final int ni = i + chance;
      final int nj = j + dj;
      if (!isValidSquare(ni, nj)) continue;

      if (LoadBoard.pieces[ni][nj][0] != '' &&
          LoadBoard.pieces[ni][nj][1] != myColor) {
        LoadBoard.moves[ni][nj] = 1;
      } else if (LoadBoard.enPassantRow == ni &&
          LoadBoard.enPassantCol == nj &&
          LoadBoard.pieces[i][nj][0] == '♙' &&
          LoadBoard.pieces[i][nj][1] != myColor) {
        LoadBoard.moves[ni][nj] = 1;
      }
    }
  }

  static void findPawnAttackSquares(int i, int j) {
    final int chance = LoadBoard.pieces[i][j][1] == Colors.black ? 1 : -1;
    for (final int dj in [-1, 1]) {
      final int ni = i + chance;
      final int nj = j + dj;
      if (isValidSquare(ni, nj)) {
        LoadBoard.moves[ni][nj] = 1;
      }
    }
  }

  static void findPossibleMovesRook(int i, int j) {
    final int chance = LoadBoard.pieces[i][j][1] == Colors.black ? 1 : -1;
    const List<List<int>> directions = [
      [-1, 0],
      [1, 0],
      [0, -1],
      [0, 1],
    ];
    for (final dir in directions) {
      int x = i + dir[0];
      int y = j + dir[1];
      while (isValidSquare(x, y)) {
        if (updateMoveIfEmptyOrOpponent(x, y, chance)) break;
        x += dir[0];
        y += dir[1];
      }
    }
  }

  static void findPossibleMovesKnight(int i, int j) {
    final int chance = LoadBoard.pieces[i][j][1] == Colors.black ? 1 : -1;
    final List<List<int>> knightMoves = [
      [i - 2, j - 1],
      [i - 2, j + 1],
      [i - 1, j - 2],
      [i - 1, j + 2],
      [i + 1, j - 2],
      [i + 1, j + 2],
      [i + 2, j - 1],
      [i + 2, j + 1],
    ];
    for (final move in knightMoves) {
      if (isValidSquare(move[0], move[1])) {
        updateMoveIfEmptyOrOpponent(move[0], move[1], chance);
      }
    }
  }

  static void findPossibleMovesBishop(int i, int j) {
    final int chance = LoadBoard.pieces[i][j][1] == Colors.black ? 1 : -1;
    const List<List<int>> directions = [
      [-1, -1],
      [-1, 1],
      [1, -1],
      [1, 1],
    ];
    for (final dir in directions) {
      int x = i + dir[0];
      int y = j + dir[1];
      while (isValidSquare(x, y)) {
        if (updateMoveIfEmptyOrOpponent(x, y, chance)) break;
        x += dir[0];
        y += dir[1];
      }
    }
  }

  static void findPossibleMovesQueen(int i, int j) {
    findPossibleMovesRook(i, j);
    findPossibleMovesBishop(i, j);
  }

  static void findKingAttackSquares(int i, int j) {
    for (int dx = -1; dx <= 1; dx++) {
      for (int dy = -1; dy <= 1; dy++) {
        if (dx == 0 && dy == 0) continue;
        final int ni = i + dx;
        final int nj = j + dy;
        if (isValidSquare(ni, nj)) {
          if (LoadBoard.pieces[ni][nj][0] == '' ||
              LoadBoard.pieces[ni][nj][1] != LoadBoard.pieces[i][j][1]) {
            LoadBoard.moves[ni][nj] = 1;
          }
        }
      }
    }
  }

  static void findPossibleMovesKing(int i, int j) {
    findKingAttackSquares(i, j);

    final Color kingColor = LoadBoard.pieces[i][j][1] as Color;
    final Color opponentColor =
        kingColor == Colors.white ? Colors.black : Colors.white;

    // Black castling from (0, 4)
    if (kingColor == Colors.black && i == 0 && j == 4) {
      if (LoadBoard.isCastle[1] &&
          LoadBoard.isCastle[0] &&
          LoadBoard.pieces[0][0][0] == '♜' &&
          LoadBoard.pieces[0][0][1] == Colors.black &&
          LoadBoard.pieces[0][1][0] == '' &&
          LoadBoard.pieces[0][2][0] == '' &&
          LoadBoard.pieces[0][3][0] == '' &&
          !isSquareAttacked(0, 4, opponentColor) &&
          !isSquareAttacked(0, 3, opponentColor) &&
          !isSquareAttacked(0, 2, opponentColor)) {
        LoadBoard.moves[0][2] = 1;
      }
      if (LoadBoard.isCastle[1] &&
          LoadBoard.isCastle[2] &&
          LoadBoard.pieces[0][7][0] == '♜' &&
          LoadBoard.pieces[0][7][1] == Colors.black &&
          LoadBoard.pieces[0][5][0] == '' &&
          LoadBoard.pieces[0][6][0] == '' &&
          !isSquareAttacked(0, 4, opponentColor) &&
          !isSquareAttacked(0, 5, opponentColor) &&
          !isSquareAttacked(0, 6, opponentColor)) {
        LoadBoard.moves[0][6] = 1;
      }
    }

    // White castling from (7, 4)
    if (kingColor == Colors.white && i == 7 && j == 4) {
      if (LoadBoard.isCastle[4] &&
          LoadBoard.isCastle[3] &&
          LoadBoard.pieces[7][0][0] == '♜' &&
          LoadBoard.pieces[7][0][1] == Colors.white &&
          LoadBoard.pieces[7][1][0] == '' &&
          LoadBoard.pieces[7][2][0] == '' &&
          LoadBoard.pieces[7][3][0] == '' &&
          !isSquareAttacked(7, 4, opponentColor) &&
          !isSquareAttacked(7, 3, opponentColor) &&
          !isSquareAttacked(7, 2, opponentColor)) {
        LoadBoard.moves[7][2] = 1;
      }
      if (LoadBoard.isCastle[4] &&
          LoadBoard.isCastle[5] &&
          LoadBoard.pieces[7][7][0] == '♜' &&
          LoadBoard.pieces[7][7][1] == Colors.white &&
          LoadBoard.pieces[7][5][0] == '' &&
          LoadBoard.pieces[7][6][0] == '' &&
          !isSquareAttacked(7, 4, opponentColor) &&
          !isSquareAttacked(7, 5, opponentColor) &&
          !isSquareAttacked(7, 6, opponentColor)) {
        LoadBoard.moves[7][6] = 1;
      }
    }
  }

  static bool isValidSquare(int i, int j) {
    return i >= 0 && i < 8 && j >= 0 && j < 8;
  }

  static bool updateMoveIfEmptyOrOpponent(int i, int j, int chance) {
    if (LoadBoard.pieces[i][j][0] == '') {
      LoadBoard.moves[i][j] = 1;
      return false;
    } else {
      final int oppositePieceChance =
          LoadBoard.pieces[i][j][1] == Colors.black ? 1 : -1;
      if (chance + oppositePieceChance == 0) {
        LoadBoard.moves[i][j] = 1;
      }
      return true;
    }
  }

  static void chkForKingCheck(int i, int j) {
    final Color movingColor = LoadBoard.pieces[i][j][1] as Color;
    final List<List<int>> temp = List.generate(
      8,
      (x) => List<int>.from(LoadBoard.moves[x]),
    );

    for (int x = 0; x < 8; ++x) {
      for (int y = 0; y < 8; ++y) {
        if (temp[x][y] == 1) {
          final dynamic capturedTarget = LoadBoard.pieces[x][y];
          final bool isEnPassantCapture =
              LoadBoard.pieces[i][j][0] == '♙' &&
              y != j &&
              capturedTarget[0] == '' &&
              LoadBoard.enPassantRow == x &&
              LoadBoard.enPassantCol == y;
          final dynamic enPassantPawn =
              isEnPassantCapture ? LoadBoard.pieces[i][y] : null;

          LoadBoard.pieces[x][y] = LoadBoard.pieces[i][j];
          LoadBoard.pieces[i][j] = ['', Colors.transparent];
          if (isEnPassantCapture) {
            LoadBoard.pieces[i][y] = ['', Colors.transparent];
          }

          if (isKingInCheck(movingColor)) {
            temp[x][y] = 0;
          }

          LoadBoard.pieces[i][j] = LoadBoard.pieces[x][y];
          LoadBoard.pieces[x][y] = capturedTarget;
          if (isEnPassantCapture) {
            LoadBoard.pieces[i][y] = enPassantPawn;
          }
        }
      }
    }
    LoadBoard.moves = temp;
  }

  static (int, int)? findKingPosition(Color kingColor) {
    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        if (LoadBoard.pieces[i][j][0] == '♚' &&
            LoadBoard.pieces[i][j][1] == kingColor) {
          return (i, j);
        }
      }
    }
    return null;
  }

  static bool isSquareAttacked(int targetRow, int targetCol, Color byColor) {
    final List<List<int>> savedMoves = List.generate(
      8,
      (x) => List<int>.from(LoadBoard.moves[x]),
    );

    LoadBoard.resetMoves();
    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        if (LoadBoard.pieces[i][j][0] != '' &&
            LoadBoard.pieces[i][j][1] == byColor) {
          canPieceAttackPosition(i, j);
        }
      }
    }

    final bool attacked = LoadBoard.moves[targetRow][targetCol] == 1;
    LoadBoard.moves = savedMoves;
    return attacked;
  }

  static bool isKingInCheck(Color kingColor) {
    final (int, int)? kingPos = findKingPosition(kingColor);
    if (kingPos == null) return false;
    final Color opponentColor =
        kingColor == Colors.white ? Colors.black : Colors.white;
    return isSquareAttacked(kingPos.$1, kingPos.$2, opponentColor);
  }

  static void canPieceAttackPosition(int i, int j) {
    final String piece = LoadBoard.pieces[i][j][0] as String;
    if (piece == '♙') {
      findPawnAttackSquares(i, j);
    } else if (piece == '♜') {
      findPossibleMovesRook(i, j);
    } else if (piece == '♞') {
      findPossibleMovesKnight(i, j);
    } else if (piece == '♝') {
      findPossibleMovesBishop(i, j);
    } else if (piece == '♚') {
      findKingAttackSquares(i, j);
    } else if (piece == '♛') {
      findPossibleMovesQueen(i, j);
    }
  }

  static List<String> getAllLegalMoves(Color color) {
    final int savedPlayer = LoadBoard.player;
    final List<List<int>> savedMoves = List.generate(
      8,
      (x) => List<int>.from(LoadBoard.moves[x]),
    );

    LoadBoard.player = color == Colors.white ? 1 : 2;
    final List<String> legalMoves = [];

    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        if (LoadBoard.pieces[i][j][0] != '' &&
            LoadBoard.pieces[i][j][1] == color) {
          LoadBoard.resetMoves();
          findPossibleMoves(i, j);
          for (int ti = 0; ti < 8; ti++) {
            for (int tj = 0; tj < 8; tj++) {
              if (LoadBoard.moves[ti][tj] == 1) {
                legalMoves.add(
                  LoadBoard.toUciSquare(i, j) + LoadBoard.toUciSquare(ti, tj),
                );
              }
            }
          }
        }
      }
    }

    LoadBoard.player = savedPlayer;
    LoadBoard.moves = savedMoves;
    return legalMoves;
  }

  static bool isInsufficientMaterial() {
    final List<(String, Color, int, int)> whitePieces = [];
    final List<(String, Color, int, int)> blackPieces = [];

    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        final String symbol = LoadBoard.pieces[i][j][0] as String;
        final Color color = LoadBoard.pieces[i][j][1] as Color;
        if (symbol.isEmpty || symbol == '♚') continue;
        if (color == Colors.white) {
          whitePieces.add((symbol, color, i, j));
        } else {
          blackPieces.add((symbol, color, i, j));
        }
      }
    }

    if (whitePieces.isEmpty && blackPieces.isEmpty) return true;
    if (whitePieces.isEmpty &&
        blackPieces.length == 1 &&
        (blackPieces[0].$1 == '♝' || blackPieces[0].$1 == '♞')) {
      return true;
    }
    if (blackPieces.isEmpty &&
        whitePieces.length == 1 &&
        (whitePieces[0].$1 == '♝' || whitePieces[0].$1 == '♞')) {
      return true;
    }
    if (whitePieces.length == 1 &&
        blackPieces.length == 1 &&
        whitePieces[0].$1 == '♝' &&
        blackPieces[0].$1 == '♝') {
      final bool whiteBishopSquare =
          (whitePieces[0].$3 + whitePieces[0].$4) % 2 == 0;
      final bool blackBishopSquare =
          (blackPieces[0].$3 + blackPieces[0].$4) % 2 == 0;
      return whiteBishopSquare == blackBishopSquare;
    }
    return false;
  }
}
