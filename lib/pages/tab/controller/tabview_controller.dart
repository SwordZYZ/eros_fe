import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/tag_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/app_dio/http_transformer.dart' show cachedFavoriteResponse;
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/favorite_mutation.dart';
import 'package:eros_fe/network/request.dart' show favoriteSession;
import 'package:eros_fe/pages/controller/fav_controller.dart';
import 'package:eros_fe/pages/controller/favorite_sel_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/fetch_list.dart';
import 'package:eros_fe/utils/app_cupertino_localizations_delegate.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../comm.dart';
import 'enum.dart';

const CupertinoDynamicColor _kClearButtonColor =
    CupertinoDynamicColor.withBrightness(
  color: Color(0xFF636366),
  darkColor: Color(0xFFAEAEB2),
);

abstract class TabViewController extends GetxController {
  // 当前页码
  // final _curPage = (-1).obs;
  // int get curPage => _curPage.value;
  // set curPage(int val) => _curPage.value = val;

  final TagController tagController = Get.find();

  String get listViewId => 'listViewId';

  // 最大页码
  int? maxPage = 1;

  final RxInt _nextPage = (-1).obs;
  int get nextPage => _nextPage.value;
  set nextPage(int? val) => _nextPage.value = val ?? -1;

  final RxInt _prevPage = (-1).obs;
  int get prevPage => _prevPage.value;
  set prevPage(int? val) => _prevPage.value = val ?? -1;

  // 下一页
  final RxString _nextGid = ''.obs;
  String get nextGid => _nextGid.value;
  set nextGid(String? value) => _nextGid.value = value ?? '';

  // 上一页
  final RxString _prevGid = ''.obs;
  String get prevGid => _prevGid.value;
  set prevGid(String? value) => _prevGid.value = value ?? '';

  String get next => '${nextPage > 0 ? nextPage : nextGid}';

  String get prev => '${prevPage > -1 ? prevPage : prevGid}';

  final _afterJump = false.obs;
  bool get afterJump => _afterJump.value;
  set afterJump(bool value) => _afterJump.value = value;

  final TextEditingController pageTextEditController = TextEditingController();

  final TextEditingController gidTextEditController = TextEditingController();

  final TextEditingController jumpOrSeekTextEditController =
      TextEditingController();
  final gidNode = FocusNode();

  String? heroTag;

  CancelToken? cancelToken = CancelToken();

  bool ownsResultRequest(CancelToken? token) =>
      !isClosed && identical(cancelToken, token) &&
      !(token?.isCancelled ?? false);

  Future<GalleryList?> fetchFavoritePage(
    CancelToken? token,
    Future<GalleryList?> Function() fetch,
  ) async {
    if (!Get.isRegistered<GalleryCacheController>() ||
        !Get.isRegistered<FavController>()) {
      return fetch();
    }
    final session = favoriteSession();
    final version = _paginationVersion;
    final loading = pageState;
    final cache = Get.find<GalleryCacheController>();
    final read = cache.beginFavoriteRead();
    final selector = Get.find<FavoriteSelectorController>();
    final counts = selector.beginCategoryRequest();
    final result = await fetch();
    if (!ownsResultRequest(token) || session != favoriteSession() ||
        version != _paginationVersion || pageState != loading) {
      return null;
    }
    if (result == null || cachedFavoriteResponse[result] == true) {
      return result;
    }
    // Count snapshots and per-gallery membership have independent ordering.
    final categories = result.favList;
    if (categories != null && categories.isNotEmpty) {
      selector.applyCategoryResponse(counts, categories);
    }
    final favorites = Get.find<FavController>();
    for (final row in result.gallerys ?? const <GalleryProvider>[]) {
      final gid = row.gid;
      final category = row.favcat ?? '';
      if (gid != null && gid.isNotEmpty && isNetworkFavoriteCategory(category)) {
        favorites.publish(gid, category, row.favTitle ?? '', read: read);
      }
    }
    return result;
  }

  bool canLoadMore = false;

  bool get keepPosition => prevGid.isNotEmpty || prevPage > -1;

  final RxBool _isBackgroundRefresh = false.obs;
  bool get isBackgroundRefresh => _isBackgroundRefresh.value;
  set isBackgroundRefresh(bool val) => _isBackgroundRefresh.value = val;

  final GlobalKey<SliverAnimatedListState> sliverAnimatedListKey =
      GlobalKey<SliverAnimatedListState>();

  Key galleryGroupKey = UniqueKey();

  List<GalleryProvider>? state = [];
  RxStatus status = RxStatus.loading();

  void change(List<GalleryProvider>? newState, {RxStatus? status}) {
    state = newState;
    if (status != null) {
      this.status = status;
    }
    update([listViewId]);
  }

  final Rx<PageState> _pageState = PageState.None.obs;
  PageState get pageState => _pageState.value;
  set pageState(PageState val) => _pageState.value = val;

  bool get canLoadData =>
      pageState != PageState.Loading &&
      pageState != PageState.LoadingMore &&
      pageState != PageState.LoadingPrev;

  final EhSettingService ehSettingService = Get.find();

  @override
  void onReady() {
    super.onReady();
    logger.t('onReady');
    firstLoad();
  }

  // 请求一批画廊数据
  Future<GalleryList?> fetchData({bool refresh = false}) async {
    // logger.d('super fetchData ....');
    cancelToken = CancelToken();
    return null;
  }

  Future<GalleryList?> fetchMoreData() async {
    cancelToken = CancelToken();
    return null;
  }

  Future<GalleryList?> fetchPrevData() async {
    cancelToken = CancelToken();
    return null;
  }

  Future<GalleryList?> fetchDataFrom({
    String? gid,
    PageType? pageType,
    String? jump,
    String? seek,
    int? page,
  }) async {
    cancelToken = CancelToken();
    return null;
  }

  void setResultPage(GalleryList result) {
    _resetPaginationRequests();
    nextGid = result.nextGid;
    prevGid = result.prevGid;
    nextPage = result.nextPage;
    prevPage = result.prevPage;
    maxPage = result.maxPage;
  }

  void resetResultPage() {
    _resetPaginationRequests();
    _interruptResultRequest();
    nextGid = null;
    prevGid = null;
    nextPage = null;
    prevPage = null;
    maxPage = null;
  }

  void _interruptResultRequest() {
    _paginationVersion++;
    if (cancelToken case final token? when !token.isCancelled) {
      token.cancel();
    }
    isBackgroundRefresh = false;
    if (!canLoadData) pageState = PageState.None;
  }

  // 首次请求
  Future<void> firstLoad() async {
    await loadInitialResults();
  }

  Future<CancelToken?> loadInitialResults() async {
    cancelToken?.cancel();
    CancelToken? token = cancelToken = CancelToken();
    isBackgroundRefresh = false;
    canLoadMore = false;
    await Future.delayed(200.milliseconds);
    if (!ownsResultRequest(token)) return null;
    try {
      final request = fetchData();
      token = cancelToken;
      final result = await request;
      if (!ownsResultRequest(token)) return null;
      if (result == null) {
        change(null, status: RxStatus.loading());
        return token;
      }

      final _listItem = result.gallerys;

      logger.t('_listItem ${_listItem?.length}');

      setResultPage(result);
      change(_listItem, status: RxStatus.success());
    } catch (err, stack) {
      if (!ownsResultRequest(token)) return null;
      logger.e('$err\n$stack');
      final errMsg = err is HttpException ? err.message : '$err';
      change(null, status: RxStatus.error(errMsg));
    } finally {
      if (ownsResultRequest(token)) canLoadMore = true;
    }
    return token;
  }

  Future<void> refreshInitialResults(CancelToken? initialToken) async {
    if (initialToken == null || !ownsResultRequest(initialToken)) return;

    final refresh = reloadData();
    final token = cancelToken;
    isBackgroundRefresh = true;
    try {
      await refresh;
    } catch (_) {
      // The foreground result remains available if background refresh fails.
    } finally {
      if (!isClosed && identical(token, cancelToken)) {
        isBackgroundRefresh = false;
      }
    }
  }

  // 重新加载
  Future<void> reloadData() async {
    _interruptResultRequest();
    // Keep the current list and its cursors until a replacement succeeds.
    pageState = PageState.Loading;

    CancelToken? token = cancelToken;
    try {
      final request = fetchData(refresh: true);
      token = cancelToken;
      final result = await request;
      if (!ownsResultRequest(token)) return;

      logger.t('reloadData length ${result?.gallerys?.length}');

      if (result == null) {
        if (status.isLoading || status.isError) {
          change(state, status: RxStatus.error());
        }
        return;
      }

      final List<GalleryProvider>? resultList = result.gallerys;

      setResultPage(result);

      logger.t('reloadData next $next, prev $prev');

      change(resultList, status: RxStatus.success());
      afterJump = false;
    } catch (err) {
      if (!ownsResultRequest(token)) return;
      final errmsg = err is HttpException ? err.message : '$err';
      if (status.isLoading || status.isError) {
        change(state, status: RxStatus.error(errmsg));
      } else {
        showToast(errmsg);
      }
    } finally {
      if (ownsResultRequest(token)) {
        pageState = _failedPage?.error ?? PageState.None;
        canLoadMore = true;
      }
    }
  }

  Future<void> jumpToTop() async {
    await reloadData();
  }

  final _visitedNext = <String>{};
  String? _lastPrevious;
  ({PageType direction, PageState error})? _failedPage;
  int _paginationVersion = 0;

  void _resetPaginationRequests() {
    _paginationVersion++;
    _visitedNext.clear();
    _lastPrevious = null;
    _failedPage = null;
  }

  bool _isCurrentPageRequest(
    int version,
    PageState loading,
    CancelToken? token,
  ) => !isClosed && _paginationVersion == version && pageState == loading &&
      identical(cancelToken, token);

  Future<void> retryPageLoad() =>
      _failedPage?.direction == PageType.prev ? loadPrevious() : loadDataMore();

  void _recordPageFailure(PageType direction, PageState error) {
    _failedPage = (direction: direction, error: error);
    pageState = error;
  }

  List<GalleryProvider> _newGalleries(
    List<GalleryProvider> existing,
    GalleryList result,
  ) {
    final seen = {for (final item in existing) item.gid};
    return [
      for (final item in result.gallerys ?? const <GalleryProvider>[])
        if (item.gid == null || item.gid!.isEmpty || seen.add(item.gid)) item,
    ];
  }

  Future<void> loadDataMore() async {
    // The last card can request another page during layout.
    final version = _paginationVersion;
    await Future<void>.delayed(100.milliseconds);
    if (isClosed ||
        version != _paginationVersion ||
        !canLoadData ||
        !canLoadMore ||
        _failedPage?.direction == PageType.prev ||
        next.isEmpty) {
      return;
    }

    const loading = PageState.LoadingMore;
    pageState = loading;
    CancelToken? token = cancelToken;
    try {
      while (next.isNotEmpty) {
        final requested = next;
        final requestedPage = nextPage;
        final request = fetchMoreData();
        token = cancelToken;
        final result = await request;
        if (!_isCurrentPageRequest(version, loading, token) ||
            (token?.isCancelled ?? false)) {
          return;
        }
        if (result == null) {
          _recordPageFailure(PageType.next, PageState.LoadingError);
          return;
        }

        if (_failedPage?.direction == PageType.next) _failedPage = null;
        _visitedNext.add(requested);
        nextGid = result.nextGid;
        nextPage = result.nextPage;
        maxPage = result.maxPage ?? maxPage;
        if (_visitedNext.contains(next) ||
            (requestedPage > 0 && nextPage > 0 && nextPage <= requestedPage)) {
          nextGid = null;
          nextPage = null;
        }

        final existing = state ?? const <GalleryProvider>[];
        final appended = _newGalleries(existing, result);
        if (appended.isNotEmpty) {
          change([...existing, ...appended], status: RxStatus.success());
          break;
        }
        // An unchanged list has no new tail card to trigger the next request.
      }
    } catch (error, stack) {
      if (_isCurrentPageRequest(version, loading, token) &&
          ownsResultRequest(token) &&
          error is! CancelException &&
          !(error is DioException && CancelToken.isCancel(error))) {
        _recordPageFailure(PageType.next, PageState.LoadingException);
        logger.e('Next page failed', error: error, stackTrace: stack);
      }
    } finally {
      if (_isCurrentPageRequest(version, loading, token)) {
        pageState = _failedPage?.error ?? PageState.None;
      }
    }
  }

  Future<void> loadPrevious() async {
    final version = _paginationVersion;
    await Future<void>.delayed(100.milliseconds);
    final requested = prev;
    if (isClosed ||
        version != _paginationVersion ||
        !canLoadData ||
        !canLoadMore ||
        requested.isEmpty ||
        requested == _lastPrevious) {
      return;
    }

    const loading = PageState.LoadingPrev;
    pageState = loading;
    CancelToken? token = cancelToken;
    try {
      final request = fetchPrevData();
      token = cancelToken;
      final result = await request;
      if (!_isCurrentPageRequest(version, loading, token) ||
          (token?.isCancelled ?? false)) {
        return;
      }
      if (result == null) {
        _recordPageFailure(PageType.prev, PageState.LoadingError);
        return;
      }

      if (_failedPage?.direction == PageType.prev) _failedPage = null;
      _lastPrevious = requested;
      prevGid = result.prevGid;
      prevPage = result.prevPage;
      final existing = state ?? const <GalleryProvider>[];
      final prepended = _newGalleries(existing, result);
      if (prepended.isNotEmpty) {
        change([...prepended, ...existing], status: RxStatus.success());
      }
    } catch (error, stack) {
      if (_isCurrentPageRequest(version, loading, token) &&
          ownsResultRequest(token) &&
          error is! CancelException &&
          !(error is DioException && CancelToken.isCancel(error))) {
        _recordPageFailure(PageType.prev, PageState.LoadingException);
        logger.e('Previous page failed', error: error, stackTrace: stack);
      }
    } finally {
      if (_isCurrentPageRequest(version, loading, token)) {
        pageState = _failedPage?.error ?? PageState.None;
      }
    }
  }

  Future<void> loadFrom({
    String? gid,
    PageType? pageType,
    String? jump,
    String? seek,
    int? page,
  }) async {
    resetResultPage();
    CancelToken? token = cancelToken = CancelToken();

    canLoadMore = false;
    pageState = PageState.Loading;
    change(state, status: RxStatus.loading());
    try {
      final request = fetchDataFrom(
        gid: gid,
        pageType: pageType,
        jump: jump,
        seek: seek,
        page: page,
      );
      token = cancelToken;
      final result = await request;
      if (!ownsResultRequest(token)) return;
      if (result == null) {
        change(null, status: RxStatus.loading());
        return;
      }

      final _listItem = result.gallerys;

      logger.t('loadFrom _listItem ${_listItem?.length}');

      setResultPage(result);
      change(_listItem, status: RxStatus.success());
      pageState = PageState.None;
      logger.d('loadFrom next $next, prev $prev');
      afterJump = true;
    } catch (err, stack) {
      if (!ownsResultRequest(token)) return;
      logger.e('$err\n$stack');
      final errMsg = err is HttpException ? err.message : '$err';
      pageState = PageState.LoadingError;
      change(null, status: RxStatus.error(errMsg));
    } finally {
      if (ownsResultRequest(token)) canLoadMore = true;
    }
  }

  Future<void> onRefresh() async {
    _interruptResultRequest();
    if (!status.isLoading && !status.isError) {
      change(state, status: RxStatus.success());
    }
    logger.d('prevGid: $prevGid, prevPage $prevPage,  afterJump: $afterJump');
    if ((prevGid.isNotEmpty || prevPage >= 0) && afterJump) {
      logger.d('>>>>> loadPrevious');
      await loadPrevious();
    } else {
      logger.d('>>>>> reloadData');
      await reloadData();
    }
  }

  Future<void> reLoadDataFirst() async {
    if (!(cancelToken?.isCancelled ?? false)) {
      cancelToken?.cancel();
    }
    change(null, status: RxStatus.loading());
    onReady();
  }

  Future<void> lastComplete() async {}

  @override
  void onClose() {
    cancelToken?.cancel();
    super.onClose();
  }

  void initEhTabController({
    required BuildContext context,
    required EhTabController ehTabController,
    String? tabTag,
  }) {
    ehTabController.scrollToTopCall = () => scrollToTop(context);
    ehTabController.scrollToTopRefreshCall = () => scrollToTopRefresh(context);

    tabPages.scrollControllerMap[tabTag ?? heroTag ?? ''] = ehTabController;
  }

  void scrollToTop(BuildContext context) {
    PrimaryScrollController.of(context).animateTo(0.0,
        duration: const Duration(milliseconds: 500), curve: Curves.ease);
  }

  void scrollToTopRefresh(BuildContext context) {
    PrimaryScrollController.of(context).animateTo(
        -kDefaultRefreshTriggerPullDistance,
        duration: const Duration(milliseconds: 500),
        curve: Curves.ease);
  }

  final _showDatePicker = true.obs;
  bool get showDatePicker => _showDatePicker.value;
  set showDatePicker(bool value) => _showDatePicker.value = value;

  String? lastSeek;
  String? lastJump;

  Future<void> showJumpDialog(BuildContext context) async {
    logger.d('showJumpDialog');
    return showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return nextPage > -1
            ? buildPageDialog(context)
            : buildTimeDialog(context);
      },
    );
  }

  Widget buildPageDialog(BuildContext context) {
    return CupertinoAlertDialog(
      title: Text(L10n.of(context).jump_to_page),
      content: Container(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text('${L10n.of(context).page_range} 1 - ${maxPage ?? 0}'),
            ),
            CupertinoTextField(
              decoration: BoxDecoration(
                color: ehTheme.textFieldBackgroundColor,
                borderRadius: const BorderRadius.all(Radius.circular(8.0)),
              ),
              clearButtonMode: OverlayVisibilityMode.editing,
              controller: pageTextEditController,
              autofocus: true,
              keyboardType: TextInputType.number,
              onEditingComplete: () {
                // 点击键盘完成
                _jumpToPage(context);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      actions: <Widget>[
        CupertinoDialogAction(
          child: Text(L10n.of(context).cancel),
          onPressed: () async {
            Get.back();
          },
        ),
        CupertinoDialogAction(
          child: Text(L10n.of(context).ok),
          onPressed: () async {
            // 画廊跳转
            try {
              await _jumpToPage(context);
            } catch (e, stack) {
              logger.e('jump to page error', error: e, stackTrace: stack);
              showToast(e.toString());
            }
          },
        ),
      ],
    );
  }

  Widget buildTimeDialog(BuildContext context) {
    bool editingDate = false;
    bool editingGid = false;
    if (jumpOrSeekTextEditController.text.isEmpty) {
      jumpOrSeekTextEditController.text =
          lastJump ?? DateFormat('yyyy-MM-dd').format(DateTime.now());
    }

    return CupertinoAlertDialog(
      title: Text(L10n.of(context).jump_or_seek),
      content: Container(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(L10n.of(context).enter_date_or_offset_or_gid),
            ),
            StatefulBuilder(builder: (context, setState) {
              return CupertinoTextField(
                decoration: BoxDecoration(
                  color: ehTheme.textFieldBackgroundColor,
                  borderRadius: const BorderRadius.all(Radius.circular(8.0)),
                ),
                clearButtonMode: OverlayVisibilityMode.editing,
                placeholder: L10n.of(context).date_or_offset,
                controller: jumpOrSeekTextEditController,
                autofocus: false,
                suffix: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (editingDate)
                      GestureDetector(
                        onTap: () {
                          jumpOrSeekTextEditController.clear();
                          setState(() {
                            editingDate = false;
                          });
                        },
                        child: FaIcon(FontAwesomeIcons.circleXmark,
                          size: 20.0,
                          color: CupertinoDynamicColor.resolve(
                              _kClearButtonColor, Get.context!),
                        ).paddingSymmetric(horizontal: 6),
                      ),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          showDatePicker = !showDatePicker;
                        });
                      },
                      child: FaIcon(FontAwesomeIcons.calendar,
                        size: 20.0,
                        color: showDatePicker
                            ? null
                            : CupertinoDynamicColor.resolve(
                                _kClearButtonColor, Get.context!),
                      ).paddingSymmetric(horizontal: 6),
                    ),
                  ],
                ),
                onChanged: (value) {
                  setState(() {
                    editingDate = value.isNotEmpty;
                  });
                },
                // keyboardType: TextInputType.number,
                onEditingComplete: () {
                  // 点击键盘完成
                  FocusScope.of(context).requestFocus(gidNode);
                },
              );
            }),
            Obx(() {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.only(top: 8.0),
                height: showDatePicker ? 120 : 0,
                child: Localizations.override(
                  context: context,
                  delegates: const [
                    AppGlobalCupertinoLocalizationsDelegate(),
                  ],
                  child: LayoutBuilder(builder: (context, constraints) {
                    if (constraints.maxHeight < 40) {
                      return Container();
                    }
                    return CupertinoDatePicker(
                      // yyyy-MM-dd
                      mode: CupertinoDatePickerMode.date,
                      // DateTime from lastSeek
                      initialDateTime: lastSeek != null
                          ? DateTime.tryParse(lastSeek!) ?? DateTime.now()
                          : DateTime.now(),
                      dateOrder: DatePickerDateOrder.ymd,
                      minimumYear: 2007,
                      minimumDate: DateTime(2007, 3, 20),
                      maximumYear: DateTime.now().year,
                      maximumDate:
                          DateTime.now().add(const Duration(minutes: 1)),
                      onDateTimeChanged: (value) {
                        jumpOrSeekTextEditController.text =
                            DateFormat('yyyy-MM-dd').format(value);
                      },
                    );
                  }),
                ),
              );
            }),
            const SizedBox(height: 8),
            StatefulBuilder(builder: (context, setState) {
              return CupertinoTextField(
                decoration: BoxDecoration(
                  color: ehTheme.textFieldBackgroundColor,
                  borderRadius: const BorderRadius.all(Radius.circular(8.0)),
                ),
                clearButtonMode: OverlayVisibilityMode.editing,
                focusNode: gidNode,
                placeholder: 'GID',
                controller: gidTextEditController,
                // keyboardType: TextInputType.number,
                suffix: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (editingGid)
                      GestureDetector(
                        onTap: () {
                          gidTextEditController.clear();
                          setState(() {
                            editingGid = false;
                          });
                        },
                        child: FaIcon(FontAwesomeIcons.circleXmark,
                          size: 20.0,
                          color: CupertinoDynamicColor.resolve(
                              _kClearButtonColor, Get.context!),
                        ).paddingSymmetric(horizontal: 6),
                      ),
                  ],
                ),
                onChanged: (value) {
                  setState(() {
                    editingGid = value.isNotEmpty;
                  });
                },
                onEditingComplete: () {
                  // 点击键盘完成
                  _jumpToPageWithGidOrTime(
                    pageType: PageType.next,
                  );
                },
              );
            }),
            const SizedBox(height: 8),
            Container(
              height: 40,
              child: Row(
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (prevGid.isNotEmpty)
                    Expanded(
                      child: Row(
                        children: [
                          FaIcon(FontAwesomeIcons.circleArrowLeft,
                            size: 16,
                            color: CupertinoDynamicColor.resolve(
                                CupertinoColors.secondaryLabel, context),
                          ).paddingSymmetric(horizontal: 8),
                          Expanded(
                              child: Text(
                            prevGid.replaceFirst('-', '-\n'),
                            textAlign: TextAlign.left,
                          )),
                        ],
                      ),
                    ),
                  if (nextGid.isNotEmpty)
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                              child: Text(
                            nextGid.replaceFirst('-', '-\n'),
                            textAlign: TextAlign.right,
                          )),
                          FaIcon(FontAwesomeIcons.circleArrowRight,
                            size: 16,
                            color: CupertinoDynamicColor.resolve(
                                CupertinoColors.secondaryLabel, context),
                          ).paddingSymmetric(horizontal: 8),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        CupertinoDialogAction(
          child: const FaIcon(FontAwesomeIcons.circleArrowLeft,
          ),
          onPressed: () async {
            try {
              await _jumpToPageWithGidOrTime(pageType: PageType.prev);
            } catch (e, stack) {
              logger.e('jump to Prev error', error: e, stackTrace: stack);
              showToast('$e');
            }
          },
        ),
        CupertinoDialogAction(
          child: const FaIcon(FontAwesomeIcons.circleArrowRight,
          ),
          onPressed: () async {
            // 画廊跳转
            logger.t('jump to Next');
            try {
              await _jumpToPageWithGidOrTime(
                pageType: PageType.next,
              );
            } catch (e, stack) {
              logger.e('jump to Next error', error: e, stackTrace: stack);
              showToast(e.toString());
            }
          },
        ),
      ],
    );
  }

  Future<void> _jumpToPage(BuildContext context) async {
    final String toPage = pageTextEditController.text.trim();
    if (toPage.isEmpty) {
      return;
    }
    final int page = (int.tryParse(toPage) ?? 1) - 1;
    if (page < 0 || page > (maxPage ?? 0)) {
      showToast(L10n.of(context).page_range_error);
    }
    loadFrom(
      page: page,
    );
    Get.back();
  }

  Future<void> _jumpToPageWithGidOrTime({
    PageType? pageType,
  }) async {
    final String jumpOrSeek = jumpOrSeekTextEditController.text.trim();
    final String _gid = gidTextEditController.text.trim();

    logger.t('jumpOrSeek is $jumpOrSeek _gid is $_gid');

    if (jumpOrSeek.isEmpty && _gid.isEmpty) {
      showToast(L10n.of(Get.context!).input_empty);
      return;
    }

    final jumpExp = RegExp(r'^\d+[wmy]?$');
    // YYYY, YYYY-MM or YYYY-MM-DD
    final dateExpFull = RegExp(r'^\d{4}(-\d{2}){0,2}$');
    // YY-MM or YY-MM-DD
    final dateExpShort = RegExp(r'^\d{2}(-\d{2}){1,2}$');

    String jump = '';
    String seek = '';
    if (jumpExp.hasMatch(jumpOrSeek)) {
      jump = jumpOrSeek;
    } else if (dateExpFull.hasMatch(jumpOrSeek) ||
        dateExpShort.hasMatch(jumpOrSeek)) {
      seek = jumpOrSeek;
    } else {
      showToast(L10n.of(Get.context!).input_error);
    }

    logger.t('jump is $jump, seek is $seek, gid is $_gid');

    FocusScope.of(Get.context!).requestFocus(FocusNode());

    // if _gid is not empty, toGid is _gid ,
    // else if pageType is prev, toGid is prev,
    // else if pageType is next, toGid is next
    final toGid = _gid.isEmpty
        ? pageType == PageType.prev
            ? prevGid
            : nextGid
        : _gid;

    loadFrom(
      jump: jump,
      seek: seek,
      gid: toGid,
      pageType: pageType,
    );
    Get.back();
    lastSeek = seek;
    lastJump = jump;
    jumpOrSeekTextEditController.clear();
    gidTextEditController.clear();
  }
}
