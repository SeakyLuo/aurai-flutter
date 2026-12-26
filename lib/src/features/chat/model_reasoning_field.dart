import 'package:flutter/material.dart';
import '../../domain/model_provider.dart';
import '../../providers/model_reasoning_options.dart';
import 'choice_sheet.dart';
import 'reasoning_slider.dart';
import 'settings_appearance.dart';
import 'settings_icon.dart';

class ModelReasoningField extends StatelessWidget {
  const ModelReasoningField({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.providerDefault = false,
    this.useSlider = false,
    this.fastMode,
    this.onFastModeChanged,
    this.inheritedValue,
    this.description,
    this.inheritLabel = '跟随供应商',
  });

  final ReasoningOptions choices;
  final ModelReasoning value;
  final ValueChanged<ModelReasoning>? onChanged;
  final bool providerDefault;
  final bool useSlider;
  final bool? fastMode;
  final ValueChanged<bool>? onFastModeChanged;
  final ModelReasoning? inheritedValue;
  final String? description;
  final String inheritLabel;

  @override
  Widget build(BuildContext context) {
    if (choices.values.isEmpty) return const SizedBox.shrink();
    final showSlider =
        useSlider && !choices.values.contains(ModelReasoning.enabled);
    final canReset = onChanged != null && value != ModelReasoning.inherit;
    final selectedValue = value == ModelReasoning.inherit
        ? value
        : choices.effective(value);
    final options = [
      if (!providerDefault) ModelReasoning.inherit,
      if (providerDefault || selectedValue == ModelReasoning.automatic)
        ModelReasoning.automatic,
      ...choices.values,
    ];
    final title = providerDefault ? '供应商默认${choices.title}' : choices.title;
    String label(ModelReasoning option) =>
        option == ModelReasoning.inherit && inheritedValue != null
        ? '$inheritLabel（${choices.effective(inheritedValue!).label}）'
        : option.label;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              if (showSlider)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IconButton(
                    tooltip: '恢复默认',
                    onPressed: canReset
                        ? () => onChanged!(ModelReasoning.inherit)
                        : null,
                    icon: SettingsIcon(
                      type: SettingsIconType.reset,
                      color: canReset
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).disabledColor,
                    ),
                  ),
                ),
            ],
          ),
          Material(
            color: settingsFieldColor(context),
            borderRadius: BorderRadius.circular(26),
            clipBehavior: Clip.antiAlias,
            child: showSlider
                ? ReasoningSlider(
                    fastMode: fastMode,
                    onFastModeChanged: onFastModeChanged,
                    levels: choices.values,
                    value: selectedValue,
                    inherited: inheritedValue!,
                    onChanged: onChanged,
                  )
                : ListTile(
                    minTileHeight: settingsCardHeight,
                    contentPadding: settingsCardPadding,
                    title: Text(label(selectedValue)),
                    trailing: const SettingsIcon(
                      type: SettingsIconType.chevronDown,
                    ),
                    onTap: onChanged == null
                        ? null
                        : () async {
                            final selected =
                                await showChoiceSheet<ModelReasoning>(
                                  context,
                                  title: title,
                                  selected: selectedValue,
                                  allowSearch: false,
                                  choices: [
                                    for (final option in options)
                                      (value: option, label: label(option)),
                                  ],
                                );
                            if (context.mounted &&
                                selected != null &&
                                selected != value) {
                              onChanged!(selected);
                            }
                          },
                  ),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Text(
                description!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
