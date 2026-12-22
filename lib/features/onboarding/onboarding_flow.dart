import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart' show ChannelInfo;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/onboarding.dart';
import '../../core/radio/channel_setup.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/radio/radio_presets.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import '../contacts/contact_edit_page.dart';
import '../settings/radio_settings_page.dart';

/// The guided first-run flow (issue #138 / research #134):
/// connect Bluetooth → choose a radio preset or keep/custom → set node name →
/// join/ensure Public or add an optional first contact → Finish.
///
/// Progress, Skip and completion come from the persisted [OnboardingState] on
/// [AppModel], never from `model.device`. While the flow is on screen no
/// main-tab toolbar is built. Skip writes only app metadata; every radio write
/// happens only from an explicit user action on its step.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({
    required this.controller,
    this.presetSource = const MeshbaseRadioPresetSource(),
    super.key,
  });

  final RadioController controller;

  /// Offline starter presets; tests inject their own source. Production uses
  /// the static docs snapshot plus the Meshbase India profile and never touches the network.
  final RadioPresetSource presetSource;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  RadioController get _controller => widget.controller;
  AppModel get _model => _controller.model;

  bool _busy = false;
  bool _savingProgress = false;
  Future<void> Function()? _retryProgress;

  // Keep only the metadata operation. A preset or advert may already have
  // succeeded when the local database becomes unavailable.
  Future<void> _persist(Future<void> Function() save) async {
    if (_savingProgress) return;
    setState(() => _savingProgress = true);
    try {
      await save();
      _retryProgress = null;
    } on Object {
      _retryProgress = save;
    } finally {
      if (mounted) setState(() => _savingProgress = false);
    }
  }

  String? _notice;
  BannerTone _noticeTone = BannerTone.neutral;
  RadioPreset? _selectedPreset;
  String? _nodeNameDraft;

  PublicChannelPlan? _channelPlan;
  List<ChannelInfo?>? _channelSlots;
  String? _channelReadError;
  bool _channelsReading = false;
  bool _channelsRead = false;
  int _channelEpoch = 0;
  bool? _lastConnected;
  String? _lastRadioId;

  @override
  void initState() {
    super.initState();
    _model.addListener(_onModelChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFlow();
    });
  }

  @override
  void dispose() {
    _model.removeListener(_onModelChanged);
    super.dispose();
  }

  void _onModelChanged() {
    if (!mounted) return;
    _syncFlow();
    setState(() {});
  }

  /// Advances the persisted stage when a live radio makes it possible, and
  /// loads the channel slots when the channel step becomes visible.
  void _syncFlow() {
    final state = _model.onboarding;
    if (state.isDone) return;
    final connected =
        _model.connection == RadioConnection.connected && _model.device != null;
    final radioId = connected
        ? _model.device!.publicKeyHex.toLowerCase()
        : null;
    // A channel plan belongs to one live link to one radio. Invalidate it on
    // every disconnect/reconnect and on a radio identity change, so a slot
    // that was empty for the previous radio can never be written on the next
    // connection.
    if (_lastConnected != connected || _lastRadioId != radioId) {
      _lastConnected = connected;
      _lastRadioId = radioId;
      _invalidateChannelPlan();
    }
    if (connected && state.stage == OnboardingStage.connect) {
      if (!_savingProgress && _retryProgress == null) {
        unawaited(_advanceTo(OnboardingStage.radio));
      }
      return;
    }
    if (connected &&
        state.stage == OnboardingStage.channel &&
        !_channelsRead &&
        !_channelsReading) {
      unawaited(_loadChannels());
    }
  }

  void _invalidateChannelPlan() {
    _channelEpoch++;
    _channelSlots = null;
    _channelPlan = null;
    _channelReadError = null;
    _channelsReading = false;
    _channelsRead = false;
  }

  void _setNotice(String? text, {BannerTone tone = BannerTone.neutral}) {
    if (!mounted) return;
    setState(() {
      _notice = text;
      _noticeTone = tone;
    });
  }

  Future<void> _skip() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // Metadata only: no radio command is sent from Skip.
      await _persist(_controller.skipOnboarding);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advanceTo(
    OnboardingStage stage, {
    String? notice,
    BannerTone tone = BannerTone.neutral,
  }) => _persist(() async {
    await _controller.setOnboardingStage(stage);
    if (!mounted) return;
    if (notice != null) {
      _setNotice(notice, tone: tone);
    } else {
      setState(() => _notice = null);
    }
  });

  // ------------------------------------------------------------------ radio

  Future<void> _applySelectedPreset() async {
    final preset = _selectedPreset;
    if (preset == null || _busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    // Applying a starter preset sends CMD_SET_RADIO_PARAMS, which can cut
    // the radio off the local mesh immediately. Use the same explicit
    // warning as Settings → Radio before any frequency/BW/SF/CR write.
    final confirmed = await confirmRadioParamsChange(context);
    if (!mounted) return;
    if (!confirmed) {
      setState(() => _busy = false);
      return;
    }
    try {
      final outcome = await _controller.applyRadioPreset(preset);
      if (!mounted) return;
      switch (outcome) {
        case RadioPresetApplyOutcome.applied:
          await _advanceTo(
            OnboardingStage.nodeName,
            notice: strings.onboardingPresetApplied,
          );
        case RadioPresetApplyOutcome.pathHashUnsupported:
          await _advanceTo(
            OnboardingStage.nodeName,
            notice: strings.onboardingPresetPathHashUnsupported,
            tone: BannerTone.warning,
          );
        case RadioPresetApplyOutcome.pathHashUnconfirmed:
          await _advanceTo(
            OnboardingStage.nodeName,
            notice: strings.onboardingPresetPathHashUnconfirmed,
            tone: BannerTone.warning,
          );
        case RadioPresetApplyOutcome.parametersMismatch:
          _setNotice(
            strings.onboardingPresetNotApplied,
            tone: BannerTone.danger,
          );
        case RadioPresetApplyOutcome.parametersUnconfirmed:
          _setNotice(
            strings.onboardingPresetUnconfirmed,
            tone: BannerTone.danger,
          );
      }
    } on Object catch (error) {
      _setNotice(describeRadioParamsError(error), tone: BannerTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCustomRadio() async {
    if (_busy) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            RadioSettingsPage(controller: _controller),
      ),
    );
    if (mounted) {
      // The readback card shows whatever the radio now reports.
      setState(() {});
    }
  }

  Widget _presetTile(RadioPreset preset) {
    final selected = _selectedPreset?.id == preset.id;
    return ListTile(
      key: ValueKey<String>('onboarding-preset-${preset.id}'),
      enabled: !_busy,
      selected: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(preset.displayTitle),
      subtitle: Text(preset.summary),
      onTap: _busy
          ? null
          : () => setState(() {
              _selectedPreset = preset;
              _notice = null;
            }),
    );
  }

  Widget _radioReadback(RadioDevice device) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(strings.onboardingRadioReadback),
        MeshCard(
          children: <Widget>[
            ValueRow(
              label: strings.frequencyLabel,
              value: device.frequencyLabel,
            ),
            ValueRow(
              label: strings.bandwidthLabel,
              value: device.bandwidthLabel,
            ),
            ValueRow(
              label: strings.spreadingFactorLabel,
              value: 'SF${device.sf}',
            ),
            ValueRow(
              label: strings.codingRateLabel,
              value: device.codingRateLabel,
            ),
            ValueRow(
              label: strings.pathHashModeLabel,
              value: strings.onboardingFlowByte(device.pathHashMode + 1),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRadioStep(BuildContext context) {
    final device = _model.device!;
    final presets = widget.presetSource.presets;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(strings.onboardingRadioTitle, style: textTheme.headlineSmall),
        const SizedBox(height: MeshbaseSpace.sm),
        Text(strings.onboardingRadioBody, style: textTheme.bodyMedium),
        const SizedBox(height: MeshbaseSpace.sm),
        Text(strings.onboardingPresetSnapshot, style: textTheme.bodySmall),
        const SizedBox(height: MeshbaseSpace.sm),
        MeshCard(
          children: <Widget>[for (final preset in presets) _presetTile(preset)],
        ),
        const SizedBox(height: MeshbaseSpace.md),
        FilledButton(
          key: const ValueKey<String>('onboarding-apply-preset'),
          onPressed: _selectedPreset == null || _busy
              ? null
              : _applySelectedPreset,
          child: Text(strings.onboardingApplyPresetAction),
        ),
        const SizedBox(height: MeshbaseSpace.md),
        Wrap(
          spacing: MeshbaseSpace.md,
          runSpacing: MeshbaseSpace.md,
          children: <Widget>[
            OutlinedButton(
              key: const ValueKey<String>('onboarding-keep-current'),
              onPressed: _busy
                  ? null
                  : () => unawaited(_advanceTo(OnboardingStage.nodeName)),
              child: Text(strings.onboardingKeepCurrentAction),
            ),
            OutlinedButton(
              key: const ValueKey<String>('onboarding-custom'),
              onPressed: _busy ? null : _openCustomRadio,
              child: Text(strings.onboardingCustomAction),
            ),
          ],
        ),
        const SizedBox(height: MeshbaseSpace.sm),
        _radioReadback(device),
      ],
    );
  }

  // ------------------------------------------------------------------- name

  Future<void> _saveNodeName() async {
    final device = _model.device;
    if (device == null || _busy) return;
    final name = _nodeNameDraft ?? device.nodeName;
    if (name.isEmpty || utf8.encode(name).length > 31) {
      _setNotice(
        '${strings.invalidValue}: ${strings.onboardingNameBytes}',
        tone: BannerTone.danger,
      );
      return;
    }
    if (name == device.nodeName) {
      await _advanceTo(OnboardingStage.channel);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      // Applying the preset already happened on the previous step, so the
      // zero-hop advert sent by setAdvertName goes out on the new settings.
      await _controller.setAdvertName(name);
      if (!mounted) return;
      await _advanceTo(
        OnboardingStage.channel,
        notice: strings.onboardingNameSaved,
      );
    } on Object {
      if (!mounted) return;
      // One read-only read-back: never re-send the name or the advert.
      try {
        await _controller.refreshSelf();
      } on Object {
        // The read-back failed too; the model keeps the last reported name.
      }
      if (!mounted) return;
      if (_model.device?.nodeName == name) {
        await _advanceTo(
          OnboardingStage.channel,
          notice: strings.onboardingNameAdvertUnconfirmed,
          tone: BannerTone.warning,
        );
      } else {
        _setNotice(strings.onboardingNameUnconfirmed, tone: BannerTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _keepCurrentName() async {
    if (_busy) return;
    _nodeNameDraft = null;
    await _advanceTo(OnboardingStage.channel);
  }

  Widget _buildNameStep(BuildContext context) {
    final device = _model.device!;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(strings.onboardingNameTitle, style: textTheme.headlineSmall),
        const SizedBox(height: MeshbaseSpace.sm),
        Text(strings.onboardingNameBody, style: textTheme.bodyMedium),
        const SizedBox(height: MeshbaseSpace.lg),
        TextFormField(
          key: const ValueKey<String>('onboarding-node-name'),
          initialValue: _nodeNameDraft ?? device.nodeName,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: strings.nodeNameLabel,
            helperText: strings.onboardingNameBytes,
          ),
          onChanged: (String value) => _nodeNameDraft = value,
          onFieldSubmitted: (_) => unawaited(_saveNodeName()),
        ),
        const SizedBox(height: MeshbaseSpace.lg),
        FilledButton(
          key: const ValueKey<String>('onboarding-save-name'),
          onPressed: _busy ? null : _saveNodeName,
          child: Text(strings.onboardingSaveNameAction),
        ),
        const SizedBox(height: MeshbaseSpace.md),
        TextButton(
          key: const ValueKey<String>('onboarding-keep-name'),
          onPressed: _busy ? null : _keepCurrentName,
          child: Text(strings.onboardingKeepCurrentAction),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- channel

  Future<void> _loadChannels() async {
    if (_channelsReading) return;
    final epoch = _channelEpoch;
    if (mounted) {
      setState(() {
        _channelsReading = true;
        _channelReadError = null;
      });
    }
    try {
      final slots = await _controller.readChannelSlots();
      // A stale read from a previous link/radio must not repopulate the plan.
      if (!mounted || epoch != _channelEpoch) return;
      setState(() {
        _channelSlots = slots;
        _channelPlan = planPublicChannel(slots);
        _channelReadError = null;
        _channelsReading = false;
        _channelsRead = true;
      });
    } on Object catch (error) {
      if (!mounted || epoch != _channelEpoch) return;
      setState(() {
        _channelSlots = null;
        _channelPlan = null;
        _channelReadError = describeError(error);
        _channelsReading = false;
        _channelsRead = true;
      });
    }
  }

  /// Re-reads every slot (read-only) and rebuilds the Public-channel plan.
  Future<void> _reloadChannels() async {
    _channelEpoch++;
    if (mounted) {
      setState(() {
        _channelsRead = false;
        _channelsReading = false;
        _channelReadError = null;
        _channelPlan = null;
        _channelSlots = null;
      });
    }
    await _loadChannels();
  }

  /// Manual, read-only re-check. No radio write happens here.
  Future<void> _checkChannelsAgain() async {
    if (_busy) return;
    await _reloadChannels();
  }

  Future<void> _addPublicChannel() async {
    final plan = _channelPlan;
    if (plan == null ||
        plan.status != PublicChannelPlanStatus.free ||
        plan.slot == null ||
        _busy) {
      return;
    }
    final slot = plan.slot!;
    setState(() {
      _busy = true;
      _notice = null;
    });
    final epoch = _channelEpoch;
    // Revalidate the chosen slot immediately before any write: another client
    // may have occupied it since the earlier scan.
    Object? failure;
    var writeAttempted = false;
    try {
      final ChannelInfo current = await _controller.channelInfo(slot);
      if (!mounted) return;
      if (epoch != _channelEpoch) {
        setState(() => _busy = false);
        return;
      }
      if (!isChannelSlotEmpty(current)) {
        // Somebody used this slot after our earlier read. Never overwrite it:
        // re-read all slots and let the user decide from the fresh plan.
        await _reloadChannels();
        if (!mounted) return;
        _setNotice(strings.onboardingChannelSlotTaken, tone: BannerTone.danger);
        if (mounted) setState(() => _busy = false);
        return;
      }
      writeAttempted = true;
      await _controller.saveChannel(
        index: slot,
        name: meshcorePublicChannelName,
        secret: meshcorePublicChannelSecret,
      );
    } on Object catch (error) {
      failure = error;
    }
    if (!mounted) return;
    // One read-only re-read, whether the write returned or failed: a timeout
    // can hide an applied write. Never re-send the channel command.
    await _reloadChannels();
    if (!mounted) return;
    final planAfter = _channelPlan;
    final joinedSlot = planAfter?.status == PublicChannelPlanStatus.joined
        ? planAfter!.slot
        : null;
    final observed = joinedSlot == null ? null : _channelSlots?[joinedSlot];
    if (joinedSlot != null && observed != null) {
      // saveChannel only updates the model/store after its own read-back
      // returns. A timeout after a successful write may leave the radio with
      // Public while the app still lacks it; reconcile from the observation.
      await _controller.reconcileObservedChannel(observed);
      if (!mounted) return;
      if (writeAttempted) _setNotice(strings.onboardingChannelAdded);
    } else if (failure is StateError &&
        failure.message == 'No radio connected') {
      _setNotice(strings.errorTextConnectARadioFirst, tone: BannerTone.danger);
    } else {
      _setNotice(strings.onboardingChannelUnconfirmed, tone: BannerTone.danger);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _addFirstContact() async {
    if (_busy) return;
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            ContactEditPage(controller: _controller),
      ),
    );
    if (!mounted) return;
    if (added == true) _setNotice(strings.contactQrAdded);
  }

  Future<void> _finishChannelStep() async {
    if (_busy || _channelsReading) return;
    await _advanceTo(OnboardingStage.finish);
  }

  Widget _channelStatus(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (_channelReadError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          StatusBanner(
            text: strings.onboardingChannelReadFailed,
            icon: Icons.error_outline,
            tone: BannerTone.danger,
          ),
          const SizedBox(height: MeshbaseSpace.xs),
          Text(_channelReadError!, style: textTheme.bodySmall),
          const SizedBox(height: MeshbaseSpace.sm),
        ],
      );
    }
    final plan = _channelPlan;
    if (plan == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.lg),
        child: Row(
          children: <Widget>[
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: MeshbaseSpace.md),
            Expanded(
              child: Text(
                strings.onboardingChannelReading,
                style: textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }
    final slot = plan.slot ?? 0;
    switch (plan.status) {
      case PublicChannelPlanStatus.joined:
        return Text(
          strings.onboardingChannelJoined(slot),
          style: textTheme.bodyMedium,
        );
      case PublicChannelPlanStatus.otherPublic:
        return Text(
          strings.onboardingChannelOtherPublic(slot),
          style: textTheme.bodyMedium,
        );
      case PublicChannelPlanStatus.free:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              strings.onboardingChannelFree(slot),
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: MeshbaseSpace.sm),
            FilledButton(
              key: const ValueKey<String>('onboarding-channel-add'),
              onPressed: _busy ? null : _addPublicChannel,
              child: Text(strings.onboardingChannelAddAction),
            ),
          ],
        );
      case PublicChannelPlanStatus.full:
        return Text(strings.onboardingChannelFull, style: textTheme.bodyMedium);
      case PublicChannelPlanStatus.unknown:
        return Text(
          strings.onboardingChannelUnknown,
          style: textTheme.bodyMedium,
        );
    }
  }

  Widget _buildChannelStep(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(strings.onboardingChannelTitle, style: textTheme.headlineSmall),
        const SizedBox(height: MeshbaseSpace.sm),
        Text(strings.onboardingChannelBody, style: textTheme.bodyMedium),
        const SizedBox(height: MeshbaseSpace.lg),
        _channelStatus(context),
        const SizedBox(height: MeshbaseSpace.md),
        if (_channelReadError != null ||
            _channelPlan?.status == PublicChannelPlanStatus.unknown)
          Padding(
            padding: const EdgeInsets.only(bottom: MeshbaseSpace.md),
            child: OutlinedButton(
              key: const ValueKey<String>('onboarding-channel-check-again'),
              onPressed: _busy ? null : _checkChannelsAgain,
              child: Text(strings.onboardingChannelCheckAgainAction),
            ),
          ),
        FilledButton(
          key: const ValueKey<String>('onboarding-channel-continue'),
          onPressed: _busy || _channelsReading ? null : _finishChannelStep,
          child: Text(strings.onboardingContinueAction),
        ),
        const SizedBox(height: MeshbaseSpace.xl),
        OutlinedButton.icon(
          key: const ValueKey<String>('onboarding-add-contact'),
          onPressed: _busy ? null : _addFirstContact,
          icon: const Icon(Icons.person_add_alt),
          label: Text(strings.onboardingAddContactAction),
        ),
        const SizedBox(height: MeshbaseSpace.xs),
        Text(strings.onboardingAddContactHint, style: textTheme.bodySmall),
      ],
    );
  }

  // ----------------------------------------------------------------- finish

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _persist(_controller.completeOnboarding);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildFinishStep(BuildContext context) {
    final device = _model.device!;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(strings.onboardingFinishTitle, style: textTheme.headlineSmall),
        const SizedBox(height: MeshbaseSpace.sm),
        Text(strings.onboardingFinishBody, style: textTheme.bodyMedium),
        const SizedBox(height: MeshbaseSpace.lg),
        MeshCard(
          children: <Widget>[
            ValueRow(label: strings.nodeNameLabel, value: device.nodeName),
            ValueRow(
              label: strings.frequencyLabel,
              value: device.frequencyLabel,
            ),
            ValueRow(
              label: strings.bandwidthLabel,
              value: device.bandwidthLabel,
            ),
            ValueRow(
              label: strings.spreadingFactorLabel,
              value: 'SF${device.sf}',
            ),
            ValueRow(
              label: strings.codingRateLabel,
              value: device.codingRateLabel,
            ),
          ],
        ),
        const SizedBox(height: MeshbaseSpace.lg),
        FilledButton(
          key: const ValueKey<String>('onboarding-finish'),
          onPressed: _busy ? null : _finish,
          child: Text(strings.onboardingFinishAction),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final state = _model.onboarding;
    if (state.isDone) return const SizedBox.shrink();
    final retry = _retryProgress;
    if (retry != null) {
      return Scaffold(
        body: SafeArea(
          child: EmptyState(
            icon: Icons.error_outline,
            title: strings.onboardingTitle,
            body: strings.onboardingSaveFailed,
            action: FilledButton(
              onPressed: _savingProgress ? null : () => _persist(retry),
              child: Text(strings.retryInlineAction),
            ),
          ),
        ),
      );
    }
    if (_savingProgress) return const Scaffold(body: LoadingView());
    final connected =
        _model.connection == RadioConnection.connected && _model.device != null;
    if (!connected) {
      return ConnectPage(
        controller: _controller,
        onboarding: true,
        onSkip: _skip,
      );
    }
    final stage = state.stage == OnboardingStage.connect
        ? OnboardingStage.radio
        : state.stage;
    final step = stage.index;
    final total = OnboardingStage.finish.index;
    final Widget body = switch (stage) {
      OnboardingStage.radio => _buildRadioStep(context),
      OnboardingStage.nodeName => _buildNameStep(context),
      OnboardingStage.channel => _buildChannelStep(context),
      OnboardingStage.finish => _buildFinishStep(context),
      OnboardingStage.connect => _buildRadioStep(context),
    };
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.onboardingTitle),
        actions: <Widget>[
          const ManualHelpButton(ManualTopic.firstRadio),
          TextButton(
            key: const ValueKey<String>('onboarding-skip'),
            onPressed: _busy ? null : _skip,
            child: Text(strings.onboardingSkipAction),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter,
            MeshbaseSpace.sm,
            MeshbaseSpace.gutter,
            MeshbaseSpace.xxl,
          ),
          children: <Widget>[
            Text(
              strings.onboardingStep(step, total),
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: context.palette.textSecondary),
            ),
            const SizedBox(height: MeshbaseSpace.xs),
            LinearProgressIndicator(value: step / total),
            const SizedBox(height: MeshbaseSpace.lg),
            if (_notice != null) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
                child: StatusBanner(
                  text: _notice!,
                  icon: switch (_noticeTone) {
                    BannerTone.danger => Icons.error_outline,
                    BannerTone.warning => Icons.warning_amber_rounded,
                    BannerTone.neutral => Icons.info_outline,
                  },
                  tone: _noticeTone,
                ),
              ),
              const SizedBox(height: MeshbaseSpace.lg),
            ],
            body,
          ],
        ),
      ),
    );
  }
}
