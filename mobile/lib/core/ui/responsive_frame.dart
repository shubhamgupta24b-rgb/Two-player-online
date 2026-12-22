import 'package:flutter/material.dart';

class ResponsiveFrame extends StatelessWidget {
  static const double maxContentWidth = 520;

  final Widget? child;

  const ResponsiveFrame({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        if (!available.isFinite || available <= maxContentWidth) {
          return child ?? const SizedBox.shrink();
        }
        final media = MediaQuery.of(context);
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : media.size.height;
        return Center(
          child: MediaQuery(
            data: media.copyWith(size: Size(maxContentWidth, height)),
            child: ConstrainedBox(
              constraints: BoxConstraints.tightFor(
                width: maxContentWidth,
                height: constraints.maxHeight.isFinite ? height : null,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
