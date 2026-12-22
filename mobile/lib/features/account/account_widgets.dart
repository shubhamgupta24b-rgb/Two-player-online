import 'package:flutter/material.dart';
import '../../core/ui/app_ui.dart';

/// A text field styled like the name field on the start page.
class AccountField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final int maxLength;
  final Iterable<String>? autofill;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final Key? fieldKey;
  final TextInputType? keyboard;

  /// Room kept clear above the keyboard when the field is focused (e.g. for the button
  /// under it).
  final double keepVisibleBelow;
  const AccountField(
      {super.key,
      required this.controller,
      required this.hint,
      this.obscure = false,
      this.maxLength = 20,
      this.autofill,
      this.action = TextInputAction.next,
      this.onSubmitted,
      this.suffix,
      this.fieldKey,
      this.keyboard,
      this.keepVisibleBelow = 20});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return TextField(
      key: fieldKey,
      controller: controller,
      obscureText: obscure,
      enableSuggestions: !obscure,
      autocorrect: false,
      keyboardType: keyboard ?? (obscure ? TextInputType.visiblePassword : TextInputType.text),
      textCapitalization: TextCapitalization.none,
      scrollPadding: EdgeInsets.fromLTRB(20, 20, 20, keepVisibleBelow),
      maxLength: maxLength,
      autofillHints: autofill,
      textInputAction: action,
      onSubmitted: onSubmitted,
      cursorColor: t.light ? LightColors.ink : Brand.gold,
      style: TextStyle(
          fontFamily: Fonts.body,
          color: t.onLight ? FlatPalette.ink : t.text,
          fontWeight: FontWeight.w900,
          fontSize: 17),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        suffixIcon: suffix,
        hintStyle: TextStyle(
            fontFamily: Fonts.body,
            fontWeight: FontWeight.w700,
            color: t.onLight ? FlatPalette.inkMuted : t.label),
        filled: true,
        fillColor: t.onLight ? Colors.white : t.surfaceStrong,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        enabledBorder: OutlineInputBorder(
            borderRadius: Radii.rButton,
            borderSide: BorderSide(
                color: t.onLight
                    ? FlatPalette.stroke
                    : (t.light ? LightColors.stroke : Colors.white.withValues(alpha: 0.14)))),
        focusedBorder: OutlineInputBorder(
            borderRadius: Radii.rButton,
            borderSide: BorderSide(
                color: t.onLight ? FlatPalette.ink : (t.light ? Skin.accentDeep : Brand.gold),
                width: 2)),
      ),
    );
  }
}

/// A rounded card with a title and body text, as on the Privacy page.
class InfoCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Color? tint;
  const InfoCard({super.key, this.title, required this.child, this.tint});
  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: context.skin.surface(radius: Radii.lg, depth: 0.8, tint: tint),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null) ...[
          Text(title!,
              style: TextStyle(
                  fontFamily: Fonts.body,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  color: t.onLight ? FlatPalette.ink : t.text)),
          const SizedBox(height: 4),
        ],
        DefaultTextStyle.merge(
            style: TextStyle(
                fontFamily: Fonts.body,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                height: 1.4,
                color: t.onLight ? FlatPalette.inkMuted : t.textMuted),
            child: child),
      ]),
    );
  }
}

/// The scrollable, edge-to-edge safe page frame used by the account pages.
class AccountPage extends StatelessWidget {
  final List<Widget> children;
  final double maxWidth;
  const AccountPage({super.key, required this.children, this.maxWidth = 560});
  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: true,
        body: AppBackground(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: ListView(
                    // Scrolling the page puts the keyboard away, as in native apps.
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: children),
              ),
            ),
          ),
        ),
      );
}
