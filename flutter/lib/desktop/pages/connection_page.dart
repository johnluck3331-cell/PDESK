// main window right pane

import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/service_status_helper.dart';
import 'package:flutter_hbb/common/widgets/connection_page_title.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/peer_tab_page.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;

class OnlineStatusWidget extends StatefulWidget {
  const OnlineStatusWidget(
      {Key? key, this.onSvcStatusChanged, this.showServiceActions = false})
      : super(key: key);

  final VoidCallback? onSvcStatusChanged;
  final bool showServiceActions;

  @override
  State<OnlineStatusWidget> createState() => _OnlineStatusWidgetState();
}

/// State for the connection page.
class _OnlineStatusWidgetState extends State<OnlineStatusWidget> {
  final _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  final _svcIsUsingPublicServer = true.obs;
  final _autoConnect = ServiceAutoConnectGuard();
  Timer? _updateTimer;

  double get em => 14.0;
  double? get height => bind.isIncomingOnly() ? null : em * 3;

  void onUsePublicServerGuide() {
    const url = "https://desk.parsipol.com";
    canLaunchUrlString(url).then((can) {
      if (can) {
        launchUrlString(url);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(Duration(seconds: 1), () async {
      updateStatus();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  Widget _buildPardisReadyPill(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ms = ParsipolServerPing.latencyMs.value;
    final success = PdTokens.success(context);
    final Color pingColor = ms == null
        ? PdTokens.muted(context)
        : ms <= 80
            ? success
            : ms <= 180
                ? kColorWarn
                : PdTokens.danger(context);
    final serverTextColor =
        dark ? const Color(0xFFC8DADF) : const Color(0xFF2F4850);
    final hairlineColor =
        (dark ? Colors.white : const Color(0xFF14232A)).withOpacity(0.18);

    Widget divider() => Container(
          width: 1,
          height: 12,
          color: hairlineColor,
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 9,
        runSpacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 8,
                width: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: success,
                  boxShadow: [
                    BoxShadow(
                      color: success.withOpacity(0.35),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                translate('Ready'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          divider(),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dns_rounded,
                size: 14,
                color: PdTokens.accent(context),
              ),
              const SizedBox(width: 5),
              Text(
                translate('Powered by Parsipol dedicated server'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: serverTextColor,
                ),
              ),
            ],
          ),
          if (ms != null) ...[
            divider(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: pingColor.withOpacity(dark ? 0.16 : 0.11),
                borderRadius: BorderRadius.circular(PdTokens.radiusPill),
                border: Border.all(color: pingColor.withOpacity(0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 5.5,
                    width: 5.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: pingColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$ms ms',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: pingColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pardis = PdTokens.isPardis(context);
    if (widget.showServiceActions) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 44),
        child: Obx(() {
          final stopped = _svcStopped.value;
          final status = stateGlobal.svcStatus.value;
          if (pardis && !stopped && status == SvcStatus.ready) {
            widget.onSvcStatusChanged?.call();
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: _buildPardisReadyPill(context),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Icon(Icons.circle,
                        size: 10,
                        color: stopped || status == SvcStatus.connecting
                            ? kColorWarn
                            : status == SvcStatus.ready
                                ? PdTokens.success(context)
                                : PdTokens.danger(context)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: _buildConnStatusMsg()),
                ],
              ),
              if (stopped || status == SvcStatus.notReady)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ElevatedButton.icon(
                      onPressed: () => start_service(true),
                      icon: const Icon(Icons.power_settings_new),
                      label: Text(translate(stopped ? 'Start service' : 'Retry')),
                    ),
                  ),
                ),
            ],
          );
        }),
      );
    }
    final isIncomingOnly = bind.isIncomingOnly();
    startServiceWidget() => Offstage(
          offstage: !_svcStopped.value,
          child: InkWell(
                  onTap: () async {
                    await start_service(true);
                  },
                  child: Text(translate("Start service"),
                      style: TextStyle(
                          decoration: TextDecoration.underline, fontSize: em)))
              .marginOnly(left: em),
        );

    setupServerWidget() => Flexible(
          child: Offstage(
            offstage: !(!_svcStopped.value &&
                stateGlobal.svcStatus.value == SvcStatus.ready &&
                _svcIsUsingPublicServer.value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(', ', style: TextStyle(fontSize: em)),
                Flexible(
                  child: InkWell(
                    onTap: onUsePublicServerGuide,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            translate('setup_server_tip'),
                            style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize: em),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        );

    basicWidget() => Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              height: 8,
              width: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: _svcStopped.value ||
                        stateGlobal.svcStatus.value == SvcStatus.connecting
                    ? kColorWarn
                    : (stateGlobal.svcStatus.value == SvcStatus.ready
                        ? PdTokens.success(context)
                        : PdTokens.danger(context)),
              ),
            ).marginSymmetric(horizontal: em),
            Container(
              width: isIncomingOnly ? 226 : null,
              child: _buildConnStatusMsg(),
            ),
            // stop
            if (!isIncomingOnly) startServiceWidget(),
            // ready && public
            // No need to show the guide if is custom client.
            if (!isIncomingOnly) setupServerWidget(),
          ],
        );

    return Container(
      constraints: BoxConstraints(minHeight: height ?? 0),
      alignment: AlignmentDirectional.centerStart,
      child: Obx(() {
        final isReady =
            !_svcStopped.value && stateGlobal.svcStatus.value == SvcStatus.ready;
        if (isIncomingOnly) {
          return Column(
            children: [
              basicWidget(),
              Align(
                      child: startServiceWidget(),
                      alignment: Alignment.centerLeft)
                  .marginOnly(top: 2.0, left: 22.0),
            ],
          );
        }
        if (pardis && isReady) {
          widget.onSvcStatusChanged?.call();
          return _buildPardisReadyPill(context);
        }
        if (pardis) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: PdTokens.surface(context).withOpacity(0.88),
              borderRadius: BorderRadius.circular(PdTokens.radiusPill),
              border: Border.all(color: PdTokens.border(context)),
            ),
            child: basicWidget(),
          );
        }
        return basicWidget();
      }),
    ).paddingOnly(right: isIncomingOnly ? 8 : 0);
  }

  _buildConnStatusMsg() {
    widget.onSvcStatusChanged?.call();
    return Text(
      _svcStopped.value
          ? translate("Service is not running")
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? translate("connecting_status")
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? translate("not_ready_status")
                  : translate('Ready'),
      style: TextStyle(fontSize: em),
    );
  }

  updateStatus() async {
    final status =
        jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    final statusNum = status['status_num'] as int;
    if (statusNum == 0) {
      stateGlobal.svcStatus.value = SvcStatus.connecting;
    } else if (statusNum == -1) {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    } else if (statusNum == 1) {
      stateGlobal.svcStatus.value = SvcStatus.ready;
    } else {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    }
    _svcIsUsingPublicServer.value = await bind.mainIsUsingPublicServer();
    if (!_svcStopped.value && stateGlobal.svcStatus.value == SvcStatus.ready) {
      unawaited(ParsipolServerPing.measureOnceOnReady());
    }
    if (_autoConnect.shouldRetry(
        stopped: _svcStopped.value, status: stateGlobal.svcStatus.value)) {
      unawaited(start_service(true));
    }
    try {
      stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
    } catch (_) {}
  }
}

/// Connection page for connecting to a remote peer.
class ConnectionPage extends StatefulWidget {
  final bool embedded;
  const ConnectionPage({Key? key, this.embedded = false}) : super(key: key);

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

/// State for the connection page.
class _ConnectionPageState extends State<ConnectionPage>
    with SingleTickerProviderStateMixin, WindowListener {
  /// Controller for the id input bar.
  final _idController = IDTextEditingController();

  final RxBool _idInputFocused = false.obs;
  final FocusNode _idFocusNode = FocusNode();
  final TextEditingController _idEditingController = TextEditingController();

  String selectedConnectionType = 'Connect';

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  final _menuOpen = false.obs;

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _idFocusNode.addListener(onFocusChanged);
    if (_idController.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lastRemoteId = await bind.mainGetLastRemoteId();
        if (lastRemoteId != _idController.id) {
          setState(() {
            _idController.id = lastRemoteId;
          });
        }
      });
    }
    Get.put<TextEditingController>(_idEditingController);
    Get.put<IDTextEditingController>(_idController);
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    _idController.dispose();
    windowManager.removeListener(this);
    _allPeersLoader.clear();
    _idFocusNode.removeListener(onFocusChanged);
    _idFocusNode.dispose();
    _idEditingController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    if (Get.isRegistered<TextEditingController>()) {
      Get.delete<TextEditingController>();
    }
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    super.onWindowEvent(eventName);
    if (eventName == 'minimize') {
      isWindowMinimized = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      if (isWindowMinimized && isWindows) {
        // windows can't update when minimized.
        Get.forceAppUpdate();
      }
      isWindowMinimized = false;
    }
  }

  @override
  void onWindowEnterFullScreen() {
    // Remove edge border by setting the value to zero.
    stateGlobal.resizeEdgeSize.value = 0;
  }

  @override
  void onWindowLeaveFullScreen() {
    // Restore edge border to default edge size.
    stateGlobal.resizeEdgeSize.value = stateGlobal.isMaximized.isTrue
        ? kMaximizeEdgeSize
        : windowResizeEdgeSize;
  }

  @override
  void onWindowClose() {
    super.onWindowClose();
    bind.mainOnMainWindowClose();
  }

  void onFocusChanged() {
    _idInputFocused.value = _idFocusNode.hasFocus;
    if (_idFocusNode.hasFocus) {
      if (_allPeersLoader.needLoad) {
        _allPeersLoader.getAllPeers();
      }

      final textLength = _idEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      _idEditingController.selection =
          TextSelection(baseOffset: 0, extentOffset: textLength);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    final body = Column(
      children: [
        Row(
          children: [
            Flexible(child: _buildRemoteIDTextField(context)),
          ],
        ).marginOnly(top: widget.embedded ? 0 : (isWindows ? 6 : 22)),
        SizedBox(height: isWindows ? 14 : 12),
        if (!isWindows) Divider().paddingOnly(right: 12),
        Expanded(child: PeerTabPage()),
      ],
    );
    return Column(
      children: [
        Expanded(
            child: widget.embedded ? body : body.paddingOnly(left: 12.0)),
        if (!widget.embedded && !isOutgoingOnly) const Divider(height: 1),
        if (!widget.embedded && !isOutgoingOnly) OnlineStatusWidget()
      ],
    );
  }

  /// Callback for the connect button.
  /// Connects to the selected peer.
  void onConnect(
      {bool isFileTransfer = false,
      bool isViewCamera = false,
      bool isTerminal = false,
      bool isTcpTunneling = false}) {
    var id = _idController.id;
    connect(context, id,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling);
  }

  InputDecoration _winIdDecoration(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(PdTokens.radiusControl),
        borderSide: BorderSide(color: color, width: width));
    return InputDecoration(
      filled: true,
      fillColor: PdTokens.surface(context),
      counterText: '',
      hintText: _idInputFocused.value ? null : translate('Enter Remote ID'),
      hintStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          letterSpacing: 0,
          color: PdTokens.muted(context)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      border: border(PdTokens.border(context), 1),
      enabledBorder: border(PdTokens.border(context), 1),
      focusedBorder: border(PdTokens.accent(context), 1.6),
    );
  }

  /// UI for the remote ID TextField.
  /// Search for a peer.
  Widget _buildRemoteIDTextField(BuildContext context) {
    Widget buildActions() => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            mainAxisSize: isWindows ? MainAxisSize.min : MainAxisSize.max,
            children: [
              SizedBox(
                height: isWindows ? 50.0 : 28.0,
                width: isWindows ? 132.0 : null,
                child: ElevatedButton(
                  style: isWindows
                      ? ElevatedButton.styleFrom(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  PdTokens.radiusControl)),
                          textStyle: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600))
                      : null,
                  onPressed: () {
                    onConnect();
                  },
                  child: Text(translate("Connect")),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: isWindows ? 50.0 : 28.0,
                width: isWindows ? 50.0 : 28.0,
                decoration: BoxDecoration(
                  color: isWindows ? PdTokens.surface(context) : null,
                  border: Border.all(
                      color: isWindows
                          ? PdTokens.border(context)
                          : Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(
                      isWindows ? PdTokens.radiusControl : PdTokens.radiusXs),
                ),
                child: SizedBox.expand(
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      return Obx(() => InkWell(
                            child: _menuOpen.value
                                ? Transform.rotate(
                                    angle: pi,
                                    child: Icon(IconFont.more, size: 14),
                                  )
                                : Icon(IconFont.more, size: 14),
                            onTap: () async {
                              _menuOpen.value = true;
                              final button =
                                  context.findRenderObject()! as RenderBox;
                              final overlay = Navigator.of(context)
                                  .overlay!
                                  .context
                                  .findRenderObject()! as RenderBox;
                              final position = RelativeRect.fromRect(
                                Rect.fromPoints(
                                  button.localToGlobal(
                                      Offset(0, button.size.height),
                                      ancestor: overlay),
                                  button.localToGlobal(
                                      button.size.bottomRight(Offset.zero),
                                      ancestor: overlay),
                                ),
                                Offset.zero & overlay.size,
                              );
                              await mod_menu
                                  .showMenu(
                                context: context,
                                position: position,
                                items: [
                                  (
                                    'Transfer file',
                                    () => onConnect(isFileTransfer: true)
                                  ),
                                  (
                                    'View camera',
                                    () => onConnect(isViewCamera: true)
                                  ),
                                  (
                                    '${translate('Terminal')} (beta)',
                                    () => onConnect(isTerminal: true)
                                  ),
                                  // `connect` routes this through the
                                  // desktop path only; the peer card gates
                                  // it the same way.
                                  if (isDesktop)
                                    (
                                      'TCP tunneling',
                                      () => onConnect(isTcpTunneling: true)
                                    ),
                                ]
                                    .map((e) => MenuEntryButton<String>(
                                          childBuilder: (TextStyle? style) =>
                                              Text(
                                            translate(e.$1),
                                            style: style,
                                          ),
                                          proc: () => e.$2(),
                                          padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  kDesktopMenuPadding.left),
                                          dismissOnClicked: true,
                                        ))
                                    .map((e) => e.build(
                                        context,
                                        const MenuConfig(
                                            commonColor: CustomPopupMenuTheme
                                                .commonColor,
                                            height: CustomPopupMenuTheme.height,
                                            dividerHeight: CustomPopupMenuTheme
                                                .dividerHeight)))
                                    .expand((i) => i)
                                    .toList(),
                                elevation: 8,
                              )
                                  .then((_) {
                                _menuOpen.value = false;
                              });
                            },
                          ));
                    },
                  ),
                ),
              ),
            ]);
    final idCardInner = Ink(
      child: Column(
        children: [
          getConnectionPageTitle(context, false)
              .marginOnly(bottom: isWindows ? 14 : 15),
          Row(
            children: [
              Expanded(
                  child: RawAutocomplete<Peer>(
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text == '') {
                      _autocompleteOpts = const Iterable<Peer>.empty();
                    } else if (_allPeersLoader.peers.isEmpty &&
                        !_allPeersLoader.isPeersLoaded) {
                      Peer emptyPeer = Peer(
                        id: '',
                        username: '',
                        hostname: '',
                        alias: '',
                        platform: '',
                        tags: [],
                        hash: '',
                        password: '',
                        forceAlwaysRelay: false,
                        rdpPort: '',
                        rdpUsername: '',
                        loginName: '',
                        device_group_name: '',
                        note: '',
                      );
                      _autocompleteOpts = [emptyPeer];
                    } else {
                      String textWithoutSpaces =
                          textEditingValue.text.replaceAll(" ", "");
                      if (int.tryParse(textWithoutSpaces) != null) {
                        textEditingValue = TextEditingValue(
                          text: textWithoutSpaces,
                          selection: textEditingValue.selection,
                        );
                      }
                      String textToFind = textEditingValue.text.toLowerCase();
                      _autocompleteOpts = _allPeersLoader.peers
                          .where((peer) =>
                              peer.id.toLowerCase().contains(textToFind) ||
                              peer.username
                                  .toLowerCase()
                                  .contains(textToFind) ||
                              peer.hostname
                                  .toLowerCase()
                                  .contains(textToFind) ||
                              peer.alias.toLowerCase().contains(textToFind))
                          .toList();
                      _allPeersLoader.queryOnlines(_autocompleteOpts);
                    }
                    return _autocompleteOpts;
                  },
                  focusNode: _idFocusNode,
                  textEditingController: _idEditingController,
                  fieldViewBuilder: (
                    BuildContext context,
                    TextEditingController fieldTextEditingController,
                    FocusNode fieldFocusNode,
                    VoidCallback onFieldSubmitted,
                  ) {
                    updateTextAndPreserveSelection(
                        fieldTextEditingController, _idController.text);
                    return Obx(() => TextField(
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.visiblePassword,
                          focusNode: fieldFocusNode,
                          style: TextStyle(
                            fontFamily: MyTheme.appFontFamily,
                            fontSize: isWindows ? 20 : 22,
                            height: isWindows ? 1.2 : 1.4,
                            fontWeight: isWindows ? FontWeight.w500 : null,
                            letterSpacing: isWindows ? 1.5 : null,
                          ),
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          cursorColor:
                              Theme.of(context).textTheme.titleLarge?.color,
                          decoration: isWindows
                              ? _winIdDecoration(context)
                              : InputDecoration(
                                  filled: false,
                                  counterText: '',
                                  hintText: _idInputFocused.value
                                      ? null
                                      : translate('Enter Remote ID'),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 15, vertical: 13)),
                          controller: fieldTextEditingController,
                          inputFormatters: [IDTextInputFormatter()],
                          onChanged: (v) {
                            _idController.id = v;
                          },
                          onSubmitted: (_) {
                            onConnect();
                          },
                        ).workaroundFreezeLinuxMint());
                  },
                  onSelected: (option) {
                    setState(() {
                      _idController.id = option.id;
                      FocusScope.of(context).unfocus();
                    });
                  },
                  optionsViewBuilder: (BuildContext context,
                      AutocompleteOnSelected<Peer> onSelected,
                      Iterable<Peer> options) {
                    options = _autocompleteOpts;
                    double maxHeight = options.length * 50;
                    if (options.length == 1) {
                      maxHeight = 52;
                    } else if (options.length == 3) {
                      maxHeight = 146;
                    } else if (options.length == 4) {
                      maxHeight = 193;
                    }
                    maxHeight = maxHeight.clamp(0, 200);

                    return Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.3),
                                blurRadius: 5,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: Material(
                                elevation: 4,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: maxHeight,
                                    maxWidth: 319,
                                  ),
                                  child: _allPeersLoader.peers.isEmpty &&
                                          !_allPeersLoader.isPeersLoaded
                                      ? Container(
                                          height: 80,
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ))
                                      : Padding(
                                          padding:
                                              const EdgeInsets.only(top: 5),
                                          child: ListView(
                                            children: options
                                                .map((peer) =>
                                                    AutocompletePeerTile(
                                                        onSelect: () =>
                                                            onSelected(peer),
                                                        peer: peer))
                                                .toList(),
                                          ),
                                        ),
                                ),
                              ))),
                    );
                  },
                )),
                if (isWindows) const SizedBox(width: 10),
                if (isWindows) buildActions(),
              ],
            ),
            if (!isWindows)
              Padding(
                padding: const EdgeInsets.only(top: 13.0),
                child: buildActions(),
              ),
          ],
        ),
    );
    final Widget w = isWindows
        ? PdCard(
            margin: widget.embedded
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(0, 8, 12, 0),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: idCardInner,
          )
        : Container(
            width: 320 + 20 * 2,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
            decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(13)),
                border: Border.all(
                    color: Theme.of(context).colorScheme.background)),
            child: idCardInner,
          );
    return Container(
        constraints: BoxConstraints(maxWidth: isWindows ? 640 : 600), child: w);
  }
}
