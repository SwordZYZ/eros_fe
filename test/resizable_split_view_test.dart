import 'package:eros_fe/pages/tab/view/resizable_split_view.dart';
import 'package:eros_fe/route/navigation_region.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

const _leftKey = ValueKey('left-pane');
const _rightKey = ValueKey('right-pane');
const _dividerWidth = 0.6;
const _minPaneWidth = 320.0;
const _minSplitWidth = 2 * _minPaneWidth + _dividerWidth;
const _frame = Duration(milliseconds: 16);
final _handle = find.byKey(ResizableSplitView.handleKey);

Future<void> _pumpSplitView(
  WidgetTester tester,
  ValueNotifier<double> width,
  ValueNotifier<double> proportion, {
  bool isIPad = false,
}) {
  return tester.pumpWidget(
    CupertinoApp(
      builder: (context, child) => NavigationRegionScope(
        region: NavigationRegion.single,
        isIPad: isIPad,
        child: child!,
      ),
      home: Center(
        child: ListenableBuilder(
          listenable: Listenable.merge([width, proportion]),
          builder: (context, child) => SizedBox(
            width: width.value,
            height: 500,
            child: ResizableSplitView(
              proportion: proportion.value,
              onProportionChanged: (value) => proportion.value = value,
              left: const SizedBox.expand(key: _leftKey),
              right: const SizedBox.expand(key: _rightKey),
            ),
          ),
        ),
      ),
    ),
  );
}

double _leftWidth(WidgetTester tester) =>
    tester.getSize(find.byKey(_leftKey)).width;

void main() {
  testWidgets('divider tracks the drag while the handle animates', (
    tester,
  ) async {
    await _pumpSplitView(tester, ValueNotifier(800), ValueNotifier(0.5));
    final start = _leftWidth(tester);
    expect(start, moreOrLessEquals((800 - _dividerWidth) / 2));
    final restingHeight = tester.getSize(_handle).height;
    final gesture = await tester.startGesture(tester.getCenter(_handle));
    await gesture.moveBy(const Offset(35, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(start + 35));

    // Both updates must count, even when delivered in the same frame.
    await gesture.moveBy(const Offset(6, 0));
    await gesture.moveBy(const Offset(9, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(start + 50));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_leftWidth(tester), moreOrLessEquals(start + 50));
    expect(tester.getSize(_handle).height, greaterThan(restingHeight));

    await gesture.moveBy(const Offset(-25, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(start + 25));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_leftWidth(tester), moreOrLessEquals(start + 25));
    expect(tester.getSize(_handle).height, restingHeight);
  });

  testWidgets('both limits clamp and allow immediate reversal', (tester) async {
    const maxLeft = 800 - _dividerWidth - _minPaneWidth;
    await _pumpSplitView(tester, ValueNotifier(800), ValueNotifier(0.5));
    final gesture = await tester.startGesture(tester.getCenter(_handle));
    await gesture.moveBy(const Offset(110, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(maxLeft));
    await gesture.moveBy(const Offset(-10, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(maxLeft - 10));
    await gesture.moveBy(const Offset(-170, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), _minPaneWidth);
    await gesture.moveBy(const Offset(10, 0));
    await tester.pump(_frame);
    expect(_leftWidth(tester), moreOrLessEquals(_minPaneWidth + 10));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_leftWidth(tester), moreOrLessEquals(_minPaneWidth + 10));
    expect(tester.getSize(_handle).height, 55);
  });

  testWidgets(
    'near the minimum width the drag stays finite and narrowing keeps the ratio',
    (tester) async {
      final width = ValueNotifier(642.0);
      final proportion = ValueNotifier(0.25);
      await _pumpSplitView(tester, width, proportion);
      final travel = width.value - _minSplitWidth;
      expect(_leftWidth(tester), moreOrLessEquals(_minPaneWidth + travel / 4));
      await tester.drag(_handle, const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(_leftWidth(tester), moreOrLessEquals(_minPaneWidth + travel));
      expect(proportion.value, 1);

      proportion.value = 0.25;
      for (final narrowWidth in [640.0, 600.0]) {
        width.value = narrowWidth;
        await tester.pump();
        await tester.drag(_handle, const Offset(30, 0));
        await tester.pumpAndSettle();
        final half = (narrowWidth - _dividerWidth) / 2;
        expect(_leftWidth(tester), moreOrLessEquals(half));
        expect(
          tester.getSize(find.byKey(_rightKey)).width,
          moreOrLessEquals(half),
        );
        expect(proportion.value, 0.25);
      }
      width.value = 800;
      await tester.pump();
      expect(
        _leftWidth(tester),
        moreOrLessEquals(_minPaneWidth + (800 - _minSplitWidth) / 4),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a non-finite proportion from an older layout recovers', (
    tester,
  ) async {
    final proportion = ValueNotifier(double.nan);
    await _pumpSplitView(tester, ValueNotifier(800), proportion);
    expect(_leftWidth(tester), _minPaneWidth);
    await tester.drag(_handle, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(_leftWidth(tester), moreOrLessEquals(_minPaneWidth + 60));
    expect(proportion.value, moreOrLessEquals(60 / (800 - _minSplitWidth)));
  });

  testWidgets('iPad keeps 345 on the left and 320 on the right at the limits', (
    tester,
  ) async {
    final width = ValueNotifier(800.0);
    await _pumpSplitView(tester, width, ValueNotifier(0.5), isIPad: true);
    await tester.drag(_handle, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(_leftWidth(tester), 345);
    await tester.drag(_handle, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(_rightKey)).width, moreOrLessEquals(320));

    width.value = ResizableSplitView.minimumIPadWidth;
    await tester.pump();
    final left = tester.getRect(find.byKey(_leftKey));
    final right = tester.getRect(find.byKey(_rightKey));
    expect(left.width, moreOrLessEquals(345));
    expect(right.width, moreOrLessEquals(320));
    expect(right.left - left.right, moreOrLessEquals(_dividerWidth));
  });
}
