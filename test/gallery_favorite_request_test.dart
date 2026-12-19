import 'dart:async';
import 'package:eros_fe/network/favorite_mutation.dart';
import 'package:eros_fe/extension.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/favorite_server.dart';

class _Settings extends EhSettingService {
  // Skip preferences and plugin initialization in this networking test.
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _User extends UserController {
  @override
  int generation = 0;
  // Skip persistent profile setup for the synthetic test user.
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _Binding();
  late FavoriteServer server;
  final previousConfig = globalDioConfig;

  setUp(() async {
    Get.testMode = true;
    server = await FavoriteServer.start();
    Get.put(LocaleService());
    Get.put<EhSettingService>(_Settings());
    final user = Get.put<UserController>(_User());
    user.user.value = user.user.value.copyWith(
      memberId: '123'.oN,
      passHash: '0123456789abcdef0123456789abcdef'.oN,
    );
    Api.cacheOption = CacheOptions(store: MemCacheStore());
    globalDioConfig = server.config;
  });

  tearDown(() async {
    await server.close();
    globalDioConfig = previousConfig;
    Get.reset();
  });

  test(
    'reads nonempty uploaders by gallery ID from a partial response',
    () async {
      server.galleryMetadata = [
        {'gid': 3, 'uploader': '  Third  '},
        {'gid': 2, 'error': 'missing'},
        {'gid': 4, 'uploader': ' '},
        {'gid': 1, 'uploader': 'First'},
      ];
      expect(
        await Api.getGalleryUploaders([
          ['1', 'abc'],
          ['2', 'def'],
          ['3', 'ghi'],
          ['4', 'jkl'],
        ], baseUrl: server.origin),
        {'1': 'First', '3': 'Third'},
      );
    },
  );

  test('confirms add, move and removal against fresh server state', () async {
    expect((await galleryGetFavorite('1', 'token')).selectFavcat, isNull);
    await galleryAddFavorite('1', 'token', favcat: '0', favnote: 'a & 中文');
    expect(server.category, '0');
    expect(server.note, 'a & 中文');
    await galleryAddFavorite('1', 'token', favcat: '9');
    expect(server.category, '9');
    await galleryAddFavorite('1', 'token');
    expect(server.category, isNull);
    expect(server.reads, 3);
  });

  test('saved POST with lost response is confirmed without replay', () async {
    server.disconnectAfterSave = true;
    const note = '  中文 + &=\nsecond line  ';
    await galleryAddFavorite('1', 'token', favcat: '3', favnote: note);
    expect(server.writes, hasLength(1));
    expect(server.note, note);
    expect(server.details, 1);
    expect(server.reads, 1);
  });

  test('HTTP 200 without the requested change fails', () async {
    server.category = '1';
    server.response = FavoriteWrite.reject;
    await expectLater(
      galleryAddFavorite('1', 'token', favcat: '2'),
      throwsException,
    );
    await expectLater(galleryAddFavorite('1', 'token'), throwsException);
    expect(server.category, '1');
  });

  test('403 stops and disconnect triggers only fresh detail reads', () async {
    for (final mode in [FavoriteWrite.httpError, FavoriteWrite.disconnect]) {
      server.response = mode;
      await expectLater(
        galleryAddFavorite('1', 'token', favcat: '2'),
        throwsException,
      );
    }
    expect(server.reads, 0);
    expect(server.details, 3);
    expect(server.writes, hasLength(2));
    expect(server.category, isNull);
  });

  test('login HTML cannot confirm a removal', () async {
    server.showLoginPage = true;
    await expectLater(galleryAddFavorite('1', 'token'), throwsException);
  });

  Matcher fails(FavoriteMutationFailure reason) => throwsA(
    isA<FavoriteMutationException>().having((e) => e.failure, 'reason', reason),
  );

  test('delayed visibility needs three reads and one write', () async {
    server.staleDetails = 2;
    await galleryAddFavorite('1', 't', favcat: '1');
    expect([server.writes.length, server.details, server.reads], [1, 3, 1]);
  });

  test('popup disagreement and unknown detail never confirm', () async {
    server.popupCategory = '3';
    await expectLater(
      galleryAddFavorite('1', 't', favcat: '1'),
      fails(FavoriteMutationFailure.unconfirmed),
    );
    server.detailBody =
        '<span id="fav"><div></div></span><a id="favoritelink">Add to Favorites</a>';
    await expectLater(
      galleryAddFavorite('1', 't'),
      fails(FavoriteMutationFailure.unconfirmed),
    );
    expect([server.writes.length, server.details, server.reads], [2, 6, 3]);
  });

  test(
    'rejects bad categories and distinguishes login, refusal and challenge',
    () async {
      await expectLater(
        galleryAddFavorite('1', 't', favcat: 'l'),
        throwsArgumentError,
      );
      for (final (code, location, body, failure) in [
        (401, null, '', FavoriteMutationFailure.authentication),
        (302, '/bounce_login.php', '', FavoriteMutationFailure.authentication),
        (
          200,
          null,
          '<form id="login"></form>',
          FavoriteMutationFailure.authentication,
        ),
        (403, null, '', FavoriteMutationFailure.rejected),
        (
          503,
          null,
          '<title>Just a moment</title>',
          FavoriteMutationFailure.rejected,
        ),
      ]) {
        server.submitStatus = code;
        server.submitLocation = location;
        server.submitBody = body;
        await expectLater(galleryAddFavorite('1', 't'), fails(failure));
      }
      expect(server.details, 0);
      expect(server.writes, hasLength(5));
    },
  );

  test('408 and 5xx each allow read-back but never replay', () async {
    server.category = '2';
    for (final status in [408, 503]) {
      server.submitStatus = status;
      await galleryAddFavorite('1', 't', favcat: '2');
    }
    expect([server.writes.length, server.details, server.reads], [2, 2, 2]);
  });

  test('one gid is locked while another proceeds', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    server.beforeWriteResponse = (gid) async {
      if (gid == '1') {
        entered.complete();
        await release.future;
      }
    };
    final first = galleryAddFavorite('1', 't', favcat: '1');
    await entered.future;
    await expectLater(
      galleryAddFavorite('1', 't'),
      fails(FavoriteMutationFailure.busy),
    );
    await galleryAddFavorite('2', 't', favcat: '2');
    expect(server.category, '2');
    release.complete();
    await first;
    expect(server.category, '1');
    expect(server.writes, hasLength(2));
  });

  test(
    'account changes, same-account relogin and site changes abort confirmation',
    () async {
      final user = Get.find<UserController>() as _User;
      final settings = Get.find<EhSettingService>();
      for (final change in <void Function()>[
        () => user.generation++,
        () => user.user.value = user.user.value.copyWith(memberId: '456'.oN),
        () => settings.isSiteEx.value = true,
      ]) {
        server.beforeDetail = () async => change();
        await expectLater(
          galleryAddFavorite('1', 't', favcat: '1'),
          fails(FavoriteMutationFailure.accountChanged),
        );
      }
      expect([server.writes.length, server.details, server.reads], [3, 3, 0]);
    },
  );

  test('total timeout cancels a slow confirmation and releases gid', () async {
    final release = Completer<void>();
    server.beforeDetail = () => release.future;
    await expectLater(
      galleryAddFavorite(
        '1',
        't',
        favcat: '1',
        timeout: const Duration(seconds: 3),
      ),
      fails(FavoriteMutationFailure.unconfirmed),
    );
    expect(server.details, 1);
    release.complete();
    await galleryAddFavorite('1', 't');
    expect(server.writes, hasLength(2));
    expect(server.reads, 0);
  });

  test(
    'text forms preserve repeated keys, empty values and special characters',
    () async {
      const value = ' 中文 + &=\nsecond ';
      expect(await actionDeleteUserTag(usertags: ['12', '34']), isTrue);
      expect(server.forms.last['modify_usertags[]'], ['12', '34']);
      await postEhProfile(paramMap: {'name': value, 'empty': ''});
      expect(server.forms.last, {
        'name': [value],
        'empty': [''],
      });
      await postArchiverLocalDownload(
        '/archiver.php',
        dltype: 'org',
        dlcheck: 'a+b',
      );
      expect(server.forms.last, {
        'dltype': ['org'],
        'dlcheck': ['a+b'],
      });
      await postArchiverRemoteDownload('/archiver.php', '1280');
      expect(server.forms.last['hathdl_xres'], ['1280']);
      server.formLocation = '/g/1/t/';
      expect(
        await postComment(
          gid: '1',
          token: 't',
          comment: value,
          isEdit: true,
          commentId: '42',
        ),
        isTrue,
      );
      expect(server.forms.last, {
        'commenttext_edit': [value],
        'edit_comment': ['42'],
      });
      server.formLocation = 'https://forums.e-hentai.org/index.php';
      expect(await postComment(gid: '1', token: 't', comment: value), isFalse);
      expect(server.forms.last['commenttext_new'], [value]);
      expect(await actionDeleteUserTag(usertags: ['12']), isFalse);
      expect(
        server.contentTypes,
        everyElement('application/x-www-form-urlencoded'),
      );
    },
  );
}
