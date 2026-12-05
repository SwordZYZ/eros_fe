import 'package:eros_fe/pages/tab/view/list/gallery_viewport_center.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('gallery retains its midpoint through a shorter window', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const listKey = ValueKey('gallery-inner');
    await tester.pumpWidget(
      CupertinoApp(
        home: ExtendedNestedScrollView(
          headerSliverBuilder: (_, _) => const [],
          body: GalleryViewportCenter(
            child: CustomScrollView(
              key: listKey,
              slivers: [
                SliverFixedExtentList.builder(
                  itemExtent: 100,
                  itemCount: 40,
                  itemBuilder: (_, index) => Text('card $index'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final inner = find.descendant(
      of: find.byKey(listKey),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(inner).position;
    position.jumpTo(1000);
    await tester.pumpAndSettle();
    final oldCenter = position.pixels + position.viewportDimension / 2;
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(position.pixels + position.viewportDimension / 2, oldCenter);
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(position.pixels, 1000);
    expect(tester.takeException(), isNull);
  });
}
