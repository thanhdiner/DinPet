import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../data/java_dinpet_api.dart';
import '../data/java_public_api.dart';
import 'app_controller.dart';
import 'app_routes.dart';
import 'app_theme.dart';

typedef DinPetTabShellBuilder = Widget Function(
  BuildContext context,
  ValueListenable<int> tabIndex,
  ValueChanged<int> onTabChanged,
);

class DinPetApp extends StatefulWidget {
  static const _base = String.fromEnvironment('DINPET_JAVA_BASE_URL');
  static const _live = bool.fromEnvironment('DINPET_JAVA_LIVE');
  static bool get usesLiveApi => _base.isNotEmpty && _live;

  const DinPetApp({
    super.key,
    this.controller,
    this.createController,
    this.screens = const {},
    this.tabShellBuilder,
  });

  final AppController? controller;
  final AppController Function(JavaPublicApi?)? createController;
  final Map<String, WidgetBuilder> screens;
  final DinPetTabShellBuilder? tabShellBuilder;

  @override
  State<DinPetApp> createState() => _DinPetAppState();
}

class _DinPetAppState extends State<DinPetApp> {
  AppController? _owned;
  AppController get _controller =>
      widget.controller ?? (_owned ??= _makeController());

  late final _DinPetRouteInformationParser _parser =
      _DinPetRouteInformationParser();
  late final _DinPetRouterDelegate _delegate = _DinPetRouterDelegate(
    controller: _controller,
    screens: widget.screens,
    tabShellBuilder: widget.tabShellBuilder,
  );

  AppController _makeController() {
    const base = DinPetApp._base;
    final live = DinPetApp.usesLiveApi;
    final java = base.isEmpty
        ? null
        : live
        ? JavaDinPetApi(Uri.parse(base))
        : JavaPublicApi(Uri.parse(base));
    final create = widget.createController;
    if (create != null) return create(java);
    if (java is JavaDinPetApi) return AppController.live(java);
    return AppController.mock(java: java);
  }

  @override
  void initState() {
    super.initState();
    final controller = _controller;
    if (controller.liveMode) controller.restoreJavaSession();
  }

  @override
  void dispose() {
    if (widget.tabShellBuilder != null) _delegate.dispose();
    _owned?.dispose();
    super.dispose();
  }

  Route<void> _route(RouteSettings settings) {
    final uri = Uri.tryParse(settings.name ?? '/') ?? Uri(path: '/404');
    final route = AppRoutes.match(uri);
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) => _buildPage(context, route, widget.screens),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tabShellBuilder != null) {
      return DinPetScope(
        controller: _controller,
        child: MaterialApp.router(
          title: 'DinPet',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          scrollBehavior: const DinPetScrollBehavior(),
          locale: const Locale('vi', 'VN'),
          supportedLocales: const [Locale('vi', 'VN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routeInformationParser: _parser,
          routerDelegate: _delegate,
          backButtonDispatcher: RootBackButtonDispatcher(),
        ),
      );
    }

    // Chế độ cổ điển giữ tương thích ngược cho các unit/widget test cô lập.
    return DinPetScope(
      controller: _controller,
      child: MaterialApp(
        title: 'DinPet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        scrollBehavior: const DinPetScrollBehavior(),
        locale: const Locale('vi', 'VN'),
        supportedLocales: const [Locale('vi', 'VN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        onGenerateRoute: _route,
        onGenerateInitialRoutes: (name) => [
          if (name != AppRoutes.home)
            _route(const RouteSettings(name: AppRoutes.home)),
          _route(RouteSettings(name: name)),
        ],
      ),
    );
  }
}

Widget _buildPage(
  BuildContext context,
  String route,
  Map<String, WidgetBuilder> screens,
) {
  final controller = DinPetScope.watch(context);
  final gate = AppRoutes.gate(route, controller);
  if (gate == '') return const _Message('Bạn không có quyền truy cập.');
  if (gate != null) {
    final builder =
        screens[gate] ??
        (gate == AppRoutes.accountLogin ? screens[AppRoutes.account] : null);
    return builder == null
        ? _Message(AppRoutes.pages[gate]!)
        : builder(context);
  }
  final builder =
      screens[route] ??
      switch (route) {
        AppRoutes.accountLogin => screens[AppRoutes.account],
        AppRoutes.orderTracking ||
        AppRoutes.orderHistory => screens[AppRoutes.orders],
        _ => null,
      };
  if (builder != null) return builder(context);
  if (route == AppRoutes.admin) return const _EmployeeIndex();
  final name = AppRoutes.pages[route];
  return _Message(
    name == null
        ? 'Không tìm thấy trang.'
        : '$name · Đang chờ tích hợp giao diện',
  );
}

class _DinPetRouteInformationParser extends RouteInformationParser<Uri> {
  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) {
    return SynchronousFuture(routeInformation.uri);
  }

  @override
  RouteInformation restoreRouteInformation(Uri configuration) {
    return RouteInformation(uri: configuration);
  }
}

/// RouterDelegate đồng bộ hai chiều URL trình duyệt <-> `DinPetTabShell` & sub-routes:
/// - Reload giữ đúng tab/trang hiện tại.
/// - Back/Forward của trình duyệt hoạt động cả giữa 5 tab lẫn trang con.
/// - Tách riêng `/tai-khoan/dang-nhap` cho luồng đăng nhập.
class _DinPetRouterDelegate extends RouterDelegate<Uri>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  _DinPetRouterDelegate({
    required this.controller,
    required this.screens,
    required this.tabShellBuilder,
  }) {
    _observer = _UrlSyncObserver(onLocationChanged: _onNavigatorChanged);
    _wasSignedIn = controller.customer != null;
    _wasSessionReady = controller.sessionReady;
    controller.addListener(_handleAuthChanged);
  }

  final AppController controller;
  final Map<String, WidgetBuilder> screens;
  final DinPetTabShellBuilder? tabShellBuilder;

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  late final _UrlSyncObserver _observer;
  final ValueNotifier<int> _tabIndex = ValueNotifier<int>(0);
  Uri _currentUri = Uri(path: AppRoutes.home);
  Uri? _pendingRedirectUri;
  final List<Uri> _subStack = [];
  bool _suppressObserver = false;
  bool _wasSignedIn = false;
  bool _wasSessionReady = false;

  static const List<String> _tabRoutes = [
    AppRoutes.home,
    AppRoutes.products,
    AppRoutes.booking,
    AppRoutes.orders,
    AppRoutes.account,
  ];

  bool _isAllowedUnauthenticated(Uri uri) {
    final matched = AppRoutes.match(uri);
    return matched.startsWith('/admin') ||
        AppRoutes.isPublicCustomerRoute(matched);
  }

  void _syncBrowserUrl(Uri uri) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SystemNavigator.routeInformationUpdated(uri: uri);
    });
  }

  void _applyDestination(Uri target) {
    final matched = AppRoutes.match(target);
    final tabIdx = _tabIndexFor(matched);
    if (tabIdx != null) {
      _subStack.clear();
      _tabIndex.value = tabIdx;
      _currentUri = target;
      return;
    }
    _tabIndex.value = _parentTabForSubRoute(matched);
    _subStack
      ..clear()
      ..add(target);
    _currentUri = target;
  }

  void _handleAuthChanged() {
    if (!controller.sessionReady) return;
    final justBecameReady = !_wasSessionReady;
    _wasSessionReady = true;
    final signedIn = controller.customer != null;

    // Khi vừa khôi phục phiên xong (live mode) mà chưa đăng nhập và đang ở route cần auth
    if (!signedIn && !_isAllowedUnauthenticated(_currentUri)) {
      _pendingRedirectUri = _currentUri;
      _subStack.clear();
      final loginUri = Uri(path: AppRoutes.accountLogin);
      _currentUri = loginUri;
      _wasSignedIn = false;
      _syncBrowserUrl(loginUri);
      notifyListeners();
      return;
    }

    // Khi đăng nhập / đăng ký thành công -> quay về màn đích (hoặc Trang chủ)
    if (signedIn && !_wasSignedIn) {
      _wasSignedIn = true;
      final dest = _pendingRedirectUri ?? Uri(path: AppRoutes.home);
      _pendingRedirectUri = null;
      final matched = AppRoutes.match(_currentUri);
      if (AppRoutes.isPublicCustomerRoute(matched) ||
          matched == AppRoutes.account) {
        _applyDestination(dest);
        _syncBrowserUrl(_currentUri);
        notifyListeners();
        return;
      }
    }

    // Khi đăng xuất hoặc phiên hết hạn (401)
    if (!signedIn && _wasSignedIn) {
      _wasSignedIn = false;
      if (!_isAllowedUnauthenticated(_currentUri)) {
        _pendingRedirectUri = null;
        _subStack.clear();
        final loginUri = Uri(path: AppRoutes.accountLogin);
        _currentUri = loginUri;
        _syncBrowserUrl(loginUri);
        notifyListeners();
        return;
      }
    }

    _wasSignedIn = signedIn;
    if (justBecameReady) notifyListeners();
  }

  static int? _tabIndexFor(String route) {
    final normalized = switch (route) {
      AppRoutes.orderHistory || AppRoutes.orderTracking => AppRoutes.orders,
      _ => route,
    };
    final idx = _tabRoutes.indexOf(normalized);
    return idx >= 0 ? idx : null;
  }

  static int _parentTabForSubRoute(String route) {
    if (route == AppRoutes.productPattern) return 1;
    if (route == AppRoutes.accountLogin || route.startsWith('/tai-khoan/')) {
      return 4;
    }
    if (route.startsWith('/admin')) return 4;
    return 0;
  }

  void _handleTabChanged(int index) {
    if (index < 0 || index >= _tabRoutes.length) return;
    if (controller.customer == null) {
      _pendingRedirectUri = Uri(path: _tabRoutes[index]);
      final loginUri = Uri(path: AppRoutes.accountLogin);
      _currentUri = loginUri;
      _syncBrowserUrl(loginUri);
      notifyListeners();
      return;
    }
    _tabIndex.value = index;
    _subStack.clear();
    final nextUri = Uri(path: _tabRoutes[index]);
    if (_currentUri != nextUri) {
      _currentUri = nextUri;
      SystemNavigator.routeInformationUpdated(uri: nextUri);
      notifyListeners();
    }
  }

  void _onNavigatorChanged(String? name) {
    if (_suppressObserver || name == null || name.isEmpty) return;
    final uri = Uri.tryParse(name);
    if (uri == null) return;
    if (_currentUri == uri) return;
    _currentUri = uri;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SystemNavigator.routeInformationUpdated(uri: uri);
    });
  }

  @override
  Uri get currentConfiguration => _currentUri;

  @override
  Future<void> setNewRoutePath(Uri configuration) async {
    final normalizedPath = configuration.path.isEmpty
        ? AppRoutes.home
        : configuration.path;
    final normalizedUri = configuration.replace(path: normalizedPath);
    final matched = AppRoutes.match(normalizedUri);

    // Đang khôi phục phiên live: ghi nhớ route đích, chờ sessionReady rồi quyết định.
    if (!controller.sessionReady) {
      _currentUri = normalizedUri;
      if (!_isAllowedUnauthenticated(normalizedUri)) {
        _pendingRedirectUri = normalizedUri;
      }
      notifyListeners();
      return;
    }

    // Chặn khách đã đăng nhập mở lại `/tai-khoan/dang-nhap` -> đưa về đích hoặc `/tai-khoan`.
    if (matched == AppRoutes.accountLogin && controller.customer != null) {
      final dest = _pendingRedirectUri ?? Uri(path: AppRoutes.account);
      _pendingRedirectUri = null;
      _applyDestination(dest);
      _syncBrowserUrl(_currentUri);
      notifyListeners();
      return;
    }

    // Bắt buộc đăng nhập với mọi route khách hàng (trừ auth & /admin/* notice).
    if (controller.customer == null &&
        !_isAllowedUnauthenticated(normalizedUri)) {
      _pendingRedirectUri = normalizedUri;
      _subStack.clear();
      final loginUri = Uri(path: AppRoutes.accountLogin);
      _currentUri = loginUri;
      _syncBrowserUrl(loginUri);
      notifyListeners();
      return;
    }

    // Route auth hoặc /admin/* khi chưa login -> hiển thị trực tiếp route đó.
    if (controller.customer == null) {
      _subStack.clear();
      _currentUri = normalizedUri;
      notifyListeners();
      return;
    }

    _applyDestination(normalizedUri);
    notifyListeners();
  }

  Route<void> _onGenerateRoute(RouteSettings settings) {
    final uri = Uri.tryParse(settings.name ?? '/') ?? Uri(path: '/404');
    final route = AppRoutes.match(uri);
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) => _buildPage(context, route, screens),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shell = tabShellBuilder;
    if (shell == null) return const SizedBox.shrink();

    // Đang kiểm tra phiên đăng nhập từ backend: không cho ló nội dung trước khi xác thực.
    if (!controller.sessionReady) {
      return const Material(
        color: Color(0xFFF5FAFB),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // Chưa đăng nhập: chỉ hiển thị màn auth (hoặc thông báo chặn /admin/*), không mount tab shell.
    if (controller.customer == null) {
      final matched = AppRoutes.match(_currentUri);
      final targetRoute =
          matched.startsWith('/admin') ||
              AppRoutes.isPublicCustomerRoute(matched)
          ? matched
          : AppRoutes.accountLogin;
      return Navigator(
        key: navigatorKey,
        pages: [
          MaterialPage<void>(
            key: ValueKey('auth-gate:$targetRoute'),
            name: targetRoute == AppRoutes.accountLogin
                ? AppRoutes.accountLogin
                : _currentUri.toString(),
            child: Builder(
              builder: (context) => _buildPage(context, targetRoute, screens),
            ),
          ),
        ],
        onDidRemovePage: (_) {},
      );
    }

    final pages = <Page<void>>[
      MaterialPage<void>(
        key: const ValueKey('dinpet-tab-shell'),
        name: _tabRoutes[_tabIndex.value],
        child: shell(context, _tabIndex, _handleTabChanged),
      ),
      for (final subUri in _subStack)
        MaterialPage<void>(
          key: ValueKey('sub:${subUri.toString()}'),
          name: subUri.toString(),
          child: Builder(
            builder: (context) =>
                _buildPage(context, AppRoutes.match(subUri), screens),
          ),
        ),
    ];

    return Navigator(
      key: navigatorKey,
      observers: [_observer],
      pages: pages,
      onGenerateRoute: _onGenerateRoute,
      onDidRemovePage: (page) {
        if (_subStack.isEmpty) return;
        final name = page.name;
        final removed = _subStack.indexWhere((u) => u.toString() == name);
        if (removed >= 0) {
          _subStack.removeAt(removed);
          final fallback = _subStack.isNotEmpty
              ? _subStack.last
              : Uri(path: _tabRoutes[_tabIndex.value]);
          _currentUri = fallback;
          _suppressObserver = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _suppressObserver = false;
            SystemNavigator.routeInformationUpdated(uri: fallback);
            notifyListeners();
          });
        }
      },
    );
  }

  @override
  void dispose() {
    controller.removeListener(_handleAuthChanged);
    _tabIndex.dispose();
    super.dispose();
  }
}

class _UrlSyncObserver extends NavigatorObserver {
  _UrlSyncObserver({required this.onLocationChanged});

  final void Function(String? routeName) onLocationChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && route is PageRoute) {
      onLocationChanged(route.settings.name);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute) {
      onLocationChanged(newRoute.settings.name);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute is PageRoute) {
      onLocationChanged(previousRoute.settings.name);
    }
  }
}

class _Message extends StatelessWidget {
  const _Message(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('DinPet')),
    body: Center(child: Text(message, textAlign: TextAlign.center)),
  );
}

class _EmployeeIndex extends StatelessWidget {
  const _EmployeeIndex();
  @override
  Widget build(BuildContext context) {
    final access = DinPetScope.watch(context).access;
    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý DinPet')),
      body: ListView(
        children: [
          for (final route in AppRoutes.employeePages(access))
            if (route != AppRoutes.admin)
              ListTile(
                title: Text(AppRoutes.pages[route]!),
                onTap: () => Navigator.pushNamed(context, route),
              ),
        ],
      ),
    );
  }
}
