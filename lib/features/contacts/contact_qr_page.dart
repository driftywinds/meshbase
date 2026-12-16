import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/contact_qr.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

/// The contact QR screen: one tab scans someone else's code, the other shows
/// this node's own contact code.
///
/// The QR payload is the documented MeshCore URL
/// (`meshcore://contact/add?name=…&public_key=…&type=…`, upstream
/// `docs/qr_codes.md`).
class ContactQrPage extends StatefulWidget {
  const ContactQrPage({
    required this.model,
    required this.controller,
    this.initialTab = 0,
    this.scannerBuilder,
    super.key,
  });

  final AppModel model;
  final RadioController controller;

  /// 0 = Scan, 1 = My QR.
  final int initialTab;

  /// Test seam: replaces the camera preview with a widget that calls the
  /// callback with a scanned value. Production leaves this null.
  final Widget Function(BuildContext context, ValueChanged<String> onDetected)?
  scannerBuilder;

  @override
  State<ContactQrPage> createState() => _ContactQrPageState();
}

class _ContactQrPageState extends State<ContactQrPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.initialTab.clamp(0, 1),
  )..addListener(_onTabChanged);
  ContactQrData? _scanned;
  String? _scanError;
  bool _adding = false;

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  bool get _connected => widget.model.connection == RadioConnection.connected;

  void _handleScan(String raw) {
    if (_scanned != null || _adding) return;
    final result = parseContactQr(raw);
    if (result.data == null) {
      if (mounted) {
        setState(() => _scanError = _failureText(result.failure!));
      }
      return;
    }
    if (mounted) {
      setState(() {
        _scanned = result.data;
        _scanError = null;
      });
    }
  }

  void _scanAgain() {
    setState(() {
      _scanned = null;
      _scanError = null;
      _adding = false;
    });
  }

  Future<void> _add(ContactQrData data) async {
    if (!_connected || _adding) return;
    setState(() => _adding = true);
    final existing = widget.model.contactById(
      data.publicKeyHex.substring(0, 12),
    );
    try {
      await widget.controller.addUpdateContact(
        Contact(
          pubkey: Uint8List.fromList(bytesFromHex(data.publicKeyHex)),
          type: _typeByte(_contactType(data.type)),
          flags: 0,
          outPathLen: 0xFF,
          outPath: Uint8List(64),
          name: data.name,
          lastAdvertTimestamp: 0,
          latE6: 0,
          lonE6: 0,
          lastmod: 0,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        existing != null ? Strings.contactQrUpdated : Strings.contactQrAdded,
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _adding = false;
          _scanError = describeError(error);
        });
      }
    }
  }

  String _failureText(ContactQrFailure failure) => switch (failure) {
    ContactQrFailure.notContact => Strings.qrNotContact,
    ContactQrFailure.channelNotSupported => Strings.qrChannelNotSupported,
    ContactQrFailure.missingField => Strings.qrMissingField,
    ContactQrFailure.nameTooLong => Strings.qrNameTooLong,
    ContactQrFailure.invalidPublicKey => Strings.qrInvalidPublicKey,
    ContactQrFailure.invalidType => Strings.qrInvalidType,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.contactQrTitle),
        bottom: TabBar(
          controller: _tabs,
          tabs: const <Widget>[
            Tab(text: Strings.scanQrTab),
            Tab(text: Strings.myQrTab),
          ],
        ),
      ),
      body: _tabs.index == 0 ? _buildScan(context) : _buildMyQr(context),
    );
  }

  Widget _buildScan(BuildContext context) {
    final scanner =
        widget.scannerBuilder?.call(context, _handleScan) ??
        _CameraScan(onDetected: _handleScan);
    return Column(
      children: <Widget>[
        const StatusBanner(
          text: Strings.scanQrInstruction,
          icon: Icons.qr_code_scanner,
        ),
        if (!_connected)
          const StatusBanner(
            text: Strings.radioDisconnectedBar,
            icon: Icons.sensors_off_outlined,
            tone: BannerTone.warning,
          ),
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: scanner),
              if (_scanError != null)
                Positioned(
                  top: MeshbaseSpace.md,
                  left: MeshbaseSpace.gutter,
                  right: MeshbaseSpace.gutter,
                  child: StatusBanner(
                    text: _scanError!,
                    icon: Icons.error_outline,
                    tone: BannerTone.danger,
                  ),
                ),
              if (_scanned != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _ScannedContactCard(
                    data: _scanned!,
                    connected: _connected,
                    adding: _adding,
                    onAdd: () => _add(_scanned!),
                    onScanAgain: _adding ? null : _scanAgain,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMyQr(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final device = widget.model.device;
        if (device == null) {
          return const EmptyState(
            icon: Icons.qr_code_2,
            title: Strings.myQrNeedsRadioTitle,
            body: Strings.myQrNeedsRadioBody,
          );
        }
        final name = device.nodeName.trim().isEmpty
            ? device.name.trim()
            : device.nodeName.trim();
        String uri;
        try {
          uri = buildContactQrUri(
            name: name,
            publicKeyHex: device.publicKeyHex,
            type: 1,
          );
        } on ArgumentError {
          return const EmptyState(
            icon: Icons.error_outline,
            title: Strings.myQrUnusable,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter,
            MeshbaseSpace.xl,
            MeshbaseSpace.gutter,
            MeshbaseSpace.xxl,
          ),
          children: <Widget>[
            Center(
              child: ContactQrImage(
                data: uri,
                semanticsLabel: Strings.contactQrSemantics(name),
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            Text(
              name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: MeshbaseSpace.xs),
            Text(
              Strings.myQrNote,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: MeshbaseColors.textSecondary),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            MeshCard(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.publicKeyLabel,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: MeshbaseColors.textSecondary),
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      SelectableText(
                        device.publicKeyHex,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The white QR tile. The payload URL is public so a test can assert exactly
/// what the page encodes without reaching into the painter.
class ContactQrImage extends StatelessWidget {
  const ContactQrImage({
    required this.data,
    required this.semanticsLabel,
    super.key,
  });

  final String data;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MeshbaseSpace.md),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
      ),
      child: QrImageView(
        data: data,
        version: QrVersions.auto,
        size: 240,
        backgroundColor: const Color(0xFFFFFFFF),
        semanticsLabel: semanticsLabel,
      ),
    );
  }
}

class _ScannedContactCard extends StatelessWidget {
  const _ScannedContactCard({
    required this.data,
    required this.connected,
    required this.adding,
    required this.onAdd,
    required this.onScanAgain,
  });

  final ContactQrData data;
  final bool connected;
  final bool adding;
  final VoidCallback onAdd;
  final VoidCallback? onScanAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MeshCard(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(MeshbaseSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  MeshAvatar(seed: data.name, size: 40),
                  const SizedBox(width: MeshbaseSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(data.name, style: theme.textTheme.titleMedium),
                        Text(
                          _typeLabel(data.type),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: MeshbaseColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Text(
                Strings.publicKeyLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
              SelectableText(
                data.publicKeyHex,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton(
                      onPressed: connected && !adding ? onAdd : null,
                      child: adding
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(Strings.addScannedContactAction),
                    ),
                  ),
                  const SizedBox(width: MeshbaseSpace.sm),
                  TextButton(
                    onPressed: onScanAgain,
                    child: const Text(Strings.scanAgainAction),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CameraScan extends StatefulWidget {
  const _CameraScan({required this.onDetected});

  final ValueChanged<String> onDetected;

  @override
  State<_CameraScan> createState() => _CameraScanState();
}

enum _CameraState { checking, granted, denied, permanentlyDenied }

class _CameraScanState extends State<_CameraScan> {
  _CameraState _state = _CameraState.checking;
  MobileScannerController? _scanner;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  @override
  void dispose() {
    unawaited(_scanner?.dispose());
    super.dispose();
  }

  Future<void> _ask() async {
    PermissionStatus status;
    try {
      status = await Permission.camera.status;
      if (status.isDenied) status = await Permission.camera.request();
    } on Object {
      if (mounted) setState(() => _state = _CameraState.denied);
      return;
    }
    if (!mounted) return;
    if (status.isGranted) {
      await _scanner?.dispose();
      _scanner = MobileScannerController(
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
      if (mounted) setState(() => _state = _CameraState.granted);
      return;
    }
    setState(() {
      _state = status.isPermanentlyDenied
          ? _CameraState.permanentlyDenied
          : _CameraState.denied;
    });
  }

  void _retry() {
    unawaited(_scanner?.dispose());
    _scanner = MobileScannerController(
      formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
    setState(() => _attempt++);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        widget.onDetected(value);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_state) {
      case _CameraState.checking:
        return const LoadingView();
      case _CameraState.denied:
      case _CameraState.permanentlyDenied:
        final theme = Theme.of(context);
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(MeshbaseSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.no_photography_outlined,
                  size: 48,
                  color: MeshbaseColors.textSecondary,
                ),
                const SizedBox(height: MeshbaseSpace.md),
                Text(
                  Strings.cameraAccessTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: MeshbaseSpace.sm),
                Text(
                  Strings.cameraAccessBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: MeshbaseColors.textSecondary,
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                FilledButton(
                  onPressed: _state == _CameraState.denied
                      ? () {
                          setState(() => _state = _CameraState.checking);
                          unawaited(_ask());
                        }
                      : () => unawaited(openAppSettings()),
                  child: Text(
                    _state == _CameraState.denied
                        ? Strings.allowCameraAction
                        : Strings.openSettingsAction,
                  ),
                ),
              ],
            ),
          ),
        );
      case _CameraState.granted:
        return MobileScanner(
          key: ValueKey<int>(_attempt),
          controller: _scanner,
          onDetect: _onDetect,
          errorBuilder: (BuildContext context, MobileScannerException error) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(MeshbaseSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.no_photography_outlined,
                      size: 48,
                      color: MeshbaseColors.textSecondary,
                    ),
                    const SizedBox(height: MeshbaseSpace.md),
                    Text(
                      Strings.cameraUnavailable,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: MeshbaseSpace.sm),
                    Text(
                      error.errorCode.message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: MeshbaseSpace.lg),
                    OutlinedButton(
                      onPressed: _retry,
                      child: const Text(Strings.cameraTryAgainAction),
                    ),
                  ],
                ),
              ),
            );
          },
        );
    }
  }
}

ContactType _contactType(int type) => switch (type) {
  1 => ContactType.chat,
  2 => ContactType.repeater,
  3 => ContactType.roomServer,
  4 => ContactType.sensor,
  _ => ContactType.unknown,
};

int _typeByte(ContactType type) => switch (type) {
  ContactType.chat => 1,
  ContactType.repeater => 2,
  ContactType.roomServer => 3,
  ContactType.sensor => 4,
  ContactType.unknown => 0,
};

String _typeLabel(int type) => switch (type) {
  1 => 'Chat',
  2 => 'Repeater',
  3 => 'Room server',
  4 => 'Sensor',
  _ => 'Unknown',
};
