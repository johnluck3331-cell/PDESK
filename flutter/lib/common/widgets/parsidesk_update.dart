import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/parsidesk_brand.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

const _kMembersUrl = 'https://desk.parsipol.com/members/';
const _kDownloadEvent = 'parsidesk-download-new-version';
const _kInstallEvent = 'parsidesk-update-me';
const _kCyan = Color(0xFF06B6D4);

bool _notificationShown = false;

Color _pardisGold(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFD4AE74)
        : const Color(0xFFB8925A);

Color _pardisButtonFill(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF16958D)
        : PdTokens.accent(context);

/// One-shot startup prompt. The persistent card stays available afterwards.
void triggerParsideskUpdateNotification(String updateUrl) {
  if (isWeb || updateUrl.isEmpty || _notificationShown) return;
  _notificationShown = true;
  showParsideskUpdateDialog();
}

Future<void> showParsideskUpdateDialog() async {
  final version = bind.mainGetNewVersion();
  var current = '';
  var notes = '';
  try {
    current = await bind.mainGetVersion();
  } catch (_) {}
  try {
    final raw = await bind.mainGetCommon(key: 'parsidesk-update-info');
    if (raw.isNotEmpty && !raw.startsWith('error:')) {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['notes'] != null) {
        notes = decoded['notes'].toString().trim();
      }
    }
  } catch (_) {}
  final badgeText = current.isNotEmpty && version.isNotEmpty && current != version
      ? '$current → $version'
      : version;
  gFFI.dialogManager.dismissAll();
  await gFFI.dialogManager.show((setState, close, context) {
    final accent = PdTokens.accent(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomAlertDialog(
      title: null,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: dark
                      ? const [Color(0xFF167B75), Color(0xFF0E3D3F)]
                      : [
                          accent,
                          Color.lerp(accent, const Color(0xFF14232A), 0.45)!,
                        ],
                ),
                borderRadius:
                    BorderRadius.circular(PdTokens.radiusControl + 2),
                border: Border.all(color: Colors.white.withOpacity(0.14)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withOpacity(0.22)),
                    ),
                    child: const Icon(Icons.system_update_alt_rounded,
                        color: Colors.white, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          translate('Update available'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (badgeText.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.24)),
                            ),
                            child: Text(
                              badgeText,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              translate('A new version is ready to download and install.'),
              style: const TextStyle(fontSize: 13.5, height: 1.5),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: PdTokens.subtle(context),
                  borderRadius: BorderRadius.circular(PdTokens.radiusControl),
                  border: Border.all(color: PdTokens.border(context)),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 140),
                  child: SingleChildScrollView(
                    child: Text(
                      notes,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: PdTokens.body(context).color,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        dialogButton('Later', onPressed: close, isOutline: true),
        dialogButton('Update now', onPressed: () {
          close();
          startParsideskUpdate();
        }),
      ],
      onCancel: close,
    );
  });
}

/// Begins the update. On Windows this downloads and installs in-app in one
/// seamless modal; on other platforms it opens the download page.
Future<void> startParsideskUpdate() async {
  if (!isWindows) {
    await launchUrl(Uri.parse(_kMembersUrl));
    return;
  }

  final downloadId = SimpleWrapper('');
  final onCanceled = SimpleWrapper<VoidCallback>(() {});
  final stage = ValueNotifier<String>('preparing');
  var userClosed = false;

  Future<void> cancel() async {
    userClosed = true;
    onCanceled.value();
    if (downloadId.value.isNotEmpty) {
      await bind.mainSetCommon(
          key: 'cancel-downloader', value: downloadId.value);
      for (int i = 0; i < 10; i++) {
        await Future.delayed(const Duration(milliseconds: 300));
        if ('error:Downloader not found' ==
            await bind.mainGetCommon(
                key: 'download-data-${downloadId.value}')) {
          break;
        }
      }
    }
  }

  final verifiedUrl = ValueNotifier<String?>(null);

  gFFI.dialogManager.dismissAll();
  gFFI.dialogManager.show((setState, close, context) {
    final accent = PdTokens.accent(context);
    return CustomAlertDialog(
      title: ValueListenableBuilder<String>(
        valueListenable: stage,
        builder: (context, currentStage, _) {
          final isInstalling = currentStage == 'installing';
          final titleKey = currentStage == 'preparing'
              ? 'Preparing for installation ...'
              : isInstalling
                  ? 'Installing update'
                  : 'Downloading update';
          return Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isInstalling
                      ? Icons.install_desktop_rounded
                      : Icons.system_update_alt_rounded,
                  color: accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(translate(titleKey))),
            ],
          );
        },
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 320, maxWidth: 400),
        child: ValueListenableBuilder<String?>(
          valueListenable: verifiedUrl,
          builder: (context, url, _) {
            if (url == null) {
              return Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    minHeight: 10,
                    backgroundColor: accent.withOpacity(0.12),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              );
            }
            return ParsideskUpdateProgress(
              url,
              downloadId,
              onCanceled,
              onStageChanged: (s) {
                if (stage.value != s) stage.value = s;
              },
            ).paddingOnly(top: 8);
          },
        ),
      ),
      actions: [
        ValueListenableBuilder<String>(
          valueListenable: stage,
          builder: (context, currentStage, _) {
            if (currentStage == 'installing') {
              return const SizedBox.shrink();
            }
            return dialogButton('Cancel', onPressed: () async {
              await cancel();
              close();
            }, isOutline: true);
          },
        ),
      ],
      onCancel: () async {
        if (stage.value == 'installing') return;
        await cancel();
        close();
      },
    );
  });

  final String url;
  try {
    url = await bind.mainGetCommon(key: 'parsidesk-verified-download-url');
  } catch (e) {
    if (!userClosed) _showParsideskUpdateError(e.toString());
    return;
  }
  if (userClosed) return;
  if (url.isEmpty || url.startsWith('error:')) {
    _showParsideskUpdateError(url.replaceFirst('error:', ''));
    return;
  }
  stage.value = 'downloading';
  verifiedUrl.value = url;
}

void _showParsideskUpdateError(String error) {
  debugPrint('ParsiDesk update error: $error');
  gFFI.dialogManager.dismissAll();
  gFFI.dialogManager.show((setState, close, context) {
    return CustomAlertDialog(
      title: Row(children: [
        Icon(Icons.error_outline_rounded, color: PdTokens.danger(context)),
        const SizedBox(width: 10),
        Expanded(child: Text(translate('Error'))),
      ]),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(translate(
                'The update could not be completed. Retry or download it from the website.')),
            if (error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: PdTokens.subtle(context),
                  borderRadius: BorderRadius.circular(PdTokens.radiusSmall),
                  border: Border.all(color: PdTokens.border(context)),
                ),
                child: SelectionArea(
                  child: Text(error,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                          fontSize: 12, color: PdTokens.muted(context))),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        dialogButton('Download', onPressed: () {
          launchUrl(Uri.parse(_kMembersUrl));
          close();
        }, isOutline: true),
        dialogButton('Retry', onPressed: () {
          close();
          startParsideskUpdate();
        }),
        dialogButton('Close', onPressed: close, isOutline: true),
      ],
      onCancel: close,
    );
  });
}

/// A compact, theme-aware card that remains on the home page until updated.
class ParsideskUpdateCard extends StatelessWidget {
  final String updateUrl;
  const ParsideskUpdateCard({Key? key, required this.updateUrl})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final version = bind.mainGetNewVersion();
    final accent = PdTokens.accent(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        PdTokens.isPardis(context) ? _pardisGold(context) : _kCyan;
    final icon = Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: accent.withOpacity(dark ? 0.18 : 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.system_update_alt_rounded, color: accent, size: 20),
    );
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(translate('Update available'),
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700)),
            if (version.isNotEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withOpacity(dark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(PdTokens.radiusPill),
                ),
                child: Text(
                  version,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          translate('A new version is available.'),
          style: TextStyle(fontSize: 12, color: PdTokens.muted(context)),
        ),
      ],
    );
    final button = ElevatedButton(
      onPressed: () => startParsideskUpdate(),
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: _pardisButtonFill(context),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PdTokens.radiusControl)),
      ),
      child: Text(translate('Update now')),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 340;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                accent.withOpacity(dark ? 0.12 : 0.08),
                secondary.withOpacity(dark ? 0.10 : 0.10),
              ],
            ),
            borderRadius: BorderRadius.circular(PdTokens.cardRadius(context)),
            border: Border.all(
                color: accent.withOpacity(dark ? 0.34 : 0.30)),
          ),
          child: isWide
              ? Row(children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(child: text),
                  const SizedBox(width: 10),
                  button,
                ])
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(child: text),
                    ]),
                    const SizedBox(height: 11),
                    SizedBox(width: double.infinity, child: button),
                  ],
                ),
        );
      },
    );
  }
}

class ParsideskUpdateProgress extends StatefulWidget {
  final String downloadUrl;
  final SimpleWrapper downloadId;
  final SimpleWrapper onCanceled;
  final ValueChanged<String>? onStageChanged;
  const ParsideskUpdateProgress(
      this.downloadUrl, this.downloadId, this.onCanceled,
      {Key? key, this.onStageChanged})
      : super(key: key);

  @override
  State<ParsideskUpdateProgress> createState() =>
      _ParsideskUpdateProgressState();
}

class _ParsideskUpdateProgressState extends State<ParsideskUpdateProgress> {
  Timer? _timer;
  int? _totalSize;
  int _downloadedSize = 0;
  bool _downloadFinished = false;
  bool _installing = false;
  int _getDataFailedCount = 0;

  @override
  void initState() {
    super.initState();
    widget.onCanceled.value = () => _cancelQueryTimer();
    platformFFI.registerEventHandler(
        _kDownloadEvent, _kDownloadEvent, _handleDownload,
        replace: true);
    bind.mainSetCommon(
        key: 'parsidesk-download-new-version', value: widget.downloadUrl);
  }

  @override
  void dispose() {
    _cancelQueryTimer();
    platformFFI.unregisterEventHandler(_kDownloadEvent, _kDownloadEvent);
    platformFFI.unregisterEventHandler(_kInstallEvent, _kInstallEvent);
    super.dispose();
  }

  void _cancelQueryTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _handleDownload(Map<String, dynamic> evt) async {
    if (evt.containsKey('id')) {
      widget.downloadId.value = evt['id'] as String;
      _timer = Timer.periodic(
          const Duration(milliseconds: 300), (_) => _updateDownloadData());
    } else {
      _onError(evt['error']?.toString() ?? '$evt');
    }
  }

  void _updateDownloadData() {
    String err = '';
    final data =
        bind.mainGetCommonSync(key: 'download-data-${widget.downloadId.value}');
    if (data.startsWith('error:')) {
      err = data.substring('error:'.length);
    } else {
      try {
        jsonDecode(data).forEach((key, value) {
          if (key == 'total_size') {
            if (value is int) _totalSize = value;
          } else if (key == 'downloaded_size') {
            _downloadedSize = value as int;
          } else if (key == 'finished') {
            _downloadFinished = value as bool;
          } else if (key == 'error') {
            if (value != null) err = value.toString();
          }
        });
        if (err.isEmpty &&
            _downloadFinished &&
            _totalSize != null &&
            _totalSize! > 0 &&
            _downloadedSize >= _totalSize!) {
          _cancelQueryTimer();
          bind.mainSetCommon(
              key: 'remove-downloader', value: widget.downloadId.value);
          widget.onStageChanged?.call('installing');
          setState(() => _installing = true);
          _install();
          return;
        }
      } catch (e) {
        _getDataFailedCount += 1;
        if (_getDataFailedCount > 3) err = e.toString();
      }
    }
    if (err.isNotEmpty) {
      _onError(err);
    } else {
      setState(() {});
    }
  }

  Future<void> _install() async {
    platformFFI.registerEventHandler(_kInstallEvent, _kInstallEvent,
        (evt) async {
      if (evt['cancelled'] == 'true') {
        _cancelQueryTimer();
        gFFI.dialogManager.dismissAll();
      } else if (evt.containsKey('error')) {
        _onError(evt['error'] as String);
      }
    }, replace: true);
    try {
      await bind.mainSetCommon(
          key: 'parsidesk-update-me', value: widget.downloadUrl);
    } catch (e) {
      _onError(e.toString());
    }
  }

  void _onError(String error) {
    _cancelQueryTimer();
    _showParsideskUpdateError(error);
  }

  double? get _fraction {
    if (_installing) return null;
    if (_totalSize == null || _totalSize == 0) return 0.0;
    return (_downloadedSize / _totalSize!).clamp(0.0, 1.0);
  }

  String _sizeText() {
    if (_totalSize == null || _totalSize == 0) return '';
    const mb = 1048576.0;
    return '${(_downloadedSize / mb).toStringAsFixed(1)} / '
        '${(_totalSize! / mb).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final fraction = _fraction;
    final accent = PdTokens.accent(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        PdTokens.isPardis(context) ? _pardisGold(context) : _kCyan;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 12,
            child: Stack(children: [
              Container(color: accent.withOpacity(dark ? 0.18 : 0.12)),
              if (fraction == null)
                LinearProgressIndicator(
                  minHeight: 12,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                )
              else
                AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: fraction,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [accent, secondary]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              fraction == null
                  ? translate('Installing update')
                  : '${(fraction * 100).floor()}%',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              _sizeText(),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 12,
                color: PdTokens.muted(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (fraction == null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: accent.withOpacity(dark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(PdTokens.radiusSmall),
              border: Border.all(color: accent.withOpacity(0.24)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    translate(
                        'The app will restart automatically to finish installing.'),
                    style: TextStyle(
                        fontSize: 12, color: PdTokens.body(context).color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
