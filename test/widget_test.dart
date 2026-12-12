import 'package:flutter/material.dart';
import 'package:flutter_gemini/flutter_gemini.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sicillian_defence/LoadBoard.dart';
import 'package:sicillian_defence/Validations.dart';
import 'package:sicillian_defence/main.dart';

void clearBoard() {
  LoadBoard.resetBoard();
  for (int i = 0; i < 8; i++) {
    for (int j = 0; j < 8; j++) {
      LoadBoard.pieces[i][j] = ['', Colors.transparent];
    }
  }
  LoadBoard.isCastle = List.generate(6, (_) => false);
}

void main() {
  setUpAll(() {
    Gemini.init(apiKey: 'test-key');
  });

  group('Chess Validation Rules', () {
    test('Initial board FEN and legal moves count for White', () {
      LoadBoard.resetBoard();
      expect(
        LoadBoard.toFen(),
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
      );
      final legalWhite = Validations.getAllLegalMoves(Colors.white);
      expect(legalWhite.length, 20); // 16 pawn moves + 4 knight moves
    });

    test('Both castling sides available independently when clear and safe', () {
      clearBoard();
      LoadBoard.pieces[7][4] = ['♚', Colors.white];
      LoadBoard.pieces[7][0] = ['♜', Colors.white];
      LoadBoard.pieces[7][7] = ['♜', Colors.white];
      LoadBoard.pieces[0][4] = ['♚', Colors.black];
      LoadBoard.isCastle = [false, false, false, true, true, true];
      LoadBoard.player = 1;

      LoadBoard.resetMoves();
      Validations.findPossibleMoves(7, 4);

      expect(LoadBoard.moves[7][2], 1); // Queenside castle
      expect(LoadBoard.moves[7][6], 1); // Kingside castle
    });

    test('Castling blocked through check or when rook is missing', () {
      clearBoard();
      LoadBoard.pieces[7][4] = ['♚', Colors.white];
      LoadBoard.pieces[7][7] = ['♜', Colors.white];
      // Rook on a1 missing even though isCastle[3] is true
      LoadBoard.pieces[0][4] = ['♚', Colors.black];
      // Black rook attacks f1 (7, 5)
      LoadBoard.pieces[2][5] = ['♜', Colors.black];
      LoadBoard.isCastle = [false, false, false, true, true, true];
      LoadBoard.player = 1;

      LoadBoard.resetMoves();
      Validations.findPossibleMoves(7, 4);

      expect(LoadBoard.moves[7][2], 0); // No queenside rook
      expect(LoadBoard.moves[7][6], 0); // f1 is attacked by black rook
    });

    test('En passant capture is valid and removes pawn', () {
      clearBoard();
      LoadBoard.pieces[7][4] = ['♚', Colors.white];
      LoadBoard.pieces[0][4] = ['♚', Colors.black];
      LoadBoard.pieces[3][4] = ['♙', Colors.white]; // e5
      LoadBoard.pieces[3][3] = ['♙', Colors.black]; // d5 just double-moved
      LoadBoard.enPassantRow = 2; // d6
      LoadBoard.enPassantCol = 3;
      LoadBoard.player = 1;

      LoadBoard.resetMoves();
      Validations.findPossibleMoves(3, 4);

      expect(LoadBoard.moves[2][3], 1); // e5xd6 en passant
    });

    test('King cannot step adjacent to enemy king', () {
      clearBoard();
      LoadBoard.pieces[4][4] = ['♚', Colors.white]; // e4
      LoadBoard.pieces[2][4] = ['♚', Colors.black]; // e6
      LoadBoard.pieces[3][4] = ['♙', Colors.black]; // e5 protected by black king
      LoadBoard.player = 1;

      LoadBoard.resetMoves();
      Validations.findPossibleMoves(4, 4);

      expect(LoadBoard.moves[3][4], 0); // Protected by black king
      expect(LoadBoard.moves[3][3], 0); // Adjacent to black king
      expect(LoadBoard.moves[3][5], 0); // Adjacent to black king
    });

    test('Stalemate vs Checkmate detection', () {
      // Classic stalemate: Black king on h8, White queen on g6, White king on f7
      clearBoard();
      LoadBoard.pieces[0][7] = ['♚', Colors.black];
      LoadBoard.pieces[2][6] = ['♛', Colors.white];
      LoadBoard.pieces[1][5] = ['♚', Colors.white];

      expect(Validations.isKingInCheck(Colors.black), false);
      expect(Validations.getAllLegalMoves(Colors.black), isEmpty);

      // Move queen to g7 -> Checkmate
      LoadBoard.pieces[2][6] = ['', Colors.transparent];
      LoadBoard.pieces[1][6] = ['♛', Colors.white];

      expect(Validations.isKingInCheck(Colors.black), true);
      expect(Validations.getAllLegalMoves(Colors.black), isEmpty);
    });
  });

  group('HomePage & 2-Player Board Widget Tests', () {
    testWidgets('HomePage opens 2-player board, makes move, and undoes cleanly',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const SicillianDefence());
      await tester.pumpAndSettle();

      expect(find.text('Sicilian Defence'), findsOneWidget);
      expect(find.text('Play with AI'), findsOneWidget);
      expect(find.text('Play with Player'), findsOneWidget);

      await tester.tap(find.text('Play with Player'));
      await tester.pumpAndSettle();

      expect(find.text("White's Turn"), findsOneWidget);

      // Tap e2 pawn (row 6, col 4 -> index 52) and move to e4 (row 4, col 4 -> index 36)
      final squares = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(GestureDetector),
      );
      expect(squares, findsNWidgets(64));

      await tester.tap(squares.at(52));
      await tester.pump();

      await tester.tap(squares.at(36));
      await tester.pumpAndSettle();

      expect(find.text("Black's Turn"), findsOneWidget);
      expect(find.text('1. e2-e4'), findsOneWidget);

      // Undo move
      await tester.tap(find.byTooltip('Undo Move'));
      await tester.pumpAndSettle();

      expect(find.text("White's Turn"), findsOneWidget);
    });

    test('resolveGeminiApiKey returns empty safely when dotenv is uninitialized',
        () {
      expect(resolveGeminiApiKey(), '');
    });

    testWidgets('AI mode prompts for API key cleanly when none is configured',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      LoadBoard.hasGeminiApiKey = false;

      await tester.pumpWidget(const SicillianDefence());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Play with AI'));
      await tester.pumpAndSettle();

      expect(find.text('API Key'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
