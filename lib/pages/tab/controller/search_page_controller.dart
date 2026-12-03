import 'dart:async';
import 'dart:collection';

import 'package:eros_fe/common/controller/advance_search_controller.dart';
import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/models/advance_search.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:eros_fe/utils/vibrate.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import '../fetch_list.dart';
import 'default_tabview_controller.dart';

enum SearchType {
  normal,
  watched,
  favorite,
}

enum ListType {
  gallery,
  tag,
  init,
}

typedef _SearchFilters = ({
  SearchType type,
  int categories,
  AdvanceSearch? advanced,
});

class SearchPageController extends DefaultTabViewController {
  SearchPageController({this.repository = const SearchRepository()});

  final SearchRepository repository;

  bool _preservePrependPosition = false;

  @override
  bool get keepPosition => _preservePrependPosition;

  @override
  void change(List<GalleryProvider>? newState, {RxStatus? status}) {
    final previousFirst = state?.firstOrNull?.gid;
    if (!identical(state, newState)) {
      _preservePrependPosition = previousFirst != null &&
          newState?.firstOrNull?.gid != previousFirst &&
          newState?.any((item) => item.gid == previousFirst) == true;
    }
    super.change(newState, status: status);
  }

  late bool _autoComplete = false;
  late final String tabIndex = 'search_${repository.routeTag ?? searchPageCtrlTag}';

  final _submittedFilters = Rxn<_SearchFilters>();
  final AdvanceSearchController _advancedSearch = Get.find();

  bool get translateSearchHistory => ehSettingService.translateSearchHistory;
  set translateSearchHistory(bool value) =>
      ehSettingService.translateSearchHistory = value;

  final TagTransController tagTransController = Get.find<TagTransController>();

  // 搜索输入框的控制器
  late final TextEditingController searchTextController =
      TextEditingController();

  bool get textIsNotEmpty => searchTextController.text.isNotEmpty;

  String get _draftSearchText => searchTextController.text.trim();

  String? get _draftGalleryUrl {
    final draft = _draftSearchText;
    if (!draft.isURL) return null;
    return regGalleryUrl.firstMatch(draft)?.group(0) ??
        regGalleryPageUrl.firstMatch(draft)?.group(0);
  }

  bool get textIsGalleryUrl => _draftGalleryUrl != null;

  String get placeholderText {
    final BuildContext context = Get.context!;
    // logger.t('$searchType');
    switch (_submittedFilters.value?.type ?? searchType) {
      case SearchType.favorite:
        return '${L10n.of(context).search} ${L10n.of(context).tab_favorite}';
      case SearchType.watched:
        return '${L10n.of(context).search} ${L10n.of(context).tab_watched}';
      case SearchType.normal:
      default:
        return '${L10n.of(context).search} ${L10n.of(context).tab_gallery}';
    }
  }

  final Rx<ListType> _listType = ListType.init.obs;
  ListType get listType => _listType.value;
  set listType(ListType val) => _listType.value = val;

  final RxList<TagTranslat> qryTags = <TagTranslat>[].obs;
  late String currQryText;

  FocusNode searchFocusNode = FocusNode();

  Timer? _suggestionDebounce;
  int _inputVersion = 0;
  String _observedInput = '';

  final _lastSearchText = ''.obs;

  String get lastSearchText => _lastSearchText.value;

  set lastSearchText(String val) => _lastSearchText.value = val;

  /// 自动获取焦点
  bool autofocus = false;

  final _quickSearchOpen = false.obs;
  bool get isQuickSearchOpen => _quickSearchOpen.value;

  final QuickSearchController quickSearchController = Get.find();
  final LocaleService localeService = Get.find();

  bool get isTagTranslat => ehSettingService.isTagTranslate;

  /// 控制右侧按钮展开折叠
  bool get isSearchBarComp => ehSettingService.isSearchBarComp.value;

  set isSearchBarComp(bool val) => ehSettingService.isSearchBarComp.value = val;

  @override
  FetchListClient getFetchListClient(FetchParams fetchParams) {
    final filters = _submittedFilters.value ?? _currentFilters;
    return SearchFetchListClient(
      fetchParams: fetchParams
        ..searchType = filters.type
        ..galleryListType = _typeMap[filters.type]
        ..cats = filters.categories
        ..advanceSearch = filters.advanced,
      globalSearch: filters.advanced != null,
    );
  }

  _SearchFilters get _currentFilters => (
        type: searchType,
        categories: cats ?? ehSettingService.catFilter.value,
        advanced: _advancedSearch.enableAdvance
            ? _advancedSearch.advanceSearch.value
            : null,
      );

  /// 执行搜索
  Future<void> _startSearch() async {
    _invalidateInputActions();
    resetResultPage();
    afterJump = false;
    canLoadMore = true;

    // Result cursors belong to the submitted query and filters.
    searchText = _draftSearchText;
    final filters = _currentFilters;
    _submittedFilters.value = searchText.isEmpty
        ? null
        : (
            type: filters.type,
            categories: filters.categories,
            advanced: (_autoComplete ? repository.advanceSearch : null) ??
                filters.advanced,
          );
    lastSearchText = searchText;
    _autoComplete = false;

    if (searchText.isNotEmpty) {
      _addHistory();

      change(state, status: RxStatus.loading());

      final request = fetchData(refresh: true);
      final token = cancelToken;
      try {
        final rult = await request;
        if (!ownsResultRequest(token)) return;
        if (rult == null) {
          throw EhError(error: 'No search response');
        }

        setResultPage(rult);
        change(rult.gallerys ?? [], status: RxStatus.success());
      } catch (err) {
        if (ownsResultRequest(token)) {
          change(null, status: RxStatus.error(err.toString()));
        }
      }
    } else {
      listType = ListType.init;
      change(<GalleryProvider>[], status: RxStatus.empty());
    }
  }

  /// 点击键盘完成
  Future<void> onEditingComplete({Route<dynamic>? sourceRoute}) async {
    if (textIsGalleryUrl) {
      await jumpToGallery(sourceRoute: sourceRoute);
      return;
    }
    listType = ListType.gallery;
    await _startSearch();
  }

  void _invalidateInputActions() {
    _inputVersion++;
    _suggestionDebounce?.cancel();
    qryTags.clear();
  }

  void _onSearchInputChanged() {
    final input = searchTextController.text;
    if (input == _observedInput) return;
    _observedInput = input;
    _invalidateInputActions();

    final version = _inputVersion;
    _suggestionDebounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(_showSuggestions(input.trim(), version));
    });
  }

  Future<void> _showSuggestions(String draft, int version) async {
    if (isClosed || version != _inputVersion) return;
    if (draft.isEmpty) {
      listType = ListType.init;
      return;
    }

    lastSearchText = draft;
    if (_autoComplete) {
      listType = ListType.gallery;
      await _startSearch();
      return;
    }

    if (listType == ListType.gallery && draft == searchText) return;

    listType = ListType.tag;
    if (_draftGalleryUrl != null) return;

    final term = draft.split(RegExp(r'[ ;"]')).last;
    currQryText = term;
    if (term.isEmpty) return;

    try {
      final suggestions = await fetchTagSuggestions(term);
      if (!isClosed && version == _inputVersion) {
        qryTags.assignAll(suggestions);
      }
    } catch (_) {
      // The suggestion list was cleared when this input became current.
    }
  }

  Future<List<TagTranslat>> fetchTagSuggestions(String term) =>
      localeService.isLanguageCodeZh
          ? tagTransController.getTagTranslatesLike(text: term, limit: 200)
          : Api.tagSuggest(text: term);

  final _typeMap = {
    SearchType.favorite: GalleryListType.favorite,
    SearchType.normal: GalleryListType.gallery,
    SearchType.watched: GalleryListType.watched,
  };

  List<String> searchHistory = <String>[].obs;

  void _addHistory() {
    searchHistory.insert(0, searchTextController.text.trim());
    searchHistory = LinkedHashSet<String>.from(searchHistory).toList();
    if (searchHistory.length > 100) {
      searchHistory.removeRange(100, searchHistory.length);
    }
    hiveHelper.setSearchHistory(searchHistory);
  }

  void removeHistory(Object? value) {
    searchHistory.remove(value);
    update([GetIds.SEARCH_INIT_VIEW]);
    hiveHelper.setSearchHistory(searchHistory);
  }

  void clearHistory() {
    searchHistory.clear();
    update([GetIds.SEARCH_INIT_VIEW]);
    hiveHelper.setSearchHistory(searchHistory);
  }

  void switchTranslateHistory() {
    translateSearchHistory = !translateSearchHistory;
    update([GetIds.SEARCH_INIT_VIEW]);
  }

  @override
  void onInit() {
    logger.d('SearchPageController ${repository.routeTag} onInit');

    searchHistory = hiveHelper.getAllSearchHistory();
    super.onInit();
  }

  @override
  void onReady() {
    initSearchText = repository.searchText;
    searchType = repository.searchType;
    _autoComplete = initSearchText?.trim().isNotEmpty ?? false;
    searchTextController.addListener(_onSearchInputChanged);
    // searchHistory = hiveHelper.getAllSearchHistory();
    super.onReady();
  }

  @override
  Future<void> firstLoad() async {
    if (initSearchText != null && initSearchText!.trim().isNotEmpty) {
      searchTextController.text = initSearchText!.trim();
      autofocus = false;
    } else {
      autofocus = true;
    }
    change(<GalleryProvider>[], status: RxStatus.empty());
    canLoadMore = true;
  }

  @override
  void onClose() {
    searchTextController.removeListener(_onSearchInputChanged);
    _invalidateInputActions();
    super.onClose();
  }

  /// 添加当前搜索框内容到快速搜索
  void addToQuickSearch() {
    final String _text = searchTextController.text;
    if (_text.isNotEmpty) {
      quickSearchController.addText(_text);
    }
  }

  /// 打开快速搜索列表
  Future<void> quickSearchList(BuildContext context) async {
    if (isQuickSearchOpen) return;

    final searchRoute = ModalRoute.of(context);
    autofocus = false;
    searchFocusNode.unfocus();
    _quickSearchOpen.value = true;
    final Object? text;
    try {
      text = await Navigator.of(context).pushNamed<Object?>(EHRoutes.quickSearch);
    } finally {
      if (!isClosed) {
        _quickSearchOpen.value = false;
      }
    }

    if (isClosed || !context.mounted || text is! String) {
      return;
    }
    searchTextController.value = TextEditingValue(
      text: '$text ',
      selection: TextSelection.fromPosition(
        TextPosition(
          affinity: TextAffinity.downstream,
          offset: '$text '.length,
        ),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted &&
          !isClosed &&
          !isQuickSearchOpen &&
          (searchRoute?.isCurrent ?? true)) {
        searchFocusNode.requestFocus();
      }
    });
  }

  /// tag搜索结果上屏
  void addQryTag(TagTranslat suggestion) {
    if (!qryTags.contains(suggestion)) return;
    final _qry = suggestion;
    final String _add = _qry.key.contains(' ')
        ? '${_qry.namespace.trim().shortName}:"${_qry.key}\$"'
        : '${_qry.namespace.trim().shortName}:${_qry.key}\$';
    logger.d('_add $_add ');

    final String _lastSearchText = lastSearchText;
    final String _newSearch =
        _lastSearchText.replaceAll(RegExp('$currQryText\$'), _add);
    logger.d(
        '_lastSearchText $_lastSearchText \n_currQry $currQryText\n_newSearch $_newSearch ');

    _autoComplete = false;
    searchTextController.value = TextEditingValue(
      text: '$_newSearch ',
      selection: TextSelection.fromPosition(TextPosition(
          affinity: TextAffinity.downstream, offset: '$_newSearch '.length)),
    );

    FocusScope.of(Get.context!).requestFocus(searchFocusNode);
    qryTags.clear();

    tagTransController.tapTagTranslate(_qry);
  }

  void appendTextToSearch(String text) {
    final String _lastSearchText = searchTextController.text;
    final String _newSearch = '$_lastSearchText $text';
    _autoComplete = false;
    searchTextController.value = TextEditingValue(
      text: '$_newSearch ',
      selection: TextSelection.fromPosition(
        TextPosition(
          affinity: TextAffinity.downstream,
          offset: '$_newSearch '.length,
        ),
      ),
    );

    FocusScope.of(Get.context!).requestFocus(searchFocusNode);
  }

  void clearText() {
    vibrateUtil.light();
    searchTextController.clear();
  }

  Future<GalleryImage?> resolveGalleryImage(String url) => fetchImageInfoByApi(url);

  Future<void> jumpToGallery({Route<dynamic>? sourceRoute}) async {
    final url = _draftGalleryUrl;
    if (url == null || isClosed) return;

    // The keyboard hiding can rebuild the search field before the reader opens.
    autofocus = false;
    _invalidateInputActions();
    final version = _inputVersion;
    final navigator = sourceRoute?.navigator;
    bool isCurrent() => !isClosed &&
        version == _inputVersion &&
        (sourceRoute == null ||
            (navigator != null &&
                identical(sourceRoute.navigator, navigator) &&
                sourceRoute.isCurrent));

    searchFocusNode.unfocus();
    try {
      await NavigatorUtil.goGalleryPage(
        url: url,
        sourceRoute: sourceRoute,
        canOpen: isCurrent,
        resolveImagePage: (url) async {
          final image = await resolveGalleryImage(url);
          if (image == null ||
              (image.gid?.isEmpty ?? true) ||
              (image.token?.isEmpty ?? true)) {
            throw EhError(error: 'Gallery image link returned no result');
          }
          return image;
        },
      );
    } catch (error, stackTrace) {
      if (isCurrent()) {
        logger.e('Could not open gallery link', error: error, stackTrace: stackTrace);
        showToast(L10n.current.list_load_more_fail);
      }
    }
  }
}
