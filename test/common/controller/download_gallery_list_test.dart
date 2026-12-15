import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/pages/item/download_gallery_item.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Service extends Fake {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});
}

class _Settings extends _Service implements EhSettingService {
  @override
  bool get isPureDarkTheme => false;
}

class _Cache extends _Service implements CacheController {}

class _Theme extends _Service implements ThemeService {
  @override
  ThemesModeEnum get themeModel => ThemesModeEnum.lightMode;
}

// Use the real task map and list without starting storage or network services.
class _Downloads extends DownloadController {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  void onClose() {}
}

class _View extends DownloadViewController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

GalleryTask _task(int id) => GalleryTask(
  gid: id,
  token: '',
  title: 'Gallery $id',
  dirPath: null,
  fileCount: 8,
  completCount: 8,
  addTime: id,
  status: TaskStatus.complete.value,
);

void main() {
  testWidgets(
    'downloads follow the task map across detail routes and hidden tabs',
    (tester) async {
      Get.testMode = true;
      Get.put<EhSettingService>(_Settings());
      Get.put<ThemeService>(_Theme());
      Get.put<CacheController>(_Cache());
      final downloads = Get.put<DownloadController>(
        _Downloads(),
        permanent: true,
      );
      final view = Get.put<DownloadViewController>(_View(), permanent: true);
      final tasks = downloads.dState.galleryTaskMap;
      final tab = CupertinoTabController();
      final scroll = ScrollController();
      final details = GlobalKey<NavigatorState>();
      addTearDown(() {
        tab.dispose();
        scroll.dispose();
        Get.reset();
      });
      await tester.pumpWidget(
        GetCupertinoApp(
          home: Row(
            children: [
              Expanded(
                child: CupertinoTabScaffold(
                  controller: tab,
                  tabBar: CupertinoTabBar(
                    items: const [
                      BottomNavigationBarItem(icon: Text('Other')),
                      BottomNavigationBarItem(icon: Text('Downloads')),
                    ],
                  ),
                  tabBuilder: (_, index) => index == 0
                      ? const SizedBox()
                      : CupertinoTabView(
                          builder: (_) =>
                              DownloadGalleryView(scrollController: scroll),
                        ),
                ),
              ),
              Expanded(
                child: Navigator(
                  key: details,
                  onGenerateRoute: (settings) => GetPageRoute(
                    settings: settings,
                    page: () => const SizedBox(),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      void expectCards(List<int> ids) {
        final cards = tester.widgetList<DownloadGalleryItem>(
          find.byType(DownloadGalleryItem),
        );
        expect(cards.map((card) => card.galleryTask.gid), ids);
        for (final id in ids) {
          expect(find.text('Gallery $id').hitTestable(), findsOneWidget);
        }
      }

      for (var id = 1; id <= 3; id++) {
        details.currentState!.pushNamed('/detail/$id');
        await tester.pumpAndSettle();
        tasks[id] = _task(id);
        await tester.pump();
        tab.index = 1;
        await tester.pump();
        expectCards([for (var n = id; n > 0; n--) n]);
        tab.index = 0;
        await tester.pumpAndSettle();
        details.currentState!.pop();
        await tester.pumpAndSettle();
        expect(Get.find<DownloadViewController>(), same(view));
      }
      tasks.remove(2);
      await tester.pump();
      tab.index = 1;
      await tester.pumpAndSettle();
      expectCards([3, 1]);
      tasks.clear();
      await tester.pump();
      expectCards([]);
      tasks.assignAll({for (var id = 1; id <= 30; id++) id: _task(id)});
      await tester.pumpAndSettle();
      scroll.jumpTo(450);
      await tester.pumpAndSettle();
      tasks[27] = _task(27).copyWith(title: 'Updated');
      await tester.pump();
      expect(scroll.offset, 450);
      expect(find.text('Updated'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
