import 'package:flutter/widgets.dart';
import 'package:flutter_intro/flutter_intro.dart';

/// Put directly inside an [Intro]. While a guided tour is showing, Back
/// closes the tour instead of leaving the screen.
///
/// flutter_intro draws its bubble in the app's root overlay and only removes
/// it when the tour finishes, so leaving the screen mid-tour used to leave
/// the bubble floating over the next screen (and its callbacks pointing at
/// widgets that no longer exist).
class IntroBackGuard extends StatelessWidget {
  final Widget child;

  const IntroBackGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final intro = Intro.of(context);
    return ValueListenableBuilder<IntroStatus>(
      valueListenable: intro.statusNotifier,
      builder: (context, status, child) => PopScope(
        canPop: !status.isOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && intro.status.isOpen) intro.dispose();
        },
        child: child!,
      ),
      child: child,
    );
  }
}
