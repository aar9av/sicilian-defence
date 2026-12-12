// ignore_for_file: file_names

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_gemini/flutter_gemini.dart';
import 'LoadBoard.dart';
import 'Validations.dart';

class _BoardSnapshot {
  final List<List<dynamic>> pieces;
  final int player;
  final List<bool> isCastle;
  final int? enPassantRow;
  final int? enPassantCol;
  final int? lastMoveFromRow;
  final int? lastMoveFromCol;
  final int? lastMoveToRow;
  final int? lastMoveToCol;
  final int halfMoveClock;
  final int fullMoveNumber;
  final List<String> deadWhitePieces;
  final List<String> deadBlackPieces;
  final int chkX;
  final int chkY;
  final List<String> moveHistory;

  _BoardSnapshot({
    required this.pieces,
    required this.player,
    required this.isCastle,
    required this.enPassantRow,
    required this.enPassantCol,
    required this.lastMoveFromRow,
    required this.lastMoveFromCol,
    required this.lastMoveToRow,
    required this.lastMoveToCol,
    required this.halfMoveClock,
    required this.fullMoveNumber,
    required this.deadWhitePieces,
    required this.deadBlackPieces,
    required this.chkX,
    required this.chkY,
    required this.moveHistory,
  });
}

class Board extends StatefulWidget {
  final bool isAI;

  const Board({super.key, required this.isAI});

  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> {
  static const List<String> _preferredGeminiModels = [
    'models/gemini-3.5-flash',
    'models/gemini-3.5-flash-lite',
    'models/gemini-3-flash-preview',
    'models/gemini-flash-latest',
  ];

  static const Map<String, int> _pieceValues = {
    '♛': 9,
    '♜': 5,
    '♝': 3,
    '♞': 3,
    '♙': 1,
  };

  bool isLoading = false;
  bool isAIThinking = false;
  bool isPromoting = false;
  bool isGameOver = false;
  String? aiInitError;
  String? gameOverTitle;
  String? gameOverMessage;

  List<String> deadBlackPieces = [];
  List<String> deadWhitePieces = [];
  List<String> moveHistory = [];
  final List<_BoardSnapshot> _undoStack = [];

  int chkX = -1, chkY = -1;
  String aiStatusText = 'Ready';
  String _activeGeminiModel = _preferredGeminiModels.first;
  Gemini get gemini => Gemini.instance;

  @override
  void initState() {
    super.initState();
    LoadBoard.resetBoard();
    isLoading = widget.isAI;
    if (widget.isAI) {
      trainAI();
    }
  }

  // ---------------------------------------------------------------------------
  // Game State & Move Execution
  // ---------------------------------------------------------------------------

  _BoardSnapshot _captureSnapshot() {
    return _BoardSnapshot(
      pieces: LoadBoard.clonePieces(),
      player: LoadBoard.player,
      isCastle: List<bool>.from(LoadBoard.isCastle),
      enPassantRow: LoadBoard.enPassantRow,
      enPassantCol: LoadBoard.enPassantCol,
      lastMoveFromRow: LoadBoard.lastMoveFromRow,
      lastMoveFromCol: LoadBoard.lastMoveFromCol,
      lastMoveToRow: LoadBoard.lastMoveToRow,
      lastMoveToCol: LoadBoard.lastMoveToCol,
      halfMoveClock: LoadBoard.halfMoveClock,
      fullMoveNumber: LoadBoard.fullMoveNumber,
      deadWhitePieces: List<String>.from(deadWhitePieces),
      deadBlackPieces: List<String>.from(deadBlackPieces),
      chkX: chkX,
      chkY: chkY,
      moveHistory: List<String>.from(moveHistory),
    );
  }

  void _restoreSnapshot(_BoardSnapshot snapshot) {
    LoadBoard.restorePieces(snapshot.pieces);
    LoadBoard.player = snapshot.player;
    LoadBoard.isCastle = List<bool>.from(snapshot.isCastle);
    LoadBoard.enPassantRow = snapshot.enPassantRow;
    LoadBoard.enPassantCol = snapshot.enPassantCol;
    LoadBoard.lastMoveFromRow = snapshot.lastMoveFromRow;
    LoadBoard.lastMoveFromCol = snapshot.lastMoveFromCol;
    LoadBoard.lastMoveToRow = snapshot.lastMoveToRow;
    LoadBoard.lastMoveToCol = snapshot.lastMoveToCol;
    LoadBoard.halfMoveClock = snapshot.halfMoveClock;
    LoadBoard.fullMoveNumber = snapshot.fullMoveNumber;
    LoadBoard.x = -1;
    LoadBoard.y = -1;
    LoadBoard.isPieceSelected = false;
    LoadBoard.resetMoves();

    deadWhitePieces = List<String>.from(snapshot.deadWhitePieces);
    deadBlackPieces = List<String>.from(snapshot.deadBlackPieces);
    chkX = snapshot.chkX;
    chkY = snapshot.chkY;
    moveHistory = List<String>.from(snapshot.moveHistory);
    isGameOver = false;
    gameOverTitle = null;
    gameOverMessage = null;
  }

  void _undoMove() {
    if (isAIThinking || isPromoting || _undoStack.isEmpty) return;

    setState(() {
      if (widget.isAI) {
        // Undo AI's move and human's previous move to return to White's turn.
        while (_undoStack.isNotEmpty) {
          final snap = _undoStack.removeLast();
          _restoreSnapshot(snap);
          if (LoadBoard.player % 2 == 1) break;
        }
        aiStatusText = 'Your turn';
      } else {
        final snap = _undoStack.removeLast();
        _restoreSnapshot(snap);
      }
    });
  }

  void _resetGameState() {
    LoadBoard.resetBoard();
    deadWhitePieces.clear();
    deadBlackPieces.clear();
    moveHistory.clear();
    _undoStack.clear();
    chkX = -1;
    chkY = -1;
    isGameOver = false;
    isAIThinking = false;
    isPromoting = false;
    gameOverTitle = null;
    gameOverMessage = null;
    aiStatusText = 'Ready';
  }

  Future<void> _onSquareTap(int i, int j) async {
    if (isGameOver || isAIThinking || isPromoting) return;
    if (widget.isAI && LoadBoard.player % 2 == 0) return;

    final Color turnColor = LoadBoard.currentTurnColor();

    if (LoadBoard.isPieceSelected && LoadBoard.moves[i][j] == 1) {
      final int fromX = LoadBoard.x;
      final int fromY = LoadBoard.y;
      final String uciMove =
          LoadBoard.toUciSquare(fromX, fromY) + LoadBoard.toUciSquare(i, j);

      await _executeMove(fromX, fromY, i, j);

      if (widget.isAI && !isGameOver && mounted) {
        await _playAIMove(uciMove);
      }
      return;
    }

    final String tappedPiece = LoadBoard.pieces[i][j][0] as String;
    final Color tappedColor = LoadBoard.pieces[i][j][1] as Color;

    if (tappedPiece.isNotEmpty && tappedColor == turnColor) {
      if (LoadBoard.isPieceSelected && LoadBoard.x == i && LoadBoard.y == j) {
        setState(() {
          LoadBoard.isPieceSelected = false;
          LoadBoard.x = -1;
          LoadBoard.y = -1;
          LoadBoard.resetMoves();
        });
      } else {
        setState(() {
          LoadBoard.resetMoves();
          LoadBoard.x = i;
          LoadBoard.y = j;
          LoadBoard.isPieceSelected = true;
          Validations.findPossibleMoves(i, j);
        });
      }
    } else if (LoadBoard.isPieceSelected) {
      setState(() {
        LoadBoard.isPieceSelected = false;
        LoadBoard.x = -1;
        LoadBoard.y = -1;
        LoadBoard.resetMoves();
      });
    }
  }

  Future<void> _executeMove(
    int fromX,
    int fromY,
    int toX,
    int toY, {
    String? aiPromotionPiece,
  }) async {
    _undoStack.add(_captureSnapshot());

    final String movingSymbol = LoadBoard.pieces[fromX][fromY][0] as String;
    final Color movingColor = LoadBoard.pieces[fromX][fromY][1] as Color;

    dynamic captured = LoadBoard.pieces[toX][toY];
    final bool isEnPassant = movingSymbol == '♙' &&
        fromY != toY &&
        (captured[0] as String).isEmpty &&
        LoadBoard.enPassantRow == toX &&
        LoadBoard.enPassantCol == toY;

    if (isEnPassant) {
      captured = LoadBoard.pieces[fromX][toY];
      LoadBoard.pieces[fromX][toY] = ['', Colors.transparent];
    }

    // Execute primary piece displacement
    LoadBoard.pieces[toX][toY] = [movingSymbol, movingColor];
    LoadBoard.pieces[fromX][fromY] = ['', Colors.transparent];

    // Update castling rook movement & rights
    final bool isCastleMove =
        movingSymbol == '♚' && (fromY - toY).abs() == 2;
    _updateCastlingState(fromX, fromY, toX, toY);

    // Update en passant target square
    if (movingSymbol == '♙' && (fromX - toX).abs() == 2) {
      LoadBoard.enPassantRow = (fromX + toX) ~/ 2;
      LoadBoard.enPassantCol = fromY;
    } else {
      LoadBoard.enPassantRow = null;
      LoadBoard.enPassantCol = null;
    }

    // Update halfmove / fullmove clocks
    final bool isCapture = (captured[0] as String).isNotEmpty;
    if (movingSymbol == '♙' || isCapture) {
      LoadBoard.halfMoveClock = 0;
    } else {
      LoadBoard.halfMoveClock++;
    }
    if (movingColor == Colors.black) {
      LoadBoard.fullMoveNumber++;
    }

    LoadBoard.lastMoveFromRow = fromX;
    LoadBoard.lastMoveFromCol = fromY;
    LoadBoard.lastMoveToRow = toX;
    LoadBoard.lastMoveToCol = toY;

    if (isCapture) {
      _recordDeadPiece(captured);
    }

    LoadBoard.isPieceSelected = false;
    LoadBoard.x = -1;
    LoadBoard.y = -1;
    LoadBoard.resetMoves();

    // Refresh board before potential promotion dialog
    setState(() {});

    String promotionSuffix = '';
    if (movingSymbol == '♙' && (toX == 0 || toX == 7)) {
      if (aiPromotionPiece != null) {
        LoadBoard.pieces[toX][toY][0] = aiPromotionPiece;
        promotionSuffix = '=$aiPromotionPiece';
      } else {
        final String chosen = await _showPromotionDialog(toX, toY, movingColor);
        LoadBoard.pieces[toX][toY][0] = chosen;
        promotionSuffix = '=$chosen';
      }
    }

    if (!mounted) return;

    // Advance turn
    LoadBoard.player++;
    final Color nextTurnColor = LoadBoard.currentTurnColor();

    // Check / Checkmate / Stalemate evaluation
    final bool opponentInCheck = Validations.isKingInCheck(nextTurnColor);
    if (opponentInCheck) {
      final (int, int)? kingPos = Validations.findKingPosition(nextTurnColor);
      chkX = kingPos?.$1 ?? -1;
      chkY = kingPos?.$2 ?? -1;
    } else {
      chkX = -1;
      chkY = -1;
    }

    final List<String> opponentLegalMoves =
        Validations.getAllLegalMoves(nextTurnColor);
    final bool insufficientMaterial = Validations.isInsufficientMaterial();

    String notation;
    if (isCastleMove) {
      notation = toY == 6 ? 'O-O' : 'O-O-O';
    } else {
      final String fromSq = LoadBoard.toUciSquare(fromX, fromY);
      final String toSq = LoadBoard.toUciSquare(toX, toY);
      final String sep = isCapture ? '×' : '-';
      notation = '$fromSq$sep$toSq$promotionSuffix';
    }

    if (opponentLegalMoves.isEmpty && opponentInCheck) {
      notation += '#';
    } else if (opponentInCheck) {
      notation += '+';
    }
    moveHistory.add(notation);

    setState(() {});

    if (opponentLegalMoves.isEmpty) {
      if (opponentInCheck) {
        final String winner = movingColor == Colors.white ? 'White' : 'Black';
        _finishGame(
          title: 'Checkmate!',
          message: widget.isAI && winner == 'Black'
              ? 'Gemini AI wins by checkmate.'
              : '$winner wins by checkmate!',
        );
      } else {
        _finishGame(
          title: 'Stalemate',
          message: 'Draw — no legal moves remaining.',
        );
      }
    } else if (insufficientMaterial) {
      _finishGame(
        title: 'Draw',
        message: 'Insufficient material to force checkmate.',
      );
    }
  }

  void _updateCastlingState(int fromX, int fromY, int toX, int toY) {
    if (LoadBoard.pieces[toX][toY][0] == '♚' && (fromY - toY).abs() == 2) {
      if (toY == 2) {
        LoadBoard.pieces[toX][0] = ['', Colors.transparent];
        LoadBoard.pieces[toX][3] = ['♜', LoadBoard.pieces[toX][toY][1]];
      } else if (toY == 6) {
        LoadBoard.pieces[toX][7] = ['', Colors.transparent];
        LoadBoard.pieces[toX][5] = ['♜', LoadBoard.pieces[toX][toY][1]];
      }
    }

    // Revoke castling if king or rook moves from its original square
    if (fromX == 0 && fromY == 0) LoadBoard.isCastle[0] = false;
    if (fromX == 0 && fromY == 4) LoadBoard.isCastle[1] = false;
    if (fromX == 0 && fromY == 7) LoadBoard.isCastle[2] = false;
    if (fromX == 7 && fromY == 0) LoadBoard.isCastle[3] = false;
    if (fromX == 7 && fromY == 4) LoadBoard.isCastle[4] = false;
    if (fromX == 7 && fromY == 7) LoadBoard.isCastle[5] = false;

    // Also revoke castling if a corner rook is captured on its original square
    if (toX == 0 && toY == 0) LoadBoard.isCastle[0] = false;
    if (toX == 0 && toY == 7) LoadBoard.isCastle[2] = false;
    if (toX == 7 && toY == 0) LoadBoard.isCastle[3] = false;
    if (toX == 7 && toY == 7) LoadBoard.isCastle[5] = false;
  }

  void _recordDeadPiece(dynamic piece) {
    final String symbol = piece[0] as String;
    final Color color = piece[1] as Color;
    if (symbol.isEmpty) return;

    if (color == Colors.black) {
      deadBlackPieces.add(symbol);
      deadBlackPieces.sort(
        (a, b) => (_pieceValues[b] ?? 0).compareTo(_pieceValues[a] ?? 0),
      );
    } else {
      deadWhitePieces.add(symbol);
      deadWhitePieces.sort(
        (a, b) => (_pieceValues[b] ?? 0).compareTo(_pieceValues[a] ?? 0),
      );
    }
  }

  Future<String> _showPromotionDialog(int i, int j, Color pieceColor) async {
    isPromoting = true;
    const List<String> pieces = ['♛', '♜', '♝', '♞'];
    const List<String> labels = ['Queen', 'Rook', 'Bishop', 'Knight'];

    final String? result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Color(0xFF334155)),
            ),
            title: const Text(
              'Promote Pawn',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: SizedBox(
              width: 240,
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: List.generate(4, (index) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(dialogContext, pieces[index]),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF475569)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            pieces[index],
                            style: TextStyle(
                              fontSize: 44,
                              color: pieceColor == Colors.white
                                  ? Colors.white
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            labels[index],
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      },
    );

    isPromoting = false;
    return result ?? '♛';
  }

  void _finishGame({required String title, required String message}) {
    setState(() {
      isGameOver = true;
      gameOverTitle = title;
      gameOverMessage = message;
    });

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          title: Row(
            children: [
              const Icon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B)),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Text(
            '$message\nTotal moves: ${(moveHistory.length / 2).ceil()}',
            style: const TextStyle(color: Color(0xFFCBD5E1), height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                Navigator.pop(context);
              },
              child: const Text(
                'Home',
                style: TextStyle(color: Color(0xFF94A3B8)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: const Color(0xFF0F172A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                setState(_resetGameState);
              },
              child: const Text(
                'New Game',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Gemini AI Integration
  // ---------------------------------------------------------------------------

  String _extractCandidateText(Candidates? candidate) {
    final parts = candidate?.content?.parts;
    if (parts == null || parts.isEmpty) {
      return candidate?.output ?? '';
    }
    return parts
        .map((p) => p.text ?? '')
        .where((t) => t.isNotEmpty)
        .join('\n')
        .trim();
  }

  bool _isUsableTextModel(GeminiModel model) {
    final name = model.name ?? '';
    final methods = model.supportedGenerationMethods ?? const [];
    if (!name.contains('gemini') || !methods.contains('generateContent')) {
      return false;
    }
    const excludedTokens = [
      '-tts',
      '-image',
      'nano-banana',
      'robotics',
      'computer-use',
      'transcribe',
      'embedding',
      'aqa',
      'omni',
    ];
    for (final token in excludedTokens) {
      if (name.contains(token)) return false;
    }
    return true;
  }

  Future<void> trainAI() async {
    if (!LoadBoard.hasGeminiApiKey) {
      setState(() {
        isLoading = false;
        aiInitError =
            'No Gemini API key configured.\nTap "API Key" to enter your key and play vs AI.';
        aiStatusText = 'API Key Needed';
      });
      return;
    }

    setState(() {
      isLoading = true;
      aiInitError = null;
      aiStatusText = 'Connecting to Gemini...';
    });

    try {
      String? workingModel;
      Object? lastError;

      for (final model in _preferredGeminiModels) {
        try {
          final response = await gemini.text(
            'Reply ONLY with "READY".',
            modelName: model,
            generationConfig: GenerationConfig(temperature: 0.1),
          );
          if (_extractCandidateText(response).isNotEmpty) {
            workingModel = model;
            break;
          }
        } catch (e) {
          lastError = e;
        }
      }

      if (workingModel == null) {
        final availableModels = await gemini.listModels();
        for (final m in availableModels.where(_isUsableTextModel)) {
          try {
            final response = await gemini.text(
              'Reply ONLY with "READY".',
              modelName: m.name,
              generationConfig: GenerationConfig(temperature: 0.1),
            );
            if (_extractCandidateText(response).isNotEmpty) {
              workingModel = m.name;
              break;
            }
          } catch (e) {
            lastError = e;
          }
        }
        if (workingModel == null && lastError != null) {
          throw lastError;
        }
      }

      if (!mounted) return;
      setState(() {
        if (workingModel != null) {
          _activeGeminiModel = workingModel;
        }
        isLoading = false;
        aiStatusText = 'Your turn (White)';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        aiInitError =
            'Unable to connect to Gemini AI.\nPlease check your internet connection or API key in .env.';
        aiStatusText = 'AI Offline';
      });
    }
  }

  Future<void> _playAIMove(String lastHumanMove) async {
    final List<String> legalBlackMoves =
        Validations.getAllLegalMoves(Colors.black);
    if (legalBlackMoves.isEmpty) return;

    setState(() {
      isAIThinking = true;
      aiStatusText = 'Gemini is thinking...';
    });

    String? chosenMove;
    String? rejectedMove;

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final String rawResponse = await callAI(
          attempt == 0 ? lastHumanMove : (rejectedMove ?? lastHumanMove),
          attempt > 0,
          lastHumanMove: lastHumanMove,
          legalMoves: legalBlackMoves,
        );
        final String extracted = _extractUciMove(rawResponse);
        if (!isUnvalidMove(extracted)) {
          chosenMove = extracted;
          break;
        }
        rejectedMove = extracted.isEmpty ? rawResponse.trim() : extracted;
      } catch (e) {
        if (attempt == 2) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Gemini request failed — playing a legal fallback move.',
                ),
                backgroundColor: Color(0xFF334155),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
      }
    }

    if (!mounted) return;

    bool usedFallback = false;
    if (chosenMove == null) {
      chosenMove = _pickFallbackMove(legalBlackMoves);
      usedFallback = true;
    }

    final int fromRow = 56 - chosenMove.codeUnitAt(1);
    final int fromCol = chosenMove.codeUnitAt(0) - 97;
    final int toRow = 56 - chosenMove.codeUnitAt(3);
    final int toCol = chosenMove.codeUnitAt(2) - 97;

    String? aiPromo;
    if (chosenMove.length == 5) {
      aiPromo = _promotionSymbolFromChar(chosenMove[4]);
    } else if (LoadBoard.pieces[fromRow][fromCol][0] == '♙' && toRow == 7) {
      aiPromo = '♛';
    }

    await _executeMove(
      fromRow,
      fromCol,
      toRow,
      toCol,
      aiPromotionPiece: aiPromo,
    );

    if (!mounted) return;
    setState(() {
      isAIThinking = false;
      aiStatusText = usedFallback
          ? 'Fallback: $chosenMove'
          : 'Played: $chosenMove';
    });
  }

  Future<String> callAI(
    String move,
    bool isUnvalid, {
    String? lastHumanMove,
    List<String>? legalMoves,
  }) async {
    final List<String> allowed =
        legalMoves ?? Validations.getAllLegalMoves(Colors.black);
    final String fen = LoadBoard.toFen();
    final String boardText = LoadBoard.toAsciiBoard();

    final StringBuffer prompt = StringBuffer()
      ..writeln('You are playing chess as Black.')
      ..writeln('Current FEN: $fen')
      ..writeln('Board (lowercase = Black, uppercase = White):')
      ..writeln(boardText);

    if (moveHistory.isNotEmpty) {
      prompt.writeln('Moves played so far: ${moveHistory.join(' ')}');
    }
    if (lastHumanMove != null) {
      prompt.writeln('White just played: $lastHumanMove');
    }
    if (isUnvalid) {
      prompt.writeln(
        'IMPORTANT: Your previous move "$move" is ILLEGAL. Choose strictly from the legal moves list below.',
      );
    }
    prompt
      ..writeln('Legal moves for Black: ${allowed.join(', ')}')
      ..writeln(
        'Choose the strongest legal move for Black. Reply with ONLY one UCI move from the legal moves list above (e.g. c7c5, e7e5, or e2e1q for promotion). Do not include any explanation.',
      );

    final Candidates? response = await gemini.chat(
      [
        Content(
          role: 'user',
          parts: [Parts(text: prompt.toString())],
        ),
      ],
      modelName: _activeGeminiModel,
      systemPrompt:
          'You are a chess grandmaster playing Black. Output strictly one legal UCI move from the provided list, with no extra text.',
      generationConfig: GenerationConfig(temperature: 0.2),
    );

    final String output = _extractCandidateText(response);
    if (output.isEmpty) {
      throw Exception('Empty response from Gemini');
    }
    return output;
  }

  String _extractUciMove(String raw) {
    final String cleaned = raw.trim().toLowerCase();
    final RegExpMatch? match =
        RegExp(r'\b([a-h][1-8][a-h][1-8][qrbn]?)\b').firstMatch(cleaned);
    if (match != null) {
      return match.group(1)!;
    }
    return cleaned.replaceAll(RegExp(r'[^a-h1-8qrbn]'), '');
  }

  String _promotionSymbolFromChar(String ch) {
    switch (ch.toLowerCase()) {
      case 'r':
        return '♜';
      case 'b':
        return '♝';
      case 'n':
        return '♞';
      default:
        return '♛';
    }
  }

  String _pickFallbackMove(List<String> legalMoves) {
    // Prefer capture moves if available, otherwise pick a central/random legal move
    final List<String> captures = [];
    for (final move in legalMoves) {
      final int toRow = 56 - move.codeUnitAt(3);
      final int toCol = move.codeUnitAt(2) - 97;
      if ((LoadBoard.pieces[toRow][toCol][0] as String).isNotEmpty) {
        captures.add(move);
      }
    }
    final random = Random();
    if (captures.isNotEmpty) {
      return captures[random.nextInt(captures.length)];
    }
    return legalMoves[random.nextInt(legalMoves.length)];
  }

  bool isUnvalidMove(String move) {
    if (move.length != 4 && move.length != 5) {
      return true;
    }
    if (move.codeUnitAt(0) < 97 || move.codeUnitAt(0) > 104) return true;
    if (move.codeUnitAt(1) < 49 || move.codeUnitAt(1) > 56) return true;
    if (move.codeUnitAt(2) < 97 || move.codeUnitAt(2) > 104) return true;
    if (move.codeUnitAt(3) < 49 || move.codeUnitAt(3) > 56) return true;
    if (move.length == 5 && !'qrbn'.contains(move[4])) return true;

    final int fromRow = 56 - move.codeUnitAt(1);
    final int fromCol = move.codeUnitAt(0) - 97;
    final int toRow = 56 - move.codeUnitAt(3);
    final int toCol = move.codeUnitAt(2) - 97;

    if (LoadBoard.pieces[fromRow][fromCol][1] != Colors.black) {
      return true;
    }

    final int savedPlayer = LoadBoard.player;
    LoadBoard.player = 2; // Ensure Black move validation
    LoadBoard.resetMoves();
    Validations.findPossibleMoves(fromRow, fromCol);
    final bool isValid = LoadBoard.moves[toRow][toCol] == 1;
    LoadBoard.resetMoves();
    LoadBoard.player = savedPlayer;

    return !isValid;
  }

  // ---------------------------------------------------------------------------
  // UI Builders
  // ---------------------------------------------------------------------------

  int _materialScore(List<String> capturedByOpponent) {
    int sum = 0;
    for (final p in capturedByOpponent) {
      sum += _pieceValues[p] ?? 0;
    }
    return sum;
  }

  void _confirmNewGame() {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          title: const Text(
            'Start New Game?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'This will reset the current board and move history.',
            style: TextStyle(color: Color(0xFFCBD5E1)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFF94A3B8)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                setState(_resetGameState);
              },
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isWhiteTurn = LoadBoard.player % 2 == 1;
    final int whiteAdvantage =
        _materialScore(deadBlackPieces) - _materialScore(deadWhitePieces);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          ),
        ),
        child: SafeArea(
          child: isLoading
              ? _buildLoadingView()
              : aiInitError != null
                  ? _buildErrorView()
                  : Column(
                      children: [
                        _buildTopBar(isWhiteTurn),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          child: _buildPlayerCard(
                            title: widget.isAI ? 'Gemini AI' : 'Player 2 (Black)',
                            subtitle: widget.isAI ? aiStatusText : (isWhiteTurn ? 'Waiting' : 'Active turn'),
                            isBlackPlayer: true,
                            isActive: !isGameOver && !isWhiteTurn,
                            isThinking: isAIThinking,
                            capturedPieces: deadWhitePieces,
                            advantage: whiteAdvantage < 0 ? -whiteAdvantage : 0,
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final double boardSize = min(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  );
                                  return _buildChessBoard(boardSize);
                                },
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          child: _buildPlayerCard(
                            title: widget.isAI ? 'You (White)' : 'Player 1 (White)',
                            subtitle: isGameOver
                                ? (gameOverTitle ?? 'Game Over')
                                : (isWhiteTurn ? 'Active turn' : 'Waiting'),
                            isBlackPlayer: false,
                            isActive: !isGameOver && isWhiteTurn,
                            isThinking: false,
                            capturedPieces: deadBlackPieces,
                            advantage: whiteAdvantage > 0 ? whiteAdvantage : 0,
                          ),
                        ),
                        _buildMoveHistoryBar(),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildLoadingView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: const CircularProgressIndicator(
              color: Color(0xFFF59E0B),
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Preparing Gemini AI...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Setting up your opponent',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
          ),
        ],
      ),
    );
  }

  Future<void> _showApiKeyDialog() async {
    final controller = TextEditingController();
    final String? enteredKey = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          title: const Text(
            'Enter Gemini API Key',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: TextField(
            controller: controller,
            obscureText: true,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Paste your Gemini API key',
              hintStyle: const TextStyle(color: Color(0xFF64748B)),
              filled: true,
              fillColor: const Color(0xFF0F172A),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF334155)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFF94A3B8)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: const Color(0xFF0F172A),
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text(
                'Save & Retry',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (enteredKey != null && enteredKey.isNotEmpty && mounted) {
      LoadBoard.hasGeminiApiKey = true;
      Gemini.reInitialize(apiKey: enteredKey);
      await trainAI();
    }
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF334155)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: Color(0xFFF87171),
                size: 48,
              ),
              const SizedBox(height: 14),
              Text(
                aiInitError ?? 'Connection error',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Back',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF475569)),
                    ),
                    onPressed: _showApiKeyDialog,
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: const Text('API Key'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: const Color(0xFF0F172A),
                    ),
                    onPressed: trainAI,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isWhiteTurn) {
    final bool inCheck = chkX != -1 && chkY != -1;
    final String statusLabel = isGameOver
        ? (gameOverTitle ?? 'Game Over')
        : inCheck
            ? 'CHECK!'
            : (isWhiteTurn ? "White's Turn" : "Black's Turn");

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            color: Colors.white,
            tooltip: 'Back',
          ),
          Expanded(
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: inCheck
                      ? const Color(0xFF7F1D1D)
                      : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: inCheck
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF334155),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isWhiteTurn ? Colors.white : const Color(0xFF0F172A),
                        border: Border.all(color: const Color(0xFF94A3B8)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        color: inCheck ? const Color(0xFFFCA5A5) : Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed:
                (_undoStack.isNotEmpty && !isAIThinking && !isPromoting)
                    ? _undoMove
                    : null,
            icon: const Icon(Icons.undo_rounded),
            color: Colors.white,
            disabledColor: const Color(0xFF475569),
            tooltip: 'Undo Move',
          ),
          IconButton(
            onPressed: isAIThinking ? null : _confirmNewGame,
            icon: const Icon(Icons.refresh_rounded),
            color: Colors.white,
            disabledColor: const Color(0xFF475569),
            tooltip: 'New Game',
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerCard({
    required String title,
    required String subtitle,
    required bool isBlackPlayer,
    required bool isActive,
    required bool isThinking,
    required List<String> capturedPieces,
    required int advantage,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? const Color(0xFFF59E0B) : const Color(0xFF334155),
          width: isActive ? 1.6 : 1,
        ),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withOpacity(0.15),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isBlackPlayer
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF475569)),
            ),
            child: Center(
              child: isThinking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFF59E0B),
                      ),
                    )
                  : Icon(
                      widget.isAI && isBlackPlayer
                          ? Icons.auto_awesome_rounded
                          : Icons.person_rounded,
                      size: 20,
                      color: isBlackPlayer
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF0F172A),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (advantage > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF334155),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$advantage',
                          style: const TextStyle(
                            color: Color(0xFFFDE68A),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isActive
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (capturedPieces.isNotEmpty)
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF94A3B8).withOpacity(0.22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(
                    capturedPieces.join(''),
                    style: TextStyle(
                      fontSize: 18,
                      color: isBlackPlayer ? Colors.white : Colors.black,
                      shadows: isBlackPlayer
                          ? const [
                              Shadow(color: Colors.black54, blurRadius: 2),
                            ]
                          : const [
                              Shadow(color: Colors.white70, blurRadius: 2),
                            ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChessBoard(double boardSize) {
    const double borderWidth = 1.5;
    const double framePadding = 16;
    final double innerSize = max(0.0, boardSize - borderWidth * 2);
    final double gridSize = max(0.0, innerSize - framePadding * 2);
    final double squareSize = gridSize / 8;

    return Container(
      width: boardSize,
      height: boardSize,
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155), width: borderWidth),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildFileLabels(framePadding),
          Expanded(
            child: Row(
              children: [
                _buildRankLabels(framePadding),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: GridView.builder(
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 8,
                        ),
                        itemCount: 64,
                        itemBuilder: (context, index) =>
                            _buildSquare(index, squareSize),
                      ),
                    ),
                  ),
                ),
                _buildRankLabels(framePadding),
              ],
            ),
          ),
          _buildFileLabels(framePadding),
        ],
      ),
    );
  }

  Widget _buildFileLabels(double framePadding) {
    return SizedBox(
      height: framePadding,
      child: Row(
        children: [
          SizedBox(width: framePadding),
          ...List.generate(8, (col) {
            return Expanded(
              child: Center(
                child: Text(
                  String.fromCharCode('A'.codeUnitAt(0) + col),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ),
            );
          }),
          SizedBox(width: framePadding),
        ],
      ),
    );
  }

  Widget _buildRankLabels(double framePadding) {
    return SizedBox(
      width: framePadding,
      child: Column(
        children: List.generate(8, (row) {
          return Expanded(
            child: Center(
              child: Text(
                '${8 - row}',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildSquare(int index, double squareSize) {
    final int i = index ~/ 8;
    final int j = index % 8;
    final String pieceSymbol = LoadBoard.pieces[i][j][0] as String;
    final Color pieceColor = LoadBoard.pieces[i][j][1] as Color;

    final bool isSelected =
        LoadBoard.isPieceSelected && LoadBoard.x == i && LoadBoard.y == j;
    final bool isValidMove = LoadBoard.moves[i][j] == 1;
    final bool isCaptureTarget = isValidMove && pieceSymbol.isNotEmpty;
    final bool isKingInCheck = chkX == i && chkY == j;
    final bool isLastMove =
        (LoadBoard.lastMoveFromRow == i && LoadBoard.lastMoveFromCol == j) ||
            (LoadBoard.lastMoveToRow == i && LoadBoard.lastMoveToCol == j);

    Color squareColor = LoadBoard.getSquareColor(index);
    if (isKingInCheck) {
      squareColor = const Color(0xFFDC2626);
    } else if (isSelected) {
      squareColor = const Color(0xFF0EA5E9).withOpacity(0.55);
    } else if (isLastMove) {
      squareColor = Color.alphaBlend(
        const Color(0xFFF59E0B).withOpacity(0.32),
        squareColor,
      );
    }

    return GestureDetector(
      onTap: () => _onSquareTap(i, j),
      child: Container(
        decoration: BoxDecoration(
          color: squareColor,
          border: isSelected
              ? Border.all(color: const Color(0xFFFDE047), width: 2)
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isValidMove && !isCaptureTarget)
              Container(
                height: squareSize * 0.30,
                width: squareSize * 0.30,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withOpacity(0.32),
                  shape: BoxShape.circle,
                ),
              ),
            if (isCaptureTarget)
              Container(
                margin: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFEF4444).withOpacity(0.85),
                    width: 2.8,
                  ),
                ),
              ),
            if (pieceSymbol.isNotEmpty)
              Center(
                child: Text(
                  pieceSymbol,
                  style: TextStyle(
                    fontSize: squareSize * 0.68,
                    height: 1.05,
                    color: pieceColor == Colors.white
                        ? Colors.white
                        : const Color(0xFF0F172A),
                    shadows: pieceColor == Colors.white
                        ? const [
                            Shadow(
                              color: Color(0xAA0F172A),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ]
                        : const [
                            Shadow(
                              color: Color(0x55FFFFFF),
                              blurRadius: 1.5,
                              offset: Offset(0, 0.5),
                            ),
                          ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoveHistoryBar() {
    return Container(
      height: 38,
      margin: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B).withOpacity(0.85),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: moveHistory.isEmpty
          ? const Center(
              child: Text(
                'Tap a White piece to make the opening move',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
            )
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: (moveHistory.length / 2).ceil(),
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, turnIdx) {
                final int whiteIdx = turnIdx * 2;
                final int blackIdx = whiteIdx + 1;
                final String whiteMove = moveHistory[whiteIdx];
                final String blackMove =
                    blackIdx < moveHistory.length ? moveHistory[blackIdx] : '';

                return Center(
                  child: Text(
                    '${turnIdx + 1}. $whiteMove${blackMove.isNotEmpty ? '  $blackMove' : ''}',
                    style: TextStyle(
                      color: blackIdx >= moveHistory.length - 1
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFFCBD5E1),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              },
            ),
    );
  }
}
