// ignore_for_file: avoid_print
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:strivacity_flutter/strivacity_flutter.dart';

import '../view_factory.dart';

/// Arguments passed to [LoginPage]
///
/// [optionalOidcParams] is used when starting the login flow from the app instead of via an OIDC request to the SDK
/// [sessionId] is used by "entry" feature
/// [language] is used to set the login renderer's language on the login page
///
/// Either may be set - think of it as a union value.
typedef LoginPageArguments = ({OidcParams? optionalOidcParams, String? sessionId, String? language});

extension LoginPageArgumentUriFactory on LoginPageArguments {
  static LoginPageArguments createFrom(Uri uri) {
    return (
      sessionId: uri.queryParameters['session_id'],
      optionalOidcParams: null,
      language: uri.queryParameters['language']
    );
  }
}

class LoginPage extends StatefulWidget {
  final StrivacitySDK sdk;

  const LoginPage({super.key, required this.sdk});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  LoginPageArguments? routeArguments;
  String language = ui.PlatformDispatcher.instance.locale.toLanguageTag();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final arguments = ModalRoute.of(context)?.settings.arguments as LoginPageArguments?;
    routeArguments = arguments;

    if (routeArguments?.language != null) {
      language = routeArguments!.language!;
    }
  }

  void _showErrorToast(String msg) {
    Fluttertoast.showToast(
      msg: msg,
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      timeInSecForIosWeb: 5,
      backgroundColor: Colors.red,
      textColor: Colors.white,
      fontSize: 16.0,
    );
  }

  void _onLogin(BuildContext context) {
    Navigator.of(context).pushReplacementNamed('/profile');
  }

  void _onError(BuildContext context, dynamic e, dynamic stackTrace) {
    debugPrint(e.toString());
    debugPrint(stackTrace.toString());
    _showErrorToast(e.toString());
  }

  void _onFallback(BuildContext context, Uri uri, String? errorMessage) {
    debugPrint('Fallback error: ${errorMessage ?? 'Unknown'}');
    Navigator.of(context).pushReplacementNamed('/login-fallback', arguments: {'url': uri.toString()});
  }

  void _onClose(BuildContext context) {
    Navigator.of(context).pushReplacementNamed('/home');
  }

  void _onGlobalMessage(String msg) {
    Fluttertoast.showToast(
      msg: msg,
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      timeInSecForIosWeb: 5,
      backgroundColor: Colors.red,
      textColor: Colors.white,
      fontSize: 16.0,
      webShowClose: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Padding(
          padding: EdgeInsets.only(left: 8.0, right: 8.0, top: 64.0, bottom: 16.0),
          child: LoginRenderer(
            sdk: widget.sdk,
            viewFactory: CustomViewFactory(),
            params: routeArguments?.optionalOidcParams,
            sessionId: routeArguments?.sessionId,
            language: language,
            onLogin: (_) => _onLogin(context),
            onError: (e, stackTrace) => _onError(context, e, stackTrace),
            onFallback: (uri, errorMessage) => _onFallback(context, uri, errorMessage),
            onClose: () => _onClose(context),
            onGlobalMessage: _onGlobalMessage,
            onLanguageChanged: (lang) => setState(() => language = lang),
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            Navigator.of(context).pushReplacementNamed('/init');
          },
          child: Icon(Icons.close),
        ),
      ),
    );
  }
}
