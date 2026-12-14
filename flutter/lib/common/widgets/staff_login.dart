import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/staff_auth.dart';
import 'package:flutter_hbb/desktop/widgets/pardis_art.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';

// Shows the staff login screen until a staff member or lab user signs in.
class StaffGate extends StatelessWidget {
  final Widget child;
  const StaffGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Obx(() => StaffAuth.loggedIn.value ? child : const StaffLoginPage());
  }
}

class StaffLoginPage extends StatefulWidget {
  final VoidCallback? onCloseWindow;
  const StaffLoginPage({super.key, this.onCloseWindow});

  @override
  State<StaffLoginPage> createState() => _StaffLoginPageState();
}

class _StaffLoginPageState extends State<StaffLoginPage> with WindowListener {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _labId = TextEditingController();
  final _labFocus = FocusNode();
  bool _hide = true;
  bool _busy = false;
  String _error = '';
  // 'choose' shows the two entrance buttons; 'staff' and 'lab' show their form.
  String _view = 'choose';

  @override
  void initState() {
    super.initState();
    if (isDesktop && !isWeb) {
      windowManager.addListener(this);
    }
  }

  @override
  void dispose() {
    if (isDesktop && !isWeb) {
      windowManager.removeListener(this);
    }
    _user.dispose();
    _pass.dispose();
    _labId.dispose();
    _labFocus.dispose();
    super.dispose();
  }

  @override
  void onWindowClose() {
    _closeApp();
  }

  Future<void> _closeApp() async {
    if (widget.onCloseWindow != null) {
      widget.onCloseWindow!.call();
      return;
    }
    if (isDesktop && !isWeb) {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    }
  }

  void _open(String view) {
    if (_busy) return;
    setState(() {
      _view = view;
      _error = '';
    });
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_view == 'staff') {
      final user = _user.text.trim();
      final pass = _pass.text;
      if (user.isEmpty || pass.isEmpty) return;
      setState(() {
        _busy = true;
        _error = '';
      });
      final err = await StaffAuth.login(user, pass);
      _pass.clear();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err == null ? '' : translate(err);
      });
      return;
    }
    final id = _labId.text.trim();
    if (id.length != 4) {
      setState(() => _error = translate('Lab ID must be 4 digits'));
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await StaffAuth.loginLab(id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err == null ? '' : translate(err);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = PdTokens.accent(context).withOpacity(0.06);
    // The app-wide hover colour is an opaque grey; keep it off this page.
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: MyTheme.appFontFamily),
        hoverColor: tint,
        highlightColor: tint,
        splashColor: tint,
      ),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final child = _view == 'choose'
        ? KeyedSubtree(key: const ValueKey('choose'), child: _chooser(context))
        : _view == 'staff'
            ? KeyedSubtree(
                key: const ValueKey('staff'), child: _staffForm(context))
            : KeyedSubtree(
                key: const ValueKey('lab'), child: _labForm(context));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_view != 'choose' && !_busy) _open('choose');
        },
      },
      child: Scaffold(
        body: Stack(children: [
          const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 190,
              child: ParsiDeskBottomArt()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    20, isDesktop && !isWeb ? 48 : 24, 20, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: PdCard(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                    margin: EdgeInsets.zero,
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (widget, animation) =>
                            FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.04),
                              end: Offset.zero,
                            ).animate(animation),
                            child: widget,
                          ),
                        ),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isDesktop && !isWeb)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 38,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onPanStart: (_) => windowManager.startDragging(),
                        child: const SizedBox.expand(),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: PdThemeToggle(compact: true),
                    ),
                    if (!isMacOS && !kUseCompatibleUiMode) ...[
                      _PreLoginCaptionButton(
                        tooltip: translate('Minimize'),
                        icon: Icons.remove_rounded,
                        onTap: () => windowManager.minimize(),
                      ),
                      _PreLoginCaptionButton(
                        tooltip: translate('Close'),
                        icon: Icons.close_rounded,
                        isClose: true,
                        onTap: _closeApp,
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            const PositionedDirectional(
              top: 0,
              end: 0,
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: PdThemeToggle(),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Center(child: ParsiDeskHeader()),
        const SizedBox(height: 18),
        Text(translate('Staff login'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _backRow(BuildContext context, String title) {
    return Row(children: [
      IconButton(
        tooltip: translate('Back'),
        onPressed: _busy ? null : () => _open('choose'),
        icon: const Icon(Icons.arrow_back_rounded, size: 20),
      ),
      Expanded(
        child: Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    ]);
  }

  // First page: two distinctive entrances, ParsiPol staff and labs.
  Widget _chooser(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context),
        const SizedBox(height: 22),
        _EntranceButton(
          icon: Icons.admin_panel_settings_rounded,
          title: translate('Parsipol staff'),
          subtitle: translate('Username and password'),
          filled: true,
          onTap: _busy ? null : () => _open('staff'),
        ),
        const SizedBox(height: 12),
        _EntranceButton(
          icon: Icons.science_rounded,
          title: translate('Labs'),
          subtitle: translate('4-digit Lab ID'),
          filled: false,
          onTap: _busy ? null : () => _open('lab'),
        ),
      ],
    );
  }

  Widget _staffForm(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backRow(context, translate('Parsipol staff')),
        const SizedBox(height: 16),
        TextField(
          controller: _user,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: translate('Username')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          obscureText: _hide,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _signIn(),
          decoration: InputDecoration(
            labelText: translate('Password'),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_off : Icons.visibility,
                  size: 20),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        _errorText(theme),
        const SizedBox(height: 20),
        _loginButton(),
      ],
    );
  }

  Widget _labForm(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backRow(context, translate('Labs')),
        const SizedBox(height: 20),
        Text(translate('Enter your 4-digit Lab ID'),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13,
                color: theme.textTheme.bodySmall?.color?.withOpacity(0.75))),
        const SizedBox(height: 16),
        _LabPinField(
          controller: _labId,
          focusNode: _labFocus,
          enabled: !_busy,
          onChanged: (v) {
            if (_error.isNotEmpty) setState(() => _error = '');
            // The Lab ID alone signs the device in once all 4 digits are there.
            if (v.trim().length == 4) _signIn();
          },
          onSubmitted: (_) => _signIn(),
        ),
        _errorText(theme),
        const SizedBox(height: 20),
        _loginButton(),
      ],
    );
  }

  Widget _errorText(ThemeData theme) {
    if (_error.isEmpty) return const SizedBox.shrink();
    final danger = PdTokens.danger(context);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: danger.withOpacity(0.08),
        borderRadius: BorderRadius.circular(PdTokens.radiusSmall),
        border: Border.all(color: danger.withOpacity(0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline_rounded, size: 17, color: danger),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_error,
                style: TextStyle(color: danger, fontSize: 13, height: 1.45)),
          ),
        ],
      ),
    );
  }

  Widget _loginButton() {
    return SizedBox(
      height: 44,
      child: ElevatedButton(
        onPressed: _busy ? null : _signIn,
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Text(translate('Login')),
      ),
    );
  }
}

// Large entrance tile: solid accent for staff, outlined surface for labs.
class _EntranceButton extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool filled;
  final VoidCallback? onTap;
  const _EntranceButton(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.filled,
      required this.onTap});

  @override
  State<_EntranceButton> createState() => _EntranceButtonState();
}

class _EntranceButtonState extends State<_EntranceButton> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final filled = widget.filled;
    final accent = PdTokens.accent(context);
    final active = _hover || _focus;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fg =
        filled ? Colors.white : Theme.of(context).textTheme.titleLarge?.color;
    final sub = filled ? Colors.white.withOpacity(0.85) : PdTokens.muted(context);
    final radius = BorderRadius.circular(16);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: filled
            ? (active ? Color.lerp(accent, Colors.black, 0.12)! : accent)
            : (active
                ? Color.alphaBlend(
                    accent.withOpacity(0.05), PdTokens.surface(context))
                : PdTokens.surface(context)),
        border: Border.all(
            color: filled
                ? Colors.transparent
                : (active
                    ? accent.withOpacity(0.55)
                    : PdTokens.border(context)),
            width: 1.2),
        boxShadow: [
          BoxShadow(
              color: accent.withOpacity(filled
                  ? (active ? 0.30 : 0.18)
                  : (active ? 0.12 : 0.0)),
              blurRadius: active ? 20 : 12,
              offset: Offset(0, active ? 8 : 4)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (v) => setState(() => _hover = v),
          onFocusChange: (v) => setState(() => _focus = v),
          borderRadius: radius,
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashColor: filled
              ? Colors.white.withOpacity(0.14)
              : accent.withOpacity(0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  color: filled
                      ? Colors.white.withOpacity(0.16)
                      : accent.withOpacity(0.10),
                ),
                child: Icon(widget.icon,
                    size: 24, color: filled ? Colors.white : accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: TextStyle(
                            fontFamily: MyTheme.appFontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: fg)),
                    const SizedBox(height: 3),
                    Text(widget.subtitle,
                        style: TextStyle(
                            fontFamily: MyTheme.appFontFamily, fontSize: 12.5, color: sub)),
                  ],
                ),
              ),
              AnimatedSlide(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                offset: Offset(active ? (rtl ? -0.18 : 0.18) : 0, 0),
                child: Icon(Icons.chevron_right_rounded,
                    size: 22,
                    color: filled
                        ? Colors.white.withOpacity(0.85)
                        : (active ? accent : PdTokens.muted(context))),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


// 4-box visual PIN field backed by a single real TextField so paste, backspace,
// mobile keyboards, and tests all work natively.
class _LabPinField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  const _LabPinField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PdTokens.accent(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: 62,
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([controller, focusNode]),
              builder: (context, _) {
                final text = controller.text;
                final focused = focusNode.hasFocus;
                final activeIndex = text.length < 4 ? text.length : 3;
                return Row(
                  children: [
                    for (var i = 0; i < 4; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: PdTokens.surface(context),
                            borderRadius: BorderRadius.circular(
                                PdTokens.radiusControl),
                            border: Border.all(
                              color: focused && i == activeIndex
                                  ? accent
                                  : i < text.length
                                      ? accent.withOpacity(0.45)
                                      : PdTokens.border(context),
                              width: focused && i == activeIndex ? 1.8 : 1.1,
                            ),
                            boxShadow: focused && i == activeIndex
                                ? [
                                    BoxShadow(
                                      color: accent.withOpacity(0.14),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: i < text.length
                              ? Text(
                                  text[i],
                                  style: TextStyle(
                                    fontFamily: MyTheme.appFontFamily,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                )
                              : Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: PdTokens.muted(context)
                                        .withOpacity(0.28),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0.01,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  cursorColor: Colors.transparent,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreLoginCaptionButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final bool isClose;
  final VoidCallback onTap;

  const _PreLoginCaptionButton({
    required this.tooltip,
    required this.icon,
    this.isClose = false,
    required this.onTap,
  });

  @override
  State<_PreLoginCaptionButton> createState() => _PreLoginCaptionButtonState();
}

class _PreLoginCaptionButtonState extends State<_PreLoginCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (widget.isClose
            ? const Color(0xFFE81123)
            : PdTokens.subtle(context))
        : Colors.transparent;
    final fg = _hovered && widget.isClose
        ? Colors.white
        : Theme.of(context).textTheme.bodyMedium?.color;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 44,
            height: 38,
            color: bg,
            alignment: Alignment.center,
            child: Icon(widget.icon, size: 17, color: fg),
          ),
        ),
      ),
    );
  }
}
