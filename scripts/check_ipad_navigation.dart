import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const _scaffolds = {'CupertinoPageScaffold', 'Scaffold'};
const _bars = {
  'CupertinoNavigationBar',
  'CupertinoSliverNavigationBar',
  'AppBar',
  'SliverAppBar',
};

// These entries still use the original UI outside the migrated navigation.
const _unmigratedPages = {
  'lib/pages/gallery/view/sliver/gallery_page_sliver.dart',
  'lib/pages/tab/view/empty.dart',
  'lib/pages/tab/view/quick_search_page_o.dart',
  'lib/pages/tab/view/splash_page.dart',
  'lib/pages/tab/view/unlock_page.dart',
};

// Each member can keep one existing native bar in the position specified here.
const _nativeFallbacks = {
  'lib/pages/gallery/view/sliver/gallery_page.dart': (
    'GalleryNavigationBar.build',
    'CupertinoSliverNavigationBar',
    'return',
  ),
  'lib/pages/tab/view/search_page.dart': (
    '_GallerySearchPageState.getNavigationBar',
    'CupertinoNavigationBar',
    'return',
  ),
  'lib/pages/login/view/login_cookie.dart': (
    'LoginCookie.build',
    'CupertinoNavigationBar',
    'navigationBar',
  ),
  'lib/pages/login/view/web_login_in.dart': (
    'WebLoginViewIn.build',
    'CupertinoNavigationBar',
    'navigationBar',
  ),
  'lib/pages/tab/view/donwload_labels_page.dart': (
    'DownloadLabelsView.build',
    'CupertinoNavigationBar',
    'navigationBar',
  ),
  'lib/pages/tab/view/favorite_sel_page.dart': (
    'FavoriteSelectorPage.build',
    'CupertinoNavigationBar',
    'navigationBar',
  ),
  'lib/pages/setting/setting_items/multi_selector.dart': (
    'MultiSelectorPage.build',
    'CupertinoNavigationBar',
    'navigationBar',
  ),
};

void main() {
  // The reusable implementations live outside lib/pages, in lib/widget/cupertino.
  final pages =
      Directory('lib/pages')
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .map((file) => file.path)
          .where(
            (path) =>
                path.endsWith('.dart') &&
                !path.endsWith('.g.dart') &&
                !path.endsWith('.freezed.dart') &&
                !_unmigratedPages.contains(path),
          )
          .toList()
        ..sort();

  var failures = 0;
  for (final path in pages) {
    final result = parseString(
      content: File(path).readAsStringSync(),
      path: path,
      throwIfDiagnostics: false,
    );
    for (final error in result.errors) {
      final location = result.lineInfo.getLocation(error.offset);
      stderr.writeln(
        '$path:${location.lineNumber}:${location.columnNumber}: ${error.message}',
      );
      failures++;
    }
    final visitor = _NavigationVisitor(path, (node, message) {
      final location = result.lineInfo.getLocation(node.offset);
      stderr.writeln(
        '$path:${location.lineNumber}:${location.columnNumber}: $message',
      );
      failures++;
    });
    result.unit.accept(visitor);
  }

  if (failures > 0) {
    stderr.writeln('iPad navigation check failed with $failures finding(s).');
    exitCode = 1;
  } else {
    stdout.writeln(
      'iPad navigation check passed (${pages.length} source files).',
    );
  }
}

class _NavigationVisitor extends RecursiveAstVisitor<void> {
  _NavigationVisitor(this.path, this.report);

  final String path;
  final void Function(Expression node, String message) report;
  bool _usedNativeFallback = false;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _checkCall(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    // Dart parses implicit constructor calls as method invocations before resolution.
    _checkCall(node);
    super.visitMethodInvocation(node);
  }

  void _checkCall(Expression node) {
    final name = _callName(node);
    if (name == null) {
      return;
    }
    if (_scaffolds.contains(name)) {
      report(node, 'Use EhPageScaffold instead of $name in a page.');
    }
    if (_bars.contains(name) &&
        !_usesWindowAwareBar(node, name) &&
        !_usesExistingFallback(node, name)) {
      report(
        node,
        'Use WindowAwareToolbar or the shared window-aware bar adapter instead of bare $name.',
      );
    }
  }

  bool _usesExistingFallback(Expression node, String name) {
    final fallback = _nativeFallbacks[path];
    if (fallback == null || _usedNativeFallback) {
      return false;
    }
    final (member, bar, position) = fallback;
    final method = node.thisOrAncestorOfType<MethodDeclaration>();
    final owner = method?.parent;
    if (method == null ||
        owner is! ClassDeclaration ||
        '${owner.name.lexeme}.${method.name.lexeme}' != member ||
        name != bar) {
      return false;
    }
    _usedNativeFallback = position == 'return'
        ? node.parent is ReturnStatement &&
              node.parent?.parent?.parent == method.body
        : _isArgumentOf(node, position, 'EhPageScaffold');
    return _usedNativeFallback;
  }
}

bool _usesWindowAwareBar(Expression node, String name) {
  if (name == 'CupertinoNavigationBar') {
    final parent = node.parent;
    return _isArgumentOf(node, 'appearance', 'WindowAwareToolbar') ||
        (parent is MethodInvocation &&
            parent.target == node &&
            parent.methodName.name == 'withWindowAwareBackButton');
  }
  if (name == 'CupertinoSliverNavigationBar') {
    return _isArgumentOf(node, 'child', 'WindowAwareNavigationPadding') ||
        _arguments(node).any(
          (argument) =>
              argument is NamedExpression &&
              argument.name.label.name == 'leading' &&
              _callName(argument.expression) == 'WindowAwareToolbarContent',
        );
  }
  return false;
}

bool _isArgumentOf(Expression node, String label, String call) {
  final argument = node.parent;
  return argument is NamedExpression &&
      argument.name.label.name == label &&
      _callName(argument.parent?.parent) == call;
}

Iterable<Expression> _arguments(Expression node) {
  if (node is InstanceCreationExpression) {
    return node.argumentList.arguments;
  }
  return (node as MethodInvocation).argumentList.arguments;
}

String? _callName(AstNode? node) {
  if (node is InstanceCreationExpression) {
    return node.constructorName.type.name.lexeme;
  }
  if (node is MethodInvocation) {
    final target = node.target;
    final targetName = switch (target) {
      SimpleIdentifier() => target.name,
      PrefixedIdentifier() => target.identifier.name,
      _ => null,
    };
    if (_scaffolds.contains(targetName) ||
        _bars.contains(targetName) ||
        targetName == 'EhPageScaffold') {
      return targetName;
    }
    return node.methodName.name;
  }
  return null;
}
