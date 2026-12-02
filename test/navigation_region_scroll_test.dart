import 'package:eros_fe/pages/tab/view/resizable_split_view.dart';
import 'package:eros_fe/route/navigation_region.dart';
import 'package:eros_fe/widget/cupertino/eh_page_scaffold.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _ios = TargetPlatformVariant({TargetPlatform.iOS});
const _scrollOffset = 600.0;

Future<void> _sendStatusBarTap(WidgetTester tester) async {
  const channel = SystemChannels.statusBar;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(const MethodCall('handleScrollToTop')),
    null,
  );
  await tester.pumpAndSettle();
}

Widget _app({
  required bool isIPad,
  required Widget home,
  NavigationRegion region = NavigationRegion.single,
}) => CupertinoApp(
  builder: (context, child) => NavigationRegionScope(
    region: region,
    isIPad: isIPad,
    child: MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(padding: const EdgeInsets.only(top: 24)),
      child: child!,
    ),
  ),
  home: home,
);

class _ListPage extends StatelessWidget {
  const _ListPage(this.name, {this.menu = false});

  final String name;
  final bool menu;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        CupertinoButton(
          onPressed: () => PrimaryScrollController.of(context).animateTo(
            0,
            duration: const Duration(milliseconds: 500),
            curve: Curves.ease,
          ),
          child: Text('Top $name'),
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey(name),
            itemCount: 40,
            itemExtent: 80,
            itemBuilder: (_, index) => Text('$name $index'),
          ),
        ),
      ],
    );
    return menu
        ? EhPageScaffold.menu(child: content)
        : EhPageScaffold(child: content);
  }
}

ScrollableState _list(WidgetTester tester, String name) =>
    tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(ValueKey(name)),
        matching: find.byType(Scrollable),
      ),
    );

void main() {
  testWidgets('iPad root routes ignore status-bar taps and keep explicit top', (
    tester,
  ) async {
    await tester.pumpWidget(_app(isIPad: true, home: const _ListPage('root')));
    final list = _list(tester, 'root').position;
    list.jumpTo(_scrollOffset);
    await tester.pump();

    await _sendStatusBarTap(tester);
    expect(list.pixels, _scrollOffset);
    await tester.tap(find.text('Top root'));
    await tester.pumpAndSettle();
    expect(list.pixels, 0);
  }, variant: _ios);

  for (final (name, isIPad, region) in [
    ('iPhone', false, NavigationRegion.single),
    ('iPad right pane', true, NavigationRegion.right),
  ]) {
    testWidgets('$name keeps native status-bar scrolling', (tester) async {
      // Put the scaffold at the window origin so Flutter's native hit test
      // can exercise the right pane's controller as well.
      await tester.pumpWidget(
        _app(isIPad: isIPad, region: region, home: _ListPage(name)),
      );
      final list = _list(tester, name).position;
      list.jumpTo(_scrollOffset);
      await tester.pump();

      await _sendStatusBarTap(tester);
      expect(list.pixels, 0);
    }, variant: _ios);
  }

  testWidgets('returning to an iPad settings menu keeps its primary offset', (
    tester,
  ) async {
    for (final region in [NavigationRegion.single, NavigationRegion.right]) {
      await tester.pumpWidget(
        _app(
          isIPad: true,
          region: region,
          home: const _ListPage('settings', menu: true),
        ),
      );
      final list = _list(tester, 'settings').position;
      list.jumpTo(_scrollOffset);
      await tester.pump();
      Navigator.of(tester.element(find.byType(_ListPage))).push<void>(
        CupertinoPageRoute(
          builder: (_) => const EhPageScaffold.menu(
            navigationBar: CupertinoNavigationBar(middle: Text('Submenu')),
            child: SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final back = find.byType(CupertinoNavigationBarBackButton).hitTestable();
      final bounds = tester.getRect(back);
      await tester.tapAt(
        Offset(bounds.center.dx, bounds.top + bounds.height / 4),
      );
      await tester.pumpAndSettle();
      await _sendStatusBarTap(tester);
      expect(_list(tester, 'settings').position, same(list));
      expect(list.pixels, _scrollOffset, reason: region.name);
      await tester.tap(find.text('Top settings'));
      await tester.pumpAndSettle();
      expect(list.pixels, 0);
    }
  }, variant: _ios);

  testWidgets('split navigators update protection without replacing lists', (
    tester,
  ) async {
    final split = ValueNotifier(true);
    addTearDown(split.dispose);
    Widget pane(String name) => Navigator(
      onGenerateRoute: (_) =>
          CupertinoPageRoute<void>(builder: (_) => _ListPage(name)),
    );
    final left = pane('left');
    final right = pane('right');
    await tester.pumpWidget(
      _app(
        isIPad: true,
        home: ValueListenableBuilder(
          valueListenable: split,
          builder: (context, isSplit, child) => ResizableSplitView(
            split: isSplit,
            showRight: true,
            proportion: 0.5,
            onProportionChanged: (_) {},
            left: left,
            right: right,
          ),
        ),
      ),
    );
    BuildContext scaffoldContext(String name) => tester.element(
      find.ancestor(
        of: find.byKey(ValueKey(name)),
        matching: find.byType(CupertinoPageScaffold),
      ),
    );
    final leftList = _list(tester, 'left').position;
    final rightList = _list(tester, 'right').position;
    final rightController = PrimaryScrollController.of(
      scaffoldContext('right'),
    );
    expect(PrimaryScrollController.maybeOf(scaffoldContext('left')), isNull);
    leftList.jumpTo(_scrollOffset);
    rightList.jumpTo(_scrollOffset);
    await tester.pump();
    await _sendStatusBarTap(tester);
    expect(leftList.pixels, _scrollOffset);
    expect(rightList.pixels, _scrollOffset);

    split.value = false;
    await tester.pumpAndSettle();
    expect(PrimaryScrollController.maybeOf(scaffoldContext('right')), isNull);
    expect(_list(tester, 'right').position, same(rightList));
    await _sendStatusBarTap(tester);
    expect(rightList.pixels, _scrollOffset);

    split.value = true;
    await tester.pumpAndSettle();
    expect(
      PrimaryScrollController.of(scaffoldContext('right')),
      same(rightController),
    );
    expect(_list(tester, 'left').position, same(leftList));
    expect(_list(tester, 'right').position, same(rightList));
    expect(leftList.pixels, _scrollOffset);
    expect(rightList.pixels, _scrollOffset);
  }, variant: _ios);
}
