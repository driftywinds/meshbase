import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/strings.dart';
import 'map_filters.dart';
import 'map_markers.dart';

/// Bottom sheet for the core local map's contact type and last-seen filters.
class MapFilterSheet extends StatefulWidget {
  const MapFilterSheet({
    required this.initial,
    required this.onChanged,
    super.key,
  });

  final MapFilters initial;
  final ValueChanged<MapFilters> onChanged;

  @override
  State<MapFilterSheet> createState() => _MapFilterSheetState();
}

class _MapFilterSheetState extends State<MapFilterSheet> {
  late MapFilters _filters = widget.initial;
  late final TextEditingController _keyPrefix = TextEditingController(
    text: widget.initial.keyPrefix,
  );

  @override
  void dispose() {
    _keyPrefix.dispose();
    super.dispose();
  }

  void _apply(MapFilters filters) {
    if (_keyPrefix.text != filters.keyPrefix) {
      _keyPrefix.text = filters.keyPrefix;
    }
    setState(() => _filters = filters);
    widget.onChanged(filters);
  }

  String _ageLabel(int hours) => switch (hours) {
    0 => strings.mapFilterAllTime,
    1 => strings.mapFilterOneHour,
    24 => strings.mapFilterOneDay,
    168 => strings.mapFilterSevenDays,
    720 => strings.mapFilterThirtyDays,
    4380 => strings.mapFilterSixMonths,
    _ => '$hours h',
  };

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.lg,
            0,
            MeshbaseSpace.lg,
            MeshbaseSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      strings.mapFiltersTooltip,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey<String>('map-filters-clear'),
                    onPressed: _filters.isDefault
                        ? null
                        : () => _apply(const MapFilters()),
                    child: Text(strings.mapClearFiltersAction),
                  ),
                  IconButton(
                    key: const ValueKey<String>('map-filters-close'),
                    tooltip: strings.closeAction,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                strings.mapFilterTypesHeading,
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: MeshbaseSpace.xs),
              Wrap(
                spacing: MeshbaseSpace.sm,
                runSpacing: MeshbaseSpace.xs,
                children: <Widget>[
                  for (final kind in kMapFilterKinds)
                    FilterChip(
                      key: ValueKey<String>('map-filter-type-${kind.name}'),
                      label: Text(mapMarkerKindLabel(kind)),
                      selected: _filters.visibleKinds.contains(kind),
                      onSelected: (selected) =>
                          _apply(_filters.toggleKind(kind, selected)),
                    ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              Text(
                strings.mapFilterLastSeenHeading,
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: MeshbaseSpace.xs),
              Wrap(
                spacing: MeshbaseSpace.sm,
                runSpacing: MeshbaseSpace.xs,
                children: <Widget>[
                  for (final hours in kMapTimeFilterHours)
                    ChoiceChip(
                      key: ValueKey<String>('map-filter-age-$hours'),
                      label: Text(_ageLabel(hours)),
                      selected: _filters.maxAgeHours == hours,
                      onSelected: (_) =>
                          _apply(_filters.withMaxAgeHours(hours)),
                    ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                strings.mapFilterLastSeenHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.textSecondary,
                ),
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              SwitchListTile(
                key: const ValueKey<String>('map-filter-keyprefix-enabled'),
                contentPadding: EdgeInsets.zero,
                title: Text(strings.mapFilterKeyPrefixTitle),
                value: _filters.keyPrefixEnabled,
                onChanged: (bool enabled) => _apply(
                  _filters.withKeyPrefix(
                    enabled: enabled,
                    prefix: _filters.keyPrefix,
                  ),
                ),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              TextField(
                key: const ValueKey<String>('map-filter-keyprefix-field'),
                controller: _keyPrefix,
                enabled: _filters.keyPrefixEnabled,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: strings.mapFilterKeyPrefixHint,
                  errorText: _filters.keyPrefixInvalid
                      ? strings.mapFilterKeyPrefixInvalid
                      : null,
                ),
                onChanged: (String value) => _apply(
                  _filters.withKeyPrefix(
                    enabled: _filters.keyPrefixEnabled,
                    prefix: value,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
