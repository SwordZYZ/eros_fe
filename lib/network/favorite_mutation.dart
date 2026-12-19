import 'dart:async';

import 'package:dio/dio.dart';

import 'text_form.dart';

bool isNetworkFavoriteCategory(String category) =>
    category.length == 1 &&
    category.codeUnitAt(0) >= 0x30 &&
    category.codeUnitAt(0) <= 0x39;

enum FavoriteMutationFailure {
  rejected,
  authentication,
  unconfirmed,
  accountChanged,
  busy,
}

enum FavoriteMutationPhase { submit, confirmation }

class FavoriteMutationException implements Exception {
  const FavoriteMutationException(
    this.failure, {
    this.statusCode,
    this.phase = FavoriteMutationPhase.submit,
  });

  final FavoriteMutationFailure failure;
  final int? statusCode;
  final FavoriteMutationPhase phase;

  String get diagnostic =>
      'favorite ${phase.name}: ${failure.name}, status=${statusCode ?? "unknown"}';

  @override
  String toString() => diagnostic;
}

/// null is unknown; an empty category is an explicit server-side removal.
class FavoriteServerSnapshot {
  const FavoriteServerSnapshot({
    required this.category,
    this.title = '',
    this.note,
  });

  final String? category;
  final String title;
  final String? note;
}

String normalizeFavoriteNote(String value) =>
    value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

void checkFavoriteResponse(
  Response<dynamic> response,
  FavoriteMutationPhase phase,
) {
  final body = response.data is String ? response.data as String : '';
  final status = response.statusCode ?? 0;
  if (isLoginResponse(response)) {
    throw FavoriteMutationException(
      FavoriteMutationFailure.authentication,
      phase: phase,
      statusCode: response.statusCode,
    );
  }
  if ((status >= 400 && status < 500 && status != 408) ||
      body.contains('Favorites update refused') ||
      body.contains('Request forbidden by administrative rules') ||
      body.contains('cf-chl-') ||
      body.contains('<title>Just a moment')) {
    throw FavoriteMutationException(
      FavoriteMutationFailure.rejected,
      phase: phase,
      statusCode: response.statusCode,
    );
  }
  if (status < 200 || status >= 300) {
    throw FavoriteMutationException(
      FavoriteMutationFailure.unconfirmed,
      phase: phase,
      statusCode: status,
    );
  }
}

/// POST once. An uncertain delivery may be resolved only by fresh server reads.
Future<FavoriteServerSnapshot> confirmFavoriteMutation({
  required String category,
  String note = '',
  required Future<void> Function() submit,
  required Future<FavoriteServerSnapshot> Function() readBack,
  void Function()? checkAccount,
  Future<void> Function(Duration)? wait,
}) async {
  if (category != 'favdel' && !isNetworkFavoriteCategory(category)) {
    throw ArgumentError.value(category, 'category');
  }
  checkAccount?.call();
  int? submissionStatus;
  try {
    await submit();
  } on FavoriteMutationException catch (error) {
    if (error.failure != FavoriteMutationFailure.unconfirmed) {
      rethrow;
    }
    submissionStatus = error.statusCode;
  } on TimeoutException {
    // The server may have saved before the response was lost.
  }
  final delay = wait ?? (duration) => Future<void>.delayed(duration);
  const pauses = [
    Duration.zero,
    Duration(milliseconds: 400),
    Duration(seconds: 1),
  ];
  final expected = category == 'favdel' ? '' : category;
  for (final pause in pauses) {
    if (pause != Duration.zero) {
      await delay(pause);
    }
    checkAccount?.call();
    try {
      final snapshot = await readBack();
      checkAccount?.call();
      if (snapshot.category == expected &&
          (expected.isEmpty ||
              (snapshot.note != null &&
                  normalizeFavoriteNote(snapshot.note!) ==
                      normalizeFavoriteNote(note)))) {
        return snapshot;
      }
    } on FavoriteMutationException catch (error) {
      if (error.failure != FavoriteMutationFailure.unconfirmed) {
        rethrow;
      }
    } on Exception {
      // An unreadable page is unknown, never an implicit removal.
    }
  }
  checkAccount?.call();
  throw FavoriteMutationException(
    FavoriteMutationFailure.unconfirmed,
    phase: FavoriteMutationPhase.confirmation,
    statusCode: submissionStatus,
  );
}
