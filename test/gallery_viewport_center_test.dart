import 'package:eros_fe/pages/tab/view/list/gallery_viewport_center.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterfall_flow/waterfall_flow.dart';

void main() {
  for (final masonry in [false, true]) {
    testWidgets(
      'retains a deep card across a width-only change (masonry=$masonry)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 680);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        Widget card(BuildContext context, int index) => GalleryViewportCard(
          key: ValueKey(index),
          gid: '$index',
          index: index,
          child: SizedBox(height: 115.0 + 21 * (index % 7)),
        );
        await tester.pumpWidget(
          CupertinoApp(
            home: GalleryViewportCenter(
              child: CustomScrollView(
                controller: scroll,
                slivers: [
                  if (masonry)
                    SliverWaterfallFlow(
                      gridDelegate:
                          const SliverWaterfallFlowDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 195,
                            crossAxisSpacing: 2,
                            mainAxisSpacing: 2,
                          ),
                      delegate: SliverChildBuilderDelegate(
                        card,
                        childCount: 260,
                      ),
                    )
                  else
                    SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 195,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            childAspectRatio: 0.85,
                          ),
                      delegate: SliverChildBuilderDelegate(
                        card,
                        childCount: 260,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        scroll.jumpTo(7900);
        await tester.pumpAndSettle();
        final center = const Offset(195, 340);
        final cards = find.byType(GalleryViewportCard).evaluate().toList();
        double distance(Rect rect) =>
            (center -
                    Offset(
                      center.dx.clamp(rect.left, rect.right),
                      center.dy.clamp(rect.top, rect.bottom),
                    ))
                .distanceSquared;
        cards.sort((a, b) {
          final difference = distance(
            tester.getRect(find.byWidget(a.widget)),
          ).compareTo(distance(tester.getRect(find.byWidget(b.widget))));
          return difference != 0
              ? difference
              : (a.widget as GalleryViewportCard).index.compareTo(
                  (b.widget as GalleryViewportCard).index,
                );
        });
        final original = find.byKey(cards.first.widget.key!);
        final before = tester.getRect(original);
        final y = center.dy.clamp(before.top, before.bottom);
        final ratio = (y - before.top) / before.height;
        tester.view.physicalSize = const Size(830, 680);
        await tester.pumpAndSettle();
        expect(original, findsOneWidget);
        final after = tester.getRect(original);
        expect(after.top + ratio * after.height, closeTo(y, 1.0));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('large masonry aligns the anchor on each window resize frame', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 680);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final scroll = ScrollController(initialScrollOffset: 7900);
    addTearDown(scroll.dispose);
    const count = 260;
    await tester.pumpWidget(
      CupertinoApp(
        home: GalleryViewportCenter(
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              GalleryViewportMasonry(
                itemCount: count,
                galleryIdAt: (index) => '$index',
                sliver: SliverWaterfallFlow(
                  gridDelegate:
                      const SliverWaterfallFlowDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 2,
                        mainAxisSpacing: 2,
                      ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => GalleryViewportCard(
                      key: ValueKey(index),
                      gid: '$index',
                      index: index,
                      child: AspectRatio(aspectRatio: 0.8 + 0.1 * (index % 7)),
                    ),
                    childCount: count,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The center lies in the gutter. Resolve ties by index, as the viewport does.
    const y = 340.0;
    final card = find.byType(GalleryViewportCard).evaluate().firstWhere((
      element,
    ) {
      final rect = tester.getRect(find.byWidget(element.widget));
      return rect.top <= y && y <= rect.bottom;
    });
    final original = find.byKey(card.widget.key!);
    final before = tester.getRect(original);
    final fraction = (y - before.top) / before.height;
    for (final width in [392, 396, 402, 410, 398, 390]) {
      tester.view.physicalSize = Size(width.toDouble(), 680);
      await tester.pump(const Duration(milliseconds: 16));
      final rect = tester.getRect(original);
      expect(
        rect.top + fraction * rect.height,
        closeTo(y, 1.0),
        reason: 'first frame at width $width',
      );
    }
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
  });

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
