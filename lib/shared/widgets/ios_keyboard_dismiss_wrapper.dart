import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Computes a balanced [TextScaler] that respects iOS Dynamic Type / system
/// font scale while preventing extreme scaling from clipping dense cards.
TextScaler resolveAppTextScaler(MediaQueryData mediaQueryData) {
  final maxScale = mediaQueryData.size.width < 360.0 ? 1.12 : 1.20;
  return mediaQueryData.textScaler.clamp(
    minScaleFactor: 0.92,
    maxScaleFactor: maxScale,
  );
}

/// Dismisses active text focus on outside taps and displays a compact iOS
/// "Done" accessory bar above numeric/phone keyboards that lack a submit key.
class IosKeyboardDismissWrapper extends StatefulWidget {
  final Widget child;
  final bool isDark;
  final String? doneLabel;

  @visibleForTesting
  final bool forceIosToolbarForTest;

  const IosKeyboardDismissWrapper({
    super.key,
    required this.child,
    required this.isDark,
    this.doneLabel,
    this.forceIosToolbarForTest = false,
  });

  @override
  State<IosKeyboardDismissWrapper> createState() =>
      _IosKeyboardDismissWrapperState();
}

class _IosKeyboardDismissWrapperState extends State<IosKeyboardDismissWrapper> {
  bool _showDoneBar = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_handleFocusChange);
    _showDoneBar = _isNumericOrPhoneInputFocused();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    final nextShow = _isNumericOrPhoneInputFocused();
    if (nextShow == _showDoneBar) return;

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final deferredShow = _isNumericOrPhoneInputFocused();
        if (deferredShow != _showDoneBar) {
          setState(() => _showDoneBar = deferredShow);
        }
      });
      return;
    }

    setState(() => _showDoneBar = nextShow);
  }

  bool _isNumericOrPhoneInputFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    final editable = (focusContext.widget is EditableText
            ? focusContext.widget as EditableText
            : focusContext.findAncestorWidgetOfExactType<EditableText>()) ??
        _findDescendantEditableText(focusContext, depth: 0);
    if (editable == null) return false;
    final keyboardIndex = editable.keyboardType.index;
    return keyboardIndex == TextInputType.number.index ||
        keyboardIndex == TextInputType.phone.index;
  }

  EditableText? _findDescendantEditableText(
    BuildContext context, {
    required int depth,
  }) {
    if (context.widget is EditableText) {
      return context.widget as EditableText;
    }
    if (depth >= 4) return null;

    EditableText? match;
    context.visitChildElements((element) {
      if (match != null) return;
      match = _findDescendantEditableText(element, depth: depth + 1);
    });
    return match;
  }

  void _dismissKeyboard() {
    final currentFocus = FocusManager.instance.primaryFocus;
    if (currentFocus != null && currentFocus.hasFocus) {
      currentFocus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIos =
        widget.forceIosToolbarForTest ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final showAccessoryBar = isIos && _showDoneBar && bottomInset > 0;

    return Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _dismissKeyboard,
          child: widget.child,
        ),
        if (showAccessoryBar)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            child: Material(
              color: widget.isDark
                  ? const Color(0xF50E1B2E)
                  : const Color(0xF5F5FAFF),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: widget.isDark
                          ? const Color(0x4038BDF8)
                          : const Color(0xFFBAE6FD),
                      width: 1,
                    ),
                  ),
                ),
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('ios_keyboard_done_button'),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _dismissKeyboard();
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    minimumSize: const Size(48, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    widget.doneLabel ?? 'common.done'.tr(),
                    style: TextStyle(
                      color: widget.isDark
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF0284C7),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
